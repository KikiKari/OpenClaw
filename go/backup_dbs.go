// abstraction-provenance: {"artifact_sha256": "3e084a808aaaf573473ea2e0a0fec20808c34b0c64a2a75c1a9802a31830a54a", "source_sha256": "2650544865ea01173e95c95ab46c2656bb0aba4302c38b2eee3c272f18ba937d", "target_language": "go"}
// backup_dbs.py — portiert nach go
// Quelle: python, OpenClaw@gateway2:tmp/backup_dbs.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"fmt"
	"os"
	"path/filepath"
	"time"
	"io"
)

func main() {
	workspace := os.Getenv("OPENCLAW_WORKSPACE")
	if workspace == "" {
		workspace = "/workspace"
	}
	
	backupDir := filepath.Join(workspace, "db", "backups")
	
	// Ensure backupDir exists
	err := os.MkdirAll(backupDir, 0755)
	if err != nil {
		fmt.Printf("Error creating backup directory: %v\n", err)
		return
	}
	
	timestamp := time.Now().Format("2006-01-02_15-04")
	
	dbNames := []string{"docs.db", "tree.db"}
	
	for _, dbName := range dbNames {
		src := filepath.Join(workspace, dbName)
		
		if _, err := os.Stat(src); err == nil {
			dest := filepath.Join(backupDir, fmt.Sprintf("%s_%s.bak", timestamp, dbName))
			
			err := copyFile(src, dest)
			if err != nil {
				fmt.Printf("Error copying file %s: %v\n", src, err)
				continue
			}
			
			fmt.Printf("Backup created: %s\n", dest)
		} else {
			fmt.Printf("Source db not found: %s\n", src)
		}
	}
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
	
	_, err = io.Copy(destFile, sourceFile)
	if err != nil {
		return err
	}
	
	// Copy file metadata
	sourceInfo, err := os.Stat(src)
	if err != nil {
		return err
	}
	
	return os.Chmod(dst, sourceInfo.Mode())
}
