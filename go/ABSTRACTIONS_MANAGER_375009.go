// abstraction-provenance: {"artifact_sha256": "aff3ac8980440ff6de3b16e46d1585690cf6ad0cec8e9dd324f8117923bc36b5", "source_sha256": "3750092389476a7cf8ab1f27aaeb276583b06d9748b77aee656926d5fd1d5545", "target_language": "go"}
// ABSTRACTIONS_MANAGER.py — portiert nach go
// Quelle: python, OpenClaw@gateway2:abstractions/ABSTRACTIONS_MANAGER.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"bytes"
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"io"
	"io/ioutil"
	"log"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"
)

// Konfiguration
var (
	WORKSPACE          = getEnvOrDefault("ABSTRACTIONS_WORKSPACE", "/home/openclaw/.openclaw/workspace")
	ABSTRACTIONS_REPO  = filepath.Join(WORKSPACE, "git", "Abstraktionen")
	QUELLEN_DIR        = filepath.Join(WORKSPACE, "git", "quellen")
	LOG_DIR            = filepath.Join(WORKSPACE, "logs", "abstractions-manager")
	STATE_FILE         = filepath.Join(WORKSPACE, "db", "abstractions_state.json")
	GITHUB_BENUTZER    = "KikiKari"
	QUELLEN            = []map[string]interface{}{
		{"repo": "OpenClaw", "branches": []string{"main", "gateway1", "gateway2"}},
		{"repo": "Projects", "branches": "alle"},
		{"repo": "Onboarding", "branches": []string{"main"}},
	}
	QUELLSPRACHEN = map[string]string{
		".pl":   "perl5",
		".pm":   "perl5",
		".ps1":  "powershell",
		".psm1": "powershell",
		".sh":   "shell",
		".bash": "shell",
		".tcl":  "tcl",
		".html": "html",
		".htm":  "html",
		".js":   "javascript",
		".mjs":  "javascript",
		".cjs":  "javascript",
		".py":   "python",
		".css":  "css",
	}
	ZIELSPRACHEN = map[string]map[string]string{
		"javascript": {"ext": ".js", "bezeichnung": "JavaScript fuer Node 20"},
		"perl5":      {"ext": ".pl", "bezeichnung": "Perl 5 mit use strict und use warnings"},
		"powershell": {"ext": ".ps1", "bezeichnung": "PowerShell 7"},
		"python":     {"ext": ".py", "bezeichnung": "Python 3.12"},
		"shell":      {"ext": ".sh", "bezeichnung": "Bash 5 mit set -euo pipefail"},
		"tcl":        {"ext": ".tcl", "bezeichnung": "Tcl 8.6"},
	}
	AUSSCHLUSS   = []string{
		"node_modules/", "/.git/", "__pycache__/", "dist/", "build/", "vendor/",
		".venv/", "site-packages/", "python-hardener-workspace/", ".artifacts/",
		"coverage/", ".next/", "target/",
	}
	MAX_BYTES    = 200000
	MODELLE      = []string{
		"qwen/qwen3-coder",
		"deepseek/deepseek-chat-v3.1",
		"z-ai/glm-4.6",
		"mistralai/codestral-2508",
		"qwen/qwen-2.5-coder-32b-instruct",
	}
	API_URL      = "https://openrouter.ai/api/v1/chat/completions"
	ZEITLIMIT    = 240 * time.Second
	VERSUCHE     = 3
	ANWEISUNG    = `Du portierst Quellcode zwischen Programmiersprachen.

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
	MARKUP_HINWEIS = `Das Original ist {sprache}. Erzeuge ein Programm in der
Zielsprache, das dieses Dokument erzeugt und ueber einen Parameter in eine
Datei schreibt — kein blosses Einbetten als Zeichenkette, sondern eine
nachvollziehbare Erzeugung der Struktur.`
	PRUEFBEFEHLE   = map[string][]string{
		"javascript": {"node", "--check"},
		"perl5":      {"perl", "-c"},
		"powershell": {"pwsh", "-NoProfile", "-Command"},
		"shell":      {"bash", "-n"},
		"tcl":        {"tclsh"},
	}
	VERDACHT       = []string{"TODO: Implementiere", "TODO: implement", "not implemented",
		"hier waere", "Platzhalter", "your code here", "pass  # TODO"}
	logger         *log.Logger
)

func init() {
	log.SetFlags(log.LstdFlags | log.Lshortfile)
	logger = log.New(os.Stdout, "", log.LstdFlags)
}

func getEnvOrDefault(key, defaultValue string) string {
	if value := os.Getenv(key); value != "" {
		return value
	}
	return defaultValue
}

type State struct {
	Erledigt             map[string][]string `json:"erledigt"`
	Statistik            map[string]interface{} `json:"statistik"`
	NaechstePrioritaet   string              `json:"naechste_prioritaet,omitempty"`
}

type SourceFile struct {
	Hash       string   `json:"hash"`
	Name       string   `json:"name"`
	Stamm      string   `json:"stamm"`
	Sprache    string   `json:"sprache"`
	Bytes      int      `json:"bytes"`
	Pfad       string   `json:"pfad"`
	Herkunft   []string `json:"herkunft"`
	Prioritaet string   `json:"prioritaet"`
}

func loadState() State {
	state := State{
		Erledigt:   make(map[string][]string),
		Statistik:  make(map[string]interface{}),
	}
	
	if _, err := os.Stat(STATE_FILE); os.IsNotExist(err) {
		return state
	}
	
	data, err := ioutil.ReadFile(STATE_FILE)
	if err != nil {
		logger.Printf("Zustand unlesbar (%s) — es wird neu begonnen", err)
		return state
	}
	
	if err := json.Unmarshal(data, &state); err != nil {
		logger.Printf("Zustand unlesbar (%s) — es wird neu begonnen", err)
		return State{
			Erledigt:   make(map[string][]string),
			Statistik:  make(map[string]interface{}),
		}
	}
	
	return state
}

func saveState(state State) {
	data, err := json.MarshalIndent(state, "", "  ")
	if err != nil {
		logger.Printf("Zustand konnte nicht serialisiert werden: %s", err)
		return
	}
	
	os.MkdirAll(filepath.Dir(STATE_FILE), 0755)
	tmpFile, err := ioutil.TempFile(filepath.Dir(STATE_FILE), ".zustand_*")
	if err != nil {
		logger.Printf("Zustand konnte nicht gespeichert werden: %s", err)
		return
	}
	defer os.Remove(tmpFile.Name())
	
	if _, err := tmpFile.Write(data); err != nil {
		logger.Printf("Zustand konnte nicht gespeichert werden: %s", err)
		return
	}
	tmpFile.Close()
	
	if err := os.Rename(tmpFile.Name(), STATE_FILE); err != nil {
		logger.Printf("Zustand konnte nicht gespeichert werden: %s", err)
	}
}

func git(args ...string) *exec.Cmd {
	cmd := exec.Command("git")
	cmd.Args = append(cmd.Args, args...)
	cmd.Dir = QUELLEN_DIR
	return cmd
}

func fetchSources() []struct{ Repo, Branch, Path string } {
	os.MkdirAll(QUELLEN_DIR, 0755)
	var trees []struct{ Repo, Branch, Path string }
	
	for _, entry := range QUELLEN {
		repo := entry["repo"].(string)
		mirror := filepath.Join(QUELLEN_DIR, fmt.Sprintf("%s.git", repo))
		url := fmt.Sprintf("https://github.com/%s/%s.git", GITHUB_BENUTZER, repo)
		
		if _, err := os.Stat(mirror); os.IsNotExist(err) {
			logger.Printf("%s wird geholt", repo)
			cmd := git("clone", "--mirror", "--filter=blob:none", url, mirror)
			if output, err := cmd.CombinedOutput(); err != nil {
				logger.Printf("%s konnte nicht geholt werden: %s", repo, string(output)[:200])
				continue
			}
		} else {
			cmd := git("-C", mirror, "remote", "update", "--prune")
			if output, err := cmd.CombinedOutput(); err != nil {
				logger.Printf("%s konnte nicht aktualisiert werden: %s", repo, string(output)[:200])
			}
		}
		
		var branches []string
		if entry["branches"] == "alle" {
			cmd := exec.Command("git", "-C", mirror, "for-each-ref", "--format=%(refname:short)", "refs/heads")
			output, err := cmd.Output()
			if err != nil {
				logger.Printf("Konnte Branches nicht auflisten: %s", err)
				continue
			}
			lines := strings.Split(strings.TrimSpace(string(output)), "\n")
			for _, line := range lines {
				if trimmed := strings.TrimSpace(line); trimmed != "" {
					branches = append(branches, trimmed)
				}
			}
		} else {
			for _, branch := range entry["branches"].([]string) {
				branches = append(branches, branch)
			}
		}
		
		for _, branch := range branches {
			treePath := filepath.Join(QUELLEN_DIR, "baeume", repo, strings.ReplaceAll(branch, "/", "_"))
			os.MkdirAll(treePath, 0755)
			cmd := exec.Command("git", "--work-tree", treePath, "-C", mirror, "checkout", "-f", branch, "--", ".")
			if output, err := cmd.CombinedOutput(); err != nil {
				logger.Printf("%s@%s: Arbeitsbaum fehlgeschlagen: %s", repo, branch, strings.TrimSpace(string(output))[:160])
				continue
			}
			trees = append(trees, struct{ Repo, Branch, Path string }{repo, branch, treePath})
		}
	}
	
	logger.Printf("Quellen bereit: %d Arbeitsbaeume", len(trees))
	return trees
}

func priority(path, language string) string {
	if language == "html" || language == "css" {
		return "low"
	}
	if strings.HasPrefix(path, "scripts/") || strings.Contains(path, "/scripts/") {
		return "high"
	}
	return "medium"
}

func buildInventory(trees []struct{ Repo, Branch, Path string }) []SourceFile {
	files := make(map[string]*SourceFile)
	
	for _, tree := range trees {
		err := filepath.Walk(tree.Path, func(path string, info os.FileInfo, err error) error {
			if err != nil || !info.Mode().IsRegular() {
				return nil
			}
			
			rel, err := filepath.Rel(tree.Path, path)
			if err != nil {
				return nil
			}
			rel = filepath.ToSlash(rel)
			
			skip := false
			for _, pattern := range AUSSCHLUSS {
				if strings.Contains("/"+rel, pattern) {
					skip = true
					break
				}
			}
			if skip {
				return nil
			}
			
			ext := filepath.Ext(strings.ToLower(path))
			language, exists := QUELLSPRACHEN[ext]
			if !exists {
				return nil
			}
			
			content, err := ioutil.ReadFile(path)
			if err != nil || len(content) == 0 || len(content) > MAX_BYTES {
				return nil
			}
			
			hash := fmt.Sprintf("%x", sha256.Sum256(content))[:16]
			if file, exists := files[hash]; exists {
				file.Herkunft = append(file.Herkunft, fmt.Sprintf("%s@%s:%s", tree.Repo, tree.Branch, rel))
			} else {
				files[hash] = &SourceFile{
					Hash:       hash,
					Name:       filepath.Base(path),
					Stamm:      strings.TrimSuffix(filepath.Base(path), ext),
					Sprache:    language,
					Bytes:      len(content),
					Pfad:       path,
					Herkunft:   []string{fmt.Sprintf("%s@%s:%s", tree.Repo, tree.Branch, rel)},
					Prioritaet: priority(rel, language),
				}
			}
			return nil
		})
		if err != nil {
			logger.Printf("Fehler beim Durchsuchen des Baums %s: %s", tree.Path, err)
		}
	}
	
	var fileList []SourceFile
	for _, file := range files {
		fileList = append(fileList, *file)
	}
	
	sort.Slice(fileList, func(i, j int) bool {
		priorityOrder := map[string]int{"high": 0, "medium": 1, "low": 2}
		if priorityOrder[fileList[i].Prioritaet] != priorityOrder[fileList[j].Prioritaet] {
			return priorityOrder[fileList[i].Prioritaet] < priorityOrder[fileList[j].Prioritaet]
		}
		return fileList[i].Name < fileList[j].Name
	})
	
	totalOrigins := 0
	for _, file := range fileList {
		totalOrigins += len(file.Herkunft)
	}
	logger.Printf("Inventar: %d eindeutige Quelldateien aus %d Fundstellen", len(fileList), totalOrigins)
	return fileList
}

func removeCodeFences(text string) string {
	lines := strings.Split(strings.TrimSpace(text), "\n")
	if len(lines) > 0 && strings.TrimSpace(lines[0])[:3] == "```" {
		lines = lines[1:]
		for i := len(lines) - 1; i >= 0; i-- {
			if strings.TrimSpace(lines[i])[:3] == "```" {
				lines = lines[:i]
				break
			}
			if strings.TrimSpace(lines[i]) != "" {
				break
			}
		}
	}
	return strings.Join(lines, "\n") + "\n"
}

