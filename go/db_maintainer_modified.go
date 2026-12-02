// abstraction-provenance: {"artifact_sha256": "73945e35941457e260c4b6258c8b18f281ee1d92fad719e050b1945de55e24bd", "source_sha256": "28dc4d8a4fae9b52f4c819847295d39a8cb5619addbeacc425d2c9f4a32fa1c9", "target_language": "go"}
// db_maintainer_modified.py — portiert nach go
// Quelle: python, OpenClaw@gateway2:db_maintainer_modified.py
// auch in: OpenClaw@gateway2:db_maintainer_fixed.py
// auch in: OpenClaw@gateway2:skills/db-maintainer/scripts/db_maintainer.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

// Database Maintainer Sub-Agent
// Automated database maintenance with 30min checks, hourly backups (3 days retention),
// band tree command execution for important/openclaw-tree.txt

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
	workspace     = "/home/openclaw/.openclaw/workspace"
	dbDir         = workspace + "/db"
	backupDir     = dbDir + "/backups"
	logDir        = workspace + "/logs/db-maintainer"
	importantDir  = workspace + "/important"
	retentionDays = 3
)

type Logger struct {
	logFile string
}

func NewLogger() *Logger {
	today := time.Now().Format("2006-01-02")
	return &Logger{
		logFile: fmt.Sprintf("%s/%s.log", logDir, today),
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

func (l *Logger) info(msg string)   { l.log("INFO", msg) }
func (l *Logger) warn(msg string)   { l.log("WARN", msg) }
func (l *Logger) error(msg string)  { l.log("ERROR", msg) }

type MaintainerState struct {
	LastCheck       string            `json:"last_check"`
	LastBackup      string            `json:"last_backup"`
	LastTreeUpdate  string            `json:"last_tree_update"`
	FileHashes      map[string]string `json:"file_hashes"`
}

type Document struct {
	Path   string
	Hash   string
	Mtime  int64
}

type DatabaseMaintainer struct {
	logger *Logger
	stateFile string
}

func NewDatabaseMaintainer() *DatabaseMaintainer {
	return &DatabaseMaintainer{
		logger:    NewLogger(),
		stateFile: dbDir + "/maintainer_state.json",
	}
}

func (dm *DatabaseMaintainer) loadState() MaintainerState {
	state := MaintainerState{
		FileHashes: make(map[string]string),
	}
	data, err := os.ReadFile(dm.stateFile)
	if err != nil {
		return state
	}
	if err := json.Unmarshal(data, &state); err != nil {
		return MaintainerState{
			FileHashes: make(map[string]string),
		}
	}
	return state
}

func (dm *DatabaseMaintainer) saveState(state MaintainerState) {
	data, err := json.MarshalIndent(state, "", "  ")
	if err != nil {
		dm.logger.error(fmt.Sprintf("Failed to marshal state: %v", err))
		return
	}
	if err := os.WriteFile(dm.stateFile, data, 0644); err != nil {
		dm.logger.error(fmt.Sprintf("Failed to write state file: %v", err))
	}
}

func (dm *DatabaseMaintainer) getFileHash(filepath string) string {
	f, err := os.Open(filepath)
	if err != nil {
		return ""
	}
	defer f.Close()

	h := md5.New()
	if _, err := io.Copy(h, f); err != nil {
		return ""
	}
	return hex.EncodeToString(h.Sum(nil))
}

func (dm *DatabaseMaintainer) runTreeCommand() string {
	cmd := exec.Command("tree", "-a", "-L", "6", workspace)
	output, err := cmd.CombinedOutput()
	if err != nil {
		dm.logger.error(fmt.Sprintf("tree command failed: %v, output: %s", err, string(output)))
		return ""
	}
	dm.logger.info("tree -a -L 6 executed successfully")
	return string(output)
}

func (dm *DatabaseMaintainer) updateTreeFile(treeOutput string) bool {
	if treeOutput == "" {
		return false
	}

	treeFile := importantDir + "/openclaw-tree.txt"
	header := fmt.Sprintf(`# OpenClaw Workspace Tree
# Generiert: %s
# Befehl: tree -a -L 6 %s
# Diese Datei wird automatisch von db-maintainer aktualisiert

`, time.Now().Format(time.RFC3339), workspace)

	if err := os.MkdirAll(filepath.Dir(treeFile), 0755); err != nil {
		dm.logger.error(fmt.Sprintf("Failed to create important directory: %v", err))
		return false
	}

	if err := os.WriteFile(treeFile, []byte(header+treeOutput), 0644); err != nil {
		dm.logger.error(fmt.Sprintf("Failed to write openclaw-tree.txt: %v", err))
		return false
	}
	dm.logger.info(fmt.Sprintf("openclaw-tree.txt updated: %s", treeFile))
	return true
}

func (dm *DatabaseMaintainer) scanDocumentations() []Document {
	var docs []Document

	// Glob patterns for .md files
	patterns := []string{"*.md", "**/*.md"}

	for _, pattern := range patterns {
		matches, err := filepath.Glob(filepath.Join(workspace, pattern))
		if err != nil {
			continue
		}

		for _, path := range matches {
			info, err := os.Stat(path)
			if err != nil || info.IsDir() || info.Mode()&os.ModeSymlink != 0 {
				continue
			}

			relPath, err := filepath.Rel(workspace, path)
			if err != nil {
				continue
			}

			// Exclude db/backups and node_modules
			if strings.Contains(relPath, "db/backups") || strings.Contains(relPath, "node_modules") {
				continue
			}

			docs = append(docs, Document{
				Path:  relPath,
				Hash:  dm.getFileHash(path),
				Mtime: info.ModTime().Unix(),
			})
		}
	}

	return docs
}

func (dm *DatabaseMaintainer) checkForChanges(state MaintainerState) ([]string, map[string]string) {
	currentDocs := dm.scanDocumentations()
	changes := []string{}
	currentHashes := make(map[string]string)

	for _, doc := range currentDocs {
		currentHashes[doc.Path] = doc.Hash

		if _, exists := state.FileHashes[doc.Path]; !exists {
			changes = append(changes, fmt.Sprintf("NEW: %s", doc.Path))
		} else if state.FileHashes[doc.Path] != doc.Hash {
			changes = append(changes, fmt.Sprintf("CHANGED: %s", doc.Path))
		}
	}

	for oldPath := range state.FileHashes {
		if _, exists := currentHashes[oldPath]; !exists {
			changes = append(changes, fmt.Sprintf("DELETED: %s", oldPath))
		}
	}

	return changes, currentHashes
}

func (dm *DatabaseMaintainer) updateDatabases() bool {
	cmd := exec.Command("python3", filepath.Join(workspace, "scripts", "update_docs_db.py"))
	output, err := cmd.CombinedOutput()
	if err != nil {
		dm.logger.error(fmt.Sprintf("DB-Update failed: %v, output: %s", err, string(output)))
		return false
	}
	dm.logger.info("docs.db updated")
	return true
}

func (dm *DatabaseMaintainer) updateTreeDBV2() bool {
	cmd := exec.Command("python3", filepath.Join(workspace, "scripts", "tree_indexer_v2.py"))
	output, err := cmd.CombinedOutput()
	if err != nil {
		dm.logger.error(fmt.Sprintf("Tree-DB v2 failed: %v, output: %s", err, string(output)))
		return false
	}
	dm.logger.info("tree.db v2 updated")
	return true
}

func (dm *DatabaseMaintainer) createBackup() string {
	timestamp := time.Now().Format("2006-01-02_15-04")

	for _, dbName := range []string{"docs.db", "tree.db"} {
		source := filepath.Join(dbDir, dbName)
		if _, err := os.Stat(source); err != nil {
			continue
		}

		backupName := fmt.Sprintf("%s_%s.bak", timestamp, dbName)
		backupPath := filepath.Join(backupDir, backupName)

		if err := os.MkdirAll(backupDir, 0755); err != nil {
			dm.logger.error(fmt.Sprintf("Failed to create backup directory: %v", err))
			continue
		}

		if err := copyFile(source, backupPath); err != nil {
			dm.logger.error(fmt.Sprintf("Failed to create backup %s: %v", backupName, err))
			continue
		}
		dm.logger.info(fmt.Sprintf("Backup created: %s", backupName))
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
	if err != nil {
		return err
	}

	return out.Close()
}

func (dm *DatabaseMaintainer) cleanupOldBackups() {
	cutoff := time.Now().AddDate(0, 0, -retentionDays)
	deleted := 0

	for _, dbName := range []string{"docs.db", "tree.db"} {
		pattern := filepath.Join(backupDir, fmt.Sprintf("*_%s.bak", dbName))
		matches, err := filepath.Glob(pattern)
		if err != nil {
			continue
		}

		for _, backup := range matches {
			base := filepath.Base(backup)
			parts := strings.Split(strings.TrimSuffix(base, ".bak"), "_")
			if len(parts) < 2 {
				dm.logger.warn(fmt.Sprintf("Could not parse backup date: %s", base))
				continue
			}

			dateStr := parts[0]
			timeStr := parts[1]

			backupTime, err := time.Parse("2006-01-02_15-04", dateStr+"_"+timeStr)
			if err != nil {
				dm.logger.warn(fmt.Sprintf("Could not parse backup date: %s", base))
				continue
			}

			if backupTime.Before(cutoff) {
				if err := os.Remove(backup); err != nil {
					dm.logger.error(fmt.Sprintf("Failed to delete old backup %s: %v", base, err))
					continue
				}
				deleted++
				dm.logger.info(fmt.Sprintf("Old backup deleted: %s", base))
			}
		}
	}

	if deleted == 0 {
		dm.logger.info("No old backups to delete")
	} else {
		dm.logger.info(fmt.Sprintf("%d old backups deleted (< 3 days)", deleted))
	}
}

func (dm *DatabaseMaintainer) runCycle() {
	dm.logger.info(strings.Repeat("=", 60))
	dm.logger.info("DB MAINTAINER CYCLE START")
	dm.logger.info(strings.Repeat("=", 60))

	state := dm.loadState()

	// 1. Tree command and update tree file
	dm.logger.info("Executing tree -a -L 6...")
	treeOutput := dm.runTreeCommand()
	if treeOutput != "" {
		if dm.updateTreeFile(treeOutput) {
			state.LastTreeUpdate = time.Now().Format(time.RFC3339)
		}
	}

	// 2. Update tree.db v2
	dm.logger.info("Updating tree.db v2...")
	dm.updateTreeDBV2()

	// 3. Check for changes
	dm.logger.info("Checking for documentation changes...")
	changes, currentHashes := dm.checkForChanges(state)

	if len(changes) > 0 {
		dm.logger.info(fmt.Sprintf("%d changes found:", len(changes)))
		sort.Strings(changes)
		for i := 0; i < len(changes) && i < 10; i++ {
			dm.logger.info(fmt.Sprintf("  - %s", changes[i]))
		}
		if len(changes) > 10 {
			dm.logger.info(fmt.Sprintf("  ... and %d more", len(changes)-10))
		}

		// 4. Update docs.db
		dm.logger.info("Updating docs.db...")
		if dm.updateDatabases() {
			state.LastCheck = time.Now().Format(time.RFC3339)
			state.FileHashes = currentHashes
		}
	} else {
		dm.logger.info("No documentation changes found")
	}

	// 5. Check if backup is due (hourly)
	lastBackup := state.LastBackup
	doBackup := true
	if lastBackup != "" {
		lastBackupTime, err := time.Parse(time.RFC3339, lastBackup)
		if err == nil {
			doBackup = time.Since(lastBackupTime) >= time.Hour
		}
	}

	if doBackup {
		dm.logger.info("Creating hourly backup...")
		dm.createBackup()
		state.LastBackup = time.Now().Format(time.RFC3339)

		// 6. Cleanup old backups (3 days retention)
		dm.logger.info("Cleaning up old backups (3 days retention)...")
		dm.cleanupOldBackups()
	} else {
		dm.logger.info("Backup not needed (last backup < 1h)")
	}

	dm.saveState(state)

	dm.logger.info(strings.Repeat("=", 60))
	dm.logger.info("DB MAINTAINER CYCLE END")
	dm.logger.info(strings.Repeat("=", 60))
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
