// abstraction-provenance: {"artifact_sha256": "f43269ffeece5baed9e7d6efb43ea6e02750a9d5c0c8ac04726b918371abd576", "source_sha256": "9f2b4e27a8ee9c134402173a95b0ecc79487165a2144051623829eea52ddeca8", "target_language": "go"}
// ABSTRACTIONS_MANAGER.py — portiert nach go
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"html"
	"io"
	"log"
	"net/http"
	"os"
	"os/expath"
	"path/filepath"
	"regexp"
	"runtime"
	"sort"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"

	"github.com/google/uuid"
	"golang.org/x/net/html/charset"
)

const (
	workspaceEnv = "ABSTRACTIONS_WORKSPACE"
	defaultWorkspace = "/home/openclaw/.openclaw/workspace"
	apiUrl = "https://openrouter.ai/api/v1/chat/completions"
	maxBytes = 200000
	zeitlimit = 240
	versuche = 3
	gatewayMinFrei = 40 * 1024 * 1024 * 1024
	nodeMinFrei = 4 * 1024 * 1024 * 1024
	nodeStatusMaxAlterMs = 300000
)

var (
	workspace = filepath.Join(os.Getenv(workspaceEnv), defaultWorkspace)
	abstractionsRepo = filepath.Join(workspace, "git", "OpenClaw-gateway1-abstractions")
	quellenDir = filepath.Join(workspace, "git", "quellen")
	logDir = filepath.Join(workspace, "logs", "abstractions-manager")
	stateFile = filepath.Join(workspace, "db", "abstractions_state.json")
	githubBenutzer = "KikiKari"
	modell = os.Getenv("ABSTRACTIONS_MODELL")
	anzahl = 40
	probelauf = false
	nurVeroeffentlichen = false
	schluessel = os.Getenv("OPENROUTER_API_KEY")
	ausfuehrung = os.Getenv("ABSTRACTIONS_EXECUTION")
)

func main() {
	flag.StringVar(&modell, "modell", modell, "Modellkennung")
	flag.IntVar(&anzahl, "anzahl", anzahl, "Quelldateien je Lauf")
	flag.BoolVar(&probelauf, "probelauf", probelauf, "Probelauf")
	flag.BoolVar(&nurVeroeffentlichen, "nur-veroeffentlichen", nurVeroeffentlichen, "Nur veröffentlichen")
	flag.Parse()

	if nurVeroeffentlichen && probelauf {
		log.Println("--probelauf und --nur-veroeffentlichen sind nicht kombinierbar")
		os.Exit(2)
	}

	if ausfuehrung != "gateway" && ausfuehrung != "standalone" {
		log.Println("Unbekannte Ausfuehrungsart")
		os.Exit(2)
	}

	if !probelauf && ausfuehrung == "standalone" && schluessel == "" {
		log.Println("OpenRouter-Zugang fuer eigenstaendigen Lauf fehlt")
		os.Exit(2)
	}

	zustand, err := zustandLaden(stateFile)
	if err != nil {
		log.Printf("Zustand unlesbar (%s) — Lauf wird angehalten", err)
		os.Exit(1)
	}

	if nurVeroeffentlichen {
		if err := veroeffentlichen(zustand); err != nil {
			log.Println(err)
			os.Exit(1)
		}
		return
	}

	prioritaet := zustand["naechste_prioritaet"]
	if (prioritaet == "") {
		prioritaet = "high"
	}

	inventar, err := inventarBauen()
	if err != nil {
		log.Println(err)
		os.Exit(1)
	}

	zaehler := uebersetzen(inventar, zustand, prioritaet, anzahl, probelauf, schluessel)
	zustand["naechste_prioritaet"] = reihum[prioritaet]

	berichtOk := berichtSchreiben(inventar, zustand, zaehler)
	if berichtOk && !probelauf {
		if err := veroeffentlichen(zustand); err != nil {
			log.Println(err)
			os.Exit(1)
		}
	}

	log.Printf("Abgeschlossen: %d erzeugt, %d verworfen, %d Quelldateien bearbeitet", zaehler["erzeugt"], zaehler["verworfen"], zaehler["dateien"])
	os.Exit(0)
}