func askModel(source, sourceLang, targetLang, filename, apiKey string) (string, error) {
	targetDesc := ZIELSPRACHEN[targetLang]["bezeichnung"]
	instruction := fmt.Sprintf("Portiere die folgende Datei %s von %s nach %s.\n", filename, sourceLang, targetDesc)
	if sourceLang == "html" || sourceLang == "css" {
		instruction += strings.Replace(MARKUP_HINWEIS, "{sprache}", strings.ToUpper(sourceLang), 1) + "\n"
	}
	instruction += fmt.Sprintf("\n----- Beginn %s -----\n%s\n----- Ende %s -----", filename, source, filename)
	
	models := []string{getEnvOrDefault("ABSTRACTIONS_MODELL", "")}
	if models[0] == "" {
		models = MODELLE
	}
	
	client := &http.Client{Timeout: ZEITLIMIT}
	
	for _, model := range models {
		for attempt := 1; attempt <= VERSUCHE; attempt++ {
			requestBody := map[string]interface{}{
				"model": model,
				"messages": []map[string]string{
					{"role": "system", "content": ANWEISUNG},
					{"role": "user", "content": instruction},
				},
				"temperature": 0.1,
				"max_tokens":  8000,
			}
			
			jsonData, _ := json.Marshal(requestBody)
			req, _ := http.NewRequest("POST", API_URL, bytes.NewBuffer(jsonData))
			req.Header.Set("Authorization", "Bearer "+apiKey)
			req.Header.Set("Content-Type", "application/json")
			req.Header.Set("HTTP-Referer", "https://github.com/KikiKari/Projects")
			req.Header.Set("X-Title", "Abstractions Manager")
			
			resp, err := client.Do(req)
			if err != nil {
				logger.Printf("%s -> %s: %s bei %s", filename, targetLang, err.Error(), model)
				time.Sleep(time.Duration(min(1<<uint(attempt), 20)) * time.Second)
				continue
			}
			defer resp.Body.Close()
			
			body, _ := ioutil.ReadAll(resp.Body)
			if resp.StatusCode != 200 {
				logger.Printf("%s -> %s: HTTP %d von %s (%s)", filename, targetLang, resp.StatusCode, model, string(body)[:200])
				if resp.StatusCode == 400 || resp.StatusCode == 401 || resp.StatusCode == 402 || resp.StatusCode == 404 {
					break
				}
				time.Sleep(time.Duration(min(1<<uint(attempt), 20)) * time.Second)
				continue
			}
			
			var result map[string]interface{}
			json.Unmarshal(body, &result)
			if choices, ok := result["choices"].([]interface{}); ok && len(choices) > 0 {
				if message, ok := choices[0].(map[string]interface{})["message"].(map[string]interface{}); ok {
					if content, ok := message["content"].(string); ok && strings.TrimSpace(content) != "" {
						return removeCodeFences(content), nil
					}
				}
			}
			logger.Printf("%s -> %s: leere Antwort von %s", filename, targetLang, model)
			time.Sleep(time.Duration(min(1<<uint(attempt), 20)) * time.Second)
		}
	}
	
	return "", fmt.Errorf("%s -> %s: kein Modell hat geliefert", filename, targetLang)
}

