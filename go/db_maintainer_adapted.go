// abstraction-provenance: {"artifact_sha256": "52bfdf9aba71a7715d6765a235191ea55262e683417b1c4c5c5d393356b53dd5", "source_sha256": "5b380d1a67da5f2652bc4d722b5a632cc7d287de264a2e8af36a525e00d5a9ec", "target_language": "go"}
// db_maintainer_adapted.py — portiert nach go
// Quelle: python, OpenClaw@gateway2:db_maintainer_adapted.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

/*
Database Maintainer Sub-Agent - Adapted for container
Automated database maintenance with 30min checks, hourly backups (3 days retention),
band tree command execution for important/openclaw-tree.txt
*/

package main

import (
	"crypto/md5"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"time"
)

// Use the actual workspace path inside container
var (
	WORKSPACE   = "/workspace/.openclaw/workspace"
	DB_DIR      = WORKSPACE + "/db"
	BACKUP_DIR  = DB_DIR + "/backups"
	LOG_DIR     = WORKSPACE + "/logs/db-maintainer"
	IMPORTANT_DIR = WORKSPACE + "/important"
)

type Logger struct {
	logFile *os.File
}

func NewLogger() *Logger {
	today := time.Now().Format("2006-01-02")
	logPath := filepath.Join(LOG_DIR, today+".log")
	
	// Create logs directory if it doesn't exist
	os.MkdirAll(LOG_DIR, 0755)
	
	file, err := os.OpenFile(logPath, os.O_CREATE|os.O_WRONLY|os.O_APPEND, 0644)
	if err != nil {
		panic(fmt.Sprintf("Failed to create log file: %v", err))
	}
	
	return &Logger{logFile: file}
}

func (l *Logger) log(level string, message string) {
	timestamp := time.Now().Format("2006-01-02 15:04:05")
	line := fmt.Sprintf("[%s] [%s] %s\n", timestamp, level, message)
	fmt.Print(line)
	l.logFile.WriteString(line)
}

func (l *Logger) Info(msg string) { l.log("INFO", msg) }
func (l *Logger) Warn(msg string) { l.log("WARN", msg) }
func (l *Logger) Error(msg string) { l.log("ERROR", msg) }

type State struct {
	LastCheck      *time.Time            `json:"last_check"`
	LastBackup      *time.Time            `json:"last_backup"`
	LastTreeUpdate  *time.Time            `json:"last_tree_update"`
	FileHashes      map[string]string     `json:"file_hashes"`
}

type Document struct {
	Path string `json:"path"`
	Hash string `json:"hash"`
	MTime int64 `json:"mtime"`
}

type DatabaseMaintainer struct {
	logger       *Logger
	stateFile    string
	retentionDays int
}

func NewDatabaseMaintainer() *DatabaseMaintainer {
	// Create directories
	os.MkdirAll(BACKUP_DIR, 0755)
	os.MkdirAll(LOG_DIR, 0755)
	
	return &DatabaseMaintainer{
		logger:        NewLogger(),
		stateFile:     filepath.Join(DB_DIR, "maintainer_state.json"),
		retentionDays: 3,
	}
}

func (dm *DatabaseMaintainer) loadState() *State {
	state := &State{
		FileHashes: make(map[string]string),
	}
	
	if _, err := os.Stat(dm.stateFile); err == nil {
		data, err := os.ReadFile(dm.stateFile)
		if err != nil {
			dm.logger.Error(fmt.Sprintf("Failed to read state file: %v", err))
			return state
		}
		
		var savedState struct {
			LastCheck      *time.Time `json:"last_check"`
			LastBackup     *time.Time `json:"last_backup"`
			LastTreeUpdate *time.Time `json:"last_tree_update"`
			FileHashes     map[string]string `json:"file_hashes"`
		}
		
		if err := json.Unmarshal(data, &savedState); err != nil {
			dm.logger.Error(fmt.Sprintf("Failed to parse state file: %v", err))
			return state
		}
		
		state.LastCheck = savedState.LastCheck
		state.LastBackup = savedState.LastBackup
		state.LastTreeUpdate = savedState.LastTreeUpdate
		state.FileHashes = savedState.FileHashes
	}
	
	return state
}

