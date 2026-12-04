// abstraction-provenance: {"artifact_sha256": "9a2748f537cc545e252f588cf5ddbe4906fdf092ed902a220561ef10461c973d", "source_sha256": "1d99e732c8cf55678334e740a059dc0c89a67c6ac733361e0ea1ea7b4e2de14f", "target_language": "go"}
// db_maintainer_runner.py — portiert nach go
// Quelle: python, OpenClaw@gateway2:db_maintainer_runner.py
// Erzeugt: 2026-12-04 durch ABSTRACTIONS_MANAGER.py

/*
Database Maintainer Sub-Agent (Sandbox Edition)
Geklont/modifiziert für Sandbox-Ausführung mit find-fallback.
*/

package main

import (
	"crypto/md5"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"sort"
	"strings"
	"time"
)

const (
	workspacePath = "/workspace"
	dbDir         = "db"
	backupDir     = "backups"
	logDir        = "logs/db-maintainer"
	importantDir  = "important"
)

var (
	workspace = filepath.Join(workspacePath)
	dbPath    = filepath.Join(workspace, dbDir)
	backupDirPath = filepath.Join(dbPath, backupDir)
	logDirPath    = filepath.Join(workspace, logDir)
	importantPath = filepath.Join(workspace, importantDir)
	stateFile     = filepath.Join(dbPath, "maintainer_state.json")
)

type Logger struct {
	logFile string
}

func NewLogger() *Logger {
	today := time.Now().Format("2006-01-02")
	logFile := filepath.Join(logDirPath, today+".log")
	return &Logger{logFile: logFile}
}

func (l *Logger) log(level, message string) {
	timestamp := time.Now().Format("2006-01-02 15:04:05")
	line := fmt.Sprintf("[%s] [%s] %s", timestamp, level, message)
	fmt.Println(line)
	if err := os.MkdirAll(filepath.Dir(l.logFile), 0755); err != nil {
		fmt.Fprintf(os.Stderr, "Failed to create log dir: %v\n", err)
		return
	}
	f, err := os.OpenFile(l.logFile, os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0644)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Failed to open log file: %v\n", err)
		return
	}
	defer f.Close()
	if _, err := f.WriteString(line + "\n"); err != nil {
		fmt.Fprintf(os.Stderr, "Failed to write to log file: %v\n", err)
	}
}

func (l *Logger) info(msg string)   { l.log("INFO", msg) }
func (l *Logger) warn(msg string)   { l.log("WARN", msg) }
func (l *Logger) error(msg string)  { l.log("ERROR", msg) }

type MaintainerState struct {
	LastCheck      string            `json:"last_check"`
	LastBackup     string            `json:"last_backup"`
	LastTreeUpdate string            `json:"last_tree_update"`
	FileHashes     map[string]string `json:"file_hashes"`
}

type Document struct {
	Path   string
	Hash   string
	Mtime  int64
}

type DatabaseMaintainer struct {
	logger *Logger
	state  MaintainerState
}

func NewDatabaseMaintainer() *DatabaseMaintainer {
	m := &DatabaseMaintainer{logger: NewLogger()}
	m.loadState()
	return m
}

func (m *DatabaseMaintainer) loadState() {
	if data, err := os.ReadFile(stateFile); err == nil {
		if err := json.Unmarshal(data, &m.state); err != nil {
			m.logger.error("Failed to parse state file: " + err.Error())
		}
	} else {
		m.state = MaintainerState{
			FileHashes: make(map[string]string),
		}
	}
}

func (m *DatabaseMaintainer) saveState() {
	data, err := json.MarshalIndent(m.state, "", "  ")
	if err != nil {
		m.logger.error("Failed to marshal state: " + err.Error())
		return
	}
	if err := os.WriteFile(stateFile, data, 0644); err != nil {
		m.logger.error("Failed to write state file: " + err.Error())
	}
}

func (m *DatabaseMaintainer) getFileHash(filepath string) string {
	data, err := os.ReadFile(filepath)
	if err != nil {
		return ""
	}
	hash := md5.Sum(data)
	return hex.EncodeToString(hash[:])
}

func (m *DatabaseMaintainer) runTreeCommand() string {
	// Versuche zuerst tree
	cmd := exec.Command("tree", "-a", "-L", "6", workspace)
	output, err := cmd.CombinedOutput()
	if err == nil {
		m.logger.info("tree -a -L 6 erfolgreich")
		return string(output)
	}

	// Fallback: find
	m.logger.info("tree nicht verfügbar, verwende find-fallback")
	cmd = exec.Command("find", workspace, "-maxdepth", "6",
		"-not", "-path", "*/node_modules/*",
		"-not", "-path", "*/.git/*",
		"-not", "-path", "*/db/backups/*")
	output, err = cmd.CombinedOutput()
	if err != nil {
		m.logger.error("find-fallback Exception: " + err.Error())
		return ""
	}

	lines := strings.Split(strings.TrimSpace(string(output)), "\n")
	sort.Strings(lines)

	var result []string
	for _, line := range lines {
		if line == "" {
			continue
		}
		rel := strings.TrimPrefix(line, workspace+"/")
		if rel == "" {
			continue
		}
		depth := strings.Count(rel, "/")
		indent := strings.Repeat("    ", depth)
		name := filepath.Base(rel)
		prefix := ""
		if depth > 0 {
			prefix = "├── "
		}
		result = append(result, indent+prefix+name)
	}
	return strings.Join(result, "\n")
}

