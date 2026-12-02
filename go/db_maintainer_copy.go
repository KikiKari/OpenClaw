// abstraction-provenance: {"artifact_sha256": "f185fd738464ffbace104f6bea424669ec3ebf7d70f911c56de0ae5686bbe4e8", "source_sha256": "0e331fcce8e53114bd811a13976aac289aa7bb7dfc0cd5e0656ade58fb6555c7", "target_language": "go"}
// db_maintainer_copy.py — portiert nach go
// Quelle: python, OpenClaw@gateway2:db_maintainer_copy.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

// Database Maintainer Sub-Agent
// Automated database maintenance with 30min checks, hourly backups (3 days retention),
// band tree command execution for important/openclaw-tree.txt

package main

import (
	"bufio"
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
	workspace     = "."
	dbDir         = "db"
	backupDir     = "backups"
	logDir        = "logs/db-maintainer"
	importantDir  = "important"
	treeCmd       = "tree"
	treeArgs      = "-a -L 6"
	treeTimeout   = 60 * time.Second
	treeIndexer   = "scripts/tree_indexer_v2.py"
	updateDocsDB  = "scripts/update_docs_db.py"
	retentionDays = 3
)

var (
	dbFiles = []string{"docs.db", "tree.db"}
)

type Logger struct {
	logFile *os.File
}

func NewLogger() (*Logger, error) {
	today := time.Now().Format("2006-01-02")
	logPath := filepath.Join(workspace, logDir, today+".log")
	err := os.MkdirAll(filepath.Join(workspace, logDir), 0755)
	if err != nil {
		return nil, fmt.Errorf("failed to create log directory: %w", err)
	}
	f, err := os.OpenFile(logPath, os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0644)
	if err != nil {
		return nil, fmt.Errorf("failed to open log file: %w", err)
	}
	return &Logger{logFile: f}, nil
}

