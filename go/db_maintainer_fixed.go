// abstraction-provenance: {"artifact_sha256": "55b1620081882fd941ad95ee31666af92b08296330712672cce65826ad9ddf83", "source_sha256": "099880ca3659e8eed309414d8fe92794760659c816c830a403caac4d126b7766", "target_language": "go"}
// db_maintainer_fixed.py — portiert nach go
// Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_fixed.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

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
	"sort"
	"strconv"
	"strings"
	"time"
)

const (
	workspacePath = "/workspace"
	dbDir         = workspacePath + "/db"
	backupDir     = dbDir + "/backups"
	logDir        = workspacePath + "/logs/db-maintainer"
	importantDir  = workspacePath + "/important"
	stateFile     = dbDir + "/maintainer_state.json"
	retentionDays = 3
)

type Logger struct {
	logFile string
}

func NewLogger() *Logger {
	today := time.Now().Format("2006-01-02")
	return &Logger{
		logFile: logDir + "/" + today + ".log",
	}
}

func (l *Logger) log(level, message string) {
	timestamp := time.Now().Format("2006-01-02 15:04:05")
	line := fmt.Sprintf("[%s] [%s] %s", timestamp, level, message)
	fmt.Println(line)
	
	if err := os.MkdirAll(filepath.Dir(l.logFile), 0755); err != nil {
		fmt.Fprintf(os.Stderr, "Failed to create log directory: %v\n", err)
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

func (l *Logger) Info(msg string)   { l.log("INFO", msg) }
func (l *Logger) Warn(msg string)   { l.log("WARN", msg) }
func (l *Logger) Error(msg string)  { l.log("ERROR", msg) }

type MaintainerState struct {
	LastCheck       string            `json:"last_check"`
	LastBackup      string            `json:"last_backup"`
	LastTreeUpdate  string            `json:"last_tree_update"`
	FileHashes      map[string]string `json:"file_hashes"`
}

type DocumentInfo struct {
	Path   string
	Hash   string
	Mtime  int64
}

type DatabaseMaintainer struct {
	logger *Logger
}

func NewDatabaseMaintainer() *DatabaseMaintainer {
	return &DatabaseMaintainer{
		logger: NewLogger(),
	}
}

func (m *DatabaseMaintainer) loadState() MaintainerState {
	state := MaintainerState{
		FileHashes: make(map[string]string),
	}
	
	data, err := os.ReadFile(stateFile)
	if err != nil {
		return state
	}
	
	if err := json.Unmarshal(data, &state); err != nil {
		m.logger.Error("Failed to parse state file: " + err.Error())
		return MaintainerState{
			FileHashes: make(map[string]string),
		}
	}
	
	return state
}

func (m *DatabaseMaintainer) saveState(state MaintainerState) {
	data, err := json.MarshalIndent(state, "", "  ")
	if err != nil {
		m.logger.Error("Failed to marshal state: " + err.Error())
		return
	}
	
	if err := os.WriteFile(stateFile, data, 0644); err != nil {
		m.logger.Error("Failed to write state file: " + err.Error())
	}
}

func (m *DatabaseMaintainer) getFileHash(filepath string) string {
	file, err := os.Open(filepath)
	if err != nil {
		return ""
	}
	defer file.Close()
	
	hasher := md5.New()
	if _, err := io.Copy(hasher, file); err != nil {
		return ""
	}
	
	return hex.EncodeToString(hasher.Sum(nil))
}

func (m *DatabaseMaintainer) runTreeCommand() string {
	cmd := exec.Command("tree", "-a", "-L", "6", workspacePath)
	output, err := cmd.CombinedOutput()
	
	if err != nil {
		m.logger.Error("tree command failed: " + err.Error())
		return ""
	}
	
	m.logger.Info("tree -a -L 6 executed successfully")
	return string(output)
}

func (m *DatabaseMaintainer) updateTreeFile(treeOutput string) bool {
	if treeOutput == "" {
		return false
	}
	
	treeFile := importantDir + "/openclaw-tree.txt"
	
	header := fmt.Sprintf(`# OpenClaw Workspace Tree
# Generiert: %s
# Befehl: tree -a -L 6 %s
# Diese Datei wird automatisch von db-maintainer aktualisiert

`, time.Now().Format(time.RFC3339), workspacePath)
	
	content := header + treeOutput
	
	if err := os.MkdirAll(filepath.Dir(treeFile), 0755); err != nil {
		m.logger.Error("Failed to create important directory: " + err.Error())
		return false
	}
	
	if err := os.WriteFile(treeFile, []byte(content), 0644); err != nil {
		m.logger.Error("Failed to write openclaw-tree.txt: " + err.Error())
		return false
	}
	
	m.logger.Info("openclaw-tree.txt updated: " + treeFile)
	return true
}

func (m *DatabaseMaintainer) scanDocumentations() []DocumentInfo {
	var docs []DocumentInfo
	
	// Scan for .md files
	matches, err := filepath.Glob(workspacePath + "/*.md")
	if err == nil {
		for _, match := range matches {
			info, err := os.Stat(match)
			if err != nil || info.IsDir() {
				continue
			}
			if !strings.Contains(match, "db/backups") && !strings.Contains(match, "node_modules") {
				docs = append(docs, DocumentInfo{
					Path:  strings.TrimPrefix(match, workspacePath+"/"),
					Hash:  m.getFileHash(match),
					Mtime: info.ModTime().Unix(),
				})
			}
		}
	}
	
	matches, err = filepath.Glob(workspacePath + "/**/*.md")
	if err == nil {
		for _, match := range matches {
			info, err := os.Stat(match)
			if err != nil || info.IsDir() {
				continue
			}
			if !strings.Contains(match, "db/backups") && !strings.Contains(match, "node_modules") {
				docs = append(docs, DocumentInfo{
					Path:  strings.TrimPrefix(match, workspacePath+"/"),
					Hash:  m.getFileHash(match),
					Mtime: info.ModTime().Unix(),
				})
			}
		}
	}
	
	return docs
}

func (m *DatabaseMaintainer) checkForChanges() ([]string, map[string]string) {
	state := m.loadState()
	currentDocs := m.scanDocumentations()
	
	changes := []string{}
	currentHashes := make(map[string]string)
	
	for _, doc := range currentDocs {
		path := doc.Path
		currentHashes[path] = doc.Hash
		
		if _, exists := state.FileHashes[path]; !exists {
			changes = append(changes, "NEW: "+path)
		} else if state.FileHashes[path] != doc.Hash {
			changes = append(changes, "CHANGED: "+path)
		}
	}
	
	for oldPath := range state.FileHashes {
		if _, exists := currentHashes[oldPath]; !exists {
			changes = append(changes, "DELETED: "+oldPath)
		}
	}
	
	return changes, currentHashes
}

func (m *DatabaseMaintainer) updateDatabases() bool {
	cmd := exec.Command("python3", workspacePath+"/scripts/update_docs_db.py")
	output, err := cmd.CombinedOutput()
	
	if err != nil {
		m.logger.Error("DB-Update failed: " + string(output))
		return false
	}
	
	m.logger.Info("docs.db updated")
	return true
}

func (m *DatabaseMaintainer) updateTreeDBV2() bool {
	cmd := exec.Command("python3", workspacePath+"/scripts/tree_indexer_v2.py")
	output, err := cmd.CombinedOutput()
	
	if err != nil {
		m.logger.Error("Tree-DB v2 failed: " + string(output))
		return false
	}
	
	m.logger.Info("tree.db v2 updated")
	return true
}

func (m *DatabaseMaintainer) createBackup() string {
	timestamp := time.Now().Format("2006-01-02_15-04")
	
	for _, db := range []string{"docs.db", "tree.db"} {
		source := dbDir + "/" + db
		if _, err := os.Stat(source); err != nil {
			continue
		}
		
		backupName := timestamp + "_" + db + ".bak"
		backupPath := backupDir + "/" + backupName
		
		if err := os.MkdirAll(backupDir, 0755); err != nil {
			m.logger.Error("Failed to create backup directory: " + err.Error())
			continue
		}
		
		if err := copyFile(source, backupPath); err != nil {
			m.logger.Error("Failed to create backup " + backupName + ": " + err.Error())
			continue
		}
		
		m.logger.Info("Backup created: " + backupName)
	}
	
	return timestamp
}

func copyFile(src, dst string) error {
	sourceFile, err := os.Open(src)
	if err != nil {
		return err
	}
	defer sourceFile.Close()
	
	destFile, err := os.Create(dst)
	if err != nil {
		return err
	}
	defer destFile.Close()
	
	if _, err := io.Copy(destFile, sourceFile); err != nil {
		return err
	}
	
	sourceInfo, err := os.Stat(src)
	if err != nil {
		return err
	}
	
	return os.Chmod(dst, sourceInfo.Mode())
}

func (m *DatabaseMaintainer) cleanupOldBackups() {
	cutoff := time.Now().AddDate(0, 0, -retentionDays)
	deleted := 0
	
	for _, db := range []string{"docs.db", "tree.db"} {
		matches, err := filepath.Glob(backupDir + "/*_" + db + ".bak")
		if err != nil {
			continue
		}
		
		for _, backup := range matches {
			base := filepath.Base(backup)
			parts := strings.Split(strings.TrimSuffix(base, ".bak"), "_")
			if len(parts) < 2 {
				m.logger.Warn("Could not parse backup date: " + base)
				continue
			}
			
			dateStr := parts[0]
			timeStr := parts[1]
			
			backupTime, err := time.Parse("2006-01-02_15-04", dateStr+"_"+timeStr)
			if err != nil {
				m.logger.Warn("Could not parse backup date: " + base)
				continue
			}
			
			if backupTime.Before(cutoff) {
				if err := os.Remove(backup); err != nil {
					m.logger.Error("Failed to delete old backup " + base + ": " + err.Error())
					continue
				}
				deleted++
				m.logger.Info("Old backup deleted: " + base)
			}
		}
	}
	
	if deleted == 0 {
		m.logger.Info("No old backups to delete")
	} else {
		m.logger.Info(fmt.Sprintf("%d old backups deleted (< 3 days)", deleted))
	}
}

func (m *DatabaseMaintainer) runCycle() {
	m.logger.Info(strings.Repeat("=", 60))
	m.logger.Info("DB MAINTAINER CYCLE START")
	m.logger.Info(strings.Repeat("=", 60))
	
	state := m.loadState()
	
	// 1. Tree command execution
	m.logger.Info("Executing tree -a -L 6...")
	treeOutput := m.runTreeCommand()
	if treeOutput != "" {
		m.updateTreeFile(treeOutput)
		state.LastTreeUpdate = time.Now().Format(time.RFC3339)
	}
	
	// 2. Update tree.db v2
	m.logger.Info("Updating tree.db v2...")
	m.updateTreeDBV2()
	
	// 3. Check for changes
	m.logger.Info("Checking for documentation changes...")
	changes, currentHashes := m.checkForChanges()
	
	if len(changes) > 0 {
		m.logger.Info(fmt.Sprintf("%d changes found:", len(changes)))
		
		sort.Strings(changes)
		for i := 0; i < len(changes) && i < 10; i++ {
			m.logger.Info("  - " + changes[i])
		}
		if len(changes) > 10 {
			m.logger.Info(fmt.Sprintf("  ... and %d more", len(changes)-10))
		}
		
		// 4. Update docs.db
		m.logger.Info("Updating docs.db...")
		if m.updateDatabases() {
			state.LastCheck = time.Now().Format(time.RFC3339)
			state.FileHashes = currentHashes
		}
	} else {
		m.logger.Info("No documentation changes found")
	}
	
	// 5. Check if backup is needed (hourly)
	lastBackup := state.LastBackup
	doBackup := true
	
	if lastBackup != "" {
		lastBackupTime, err := time.Parse(time.RFC3339, lastBackup)
		if err == nil {
			doBackup = time.Since(lastBackupTime) >= time.Hour
		}
	}
	
	if doBackup {
		m.logger.Info("Creating hourly backup...")
		m.createBackup()
		state.LastBackup = time.Now().Format(time.RFC3339)
		
		// 6. Cleanup old backups (3 days retention)
		m.logger.Info("Cleaning up old backups (3 days retention)...")
		m.cleanupOldBackups()
	} else {
		m.logger.Info("Backup not needed (last backup < 1h)")
	}
	
	m.saveState(state)
	
	m.logger.Info(strings.Repeat("=", 60))
	m.logger.Info("DB MAINTAINER CYCLE END")
	m.logger.Info(strings.Repeat("=", 60))
}

func main() {
	maintainer := NewDatabaseMaintainer()
	
	if err := os.MkdirAll(dbDir, 0755); err != nil {
		fmt.Fprintf(os.Stderr, "Failed to create db directory: %v\n", err)
		os.Exit(1)
	}
	
	if err := os.MkdirAll(backupDir, 0755); err != nil {
		fmt.Fprintf(os.Stderr, "Failed to create backup directory: %v\n", err)
		os.Exit(1)
	}
	
	if err := os.MkdirAll(logDir, 0755); err != nil {
		fmt.Fprintf(os.Stderr, "Failed to create log directory: %v\n", err)
		os.Exit(1)
	}
	
	if err := os.MkdirAll(importantDir, 0755); err != nil {
		fmt.Fprintf(os.Stderr, "Failed to create important directory: %v\n", err)
		os.Exit(1)
	}
	
	maintainer.runCycle()
}