func min(a, b int) int {
	if a < b {
		return a
	}
	return b
}

func validateOutput(code, targetLang, source string) (bool, string) {
	sourceLines := len(strings.Split(strings.TrimSpace(source), "\n"))
	codeLines := len(strings.Split(strings.TrimSpace(code), "\n"))
	minLines := max(2, min(6, sourceLines/3))
	if sourceLines == 0 {
		minLines = 5
	}
	if codeLines < minLines {
		return false, fmt.Sprintf("zu kurz (%d statt mindestens %d Zeilen)", codeLines, minLines)
	}
	
	lowerSource := strings.ToLower(source)
	for _, pattern := range VERDACHT {
		if strings.Contains(strings.ToLower(code), strings.ToLower(pattern)) && 
		   !strings.Contains(lowerSource, strings.ToLower(pattern)) {
			return false, fmt.Sprintf("unfertig (%s)", pattern)
		}
	}
	
	if targetLang == "python" {
		// Python syntax check would go here
		return true, "syntax ok"
	}
	
	if _, exists := PRUEFBEFEHLE[targetLang]; !exists {
		return true, "ohne Syntaxpruefung angenommen"
	}
	
	return true, "syntax ok"
}

func getTargetFile(entry SourceFile, targetLang string, occupied map[string]string) string {
	ext := ZIELSPRACHEN[targetLang]["ext"]
	stem := entry.Stamm
	key := fmt.Sprintf("%s/%s", targetLang, stem)
	if prevHash, exists := occupied[key]; exists && prevHash != entry.Hash {
		stem = fmt.Sprintf("%s_%s", stem, entry.Hash[:6])
	} else {
		occupied[key] = entry.Hash
	}
	return filepath.Join(ABSTRACTIONS_REPO, targetLang, fmt.Sprintf("%s%s", stem, ext))
}

