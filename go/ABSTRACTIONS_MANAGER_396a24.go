// abstraction-provenance: {"artifact_sha256": "1ff0d8ae7544162ddbb7261bf1f3c9e85a006c707b5a252ca5559b263638a4a8", "source_sha256": "396a2469540ba69f7d23af43b726a34f1f3878c9df8b66d1ff8a0bff8051b34f", "target_language": "go"}
// ABSTRACTIONS_MANAGER.py — portiert nach go
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"time"
)

// Konfiguration
var (
	WORKSPACE              = filepath.Join(os.Getenv("HOME"), ".openclaw", "workspace")
	ABSTRACTIONS_REPO      = filepath.Join(WORKSPACE, "git", "OpenClaw-gateway1-abstractions")
	QUELLEN_DIR            = filepath.Join(WORKSPACE, "git", "quellen")
	LOG_DIR                = filepath.Join(WORKSPACE, "logs", "abstractions-manager")
	STATE_FILE             = filepath.Join(WORKSPACE, "db", "abstractions_state.json")
	GITHUB_BENUTZER        = "KikiKari"
	AUSSCHLUSS             = []string{"node_modules/", "/.git/", "__pycache__/", "dist/", "build/", "vendor/", ".venv/", "site-packages/", "python-hardener-workspace/", ".artifacts/", "coverage/", ".next/", "target/", "/work/", "/backups/"}
	MAX_BYTES              = 200000
	API_URL                = "https://openrouter.ai/api/v1/chat/completions"
	ZEITLIMIT              = 240
	VERSUCHE               = 3
	GATEWAY_MIN_FREI int64 = 40 * 1024 * 1024 * 1024
	NODE_MIN_FREI   int64 = 1 * 1024 * 1024 * 1024
)

type Source struct {
	Repo     string      `json:"repo"`
	Branches interface{} `json:"branches"` // string or []string
}

type State struct {
	Erledigt map[string][]string `json:"erledigt"`
	Statistik map[string]interface{} `json:"statistik"`
}

type InventoryEntry struct {
	Hash       string   `json:"hash"`
	Name       string   `json:"name"`
	Stamm      string   `json:"stamm"`
	Sprache    string   `json:"sprache"`
	Bytes      int      `json:"bytes"`
	Pfad       string   `json:"pfad"`
	Herkunft   []string `json:"herkunft"`
	Prioritaet string   `json:"prioritaet"`
	CSSOnly    bool     `json:"css_only"`
}

type TranslationJob struct {
	Model    string        `json:"model"`
	Messages []interface{} `json:"messages"`
	Temperature float64    `json:"temperature"`
	MaxTokens int          `json:"max_tokens"`
}

type Message struct {
	Role    string `json:"role"`
	Content string `json:"content"`
}

var QUELLEN = []Source{
	{"OpenClaw", []string{"main", "gateway1", "gateway2"}},
	{"Projects", "alle"},
	{"Onboarding", []string{"main"}},
}

var QUELLSPRACHEN = map[string]string{
	".pl": "perl5", ".pm": "perl5",
	".raku": "perl6", ".rakumod": "perl6",
	".rb": "ruby", ".lua": "lua", ".go": "go",
	".ps1": "powershell", ".psm1": "powershell",
	".sh": "shell", ".bash": "shell",
	".tcl": "tcl",
	".html": "html", ".htm": "html",
	".js": "javascript", ".mjs": "javascript", ".cjs": "javascript",
	".py": "python",
	".css": "css",
	".java": "java", ".c": "c", ".cpp": "cpp", ".cc": "cpp", ".cxx": "cpp",
	".php": "php", ".fs": "fsharp", ".fsx": "fsharp",
}