func (dm *DatabaseMaintainer) saveState(state *State) {
	data, err := json.MarshalIndent(state, "", "  ")
	if err != nil {
		dm.logger.Error(fmt.Sprintf("Failed to serialize state: %v", err))
		return
	}
	
	if err := os.WriteFile(dm.stateFile, data, 0644); err != nil {
		dm.logger.Error(fmt.Sprintf("Failed to write state file: %v", err))
	}
}

func (dm *DatabaseMaintainer) getFileHash(filepath string) string {
	file, err := os.Open(filepath)
	if err != nil {
		return ""
	}
	defer file.Close()
	
	hash := md5.New()
	if _, err := io.Copy(hash, file); err != nil {
		return ""
	}
	
	return hex.EncodeToString(hash.Sum(nil))
}

func (dm *DatabaseMaintainer) runTreeCommand() string {
	// First try to use system tree command
	cmd := exec.Command("tree", "-a", "-L", "6", WORKSPACE)
	output, err := cmd.Output()
	
	if err == nil && cmd.ProcessState.ExitCode() == 0 {
		dm.logger.Info("tree -a -L 6 erfolgreich ausgeführt")
		return string(output)
	} else {
		stderr := ""
		if err != nil {
			if exitErr, ok := err.(*exec.ExitError); ok {
				stderr = string(exitErr.Stderr)
			}
		}
		dm.logger.Warn(fmt.Sprintf("tree command fehlgeschlagen: %s, fallback to Python implementation", stderr))
		return dm.pythonTree()
	}
}

func (dm *DatabaseMaintainer) pythonTree() string {
	lines := []string{}
	maxDepth := 6
	
	var walk func(dirPath string, prefix string, depth int) error
	walk = func(dirPath string, prefix string, depth int) error {
		if depth > maxDepth {
			return nil
		}
		
		entries, err := os.ReadDir(dirPath)
		if err != nil {
			if os.IsPermission(err) {
				lines = append(lines, prefix+"└── [Permission Denied]")
				return nil
			}
			return err
		}
		
		// Sort entries by name
		sort.Slice(entries, func(i, j int) bool {
			return strings.ToLower(entries[i].Name()) < strings.ToLower(entries[j].Name())
		})
		
		for i, entry := range entries {
			isLast := i == len(entries)-1
			connector := "├── "
			if isLast {
				connector = "└── "
			}
			
			lines = append(lines, prefix+connector+entry.Name())
			
			if entry.IsDir() && depth < maxDepth {
				extension := "│   "
				if isLast {
					extension = "    "
				}
				if err := walk(filepath.Join(dirPath, entry.Name()), prefix+extension, depth+1); err != nil {
					return err
				}
			}
		}
		return nil
	}
	
	baseName := filepath.Base(WORKSPACE)
	lines = append(lines, baseName)
	
	if err := walk(WORKSPACE, "", 0); err != nil {
		dm.logger.Error(fmt.Sprintf("Python tree implementation failed: %v", err))
		return fmt.Sprintf("Error generating tree: %v", err)
	}
	
	return strings.Join(lines, "\n")
}

func (dm *DatabaseMaintainer) updateTreeFile(treeOutput string) bool {
	if treeOutput == "" {
		return false
	}
	
	treeFile := filepath.Join(IMPORTANT_DIR, "openclaw-tree.txt")
	
	// Header mit Timestamp
	header := fmt.Sprintf(`# OpenClaw Workspace Tree
# Generiert: %s
# Befehl: tree -a -L 6 %s
# Diese Datei wird automatisch von db-maintainer aktualisiert

`, time.Now().Format(time.RFC3339), WORKSPACE)
	
	content := header + treeOutput
	
	if err := os.WriteFile(treeFile, []byte(content), 0644); err != nil {
		dm.logger.Error(fmt.Sprintf("Fehler beim Schreiben von openclaw-tree.txt: %v", err))
		return false
	}
	
	dm.logger.Info(fmt.Sprintf("openclaw-tree.txt aktualisiert: %s", treeFile))
	return true
}