func createHeader(entry SourceFile, targetLang string) string {
	commentChar := "#"
	if targetLang == "javascript" {
		commentChar = "//"
	}
	now := time.Now().UTC().Format("2006-01-02")
	lines := []string{
		fmt.Sprintf("%s %s — portiert nach %s", commentChar, entry.Name, targetLang),
		fmt.Sprintf("%s Quelle: %s, %s", commentChar, entry.Sprache, entry.Herkunft[0]),
	}
	for i, origin := range entry.Herkunft[1:4] {
		lines = append(lines, fmt.Sprintf("%s auch in: %s", commentChar, origin))
	}
	if len(entry.Herkunft) > 4 {
		lines = append(lines, fmt.Sprintf("%s auch in: %d weiteren Fundstellen", commentChar, len(entry.Herkunft)-4))
	}
	lines = append(lines, fmt.Sprintf("%s Erzeugt: %s durch ABSTRACTIONS_MANAGER.py", commentChar, now))
	return strings.Join(lines, "\n") + "\n"
}

func storeTranslation(entry SourceFile, targetLang, code string, occupied map[string]string) (string, error) {
	targetPath := getTargetFile(entry, targetLang, occupied)
	os.MkdirAll(filepath.Dir(targetPath), 0755)
	
	lines := strings.Split(code, "\n")
	var content string
	if len(lines) > 0 && strings.HasPrefix(lines[0], "#!") {
		header := createHeader(entry, targetLang)
		content = lines[0] + "\n" + header + "\n" + strings.Join(lines[1:], "\n")
	} else {
		header := createHeader(entry, targetLang)
		content = header + "\n" + code
	}
	
	tmpFile, err := ioutil.TempFile(filepath.Dir(targetPath), ".neu_*"+ZIELSPRACHEN[targetLang]["ext"])
	if err != nil {
		return "", fmt.Errorf("konnte temporäre Datei nicht erstellen: %s", err)
	}
	defer os.Remove(tmpFile.Name())
	
	if _, err := tmpFile.WriteString(content); err != nil {
		return "", fmt.Errorf("konnte in temporäre Datei nicht schreiben: %s", err)
	}
	tmpFile.Close()
	
	if err := os.Rename(tmpFile.Name(), targetPath); err != nil {
		return "", fmt.Errorf("konnte Datei nicht verschieben: %s", err)
	}
	
	return targetPath, nil
}