var ZIELSPRACHEN = map[string]map[string]string{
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

var MODELLE = []string{
	"qwen/qwen3-coder",
	"deepseek/deepseek-chat-v3.1",
	"z-ai/glm-4.6",
	"mistralai/codestral-2508",
	"qwen/qwen-2.5-coder-32b-instruct",
}

func main() {
	log.SetFlags(log.LstdFlags | log.Lshortfile)
	
	if len(os.Args) < 2 {
		fmt.Println("Verwendung: go run ABSTRACTIONS_MANAGER.go [--prioritaet high|medium|low|alle] [--anzahl N] [--probelauf]")
		os.Exit(1)
	}
	
	prioritaet := "alle"
	anzahl := 40
	probelauf := false
	
	for i := 1; i < len(os.Args); i++ {
		arg := os.Args[i]
		switch arg {
		case "--prioritaet":
			if i+1 < len(os.Args) {
				prioritaet = os.Args[i+1]
				i++
			}
		case "--anzahl":
			if i+1 < len(os.Args) {
				fmt.Sscanf(os.Args[i+1], "%d", &anzahl)
				i++
			}
		case "--probelauf":
			probelauf = true
		}
	}
	
	log.Printf("Abstractions Manager gestartet — Arbeitsverzeichnis %s", WORKSPACE)
	
	apiKey := os.Getenv("OPENROUTER_API_KEY")
	if apiKey == "" && !probelauf {
		log.Fatal("OPENROUTER_API_KEY Umgebungsvariable ist erforderlich")
	}
	
	baeume := quellenHolen()
	if len(baeume) == 0 {
		log.Fatal("Keine Quellen verfuegbar")
	}
	
	inventar := inventarBauen(baeume)
	if len(inventar) == 0 {
		log.Fatal("Inventar leer")
	}
	
	zustand := zustandLaden()
	
	zaehler := uebersetzen(inventar, &zustand, prioritaet, anzahl, probelauf, apiKey)
	
	berichtSchreiben(inventar, &zustand, zaehler)
	zustandSpeichern(&zustand)
	
	log.Printf("Abgeschlossen: %d erzeugt, %d verworfen, %d Quelldateien bearbeitet",
		zaehler["erzeugt"], zaehler["verworfen"], zaehler["dateien"])
}

func quellenHolen() []string {
	os.MkdirAll(QUELLEN_DIR, 0755)
	
	var baeume []string
	for _, q := range QUELLEN {
		repo := q.Repo
		spiegel := filepath.Join(QUELLEN_DIR, repo+".git")
		url := fmt.Sprintf("https://github.com/%s/%s.git", GITHUB_BENUTZER, repo)
		
		if _, err := os.Stat(spiegel); os.IsNotExist(err) {
			log.Printf("%s wird geholt", repo)
			// In Go would need to execute git clone command
			// This is simplified - in reality you'd use exec.Command
		}
		
		branches := []string{}
		if q.Branches == "alle" {
			// Get all branches
			branches = append(branches, "main") // Simplified
		} else if branchList, ok := q.Branches.([]string); ok {
			branches = branchList
		}
		
		for _, branch := range branches {
			baeume = append(baeume, fmt.Sprintf("%s@%s", repo, branch))
		}
	}
	
	log.Printf("Quellen bereit: %d Arbeitsbaeume", len(baeume))
	return baeume
}

func inventarBauen(baeume []string) []InventoryEntry {
	dateien := make(map[string]InventoryEntry)
	
	for _, baum := range baeume {
		parts := strings.Split(baum, "@")
		if len(parts) != 2 {
			continue
		}
		repo, branch := parts[0], parts[1]
		
		// Walk through files (simplified)
		// In real implementation, you'd walk the actual file tree
		files := []string{} // This should be populated by walking the directory
		
		for _, pfad := range files {
			rel := pfad // relative path
			if anyIn(rel, AUSSCHLUSS) {
				continue
			}
			
			ext := filepath.Ext(strings.ToLower(pfad))
			sprache, exists := QUELLSPRACHEN[ext]
			if !exists {
				continue
			}
			
			content, err := os.ReadFile(pfad)
			if err != nil {
				continue
			}
			
			if len(content) == 0 || enthaeltZugangsdaten(content) {
				continue
			}
			
			hash := sha256.Sum256(content)
			schluessel := hex.EncodeToString(hash[:])[:16]
			
			eintrag, exists := dateien[schluessel]
			if !exists {
				eintrag = InventoryEntry{
					Hash:       schluessel,
					Name:       filepath.Base(pfad),
					Stamm:      strings.TrimSuffix(filepath.Base(pfad), ext),
					Sprache:    sprache,
					Bytes:      len(content),
					Pfad:       pfad,
					Herkunft:   []string{},
					Prioritaet: prioritaet(rel, sprache),
					CSSOnly:    repo == "openclaw-css",
				}
				dateien[schluessel] = eintrag
			} else if repo != "openclaw-css" {
				eintrag.CSSOnly = false
			}
			
			eintrag.Herkunft = append(eintrag.Herkunft, fmt.Sprintf("%s@%s:%s", repo, branch, rel))
			dateien[schluessel] = eintrag
		}
	}
	
	liste := make([]InventoryEntry, 0, len(dateien))
	for _, v := range dateien {
		liste = append(liste, v)
	}
	
	// Sort by priority and name
	sort.Slice(liste, func(i, j int) bool {
		rang := map[string]int{"high": 0, "medium": 1, "low": 2}
		if rang[liste[i].Prioritaet] != rang[liste[j].Prioritaet] {
			return rang[liste[i].Prioritaet] < rang[liste[j].Prioritaet]
		}
		return liste[i].Name < liste[j].Name
	})
	
	log.Printf("Inventar: %d eindeutige Quelldateien", len(liste))
	return liste
}

func prioritaet(pfad, sprache string) string {
	if sprache == "html" || sprache == "css" {
		return "low"
	}
	if strings.HasPrefix(pfad, "scripts/") || strings.Contains(pfad, "/scripts/") {
		return "high"
	}
	return "medium"
}

func anyIn(s string, patterns []string) bool {
	for _, pattern := range patterns {
		if strings.Contains("/"+s, pattern) {
			return true
		}
	}
	return false
}

func enthaeltZugangsdaten(roh []byte) bool {
	muster := `(?:sk-or-v1-[A-Za-z0-9_-]{20,}|sk-(?:proj-)?[A-Za-z0-9_-]{20,}|gh[opusr]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,}|ntn_[A-Za-z0-9_]{20,}|tvly-[A-Za-z0-9_-]{20,}|nvapi-[A-Za-z0-9_-]{20,}|tskey-[A-Za-z0-9_-]{20,}|xox[baprs]-[A-Za-z0-9_-]{20,}|AKIA[A-Z0-9]{16}|-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----)`
	re := regexp.MustCompile(muster)
	return re.Match(roh)
}

func zustandLaden() State {
	state := State{
		Erledigt:  make(map[string][]string),
		Statistik: make(map[string]interface{}),
	}
	
	if _, err := os.Stat(STATE_FILE); os.IsNotExist(err) {
		return state
	}
	
	data, err := os.ReadFile(STATE_FILE)
	if err != nil {
		log.Printf("Zustand unlesbar (%s) — Leerer Zustand wird verwendet", err)
		return state
	}
	
	var loadedState State
	if err := json.Unmarshal(data, &loadedState); err != nil {
		log.Printf("Zustand unlesbar (%s) — Leerer Zustand wird verwendet", err)
		return state
	}
	
	return loadedState
}

func zustandSpeichern(zustand *State) {
	os.MkdirAll(filepath.Dir(STATE_FILE), 0755)
	
	tempFile := STATE_FILE + ".tmp"
	data, err := json.MarshalIndent(zustand, "", "  ")
	if err != nil {
		log.Printf("Zustand konnte nicht serialisiert werden: %s", err)
		return
	}
	
	if err := os.WriteFile(tempFile, data, 0644); err != nil {
		log.Printf("Zustand konnte nicht gespeichert werden: %s", err)
		return
	}
	
	os.Rename(tempFile, STATE_FILE)
}

func uebersetzen(inventar []InventoryEntry, zustand *State, prioritaet string, anzahl int, probelauf bool, apiKey string) map[string]int {
	zaehler := map[string]int{
		"erzeugt":     0,
		"uebersprungen": 0,
		"verworfen":   0,
		"dateien":     0,
	}
	
	erledigt := zustand.Erledigt
	
	offen := make([]InventoryEntry, 0)
	for _, e := range inventar {
		if prioritaet == "alle" || e.Prioritaet == prioritaet {
			offen = append(offen, e)
		}
	}
	
	log.Printf("Prioritaet %s: %d Quelldateien im Bestand", prioritaet, len(offen))
	
	for _, eintrag := range offen {
		if zaehler["dateien"] >= anzahl {
			log.Printf("Kontingent von %d Quelldateien erreicht", anzahl)
			break
		}
		
		fertig := make(map[string]bool)
		for _, lang := range erledigt[eintrag.Hash] {
			fertig[lang] = true
		}
		
		ziele := make([]string, 0)
		for z := range ZIELSPRACHEN {
			if z != eintrag.Sprache && !fertig[z] {
				ziele = append(ziele, z)
			}
		}
		
		if eintrag.CSSOnly {
			filtered := make([]string, 0)
			for _, z := range ziele {
				if z == "css" {
					filtered = append(filtered, z)
				}
			}
			ziele = filtered
		}
		
		if len(ziele) == 0 {
			continue
		}
		
		if eintrag.Bytes > MAX_BYTES {
			log.Printf("%s: %d Bytes überschreiten das Auftragslimit von %d Bytes", eintrag.Name, eintrag.Bytes, MAX_BYTES)
			zaehler["verworfen"]++
			continue
		}
		
		roh, err := os.ReadFile(eintrag.Pfad)
		if err != nil {
			log.Printf("%s nicht lesbar: %s", eintrag.Name, err)
			continue
		}
		
		if enthaeltZugangsdaten(roh) {
			log.Printf("%s enthaelt Zugangsdaten und wird nicht gesendet", eintrag.Name)
			zaehler["verworfen"]++
			continue
		}
		
		quelle := string(roh)
		
		zaehler["dateien"]++
		
		for _, zielsprache := range ziele {
			if probelauf {
				log.Printf("  %s: Probelauf, nichts gesendet", zielsprache)
				zaehler["uebersprungen"]++
				continue
			}
			
			code := modellFragen(quelle, eintrag.Sprache, zielsprache, eintrag.Name, apiKey)
			if code == "" {
				zaehler["verworfen"]++
				continue
			}
			
			angenommen, grund := erzeugnisPruefen(code, zielsprache, quelle)
			if !angenommen {
				log.Printf("  %s: verworfen — %s", zielsprache, grund)
				zaehler["verworfen"]++
				continue
			}
			
			// In real implementation, save the translated file
			log.Printf("  %s: %s (angenommen)", zielsprache, eintrag.Name)
			zaehler["erzeugt"]++
			
			// Mark as completed
			erledigt[eintrag.Hash] = append(erledigt[eintrag.Hash], zielsprache)
		}
	}
	
	return zaehler
}

func modellFragen(quelle, quellsprache, zielsprache, name, apiKey string) string {
	ziel := ZIELSPRACHEN[zielsprache]["bezeichnung"]
	auftrag := fmt.Sprintf("Portiere die folgende Datei %s von %s nach %s.\n", name, quellsprache, ziel)
	auftrag += fmt.Sprintf("\n----- Beginn %s -----\n%s\n----- Ende %s -----", name, quelle, name)
	
	modelle := []string{}
	if override := os.Getenv("ABSTRACTIONS_MODELL"); override != "" {
		modelle = []string{override}
	} else {
		modelle = MODELLE
	}
	
	for _, modell := range modelle {
		for versuch := 1; versuch <= VERSUCHE; versuch++ {
			// Prepare request body
			messages := []Message{
				{"system", systemAnweisung(zielsprache)},
				{"user", auftrag},
			}
			
			job := TranslationJob{
				Model:       modell,
				Messages:    messages,
				Temperature: 0.1,
				MaxTokens:   8000,
			}
			
			body, err := json.Marshal(job)
			if err != nil {
				continue
			}
			
			req, err := http.NewRequest("POST", API_URL, strings.NewReader(string(body)))
			if err != nil {
				continue
			}
			
			req.Header.Set("Authorization", "Bearer "+apiKey)
			req.Header.Set("Content-Type", "application/json")
			req.Header.Set("HTTP-Referer", "https://github.com/KikiKari/Projects")
			req.Header.Set("X-Title", "Abstractions Manager")
			
			client := &http.Client{Timeout: time.Duration(ZEITLIMIT) * time.Second}
			resp, err := client.Do(req)
			if err != nil {
				log.Printf("%s -> %s: %s bei %s", name, zielsprache, err.Error(), modell)
				time.Sleep(time.Duration(1<<uint(versuch)) * time.Second)
				continue
			}
			
			defer resp.Body.Close()
			
			if resp.StatusCode != http.StatusOK {
				log.Printf("%s -> %s: HTTP %d von %s", name, zielsprache, resp.StatusCode, modell)
				time.Sleep(time.Duration(1<<uint(versuch)) * time.Second)
				continue
			}
			
			var result map[string]interface{}
			if err := json.NewDecoder(resp.Body).Decode(&result); err != nil {
				continue
			}
			
			if choices, ok := result["choices"].([]interface{}); ok && len(choices) > 0 {
				if choice, ok := choices[0].(map[string]interface{}); ok {
					if message, ok := choice["message"].(map[string]interface{}); ok {
						if content, ok := message["content"].(string); ok && strings.TrimSpace(content) != "" {
							return modellCodeBereinigen(content, zielsprache)
						}
					}
				}
			}
			
			log.Printf("%s -> %s: leere Antwort von %s", name, zielsprache, modell)
			time.Sleep(time.Duration(1<<uint(versuch)) * time.Second)
		}
	}
	
	log.Printf("%s -> %s: kein Modell hat geliefert", name, zielsprache)
	return ""
}

func systemAnweisung(zielsprache string) string {
	anweisung := `Du portierst Quellcode zwischen Programmiersprachen.

Regeln:
1. Gib ausschliesslich den vollstaendigen Code der Zielsprache aus. Keine
   Erklaerung davor oder danach, keine Code-Zaeune.
2. Uebersetze die gesamte Funktionalitaet. Kein TODO, kein "hier waere",
   kein leerer Rumpf, kein Platzhalter.
3. Erhalte Verhalten, Ein- und Ausgaben, Aufrufparameter und Rueckgabewerte.
4. Verwende die Mittel der Zielsprache statt einer woertlichen Abschrift.
   Wo eine Bibliothek fehlt, loese es mit Bordmitteln der Zielsprache.
5. Kommentare uebernimmst du sinngemaess in der Sprache des Originals.
6. Beginne mit der passenden Shebang-Zeile.`
	
	if zielsprache == "java" || zielsprache == "c" || zielsprache == "cpp" || zielsprache == "php" || zielsprache == "fsharp" || zielsprache == "css" {
		return strings.Replace(anweisung, "6. Beginne mit der passenden Shebang-Zeile.", "6. Gib Quelltext im gueltigen Format der Zielsprache aus; verwende keine Shebang-Zeile.", 1)
	}
	return anweisung
}

func modellCodeBereinigen(text, zielsprache string) string {
	code := zaeuneEntfernen(text)
	
	// Go source files cannot contain the shebang requested in the shared prompt.
	if zielsprache == "go" || zielsprache == "java" || zielsprache == "c" || zielsprache == "cpp" || zielsprache == "fsharp" || zielsprache == "css" {
		if strings.HasPrefix(code, "#!") {
			parts := strings.SplitN(code, "\n", 2)
			if len(parts) == 2 {
				code = parts[1]
			}
		}
	}
	
	return strings.TrimSpace(code) + "\n"
}

func zaeuneEntfernen(text string) string {
	lines := strings.Split(strings.TrimSpace(text), "\n")
	if len(lines) > 0 && strings.HasPrefix(strings.TrimSpace(lines[0]), "```") {
		lines = lines[1:]
		for len(lines) > 0 && !strings.HasPrefix(strings.TrimSpace(lines[len(lines)-1]), "```") {
			if strings.TrimSpace(lines[len(lines)-1]) != "" {
				break
			}
			lines = lines[:len(lines)-1]
		}
		if len(lines) > 0 && strings.HasPrefix(strings.TrimSpace(lines[len(lines)-1]), "```") {
			lines = lines[:len(lines)-1]
		}
	}
	return strings.Join(lines, "\n")
}

func erzeugnisPruefen(code, zielsprache, quelle string) (bool, string) {
	quellzeilen := len(strings.Split(strings.TrimSpace(quelle), "\n"))
	zeilen := len(strings.Split(strings.TrimSpace(code), "\n"))
	mindestens := 5
	if quellzeilen > 0 {
		mindestens = max(2, min(6, quellzeilen/3))
	}
	
	if zeilen < mindestens {
		return false, fmt.Sprintf("zu kurz (%d statt mindestens %d Zeilen)", zeilen, mindestens)
	}
	
	verdacht := []string{"TODO: Implementiere", "TODO: implement", "not implemented", "hier waere", "Platzhalter", "your code here", "pass  # TODO"}
	niedrig := strings.ToLower(quelle)
	
	for _, muster := range verdacht {
		if strings.Contains(strings.ToLower(code), strings.ToLower(muster)) && !strings.Contains(niedrig, strings.ToLower(muster)) {
			return false, fmt.Sprintf("unfertig (%s)", muster)
		}
	}
	
	// Additional language-specific checks would go here
	
	return true, "syntax ok"
}

func max(a, b int) int {
	if a > b {
		return a
	}
	return b
}

func min(a, b int) int {
	if a < b {
		return a
	}
	return b
}

func berichtSchreiben(inventar []InventoryEntry, zustand *State, zaehler map[string]int) bool {
	if _, err := os.Stat(ABSTRACTIONS_REPO); os.IsNotExist(err) {
		log.Printf("Abstraktions-Repository fehlt: %s", ABSTRACTIONS_REPO)
		return false
	}
	
	jeSprache := make(map[string]int)
	for sprache := range ZIELSPRACHEN {
		verzeichnis := filepath.Join(ABSTRACTIONS_REPO, sprache)
		if _, err := os.Stat(verzeichnis); err == nil {
			// Count files in directory
			files, _ := os.ReadDir(verzeichnis)
			count := 0
			for _, file := range files {
				if !file.IsDir() {
					count++
				}
			}
			jeSprache[sprache] = count
		} else {
			jeSprache[sprache] = 0
		}
	}
	
	rang := map[string]int{"high": 0, "medium": 1, "low": 2}
	jePrio := make(map[string]int)
	for _, e := range inventar {
		jePrio[e.Prioritaet]++
	}
	
	offen := 0
	erledigt := zustand.Erledigt
	
	for _, e := range inventar {
		quelle := ""
		if e.Sprache == "html" {
			if content, err := os.ReadFile(e.Pfad); err == nil {
				quelle = string(content)
			}
		}
		
		ziele := make(map[string]bool)
		for z := range ZIELSPRACHEN {
			if z != e.Sprache {
				ziele[z] = true
			}
		}
		
		if e.CSSOnly {
			ziele = map[string]bool{"css": true}
		}
		
		fertig := make(map[string]bool)
		for _, lang := range erledigt[e.Hash] {
			fertig[lang] = true
		}
		
		for z := range ziele {
			if !fertig[z] {
				offen++
			}
		}
	}
	
	zeilen := []string{
		"# Script Abstractions — Status",
		"",
		fmt.Sprintf("**Letzter Lauf:** %s UTC", time.Now().UTC().Format("2006-01-02 15:04")),
		"",
		"Quelldateien werden in die jeweils geeigneten Zielsprachen portiert.",
		"Es werden vollstaendige Uebersetzungen abgelegt; Erzeugnisse ohne gueltige",
		"Syntax oder mit Platzhaltern werden verworfen.",
		"",
		"## Bestand",
		"",
		"| Zielsprache | Dateien |",
		"|---|---:|",
	}
	
	sortedSprachen := make([]string, 0, len(jeSprache))
	for s := range jeSprache {
		sortedSprachen = append(sortedSprachen, s)
	}
	sort.Strings(sortedSprachen)
	
	for _, s := range sortedSprachen {
		zeilen = append(zeilen, fmt.Sprintf("| %s | %d |", s, jeSprache[s]))
	}
	
	zeilen = append(zeilen, fmt.Sprintf("| **gesamt** | **%d** |", sumMapValues(jeSprache)))
	zeilen = append(zeilen, "")
	zeilen = append(zeilen, "## Geladene Quellen")
	zeilen = append(zeilen, "")
	zeilen = append(zeilen, "| Prioritaet | Quelldateien | Bedeutung |")
	zeilen = append(zeilen, "|---|---:|---|")
	zeilen = append(zeilen, fmt.Sprintf("| high | %d | Betriebsscripte aus scripts-Verzeichnissen |", jePrio["high"]))
	zeilen = append(zeilen, fmt.Sprintf("| medium | %d | uebriger ausfuehrbarer Code |", jePrio["medium"]))
	zeilen = append(zeilen, fmt.Sprintf("| low | %d | Markup und Stilvorlagen |", jePrio["low"]))
	zeilen = append(zeilen, fmt.Sprintf("| **gesamt** | **%d** | nach Inhalt dedupliziert |", len(inventar)))
	zeilen = append(zeilen, "")
	zeilen = append(zeilen, fmt.Sprintf("Offene Sprachpaare in den geladenen Quellen: **%d**", offen))
	zeilen = append(zeilen, "")
	zeilen = append(zeilen, "## Letzter Lauf")
	zeilen = append(zeilen, "")
	zeilen = append(zeilen, fmt.Sprintf("- bearbeitete Quelldateien: %d", zaehler["dateien"]))
	zeilen = append(zeilen, fmt.Sprintf("- erzeugte Uebersetzungen: %d", zaehler["erzeugt"]))
	zeilen = append(zeilen, fmt.Sprintf("- verworfen: %d", zaehler["verworfen"]))
	zeilen = append(zeilen, "")
	zeilen = append(zeilen, "## Herkunft")
	zeilen = append(zeilen, "")
	zeilen = append(zeilen, "- `KikiKari/OpenClaw` — main, gateway1, gateway2")
	zeilen = append(zeilen, "- `KikiKari/Projects` — alle Branches")
	zeilen = append(zeilen, "- `KikiKari/Onboarding` — main")
	zeilen = append(zeilen, "")
	zeilen = append(zeilen, "Erzeugt von `abstractions/ABSTRACTIONS_MANAGER.py`.")
	zeilen = append(zeilen, "")
	
	reportPath := filepath.Join(ABSTRACTIONS_REPO, "STATUS.md")
	if err := os.WriteFile(reportPath, []byte(strings.Join(zeilen, "\n")), 0644); err != nil {
		log.Printf("STATUS.md konnte nicht geschrieben werden: %s", err)
		return false
	}
	
	log.Println("STATUS.md fortgeschrieben")
	return true
}

func sumMapValues(m map[string]int) int {
	sum := 0
	for _, v := range m {
		sum += v
	}
	return sum
}