func (dm *DatabaseMaintainer) scanDocumentations() []Document {
	var docs []Document
	
	err := filepath.WalkDir(WORKSPACE, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return nil // Continue walking despite errors
		}
		
		if !d.IsDir() && strings.HasSuffix(d.Name(), ".md") {
			relPath, _ := filepath.Rel(WORKSPACE, path)
			
			// Skip backups and node_modules
			if strings.Contains(relPath, "db/backups") || strings.Contains(relPath, "node_modules") {
				return nil
			}
			
			info, err := d.Info()
			if err != nil {
				return nil
			}
			
			doc := Document{
				Path:  relPath,
				Hash:  dm.getFileHash(path),
				MTime: info.ModTime().Unix(),
			}
			
			docs = append(docs, doc)
		}
		
		return nil
	})
	
	if err != nil {
		dm.logger.Error(fmt.Sprintf("Error scanning documentations: %v", err))
	}
	
	return docs
}

func (dm *DatabaseMaintainer) checkForChanges(state *State) ([]string, map[string]string) {
	currentDocs := dm.scanDocumentations()
	
	var changes []string
	currentHashes := make(map[string]string)
	
	for _, doc := range currentDocs {
		path := doc.Path
		currentHashes[path] = doc.Hash
		
		if _, exists := state.FileHashes[path]; !exists {
			changes = append(changes, fmt.Sprintf("NEW: %s", path))
		} else if state.FileHashes[path] != doc.Hash {
			changes = append(changes, fmt.Sprintf("CHANGED: %s", path))
		}
	}
	
	// Prüfe auf gelöschte Dateien
	for oldPath := range state.FileHashes {
		if _, exists := currentHashes[oldPath]; !exists {
			changes = append(changes, fmt.Sprintf("DELETED: %s", oldPath))
		}
	}
	
	return changes, currentHashes
}

func (dm *DatabaseMaintainer) updateDatabases() bool {
	scriptPath := filepath.Join(WORKSPACE, "scripts", "update_docs_db.py")
	
	cmd := exec.Command("python3", scriptPath)
	output, err := cmd.CombinedOutput()
	
	if err != nil || cmd.ProcessState.ExitCode() != 0 {
		dm.logger.Error(fmt.Sprintf("DB-Update fehlgeschlagen: %s", string(output)))
		return false
	}
	
	dm.logger.Info("docs.db aktualisiert")
	return true
}

func (dm *DatabaseMaintainer) updateTreeDbV2() bool {
	scriptPath := filepath.Join(WORKSPACE, "scripts", "tree_indexer_v2.py")
	
	cmd := exec.Command("python3", scriptPath)
	output, err := cmd.CombinedOutput()
	
	if err != nil || cmd.ProcessState.ExitCode() != 0 {
		dm.logger.Error(fmt.Sprintf("Tree-DB v2 fehlgeschlagen: %s", string(output)))
		return false
	}
	
	dm.logger.Info("tree.db v2 aktualisiert")
	return true
}

func (dm *DatabaseMaintainer) createBackup() string {
	timestamp := time.Now().Format("2006-01-02_15-04")
	
	for _, dbName := range []string{"docs.db", "tree.db"} {
		source := filepath.Join(DB_DIR, dbName)
		if _, err := os.Stat(source); err == nil {
			backupName := fmt.Sprintf("%s_%s.bak", timestamp, dbName)
			backupPath := filepath.Join(BACKUP_DIR, backupName)
			
			// Copy file
			srcFile, err := os.Open(source)
			if err != nil {
				dm.logger.Error(fmt.Sprintf("Failed to open source file %s: %v", source, err))
				continue
			}
			defer srcFile.Close()
			
			dstFile, err := os.Create(backupPath)
			if err != nil {
				dm.logger.Error(fmt.Sprintf("Failed to create backup file %s: %v", backupPath, err))
				continue
			}
			defer dstFile.Close()
			
			if _, err := io.Copy(dstFile, srcFile); err != nil {
				dm.logger.Error(fmt.Sprintf("Failed to copy file %s to %s: %v", source, backupPath, err))
				continue
			}
			
			dm.logger.Info(fmt.Sprintf("Backup erstellt: %s", backupName))
		}
	}
	
	return timestamp
}