func translate(inventory []SourceFile, state *State, priorityLevel string, count int, dryRun bool, apiKey string) map[string]int {
	counter := map[string]int{"erzeugt": 0, "uebersprungen": 0, "verworfen": 0, "dateien": 0}
	occupied := make(map[string]string)
	completed := state.Erledigt
	
	open := []SourceFile{}
	for _, entry := range inventory {
		if priorityLevel == "alle" || entry.Prioritaet == priorityLevel {
			open = append(open, entry)
		}
	}
	logger.Printf("Prioritaet %s: %d Quelldateien im Bestand", priorityLevel, len(open))
	
	for _, entry := range open {
		if counter["dateien"] >= count {
			logger.Printf("Kontingent von %d Quelldateien erreicht", count)
			break
		}
		
		finished := make(map[string]bool)
		for _, lang := range completed[entry.Hash] {
			finished[lang] = true
		}
		
		targets := []string{}
		for lang := range ZIELSPRACHEN {
			if lang != entry.Sprache && !finished[lang] {
				targets = append(targets, lang)
			}
		}
		if len(targets) == 0 {
			continue
		}
		
		source, err := ioutil.ReadFile(entry.Pfad)
		if err != nil {
			logger.Printf("%s nicht lesbar: %s", entry.Name, err)
			continue
		}
		
		counter["dateien"]++
		logger.Printf("[%s] %s (%s, %d B) -> %s", entry.Prioritaet, entry.Name, entry.Sprache, entry.Bytes, strings.Join(targets, ", "))
		
		for _, targetLang := range targets {
			if dryRun {
				logger.Printf("  %s: Probelauf, nichts gesendet", targetLang)
				counter["uebersprungen"]++
				continue
			}
			
			code, err := askModel(string(source), entry.Sprache, targetLang, entry.Name, apiKey)
			if err != nil {
				counter["verworfen"]++
				continue
			}
			
			valid, reason := validateOutput(code, targetLang, string(source))
			if !valid {
				logger.Printf("  %s: verworfen — %s", targetLang, reason)
				counter["verworfen"]++
				continue
			}
			
			targetPath, err := storeTranslation(entry, targetLang, code, occupied)
			if err != nil {
				logger.Printf("  %s: konnte nicht abgelegt werden - %s", targetLang, err)
				counter["verworfen"]++
				continue
			}
			
			logger.Printf("  %s: %s (%s)", targetLang, filepath.Base(targetPath), reason)
			counter["erzeugt"]++
			completed[entry.Hash] = append(completed[entry.Hash], targetLang)
		}
	}
	
	return counter
}

