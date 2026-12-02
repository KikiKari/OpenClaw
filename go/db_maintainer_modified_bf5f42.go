// abstraction-provenance: {"artifact_sha256": "98bece85581c1505a9ddd57911a7a9f6372ce89fd68e72e4ad306ac8de82dd90", "source_sha256": "bf5f42b163736e39ac6cc25962a1fa20d11c1e128ce31df62325be06a905b8bb", "target_language": "go"}
// db_maintainer_modified.py — portiert nach go
// Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_modified.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"bytes"
	"context"
	"crypto/md5"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"time"
)

// Aktualisierter Workspace-Pfad für die aktuelle Sandbox-Umgebung
var (
	WORKSPACE     = "/workspace"
	DB_DIR        = filepath.Join(WORKSPACE, "db")
	BACKUP_DIR    = filepath.Join(DB_DIR, "backups")
	LOG_DIR       = filepath.Join(WORKSPACE, "logs", "db-maintainer")
	IMPORTANT_DIR = filepath.Join(WORKSPACE, "important")
)

func init() {
	// Verzeichnisse erstellen
	os.MkdirAll(BACKUP_DIR, 0o755)
	os.MkdirAll(LOG_DIR, 0o755)
}

// Logger ist ein einfacher Logger mit Datei-Ausgabe
type Logger struct {
	logFile string
}

func NewLogger() *Logger {
	today := time.Now().Format("2006-01-02")
	return &Logger{logFile: filepath.Join(LOG_DIR, today+".log")}
}

func (l *Logger) Log(level, message string) {
	timestamp := time.Now().Format("2006-01-02 15:04:05")
	line := fmt.Sprintf("[%s] [%s] %s", timestamp, level, message)
	fmt.Println(line)

	f, err := os.OpenFile(l.logFile, os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0o644)
	if err != nil {
		return
	}
	defer f.Close()
	f.WriteString(line + "\n")
}

func (l *Logger) Info(msg string)  { l.Log("INFO", msg) }
func (l *Logger) Warn(msg string)  { l.Log("WARN", msg) }
func (l *Logger) Error(msg string) { l.Log("ERROR", msg) }

// State entspricht dem JSON-Zustand des Maintainers
type State struct {
	LastCheck      *string           `json:"last_check"`
	LastBackup     *string           `json:"last_backup"`
	LastTreeUpdate *string           `json:"last_tree_update"`
	FileHashes     map[string]string `json:"file_hashes"`
}

type DatabaseMaintainer struct {
	logger        *Logger
	stateFile     string
	retentionDays int
}

func NewDatabaseMaintainer() *DatabaseMaintainer {
	return &DatabaseMaintainer{
		logger:        NewLogger(),
		stateFile:     filepath.Join(DB_DIR, "maintainer_state.json"),
		retentionDays: 3, // 3 Tage Backup-Aufbewahrung
	}
}

// LoadState lädt letzten Check-Zustand
func (m *DatabaseMaintainer) LoadState() *State {
	empty := func() *State {
		return &State{FileHashes: map[string]string{}}
	}

	data, err := os.ReadFile(m.stateFile)
	if err != nil {
		return empty()
	}

	state := empty()
	if err := json.Unmarshal(data, state); err != nil {
		return empty()
	}
	if state.FileHashes == nil {
		state.FileHashes = map[string]string{}
	}
	return state
}

// SaveState speichert aktuellen Zustand
func (m *DatabaseMaintainer) SaveState(state *State) error {
	data, err := json.MarshalIndent(state, "", "  ")
	if err != nil {
		return err
	}
	return os.WriteFile(m.stateFile, data, 0o644)
}

// GetFileHash berechnet MD5-Hash einer Datei
func (m *DatabaseMaintainer) GetFileHash(path string) string {
	data, err := os.ReadFile(path)
	if err != nil {
		return ""
	}
	sum := md5.Sum(data)
	return hex.EncodeToString(sum[:])
}

// RunTreeCommand führt tree -a -L 8 auf workspace aus und gibt Ergebnis zurück
func (m *DatabaseMaintainer) RunTreeCommand() (string, bool) {
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()

	cmd := exec.CommandContext(ctx, "tree", "-a", "-L", "8", WORKSPACE)
	var stdout, stderr bytes.Buffer
	cmd.Stdout = &stdout
	cmd.Stderr = &stderr

	if err := cmd.Run(); err == nil {
		m.logger.Info("tree -a -L 8 erfolgreich ausgeführt")
		return stdout.String(), true
	}

	m.logger.Error(fmt.Sprintf("tree command fehlgeschlagen: %s", stderr.String()))
	return "", false
}

func main() {
	maintainer := NewDatabaseMaintainer()
	state := maintainer.LoadState()

	if _, ok := maintainer.RunTreeCommand(); ok {
		now := time.Now().Format("2006-01-02 15:04:05")
		state.LastTreeUpdate = &now
	}

	if err := maintainer.SaveState(state); err != nil {
		maintainer.logger.Error(fmt.Sprintf("Zustand konnte nicht gespeichert werden: %v", err))
	}
}
