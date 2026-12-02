// abstraction-provenance: {"artifact_sha256": "94ab3ecff8fb0363868309a89729ee8ceba15dd84c62fa0913d3cc300be5b49c", "source_sha256": "adf9a4091a19615b849b1c683d30174e607981f4fc0b5a5274e9dafd064e4643", "target_language": "go"}
// actions_batch_wakeup.py — portiert nach go
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_batch_wakeup.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"context"
	"database/sql"
	"fmt"
	"log"
	"os"
	"os/exec"
	"time"

	_ "github.com/mattn/go-sqlite3"
	"github.com/google/go-github/v57/github"
)

var logger *log.Logger

func init() {
	logger = log.New(os.Stdout, "actions-batch-wakeup ", log.LstdFlags)
}

func connect() (*sql.DB, error) {
	db, err := sql.Open("sqlite3", "./observation_queue.db")
	return db, err
}

func initializeOutbox(db *sql.DB) error {
	_, err := db.Exec(`CREATE TABLE IF NOT EXISTS actions_result_outbox (
		run_id INTEGER,
		run_attempt INTEGER,
		status_confirmed INTEGER DEFAULT 0,
		PRIMARY KEY (run_id, run_attempt)
	)`)
	return err
}

func pending(requests []map[string]interface{}) ([]map[string]interface{}, error) {
	db, err := connect()
	if err != nil {
		return nil, err
	}
	defer db.Close()

	err = initializeOutbox(db)
	if err != nil {
		return nil, err
	}

	var pendingRequests []map[string]interface{}
	for _, request := range requests {
		var exists int
		err := db.QueryRow(
			"SELECT 1 FROM actions_result_outbox WHERE run_id=? AND run_attempt=? AND status_confirmed=1",
			request["run_id"], request["run_attempt"]).Scan(&exists)
		
		if err != nil && err != sql.ErrNoRows {
			return nil, err
		}
		
		if err == sql.ErrNoRows {
			pendingRequests = append(pendingRequests, request)
		}
	}
	
	return pendingRequests, nil
}

func discover(token string) ([]map[string]interface{}, error) {
	client := github.NewClient(nil).WithAuthToken(token)
	
	ctx := context.Background()
	runs, _, err := client.Actions.ListWorkflowRuns(ctx, "owner", "repo", nil)
	if err != nil {
		return nil, err
	}
	
	var requests []map[string]interface{}
	for _, run := range runs.WorkflowRuns {
		request := map[string]interface{}{
			"run_id":      run.GetID(),
			"run_attempt": run.GetRunAttempt(),
		}
		requests = append(requests, request)
	}
	
	return requests, nil
}

func wake(token string) (string, error) {
	requests, err := discover(token)
	if err != nil {
		return "", err
	}
	
	pendingRequests, err := pending(requests)
	if err != nil {
		return "", err
	}
	
	if len(pendingRequests) == 0 {
		return "not_needed", nil
	}
	
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	
	cmd := exec.CommandContext(ctx, "systemctl", "--user", "start", "--no-block", "openclaw-actions-batch-observer.service")
	
	output, err := cmd.CombinedOutput()
	if err != nil {
		logger.Printf("observer wakeup failed: %v, output: %s", err, string(output))
		return "", fmt.Errorf("observer_wakeup_failed")
	}
	
	return "requested", nil
}

func main() {
	if len(os.Args) < 2 {
		log.Fatal("token argument required")
	}
	
	token := os.Args[1]
	result, err := wake(token)
	if err != nil {
		log.Fatal(err)
	}
	
	fmt.Println(result)
}