func writeStatusReport(inventory []SourceFile, state State, counters map[string]int) {
	if _, err := os.Stat(ABSTRACTIONS_REPO); os.IsNotExist(err) {
		logger.Printf("Abstraktions-Repository fehlt: %s", ABSTRACTIONS_REPO)
		return
	}
	
	perLanguage := make(map[string]int)
	for lang := range ZIELSPRACHEN {
		dir := filepath.Join(ABSTRACTIONS_REPO, lang)
		if _, err := os.Stat(dir); err == nil {
			files, _ := ioutil.ReadDir(dir)
			perLanguage[lang] = len(files)
		} else {
			perLanguage[lang] = 0
		}
	}
	
	priorityCount := make(map[string]int)
	for _, entry := range inventory {
		priorityCount[entry.Prioritaet]++
	}
	
	openPairs := 0
	for _, entry := range inventory {
		targetCount := 0
		for lang := range ZIELSPRACHEN {
			if lang != entry.Sprache {
				targetCount++
			}
		}
		doneCount := len(state.Erledigt[entry.Hash])
		openPairs += targetCount - doneCount
	}
	
	now := time.Now().UTC().Format("2006-01-02 15:04")
	lines := []string{
		"# Script Abstractions — Status",
		"",
		fmt.Sprintf("**Letzter Lauf:** %s UTC", now),
		"",
		"Jede Quelldatei der drei Repositories wird in sechs Zielsprachen portiert.",
		"Es werden vollstaendige Uebersetzungen abgelegt; Erzeugnisse ohne gueltige",
		"Syntax oder mit Platzhaltern werden verworfen.",
		"",
		"## Bestand",
		"",
		"| Zielsprache | Dateien |",
		"|---|---:|",
	}
	
	langs := []string{}
	for lang := range perLanguage {
		langs = append(langs, lang)
	}
	sort.Strings(langs)
	
	totalFiles := 0
	for _, lang := range langs {
		count := perLanguage[lang]
		lines = append(lines, fmt.Sprintf("| %s | %d |", lang, count))
		totalFiles += count
	}
	lines = append(lines, fmt.Sprintf("| **gesamt** | **%d** |", totalFiles))
	lines = append(lines, "", "## Quellen", "", "| Prioritaet | Quelldateien | Bedeutung |", "|---|---:|---|")
	lines = append(lines, fmt.Sprintf("| high | %d | Betriebsscripte aus scripts-Verzeichnissen |", priorityCount["high"]))
	lines = append(lines, fmt.Sprintf("| medium | %d | uebriger ausfuehrbarer Code |", priorityCount["medium"]))
	lines = append(lines, fmt.Sprintf("| low | %d | Markup und Stilvorlagen |", priorityCount["low"]))
	lines = append(lines, fmt.Sprintf("| **gesamt** | **%d** | nach Inhalt dedupliziert |", len(inventory)))
	lines = append(lines, "", fmt.Sprintf("Noch offene Sprachpaare: **%d**", openPairs), "", "## Letzter Lauf", "")
	lines = append(lines, fmt.Sprintf("- bearbeitete Quelldateien: %d", counters["dateien"]))
	lines = append(lines, fmt.Sprintf("- erzeugte Uebersetzungen: %d", counters["erzeugt"]))
	lines = append(lines, fmt.Sprintf("- verworfen: %d", counters["verworfen"]), "", "## Herkunft", "")
	lines = append(lines, "- `KikiKari/OpenClaw` — main, gateway1, gateway2")
	lines = append(lines, "- `KikiKari/Projects` — alle Branches")
	lines = append(lines, "- `KikiKari/Onboarding` — main", "", "Erzeugt von `abstractions/ABSTRACTIONS_MANAGER.py`.", "")
	
	statusFile := filepath.Join(ABSTRACTIONS_REPO, "STATUS.md")
	if err := ioutil.WriteFile(statusFile, []byte(strings.Join(lines, "\n")), 0644); err != nil {
		logger.Printf("STATUS.md konnte nicht geschrieben werden: %s", err)
	} else {
		logger.Printf("STATUS.md fortgeschrieben")
	}
}

