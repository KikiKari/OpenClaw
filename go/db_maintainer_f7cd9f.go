// abstraction-provenance: {"artifact_sha256": "9dd896cfa9736da03a643bb071b2eccdbaf3b2d663c128395f2e6910391ae08e", "source_sha256": "f7cd9fc1fe6b9909bb0df672b2313709a085b2793c5d761844bc91cea2053c8c", "target_language": "go"}
// db_maintainer.py — portiert nach go
// Quelle: python, OpenClaw@gateway2:db_maintainer.py
// auch in: OpenClaw@gateway2:db_maintainer_custom.py
// auch in: OpenClaw@gateway2:db-maintainer.py
// auch in: OpenClaw@gateway2:tmp/db_maintainer.py
// auch in: 2 weiteren Fundstellen
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

/*
Database Maintainer Sub-Agent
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
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"
)

var (
	WORKSPACE    = "/workspace"
	DB_DIR       = WORKSPACE + "/db"
	BACKUP_DIR   = DB_DIR + "/backups"
	LOG_DIR      = WORKSPACE + "/logs/db-maintainer"
	IMPORTANT_DIR = WORKSPACE + "/important"
)

func init() {
	// Verzeichnisse erstellen
	os.MkdirAll(BACKUP_DIR, 0755)
	os.MkdirAll(LOG_DIR, 0755)
}

type Logger struct {
	logFile *os.File
}

func NewLogger() *Logger {
	today := time.Now().Format("2006-01-02")
	logFilePath := filepath.Join(LOG_DIR, today+".log")
	
	logger := &Logger{}
	
	// Öffne oder erstelle die Log-Datei im Anhang-Modus
	file, err := os.OpenFile(logFilePath, os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0644)
	if err != nil {
		fmt.Printf("Fehler beim Öffnen der Log-Datei: %v\n", err)
		return logger
	}
	logger.logFile = file
	
	return logger
}

func (l *Logger) log(level string, message string) {
	timestamp := time.Now().Format("2006-01-02 15:04:05")
	line := fmt.Sprintf("[%s] [%s] %s\n", timestamp, level, message)
	fmt.Print(line)
	if l.logFile != nil {
		l.logFile.WriteString(line)
	}
}

func (l *Logger) Info(msg string) {
	l.log("INFO", msg)
}

func (l *Logger) Warn(msg string) {
	l.log("WARN", msg)
}

func (l *Logger) Error(msg string) {
	l.log("ERROR", msg)
}

type State struct {
	LastCheck     *time.Time           `json:"last_check"`
	LastBackup    *time.Time           `json:"last_backup"`
	LastTreeUpdate *time.Time          `json:"last_tree_update"`
	FileHashes    map[string]string    `json:"file_hashes"`
}

type Document struct {
	Path  string `json:"path"`
	Hash  string `json:"hash"`
	MTime int64  `json:"mtime"`
}

type DatabaseMaintainer struct {
	Logger        *Logger
	StateFile     string
	RetentionDays int
}

func NewDatabaseMaintainer() *DatabaseMaintainer {
	return &DatabaseMaintainer{
		Logger:        NewLogger(),
		StateFile:     filepath.Join(DB_DIR, "maintainer_state.json"),
		RetentionDays: 3,
	}
}

func (dm *DatabaseMaintainer) LoadState() *State {
	state := &State{
		FileHashes: make(map[string]string),
	}
	
	if _, err := os.Stat(dm.StateFile); err == nil {
		data, err := os.ReadFile(dm.StateFile)
		if err != nil {
			dm.Logger.Error(fmt.Sprintf("Fehler beim Lesen des Zustands: %v", err))
			return state
		}
		
		var savedState struct {
			LastCheck     *time.Time        `json:"last_check"`
			LastBackup    *time.Time        `json:"last_backup"`
			LastTreeUpdate *time.Time       `json:"last_tree_update"`
			FileHashes    map[string]string `json:"file_hashes"`
		}
		
		if err := json.Unmarshal(data, &savedState); err != nil {
			dm.Logger.Error(fmt.Sprintf("Fehler beim Parsen des Zustands: %v", err))
			return state
		}
		
		state.LastCheck = savedState.LastCheck
		state.LastBackup = savedState.LastBackup
		state.LastTreeUpdate = savedState.LastTreeUpdate
		state.FileHashes = savedState.FileHashes
	}
	
	return state
}

func (dm *DatabaseMaintainer) SaveState(state *State) {
	data, err := json.MarshalIndent(state, "", "  ")
	if err != nil {
		dm.Logger.Error(fmt.Sprintf("Fehler beim Serialisieren des Zustands: %v", err))
		return
	}
	
	if err := os.WriteFile(dm.StateFile, data, 0644); err != nil {
		dm.Logger.Error(fmt.Sprintf("Fehler beim Speichern des Zustands: %v", err))
	}
}

func (dm *DatabaseMaintainer) GetFileHash(filepath string) string {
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

func (dm *DatabaseMaintainer) RunTreeCommand() *string {
	cmd := exec.Command("tree", "-a", "-L", "6", WORKSPACE)
	
	// Setze Timeout
	done := make(chan error, 1)
	go func() {
		done <- cmd.Start()
	}()
	
	select {
	case <-time.After(60 * time.Second):
		dm.Logger.Error("tree command timeout")
		return nil
	case err := <-done:
		if err != nil {
			dm.Logger.Error(fmt.Sprintf("tree command start failed: %v", err))
			return nil
		}
	}
	
	output, err := cmd.Output()
	if err != nil {
		dm.Logger.Error(fmt.Sprintf("tree command failed: %v", err))
		return nil
	}
	
	result := string(output)
	dm.Logger.Info("tree -a -L 6 erfolgreich ausgeführt")
	return &result
}

func (dm *DatabaseMaintainer) UpdateTreeFile(treeOutput *string) bool {
	if treeOutput == nil || *treeOutput == "" {
		return false
	}
	
	treeFile := filepath.Join(IMPORTANT_DIR, "openclaw-tree.txt")
	
	// Header mit Timestamp
	header := fmt.Sprintf(`# OpenClaw Workspace Tree
# Generiert: %s
# Befehl: tree -a -L 6 %s
# Diese Datei wird automatisch von db-maintainer aktualisiert

`, time.Now().Format(time.RFC3339), WORKSPACE)
	
	content := header + *treeOutput
	
	if err := os.WriteFile(treeFile, []byte(content), 0644); err != nil {
		dm.Logger.Error(fmt.Sprintf("Fehler beim Schreiben von openclaw-tree.txt: %v", err))
		return false
	}
	
	dm.Logger.Info(fmt.Sprintf("openclaw-tree.txt aktualisiert: %s", treeFile))
	return true
}

func (dm *DatabaseMaintainer) ScanDocumentations() []Document {
	var docs []Document
	
	err := filepath.Walk(WORKSPACE, func(path string, info os.FileInfo, err error) error {
		if err != nil {
			return nil // Continue walking despite errors
		}
		
		// Skip directories and symlinks
		if info.IsDir() || info.Mode()&os.ModeSymlink != 0 {
			return nil
		}
		
		// Only process .md files
		if strings.HasSuffix(info.Name(), ".md") {
			relPath, _ := filepath.Rel(WORKSPACE, path)
			
			// Exclude certain paths
			if !strings.Contains(relPath, "db/backups") && !strings.Contains(relPath, "node_modules") {
				doc := Document{
					Path:  relPath,
					Hash:  dm.GetFileHash(path),
					MTime: info.ModTime().Unix(),
				}
				docs = append(docs, doc)
			}
		}
		
		return nil
	})
	
	if err != nil {
		dm.Logger.Error(fmt.Sprintf("Fehler beim Scannen der Dokumentationen: %v", err))
	}
	
	return docs
}

func (dm *DatabaseMaintainer) CheckForChanges() ([]string, map[string]string) {
	state := dm.LoadState()
	currentDocs := dm.ScanDocumentations()
	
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

func (dm *DatabaseMaintainer) UpdateDatabases() bool {
	scriptPath := filepath.Join(WORKSPACE, "scripts", "update_docs_db.py")
	cmd := exec.Command("python3", scriptPath)
	
	// Setze Timeout
	done := make(chan error, 1)
	go func() {
		done <- cmd.Start()
	}()
	
	select {
	case <-time.After(60 * time.Second):
		dm.Logger.Error("DB-Update timeout")
		return false
	case err := <-done:
		if err != nil {
			dm.Logger.Error(fmt.Sprintf("DB-Update start failed: %v", err))
			return false
		}
	}
	
	if err := cmd.Wait(); err != nil {
		dm.Logger.Error(fmt.Sprintf("DB-Update fehlgeschlagen: %v", err))
		return false
	}
	
	dm.Logger.Info("docs.db aktualisiert")
	return true
}

func (dm *DatabaseMaintainer) UpdateTreeDbV2() bool {
	scriptPath := filepath.Join(WORKSPACE, "scripts", "tree_indexer_v2.py")
	cmd := exec.Command("python3", scriptPath)
	
	// Setze Timeout
	done := make(chan error, 1)
	go func() {
		done <- cmd.Start()
	}()
	
	select {
	case <-time.After(120 * time.Second):
		dm.Logger.Error("Tree-DB v2 timeout")
		return false
	case err := <-done:
		if err != nil {
			dm.Logger.Error(fmt.Sprintf("Tree-DB v2 start failed: %v", err))
			return false
		}
	}
	
	if err := cmd.Wait(); err != nil {
		dm.Logger.Error(fmt.Sprintf("Tree-DB v2 fehlgeschlagen: %v", err))
		return false
	}
	
	dm.Logger.Info("tree.db v2 aktualisiert")
	return true
}

func (dm *DatabaseMaintainer) CreateBackup() string {
	timestamp := time.Now().Format("2006-01-02_15-04")
	
	for _, dbName := range []string{"docs.db", "tree.db"} {
		source := filepath.Join(DB_DIR, dbName)
		if _, err := os.Stat(source); err == nil {
			backupName := fmt.Sprintf("%s_%s.bak", timestamp, dbName)
			backupPath := filepath.Join(BACKUP_DIR, backupName)
			
			// Kopiere Datei
			srcFile, err := os.Open(source)
			if err != nil {
				dm.Logger.Error(fmt.Sprintf("Fehler beim Öffnen der Quelldatei %s: %v", source, err))
				continue
			}
			
			dstFile, err := os.Create(backupPath)
			if err != nil {
				srcFile.Close()
				dm.Logger.Error(fmt.Sprintf("Fehler beim Erstellen der Zieldatei %s: %v", backupPath, err))
				continue
			}
			
			_, err = io.Copy(dstFile, srcFile)
			srcFile.Close()
			dstFile.Close()
			
			if err != nil {
				dm.Logger.Error(fmt.Sprintf("Fehler beim Kopieren der Datei %s: %v", source, err))
				continue
			}
			
			dm.Logger.Info(fmt.Sprintf("Backup erstellt: %s", backupName))
		}
	}
	
	return timestamp
}

func (dm *DatabaseMaintainer) CleanupOldBackups() {
	cutoff := time.Now().Add(-time.Duration(dm.RetentionDays) * 24 * time.Hour)
	deleted := 0
	
	for _, dbName := range []string{"docs.db", "tree.db"} {
		pattern := filepath.Join(BACKUP_DIR, fmt.Sprintf("*_%s.bak", dbName))
		matches, err := filepath.Glob(pattern)
		if err != nil {
			dm.Logger.Warn(fmt.Sprintf("Fehler beim Suchen von Backups: %v", err))
			continue
		}
		
		for _, backup := range matches {
			// Extrahiere Datum aus Filename (Format: YYYY-MM-DD_HH-MM)
			filename := filepath.Base(backup)
			parts := strings.Split(filename, "_")
			if len(parts) < 2 {
				dm.Logger.Warn(fmt.Sprintf("Konnte Backup-Datum nicht parsen: %s", filename))
				continue
			}
			
			dateStr := parts[0]
			timeStr := parts[1]
			backupTime, err := time.Parse("2006-01-02_15-04", fmt.Sprintf("%s_%s", dateStr, timeStr))
			if err != nil {
				dm.Logger.Warn(fmt.Sprintf("Konnte Backup-Datum nicht parsen: %s", filename))
				continue
			}
			
			if backupTime.Before(cutoff) {
				if err := os.Remove(backup); err != nil {
					dm.Logger.Error(fmt.Sprintf("Fehler beim Löschen des Backups %s: %v", backup, err))
					continue
				}
				deleted++
				dm.Logger.Info(fmt.Sprintf("Altes Backup gelöscht: %s", filepath.Base(backup)))
			}
		}
	}
	
	if deleted == 0 {
		dm.Logger.Info("Keine alten Backups zum Löschen")
	} else {
		dm.Logger.Info(fmt.Sprintf("%d alte Backups gelöscht (< 3 Tage)", deleted))
	}
}

func (dm *DatabaseMaintainer) RunCycle() {
	dm.Logger.Info("============================================================")
	dm.Logger.Info("DB MAINTAINER CYCLE START")
	dm.Logger.Info("============================================================")
	
	state := dm.LoadState()
	
	// 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
	dm.Logger.Info("Führe tree -a -L 8 aus...")
	treeOutput := dm.RunTreeCommand()
	if treeOutput != nil {
		if dm.UpdateTreeFile(treeOutput) {
			now := time.Now()
			state.LastTreeUpdate = &now
		}
	}
	
	// 2. tree.db aktualisieren (intern v2)
	dm.Logger.Info("Aktualisiere tree.db v2...")
	dm.UpdateTreeDbV2()
	
	// 3. Änderungen prüfen
	dm.Logger.Info("Prüfe auf Dokumentations-Änderungen...")
	changes, currentHashes := dm.CheckForChanges()
	
	if len(changes) > 0 {
		dm.Logger.Info(fmt.Sprintf("%d Änderungen gefunden:", len(changes)))
		for i, change := range changes {
			if i < 10 {
				dm.Logger.Info(fmt.Sprintf("  - %s", change))
			} else {
				dm.Logger.Info(fmt.Sprintf("  ... und %d weitere", len(changes)-10))
				break
			}
		}
		
		// 4. docs.db aktualisieren
		dm.Logger.Info("Aktualisiere docs.db...")
		if dm.UpdateDatabases() {
			now := time.Now()
			state.LastCheck = &now
			state.FileHashes = currentHashes
		}
	} else {
		dm.Logger.Info("Keine Dokumentations-Änderungen gefunden")
	}
	
	// 5. Prüfe ob Backup fällig (stündlich)
	doBackup := true
	if state.LastBackup != nil {
		doBackup = time.Since(*state.LastBackup) >= time.Hour
	}
	
	if doBackup {
		dm.Logger.Info("Erstelle stündliches Backup...")
		timestamp := dm.CreateBackup()
		now := time.Now()
		state.LastBackup = &now
		
		// 6. Alte Backups aufräumen (3 Tage Retention)
		dm.Logger.Info("Räume alte Backups auf (3 Tage Retention)...")
		dm.CleanupOldBackups()
	} else {
		dm.Logger.Info("Backup nicht nötig (letztes < 1h)")
	}
	
	dm.SaveState(state)
	
	dm.Logger.Info("============================================================")
	dm.Logger.Info("DB MAINTAINER CYCLE END")
	dm.Logger.Info("============================================================")
}

func main() {
	maintainer := NewDatabaseMaintainer()
	
	defer func() {
		if r := recover(); r != nil {
			maintainer.Logger.Error(fmt.Sprintf("CRITICAL ERROR: %v", r))
			os.Exit(1)
		}
	}()
	
	maintainer.RunCycle()
}