func (m *DatabaseMaintainer) updateTreeFile(treeOutput string) bool {
	if treeOutput == "" {
		return false
	}
	treeFile := filepath.Join(importantPath, "openclaw-tree.txt")
	header := fmt.Sprintf(`# OpenClaw Workspace Tree
# Generiert: %s
# Befehl: tree -a -L 6 %s (find-fallback)
# Diese Datei wird automatisch von db-maintainer aktualisiert

`, time.Now().Format(time.RFC3339), workspace)

	content := header + treeOutput
	if err := os.MkdirAll(filepath.Dir(treeFile), 0755); err != nil {
		m.logger.error("Failed to create important dir: " + err.Error())
		return false
	}
	if err := os.WriteFile(treeFile, []byte(content), 0644); err != nil {
		m.logger.error("Fehler beim Schreiben von openclaw-tree.txt: " + err.Error())
		return false
	}
	m.logger.info("openclaw-tree.txt aktualisiert: " + treeFile)
	return true
}

func (m *DatabaseMaintainer) scanDocumentations() []Document {
	var docs []Document
	patterns := []string{"*.md", "**/*.md"}
	
	for _, pattern := range patterns {
		matches, err := filepath.Glob(filepath.Join(workspace, pattern))
		if err != nil {
			continue
		}
		for _, mdFile := range matches {
			info, err := os.Lstat(mdFile)
			if err != nil || info.IsDir() || info.Mode()&os.ModeSymlink != 0 {
				continue
			}
			s := mdFile
			if strings.Contains(s, "db/backups") || strings.Contains(s, "node_modules") || strings.Contains(s, ".openclaw/sandbox-skills") {
				continue
			}
			rel, err := filepath.Rel(workspace, mdFile)
			if err != nil {
				continue
			}
			docs = append(docs, Document{
				Path:   rel,
				Hash:   m.getFileHash(mdFile),
				Mtime:  info.ModTime().Unix(),
			})
		}
	}
	return docs
}

func (m *DatabaseMaintainer) checkForChanges() ([]string, map[string]string) {
	currentDocs := m.scanDocumentations()
	changes := []string{}
	currentHashes := make(map[string]string)

	for _, doc := range currentDocs {
		path := doc.Path
		currentHashes[path] = doc.Hash
		if _, exists := m.state.FileHashes[path]; !exists {
			changes = append(changes, "NEW: "+path)
		} else if m.state.FileHashes[path] != doc.Hash {
			changes = append(changes, "CHANGED: "+path)
		}
	}
	for oldPath := range m.state.FileHashes {
		if _, exists := currentHashes[oldPath]; !exists {
			changes = append(changes, "DELETED: "+oldPath)
		}
	}
	return changes, currentHashes
}

func (m *DatabaseMaintainer) updateDatabases() bool {
	updateScript := filepath.Join(workspace, "scripts", "update_docs_db.py")
	if _, err := os.Stat(updateScript); err != nil {
		m.logger.warn("update_docs_db.py nicht gefunden: " + updateScript)
		return false
	}
	cmd := exec.Command("python3", updateScript)
	output, err := cmd.CombinedOutput()
	if err == nil && len(output) == 0 {
		m.logger.info("docs.db aktualisiert")
		return true
	}
	m.logger.error("DB-Update fehlgeschlagen: " + string(output))
	return false
}

func (m *DatabaseMaintainer) updateTreeDBV2() bool {
	treeScript := filepath.Join(workspace, "scripts", "tree_indexer_v2.py")
	if _, err := os.Stat(treeScript); err != nil {
		m.logger.warn("tree_indexer_v2.py nicht gefunden: " + treeScript)
		return false
	}
	cmd := exec.Command("python3", treeScript)
	output, err := cmd.CombinedOutput()
	if err == nil && len(output) == 0 {
		m.logger.info("tree.db v2 aktualisiert")
		return true
	}
	m.logger.error("Tree-DB v2 fehlgeschlagen: " + string(output))
	return false
}