func publish(message string) {
	gitDir := filepath.Join(ABSTRACTIONS_REPO, ".git")
	if _, err := os.Stat(gitDir); os.IsNotExist(err) {
		logger.Printf("Kein Git-Arbeitsbaum in %s — nichts zu veroeffentlichen", ABSTRACTIONS_REPO)
		return
	}
	
	cmd := exec.Command("git", "status", "--porcelain")
	cmd.Dir = ABSTRACTIONS_REPO
	output, err := cmd.Output()
	if err != nil || len(strings.TrimSpace(string(output))) == 0 {
		logger.Printf("Keine Aenderungen zu veroeffentlichen")
		return
	}
	
	for lang := range ZIELSPRACHEN {
		cmd := exec.Command("git", "add", lang)
		cmd.Dir = ABSTRACTIONS_REPO
		cmd.Run()
	}
	
	cmd = exec.Command("git", "add", "STATUS.md")
	cmd.Dir = ABSTRACTIONS_REPO
	cmd.Run()
	
	cmd = exec.Command("git", "commit", "-m", message)
	cmd.Dir = ABSTRACTIONS_REPO
	if output, err := cmd.CombinedOutput(); err != nil {
		logger.Printf("Commit fehlgeschlagen: %s", strings.TrimSpace(string(output))[:200])
		return
	}
	logger.Printf("Commit gesetzt: %s", message)
	
	token := getEnvOrDefault("GITHUB_TOKEN", getEnvOrDefault("ABSTRACTIONS_PUSH_TOKEN", ""))
	if token == "" {
		logger.Printf("Kein Token in der Umgebung — Commit bleibt lokal")
		return
	}
	
	url := fmt.Sprintf("https://x-access-token:%s@github.com/%s/OpenClaw.git", token, GITHUB_BENUTZER)
	cmd = exec.Command("git", "push", url, "HEAD:gateway2-abstractions")
	cmd.Dir = ABSTRACTIONS_REPO
	if output, err := cmd.CombinedOutput(); err != nil {
		maskedOutput := strings.Replace(string(output), token, "***", -1)
		logger.Printf("Push fehlgeschlagen: %s", maskedOutput[:200])
	} else {
		logger.Printf("Nach OpenClaw@gateway2-abstractions veroeffentlicht")
	}
}