func (dm *DatabaseMaintainer) cleanupOldBackups() {
	cutoff := time.Now().AddDate(0, 0, -dm.retentionDays)
	deleted := 0
	
	for _, dbName := range []string{"docs.db", "tree.db"} {
		pattern := fmt.Sprintf("*_%s.bak", dbName)
		matches, err := filepath.Glob(filepath.Join(BACKUP_DIR, pattern))
		if err != nil {
			dm.logger.Warn(fmt.Sprintf("Failed to glob backups for %s: %v", dbName, err))
			continue
		}
		
		for _, backup := range matches {
			// Extrahiere Datum aus Filename (Format: YYYY-MM-DD_HH-MM)
			filename := filepath.Base(backup)
			parts := strings.Split(filename, "_")
			if len(parts) < 2 {
				dm.logger.Warn(fmt.Sprintf("Konnte Backup-Datum nicht parsen: %s", filename))
				continue
			}
			
			dateStr := parts[0]
			timeStr := strings.TrimSuffix(parts[1], ".bak")
			
			backupTime, err := time.Parse("2006-01-02_15-04", dateStr+"_"+timeStr)
			if err != nil {
				dm.logger.Warn(fmt.Sprintf("Konnte Backup-Datum nicht parsen: %s", filename))
				continue
			}
			
			if backupTime.Before(cutoff) {
				if err := os.Remove(backup); err != nil {
					dm.logger.Error(fmt.Sprintf("Failed to delete old backup %s: %v", backup, err))
					continue
				}
				deleted++
				dm.logger.Info(fmt.Sprintf("Altes Backup gelöscht: %s", filepath.Base(backup)))
			}
		}
	}
	
	if deleted == 0 {
		dm.logger.Info("Keine alten Backups zum Löschen")
	} else {
		dm.logger.Info(fmt.Sprintf("%d alte Backups gelöscht (< 3 Tage)", deleted))
	}
}

func (dm *DatabaseMaintainer) runCycle() {
	dm.logger.Info("============================================================")
	dm.logger.Info("DB MAINTAINER CYCLE START")
	dm.logger.Info("============================================================")
	
	state := dm.loadState()
	
	// 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
	dm.logger.Info("Führe tree -a -L 8 aus...")
	treeOutput := dm.runTreeCommand()
	if treeOutput != "" {
		dm.updateTreeFile(treeOutput)
		now := time.Now()
		state.LastTreeUpdate = &now
	}
	
	// 2. tree.db aktualisieren (intern v2)
	dm.logger.Info("Aktualisiere tree.db v2...")
	dm.updateTreeDbV2()
	
	// 3. Änderungen prüfen
	dm.logger.Info("Prüfe auf Dokumentations-Änderungen...")
	changes, currentHashes := dm.checkForChanges(state)
	
	if len(changes) > 0 {
		dm.logger.Info(fmt.Sprintf("%d Änderungen gefunden:", len(changes)))
		displayCount := len(changes)
		if displayCount > 10 {
			displayCount = 10
		}
		
		for i := 0; i < displayCount; i++ {
			dm.logger.Info(fmt.Sprintf("  - %s", changes[i]))
		}
		
		if len(changes) > 10 {
			dm.logger.Info(fmt.Sprintf("  ... und %d weitere", len(changes)-10))
		}
		
		// 4. docs.db aktualisieren
		dm.logger.Info("Aktualisiere docs.db...")
		if dm.updateDatabases() {
			now := time.Now()
			state.LastCheck = &now
			state.FileHashes = currentHashes
		}
	} else {
		dm.logger.Info("Keine Dokumentations-Änderungen gefunden")
	}
	
	// 5. Prüfe ob Backup fällig (stündlich)
	doBackup := state.LastBackup == nil
	
	if state.LastBackup != nil {
		duration := time.Since(*state.LastBackup)
		hours := int(duration.Hours())
		doBackup = hours >= 1
	}
	
	if doBackup {
		dm.logger.Info("Erstelle stündliches Backup...")
		timestamp := dm.createBackup()
		now := time.Now()
		state.LastBackup = &now
		
		// 6. Alte Backups aufräumen (3 Tage Retention)
		dm.logger.Info("Räume alte Backups auf (3 Tage Retention)...")
		dm.cleanupOldBackups()
	} else {
		dm.logger.Info("Backup nicht nötig (letztes < 1h)")
	}
	
	dm.saveState(state)
	
	dm.logger.Info("============================================================")
	dm.logger.Info("DB MAINTAINER CYCLE END")
	dm.logger.Info("============================================================")
}

func main() {
	maintainer := NewDatabaseMaintainer()
	
	defer func() {
		if r := recover(); r != nil {
			maintainer.logger.Error(fmt.Sprintf("CRITICAL ERROR: %v", r))
			os.Exit(1)
		}
	}()
	
	maintainer.runCycle()
}