func (l *Logger) log(level, message string) {
	timestamp := time.Now().Format("2006-01-02 15:04:05")
	line := fmt.Sprintf("[%s] [%s] %s", timestamp, level, message)
	fmt.Println(line)
	if l.logFile != nil {
		l.logFile.WriteString(line + "\n")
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

type Document struct {
	Path   string
	Hash   string
	Mtime  int64
}

type Maintainer struct {
	logger *Logger
	state  MaintainerState
}

func NewMaintainer() (*Maintainer, error) {
	logger, err := NewLogger()
	if err != nil {
		return nil, err
	}
	m := &Maintainer{logger: logger}
	if err := m.loadState(); err != nil {
		return nil, err
	}
	return m, nil
}

func (m *Maintainer) loadState() error {
	statePath := filepath.Join(workspace, dbDir, "maintainer_state.json")
	if _, err := os.Stat(statePath); os.IsNotExist(err) {
		m.state = MaintainerState{FileHashes: make(map[string]string)}
		return nil
	}
	data, err := os.ReadFile(statePath)
	if err != nil {
		return fmt.Errorf("failed to read state file: %w", err)
	}
	if err := json.Unmarshal(data, &m.state); err != nil {
		return fmt.Errorf("failed to parse state file: %w", err)
	}
	return nil
}

func (m *Maintainer) saveState() error {
	statePath := filepath.Join(workspace, dbDir, "maintainer_state.json")
	data, err := json.MarshalIndent(m.state, "", "  ")
	if err != nil {
		return fmt.Errorf("failed to marshal state: %w", err)
	}
	if err := os.WriteFile(statePath, data, 0644); err != nil {
		return fmt.Errorf("failed to write state file: %w", err)
	}
	return nil
}

func (m *Maintainer) getFileHash(path string) (string, error) {
	f, err := os.Open(path)
	if err != nil {
		return "", err
	}
	defer f.Close()

	h := md5.New()
	if _, err := io.Copy(h, f); err != nil {
		return "", err
	}
	return hex.EncodeToString(h.Sum(nil)), nil
}

func (m *Maintainer) runTreeCommand() (string, error) {
	cmd := exec.Command(treeCmd, strings.Split(treeArgs, " ")...)
	cmd.Dir = workspace
	cmd.Stdout = nil
	cmd.Stderr = nil

	output, err := cmd.CombinedOutput()
	if err != nil {
		m.logger.Error(fmt.Sprintf("tree command failed: %s", string(output)))
		return "", err
	}
	m.logger.Info("tree -a -L 6 executed successfully")
	return string(output), nil
}

func (m *Maintainer) updateTreeFile(treeOutput string) error {
	if treeOutput == "" {
		return fmt.Errorf("empty tree output")
	}

	treeFile := filepath.Join(workspace, importantDir, "openclaw-tree.txt")
	err := os.MkdirAll(filepath.Dir(treeFile), 0755)
	if err != nil {
		return fmt.Errorf("failed to create important directory: %w", err)
	}

	header := fmt.Sprintf(`# OpenClaw Workspace Tree
# Generiert: %s
# Befehl: tree -a -L 6 %s
# Diese Datei wird automatisch von db-maintainer aktualisiert

`, time.Now().Format(time.RFC3339), workspace)

	if err := os.WriteFile(treeFile, []byte(header+treeOutput), 0644); err != nil {
		return fmt.Errorf("failed to write tree file: %w", err)
	}
	m.logger.Info(fmt.Sprintf("openclaw-tree.txt updated: %s", treeFile))
	return nil
}

func (m *Maintainer) scanDocumentations() ([]Document, error) {
	var docs []Document

	err := filepath.WalkDir(workspace, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.IsDir() {
			rel, _ := filepath.Rel(workspace, path)
			if rel == "db/backups" || rel == "node_modules" {
				return filepath.SkipDir
			}
			return nil
		}
		if !strings.HasSuffix(strings.ToLower(d.Name()), ".md") {
			return nil
		}
		info, err := d.Info()
		if err != nil {
			return err
		}
		hash, err := m.getFileHash(path)
		if err != nil {
			return err
		}
		docs = append(docs, Document{
			Path:  strings.ReplaceAll(path, workspace+string(os.PathSeparator), ""),
			Hash:  hash,
			Mtime: info.ModTime().Unix(),
		})
		return nil
	})
	if err != nil {
		return nil, err
	}
	return docs, nil
}

func (m *Maintainer) checkForChanges() ([]string, map[string]string, error) {
	currentDocs, err := m.scanDocumentations()
	if err != nil {
		return nil, nil, err
	}

	changes := []string{}
	currentHashes := make(map[string]string)

	for _, doc := range currentDocs {
		currentHashes[doc.Path] = doc.Hash
		if _, ok := m.state.FileHashes[doc.Path]; !ok {
			changes = append(changes, fmt.Sprintf("NEW: %s", doc.Path))
		} else if m.state.FileHashes[doc.Path] != doc.Hash {
			changes = append(changes, fmt.Sprintf("CHANGED: %s", doc.Path))
		}
	}

	for oldPath := range m.state.FileHashes {
		if _, ok := currentHashes[oldPath]; !ok {
			changes = append(changes, fmt.Sprintf("DELETED: %s", oldPath))
		}
	}

	return changes, currentHashes, nil
}

func (m *Maintainer) runScript(scriptPath string, timeout time.Duration) error {
	cmd := exec.Command("python3", scriptPath)
	cmd.Dir = workspace
	cmd.Stdout = nil
	cmd.Stderr = nil

	done := make(chan error, 1)
	go func() {
		done <- cmd.Run()
	}()

	select {
	case err := <-done:
		if err != nil {
			return err
		}
		return nil
	case <-time.After(timeout):
		cmd.Process.Kill()
		return fmt.Errorf("script timed out after %v", timeout)
	}
}

func (m *Maintainer) updateDatabases() error {
	scriptPath := filepath.Join(workspace, updateDocsDB)
	if err := m.runScript(scriptPath, 60*time.Second); err != nil {
		m.logger.Error(fmt.Sprintf("DB-Update failed: %v", err))
		return err
	}
	m.logger.Info("docs.db updated")
	return nil
}

func (m *Maintainer) updateTreeDBV2() error {
	scriptPath := filepath.Join(workspace, treeIndexer)
	if err := m.runScript(scriptPath, 120*time.Second); err != nil {
		m.logger.Error(fmt.Sprintf("Tree-DB v2 failed: %v", err))
		return err
	}
	m.logger.Info("tree.db v2 updated")
	return nil
}

func (m *Maintainer) createBackup() error {
	timestamp := time.Now().Format("2006-01-02_15-04")
	backupDirPath := filepath.Join(workspace, dbDir, backupDir)
	if err := os.MkdirAll(backupDirPath, 0755); err != nil {
		return fmt.Errorf("failed to create backup directory: %w", err)
	}

	for _, db := range dbFiles {
		source := filepath.Join(workspace, dbDir, db)
		if _, err := os.Stat(source); os.IsNotExist(err) {
			continue
		}
		backupName := fmt.Sprintf("%s_%s.bak", timestamp, db)
		backupPath := filepath.Join(backupDirPath, backupName)
		if err := copyFile(source, backupPath); err != nil {
			return fmt.Errorf("failed to copy %s: %w", db, err)
		}
		m.logger.Info(fmt.Sprintf("Backup created: %s", backupName))
	}
	return nil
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

func (m *Maintainer) cleanupOldBackups() error {
	cutoff := time.Now().AddDate(0, 0, -retentionDays)
	deleted := 0

	backupDirPath := filepath.Join(workspace, dbDir, backupDir)
	for _, db := range dbFiles {
		matches, err := filepath.Glob(filepath.Join(backupDirPath, fmt.Sprintf("*_%s.bak", db)))
		if err != nil {
			continue
		}
		for _, backup := range matches {
			base := filepath.Base(backup)
			parts := strings.Split(strings.TrimSuffix(base, ".bak"), "_")
			if len(parts) < 2 {
				m.logger.Warn(fmt.Sprintf("Could not parse backup date: %s", base))
				continue
			}
			dateStr := parts[0]
			timeStr := parts[1]
			backupTime, err := time.Parse("2006-01-02_15-04", dateStr+"_"+timeStr)
			if err != nil {
				m.logger.Warn(fmt.Sprintf("Could not parse backup date: %s", base))
				continue
			}
			if backupTime.Before(cutoff) {
				if err := os.Remove(backup); err != nil {
					m.logger.Error(fmt.Sprintf("Failed to delete old backup %s: %v", base, err))
					continue
				}
				deleted++
				m.logger.Info(fmt.Sprintf("Old backup deleted: %s", base))
			}
		}
	}

	if deleted == 0 {
		m.logger.Info("No old backups to delete")
	} else {
		m.logger.Info(fmt.Sprintf("%d old backups deleted (< 3 days)", deleted))
	}
	return nil
}

func (m *Maintainer) runCycle() error {
	m.logger.Info(strings.Repeat("=", 60))
	m.logger.Info("DB MAINTAINER CYCLE START")
	m.logger.Info(strings.Repeat("=", 60))

	// 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
	m.logger.Info("Führe tree -a -L 6 aus...")
	treeOutput, err := m.runTreeCommand()
	if err == nil && treeOutput != "" {
		if err := m.updateTreeFile(treeOutput); err != nil {
			m.logger.Error(fmt.Sprintf("Failed to update tree file: %v", err))
		}
		m.state.LastTreeUpdate = time.Now().Format(time.RFC3339)
	}

	// 2. tree.db aktualisieren (intern v2)
	m.logger.Info("Aktualisiere tree.db v2...")
	if err := m.updateTreeDBV2(); err != nil {
		m.logger.Error(fmt.Sprintf("Tree-DB v2 update failed: %v", err))
	}

	// 3. Änderungen prüfen
	m.logger.Info("Prüfe auf Dokumentations-Änderungen...")
	changes, currentHashes, err := m.checkForChanges()
	if err != nil {
		m.logger.Error(fmt.Sprintf("Failed to check for changes: %v", err))
	}

	if len(changes) > 0 {
		m.logger.Info(fmt.Sprintf("%d Änderungen gefunden:", len(changes)))
		sort.Strings(changes)
		for i := 0; i < len(changes) && i < 10; i++ {
			m.logger.Info(fmt.Sprintf("  - %s", changes[i]))
		}
		if len(changes) > 10 {
			m.logger.Info(fmt.Sprintf("  ... und %d weitere", len(changes)-10))
		}

		// 4. docs.db aktualisieren
		m.logger.Info("Aktualisiere docs.db...")
		if err := m.updateDatabases(); err == nil {
			m.state.LastCheck = time.Now().Format(time.RFC3339)
			m.state.FileHashes = currentHashes
		}
	} else {
		m.logger.Info("Keine Dokumentations-Änderungen gefunden")
	}

	// 5. Prüfe ob Backup fällig (stündlich)
	lastBackup := m.state.LastBackup
	doBackup := true
	if lastBackup != "" {
		t, err := time.Parse(time.RFC3339, lastBackup)
		if err == nil {
			if time.Since(t) < time.Hour {
				doBackup = false
			}
		}
	}

	if doBackup {
		m.logger.Info("Erstelle stündliches Backup...")
		if err := m.createBackup(); err != nil {
			m.logger.Error(fmt.Sprintf("Backup failed: %v", err))
		}
		m.state.LastBackup = time.Now().Format(time.RFC3339)

		// 6. Alte Backups aufräumen (3 Tage Retention)
		m.logger.Info("Räume alte Backups auf (3 Tage Retention)...")
		if err := m.cleanupOldBackups(); err != nil {
			m.logger.Error(fmt.Sprintf("Cleanup failed: %v", err))
		}
	} else {
		m.logger.Info("Backup nicht nötig (letztes < 1h)")
	}

	if err := m.saveState(); err != nil {
		return fmt.Errorf("failed to save state: %w", err)
	}

	m.logger.Info(strings.Repeat("=", 60))
	m.logger.Info("DB MAINTAINER CYCLE END")
	m.logger.Info(strings.Repeat("=", 60))
	return nil
}

func main() {
	m, err := NewMaintainer()
	if err != nil {
		fmt.Fprintf(os.Stderr, "Failed to initialize maintainer: %v\n", err)
		os.Exit(1)
	}

	if err := m.runCycle(); err != nil {
		m.logger.Error(fmt.Sprintf("CRITICAL ERROR: %v", err))
		os.Exit(1)
	}
}