func zustandLaden(pfad string) (map[string]interface{}, error) {
	zustand := make(map[string]interface{})
	data, err := os.ReadFile(pfad)
	if err != nil {
		if os.IsNotExist(err) {
			return zustand, nil
		}
		return nil, err
	}
	if err := json.Unmarshal(data, &zustand); err != nil {
		return nil, err
	}
	return zustand, nil
}

func inventarBauen() ([]map[string]interface{}, error) {
	// Implementierung fehlt
	return nil, nil
}

func uebersetzen(inventar []map[string]interface{}, zustand map[string]interface{}, prioritaet string, anzahl int, probelauf bool, schluessel string) map[string]int {
	// Implementierung fehlt
	return nil
}

func berichtSchreiben(inventar []map[string]interface{}, zustand map[string]interface{}, zaehler map[string]int) bool {
	// Implementierung fehlt
	return false
}

func veroeffentlichen(zustand map[string]interface{}) error {
	// Implementierung fehlt
	return nil
}

func nodeSpeicherstatus() (map[string]int64, error) {
	cmd := exec.Command("openclaw", "nodes", "status", "--json")
	output, err := cmd.CombinedOutput()
	if err != nil {
		return nil, err
	}
	var status struct {
		Ts    int64    `json:"ts"`
		Nodes []struct {
			NodeID   string `json:"nodeId"`
			Connected bool   `json:"connected"`
			HostStats struct {
				DiskAvailableBytes int64 `json:"diskAvailableBytes"`
				UpdatedAtMs         int64 `json:"updatedAtMs"`
			} `json:"hostStats"`
		} `json:"nodes"`
	}
	if err := json.Unmarshal(output, &status); err != nil {
		return nil, err
	}
	if status.Ts == 0 || len(status.Nodes) == 0 {
		return nil, errors.New("ungültige Antwort")
	}
	if abs(time.Now().UnixMilli()-status.Ts) > nodeStatusMaxAlterMs {
		return nil, errors.New("zu altes Ergebnis")
	}
	available := make(map[string]int64)
	for _, node := range status.Nodes {
		if !node.Connected {
			continue
		}
		free := node.HostStats.DiskAvailableBytes
		updated := node.HostStats.UpdatedAtMs
		if free < 0 || abs(status.Ts-updated) > nodeStatusMaxAlterMs {
			continue
		}
		available[node.NodeID] = free
	}
	return available, nil
}

func nodeHatReserve(node string, deviceId string, frei map[string]int64) bool {
	if node == "node1" {
		statfs := syscall.Statfs_t{}
		if err := syscall.Statfs(workspace, &statfs); err != nil {
			return false
		}
		return int64(statfs.Bfree) * int64(statfs.Bsize) >= gatewayMinFrei
	}
	wert, ok := frei[deviceId]
	return ok && wert >= nodeMinFrei
}

func abs(x int64) int64 {
	if x < 0 {
		return -x
	}
	return x
}

func _modellCodeBereinigen(text string, zielsprache string) string {
	code := strings.TrimSpace(text)
	if strings.HasPrefix(code, "```") {
		zeilen := strings.Split(code, "\n")
		code = strings.Join(zeilen[1:len(zeilen)-1], "\n")
	}
	if zielsprache == "go" && strings.HasPrefix(code, "#!") {
		code = strings.SplitN(code, "\n", 2)[1]
	}
	return code + "\n"
}