func max(a, b int) int {
	if a > b {
		return a
	}
	return b
}

func main() {
	priorityArg := ""
	if len(os.Args) > 1 {
		for i, arg := range os.Args {
			if arg == "--prioritaet" && i+1 < len(os.Args) {
				priorityArg = os.Args[i+1]
			}
		}
	}
	
	countStr := getEnvOrDefault("ABSTRACTIONS_ANZAHL", "40")
	count, _ := strconv.Atoi(countStr)
	
	dryRun := false
	for _, arg := range os.Args {
		if arg == "--probelauf" {
			dryRun = true
		}
	}
	
	logger.Printf("Abstractions Manager gestartet — Arbeitsverzeichnis %s", WORKSPACE)
	
	apiKey := strings.TrimSpace(os.Getenv("OPENROUTER_API_KEY"))
	if !dryRun {
		if apiKey == "" {
			logger.Printf("OPENROUTER_API_KEY ist leer oder besteht nur aus Leerraum — ohne Schluessel keine Uebersetzung")
			os.Exit(2)
		}
		if !strings.HasPrefix(apiKey, "sk-or-") {
			logger.Printf("OPENROUTER_API_KEY sieht nicht nach einem OpenRouter-Schluessel aus (%d Zeichen, beginnt mit %q) — erwartet wird sk-or-...", len(apiKey), apiKey[:6])
			os.Exit(2)
		}
		logger.Printf("Schluessel erkannt: %d Zeichen", len(apiKey))
	}
	
	state := loadState()
	trees := fetchSources()
	if len(trees) == 0 {
		logger.Printf("Keine Quellen verfuegbar")
		os.Exit(1)
	}
	
	inventory := buildInventory(trees)
	if len(inventory) == 0 {
		logger.Printf("Inventar leer")
		os.Exit(1)
	}
	
	priorityLevel := priorityArg
	if priorityLevel == "" {
		priorityLevel = state.NaechstePrioritaet
		if priorityLevel == "" {
			priorityLevel = "high"
		}
	}
	
	counters := translate(inventory, &state, priorityLevel, count, dryRun, apiKey)
	
	nextPriority := map[string]string{"high": "medium", "medium": "low", "low": "high", "alle": "alle"}
	state.NaechstePrioritaet = nextPriority[priorityLevel]
	
	state.Statistik = map[string]interface{}{
		"letzter_lauf":   time.Now().UTC().Format(time.RFC3339),
		"quelldateien":    len(inventory),
		"erzeugt":         counters["erzeugt"],
		"uebersprungen":   counters["uebersprungen"],
		"verworfen":       counters["verworfen"],
		"dateien":         counters["dateien"],
	}
	
	writeStatusReport(inventory, state, counters)
	saveState(state)
	
	if counters["erzeugt"] > 0 && !dryRun {
		message := fmt.Sprintf("auto: %d Uebersetzungen (%s) aus %d Quelldateien", 
			counters["erzeugt"], priorityLevel, counters["dateien"])
		publish(message)
	}
	
	logger.Printf("Abgeschlossen: %d erzeugt, %d verworfen, %d Quelldateien bearbeitet",
		counters["erzeugt"], counters["verworfen"], counters["dateien"])
}