func (m *DatabaseMaintainer) createBackup() string {
	timestamp := time.Now().Format("2006-01-02_15-04")
	for _, dbName := range []string{"docs.db", "tree.db"} {
		source := filepath.Join(dbPath, dbName)
		if _, err := os.Stat(source); err != nil {
			continue
		}
		backupName := fmt.Sprintf("%s_%s.bak", timestamp, dbName)
		backupPath := filepath.Join(backupDirPath, backupName)
		if err := os.MkdirAll(backupDirPath, 0755); err != nil {
			m.logger.error("Failed to create backup dir: " + err.Error())
			continue
		}
		if err := copyFile(source, backupPath); err != nil {
			m.logger.error("Failed to copy backup: " + err.Error())
			continue
		}
		m.logger.info("Backup erstellt: " + backupName)
	}
	return timestamp
}

func copyFile(src, dst string) error {
	in, err := os.Open(src)
	if err != nil {
		return err
	}
	defer in.Close()

	out, err := os.Create(dst)
	if err != nil {
		return err
	}
	defer out.Close()

	_, err = io.Copy(out, in)
	return err
}

func (m *DatabaseMaintainer) cleanupOldBackups() {
	cutoff := time.Now().AddDate(0, 0, -3)
	deleted := 0
	for _, dbName := range []string{"docs.db", "tree.db"} {
		matches, err := filepath.Glob(filepath.Join(backupDirPath, fmt.Sprintf("*_%s.bak", dbName)))
		if err != nil {
			continue
		}
		for _, backup := range matches {
			name := filepath.Base(backup)
			parts := strings.Split(strings.TrimSuffix(name, ".bak"), "_")
			if len(parts) < 2 {
				m.logger.warn("Konnte Backup-Datum nicht parsen: " + name)
				continue
			}
			dateStr := parts[0]
			timeStr := parts[1]
			backupTime, err := time.Parse("2006-01-02_15-04", dateStr+"_"+timeStr)
			if err != nil {
				m.logger.warn("Konnte Backup-Datum nicht parsen: " + name)
				continue
			}
			if backupTime.Before(cutoff) {
				if err := os.Remove(backup); err != nil {
					m.logger.warn("Konnte Backup nicht löschen: " + name)
					continue
				}
				deleted++
				m.logger.info("Altes Backup gelöscht: " + name)
			}
		}
	}
	if deleted == 0 {
		m.logger.info("Keine alten Backups zum Löschen")
	} else {
		m.logger.info(fmt.Sprintf("%d alte Backups gelöscht (< 3 Tage)", deleted))
	}
}

func (m *DatabaseMaintainer) runCycle() {
	m.logger.info(strings.Repeat("=", 60))
	m.logger.info("DB MAINTAINER CYCLE START")
	m.logger.info(strings.Repeat("=", 60))

	// 1. Tree
	m.logger.info("Führe tree/find aus...")
	treeOutput := m.runTreeCommand()
	if treeOutput != "" {
		if m.updateTreeFile(treeOutput) {
			m.state.LastTreeUpdate = time.Now().Format(time.RFC3339)
		}
	}

	// 2. tree.db
	m.logger.info("Aktualisiere tree.db v2...")
	m.updateTreeDBV2()

	// 3. Changes
	m.logger.info("Prüfe auf Dokumentations-Änderungen...")
	changes, currentHashes := m.checkForChanges()
	if len(changes) > 0 {
		m.logger.info(fmt.Sprintf("%d Änderungen gefunden:", len(changes)))
		for i := 0; i < len(changes) && i < 10; i++ {
			m.logger.info("  - " + changes[i])
		}
		if len(changes) > 10 {
			m.logger.info(fmt.Sprintf("  ... und %d weitere", len(changes)-10))
		}
		m.logger.info("Aktualisiere docs.db...")
		if m.updateDatabases() {
			m.state.LastCheck = time.Now().Format(time.RFC3339)
			m.state.FileHashes = currentHashes
		}
	} else {
		m.logger.info("Keine Dokumentations-Änderungen gefunden")
	}

	// 4. Backup
	lastBackup := m.state.LastBackup
	doBackup := true
	if lastBackup != "" {
		lastBackupTime, err := time.Parse(time.RFC3339, lastBackup)
		if err == nil {
			doBackup = time.Since(lastBackupTime) >= time.Hour
		}
	}

	if doBackup {
		m.logger.info("Erstelle stündliches Backup...")
		m.createBackup()
		m.state.LastBackup = time.Now().Format(time.RFC3339)
		m.logger.info("Räume alte Backups auf (3 Tage Retention)...")
		m.cleanupOldBackups()
	} else {
		m.logger.info("Backup nicht nötig (letztes < 1h)")
	}

	m.saveState()

	m.logger.info(strings.Repeat("=", 60))
	m.logger.info("DB MAINTAINER CYCLE END")
	m.logger.info(strings.Repeat("=", 60))
}

func main() {
	maintainer := NewDatabaseMaintainer()
	maintainer.runCycle()
}