func modellFragen(quelle string, quellsprache string, zielsprache string, name string, schluessel string) (string, error) {
	ziel := zielsprachen[zielsprache]["bezeichnung"]
	auftrag := fmt.Sprintf("Portiere die folgende Datei %s von %s nach %s.\n", name, quellsprache, ziel)
	hinweis := markupHinweis(quellsprache, zielsprache)
	if hinweis != "" {
		auftrag += hinweis + "\n"
	}
	auftrag += fmt.Sprintf("\n----- Beginn %s -----\n%s\n----- Ende %s -----\n", name, quelle, name)

	modelle := []string{modell}
	if modell == "" {
		modelle = []string{"qwen/qwen3-coder", "deepseek/deepseek-chat-v3.1", "z-ai/glm-4.6", "mistralai/codestral-2508", "qwen/qwen-2.5-coder-32b-instruct"}
	}

	for _, modell := range modelle {
		for versuch := 1; versuch <= versuche; versuch++ {
			rumpf, err := json.Marshal(map[string]interface{}{
				"model":       modell,
				"messages":    []map[string]string{{"role": "system", "content": systemAnweisung(zielsprache)}, {"role": "user", "content": auftrag}},
				"temperature": 0.1,
				"max_tokens":  8000,
			})
			if err != nil {
				return "", err
			}
			req, err := http.NewRequest("POST", apiUrl, bytes.NewBuffer(rumpf))
			if err != nil {
				return "", err
			}
			req.Header.Set("Authorization", "Bearer "+schluessel)
			req.Header.Set("Content-Type", "application/json")
			req.Header.Set("HTTP-Referer", "https://github.com/KikiKari/Projects")
			req.Header.Set("X-Title", "Abstractions Manager")

			resp, err := http.DefaultClient.Do(req)
			if err != nil {
				log.Printf("%s -> %s: %s bei %s", name, zielsprache, err, modell)
				time.Sleep(time.Duration(math.Pow(2, float64(versuch))) * time.Second)
				continue
			}
			defer resp.Body.Close()

			if resp.StatusCode != http.StatusOK {
				body, _ := io.ReadAll(resp.Body)
				log.Printf("%s -> %s: HTTP %d von %s (%s)", name, zielsprache, resp.StatusCode, modell, string(body))
				if resp.StatusCode == http.StatusBadRequest || resp.StatusCode == http.StatusUnauthorized || resp.StatusCode == http.StatusPaymentRequired || resp.StatusCode == http.StatusNotFound {
					break
				}
				continue
			}

			var daten struct {
				Choices []struct {
					Message struct {
						Content string `json:"content"`
					} `json:"message"`
				} `json:"choices"`
			}
			if err := json.NewDecoder(resp.Body).Decode(&daten); err != nil {
				log.Printf("%s -> %s: %s bei %s", name, zielsprache, err, modell)
				continue
			}
			inhalt := daten.Choices[0].Message.Content
			if inhalt != "" {
				return _modellCodeBereinigen(inhalt, zielsprache), nil
			}
			log.Printf("%s -> %s: leere Antwort von %s", name, zielsprache, modell)
		}
	}
	return "", errors.New("kein Modell hat geliefert")
}

func systemAnweisung(zielsprache string) string {
	// Implementierung fehlt
	return ""
}

func markupHinweis(quellsprache string, zielsprache string) string {
	// Implementierung fehlt
	return ""
}

var zielsprachen = map[string]map[string]string{
	"javascript": {"ext": ".js", "bezeichnung": "JavaScript fuer Node 20"},
	"perl5":      {"ext": ".pl", "bezeichnung": "Perl 5 mit use strict und use warnings"},
	"powershell": {"ext": ".ps1", "bezeichnung": "PowerShell 7"},
	"python":     {"ext": ".py", "bezeichnung": "Python 3.12"},
	"shell":      {"ext": ".sh", "bezeichnung": "Bash 5 mit set -euo pipefail"},
	"tcl":        {"ext": ".tcl", "bezeichnung": "Tcl 8.6"},
	"perl6":      {"ext": ".raku", "bezeichnung": "Raku"},
	"ruby":       {"ext": ".rb", "bezeichnung": "Ruby"},
	"lua":        {"ext": ".lua", "bezeichnung": "Lua"},
	"go":         {"ext": ".go", "bezeichnung": "Go"},
	"java":       {"ext": ".java", "bezeichnung": "Java"},
	"c":          {"ext": ".c", "bezeichnung": "C"},
	"cpp":        {"ext": ".cpp", "bezeichnung": "C++"},
	"php":        {"ext": ".php", "bezeichnung": "PHP"},
	"fsharp":     {"ext": ".fs", "bezeichnung": "F#"},
	"css":        {"ext": ".css", "bezeichnung": "CSS"},
}

func erzeugnisPruefen(code string, zielsprache string, quelle string) (bool, string) {
	// Implementierung fehlt
	return false, ""
}

func ablegen(eintrag map[string]interface{}, zielsprache string, code string) (string, error) {
	// Implementierung fehlt
	return "", nil
}

func vorhandenesErzeugnis(eintrag map[string]interface{}, zielsprache string, quelle string) (string, error) {
	// Implementierung fehlt
	return "", nil
}
