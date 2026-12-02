// abstraction-provenance: {"artifact_sha256": "27d8d819ec3f6d54d0841c8dca5430e6d96d700a3578ed8147e226985ade1f9e", "source_sha256": "fbc9b14bbbce757360e6c05c67a411915546ad6a7c5efed935526475c756207b", "target_language": "go"}
// batch_state.py — portiert nach go
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_state.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"context"
	"crypto/sha256"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	_ "github.com/mattn/go-sqlite3"
	"time"
)

// Initialize creates the necessary tables if they don't exist
func Initialize(db *sql.DB) error {
	_, err := db.Exec(`CREATE TABLE IF NOT EXISTS actions_batches (
        run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, workflow_sha TEXT NOT NULL,
        artifact_id INTEGER NOT NULL, request_json TEXT NOT NULL, request_sha256 TEXT NOT NULL,
        created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL,
        PRIMARY KEY (run_id, run_attempt))`)
	if err != nil {
		return err
	}

	_, err = db.Exec(`CREATE TABLE IF NOT EXISTS actions_batch_jobs (
        run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, job_id TEXT NOT NULL,
        attempt_id TEXT NOT NULL, request_json TEXT NOT NULL, request_sha256 TEXT NOT NULL,
        status TEXT NOT NULL, result_json TEXT, updated_at INTEGER NOT NULL,
        PRIMARY KEY (run_id, run_attempt, job_id),
        UNIQUE (attempt_id))`)
	if err != nil {
		return err
	}

	_, err = db.Exec(`CREATE TABLE IF NOT EXISTS actions_batch_releases (
        run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, job_id TEXT NOT NULL,
        attempt_id TEXT NOT NULL, released_at INTEGER NOT NULL,
        PRIMARY KEY (run_id, run_attempt, job_id))`)
	return err
}

// canonical converts a value to its canonical JSON representation and SHA256 hash
func canonical(value interface{}) (string, string, error) {
	data, err := json.Marshal(value)
	if err != nil {
		return "", "", err
	}
	
	text := string(data)
	hash := sha256.Sum256([]byte(text))
	return text, fmt.Sprintf("%x", hash), nil
}

// Connect establishes a database connection
func connect() (*sql.DB, error) {
	return sql.Open("sqlite3", ":memory:") // Using memory for example, replace with actual DB path
}

// RegisterBatch records an already-validated artifact once; mismatched repeats fail
func RegisterBatch(manifest map[string]interface{}) (bool, error) {
	payload, digest, err := canonical(manifest)
	if err != nil {
		return false, err
	}
	
	now := int(time.Now().Unix())
	
	db, err := connect()
	if err != nil {
		return false, err
	}
	defer db.Close()
	
	err = Initialize(db)
	if err != nil {
		return false, err
	}
	
	tx, err := db.Begin()
	if err != nil {
		return false, err
	}
	defer tx.Rollback()
	
	_, err = tx.Exec("BEGIN IMMEDIATE")
	if err != nil {
		return false, err
	}
	
	var existingDigest string
	err = tx.QueryRow("SELECT request_sha256 FROM actions_batches WHERE run_id=? AND run_attempt=?", 
		manifest["run_id"], manifest["run_attempt"]).Scan(&existingDigest)
	
	if err == nil {
		if existingDigest != digest {
			return false, errors.New("conflicting batch for workflow attempt")
		}
		return false, nil
	} else if err != sql.ErrNoRows {
		return false, err
	}
	
	_, err = tx.Exec("INSERT INTO actions_batches VALUES (?,?,?,?,?,?,?,?)",
		manifest["run_id"], manifest["run_attempt"], manifest["workflow_sha"],
		manifest["artifact_id"], payload, digest, now, now)
	if err != nil {
		return false, err
	}
	
	return tx.Commit() == nil, nil
}

// RegisterJob persists a fully constructed job before any possible node submission
func RegisterJob(runId, runAttempt int, job map[string]interface{}) (bool, error) {
	jobId, jobIdOk := job["job_id"].(string)
	attemptId, attemptIdOk := job["attempt_id"].(string)
	
	if !jobIdOk || !attemptIdOk {
		return false, errors.New("job and attempt identity required")
	}
	
	payload, digest, err := canonical(job)
	if err != nil {
		return false, err
	}
	
	now := int(time.Now().Unix())
	
	db, err := connect()
	if err != nil {
		return false, err
	}
	defer db.Close()
	
	err = Initialize(db)
	if err != nil {
		return false, err
	}
	
	tx, err := db.Begin()
	if err != nil {
		return false, err
	}
	defer tx.Rollback()
	
	_, err = tx.Exec("BEGIN IMMEDIATE")
	if err != nil {
		return false, err
	}
	
	var batchExists int
	err = tx.QueryRow("SELECT 1 FROM actions_batches WHERE run_id=? AND run_attempt=?", 
		runId, runAttempt).Scan(&batchExists)
	
	if err == sql.ErrNoRows {
		return false, errors.New("batch not registered")
	} else if err != nil {
		return false, err
	}
	
	var existingDigest string
	err = tx.QueryRow("SELECT request_sha256 FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?",
		runId, runAttempt, jobId).Scan(&existingDigest)
	
	if err == nil {
		if existingDigest != digest {
			return false, errors.New("conflicting job identity")
		}
		return false, nil
	} else if err != sql.ErrNoRows {
		return false, err
	}
	
	_, err = tx.Exec("INSERT INTO actions_batch_jobs VALUES (?,?,?,?,?,?,?,NULL,?)",
		runId, runAttempt, jobId, attemptId, payload, digest, "pending", now)
	if err != nil {
		return false, err
	}
	
	return tx.Commit() == nil, nil
}

// RegisterExcluded persists a pre-submission terminal failure with no node cleanup due
func RegisterExcluded(runId, runAttempt int, job map[string]interface{}) error {
	excludedReason, reasonOk := job["excluded_reason"].(string)
	validReasons := map[string]bool{
		"source_contains_credentials": true,
		"source_too_large":            true,
		"source_invalid_utf8":          true,
		"source_target_ineligible":    true,
		"source_empty":                true,
	}
	
	jobId, jobIdOk := job["job_id"].(string)
	attemptId, attemptIdOk := job["attempt_id"].(string)
	
	if !reasonOk || !validReasons[excludedReason] || !jobIdOk || !attemptIdOk {
		return errors.New("invalid pre-submission exclusion")
	}
	
	payload, digest, err := canonical(job)
	if err != nil {
		return err
	}
	
	now := int(time.Now().Unix())
	
	db, err := connect()
	if err != nil {
		return err
	}
	defer db.Close()
	
	err = Initialize(db)
	if err != nil {
		return err
	}
	
	tx, err := db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	
	_, err = tx.Exec("BEGIN IMMEDIATE")
	if err != nil {
		return err
	}
	
	var batchExists int
	err = tx.QueryRow("SELECT 1 FROM actions_batches WHERE run_id=? AND run_attempt=?", 
		runId, runAttempt).Scan(&batchExists)
	
	if err == sql.ErrNoRows {
		return errors.New("batch not registered")
	} else if err != nil {
		return err
	}
	
	var existingDigest, existingStatus string
	err = tx.QueryRow("SELECT request_sha256,status FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?",
		runId, runAttempt, jobId).Scan(&existingDigest, &existingStatus)
	
	if err == nil {
		if existingDigest != digest || existingStatus != "failed" {
			return errors.New("conflicting excluded job")
		}
	} else if err != sql.ErrNoRows {
		return err
	} else {
		_, err = tx.Exec("INSERT INTO actions_batch_jobs VALUES (?,?,?,?,?,?,?,NULL,?)",
			runId, runAttempt, jobId, attemptId, payload, digest, "failed", now)
		if err != nil {
			return err
		}
	}
	
	_, err = tx.Exec("INSERT OR IGNORE INTO actions_batch_releases VALUES (?,?,?,?,?)",
		runId, runAttempt, jobId, attemptId, now)
	return err
}

// ClaimJob atomically marks a pending job submitted before contacting the node
func ClaimJob(runId, runAttempt int, jobId string) (map[string]interface{}, error) {
	db, err := connect()
	if err != nil {
		return nil, err
	}
	defer db.Close()
	
	err = Initialize(db)
	if err != nil {
		return nil, err
	}
	
	tx, err := db.Begin()
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	
	_, err = tx.Exec("BEGIN IMMEDIATE")
	if err != nil {
		return nil, err
	}
	
	result, err := tx.Exec("UPDATE actions_batch_jobs SET status='submitted', updated_at=? "+
		"WHERE run_id=? AND run_attempt=? AND job_id=? AND status='pending'",
		int(time.Now().Unix()), runId, runAttempt, jobId)
	if err != nil {
		return nil, err
	}
	
	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return nil, err
	}
	
	if rowsAffected == 0 {
		return nil, nil
	}
	
	var requestJson string
	err = tx.QueryRow("SELECT request_json FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?",
		runId, runAttempt, jobId).Scan(&requestJson)
	if err != nil {
		return nil, err
	}
	
	var job map[string]interface{}
	err = json.Unmarshal([]byte(requestJson), &job)
	if err != nil {
		return nil, err
	}
	
	return job, tx.Commit()
}

// GetJob retrieves job information
func GetJob(runId, runAttempt int, jobId string) (map[string]interface{}, error) {
	db, err := connect()
	if err != nil {
		return nil, err
	}
	defer db.Close()
	
	err = Initialize(db)
	if err != nil {
		return nil, err
	}
	
	var status, requestJson, resultJson string
	var released bool
	
	row := db.QueryRow("SELECT status,request_json,result_json, "+
		"EXISTS (SELECT 1 FROM actions_batch_releases r WHERE r.run_id=j.run_id "+
		"AND r.run_attempt=j.run_attempt AND r.job_id=j.job_id AND r.attempt_id=j.attempt_id) "+
		"FROM actions_batch_jobs j "+
		"WHERE run_id=? AND run_attempt=? AND job_id=?",
		runId, runAttempt, jobId)
	
	err = row.Scan(&status, &requestJson, &resultJson, &released)
	if err == sql.ErrNoRows {
		return nil, nil
	} else if err != nil {
		return nil, err
	}
	
	var job map[string]interface{}
	err = json.Unmarshal([]byte(requestJson), &job)
	if err != nil {
		return nil, err
	}
	
	result := map[string]interface{}{
		"status":  status,
		"job":     job,
		"released": released,
	}
	
	if resultJson != "" {
		var resultData map[string]interface{}
		err = json.Unmarshal([]byte(resultJson), &resultData)
		if err != nil {
			return nil, err
		}
		result["result"] = resultData
	} else {
		result["result"] = nil
	}
	
	return result, nil
}

// RecordRelease records node cleanup only for the persisted terminal attempt
func RecordRelease(runId, runAttempt int, jobId, attemptId string) error {
	db, err := connect()
	if err != nil {
		return err
	}
	defer db.Close()
	
	err = Initialize(db)
	if err != nil {
		return err
	}
	
	tx, err := db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	
	_, err = tx.Exec("BEGIN IMMEDIATE")
	if err != nil {
		return err
	}
	
	var status, existingAttemptId string
	err = tx.QueryRow("SELECT status,attempt_id FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?",
		runId, runAttempt, jobId).Scan(&status, &existingAttemptId)
	
	if err != nil {
		return errors.New("release does not match terminal attempt")
	}
	
	if (status != "completed" && status != "failed") || existingAttemptId != attemptId {
		return errors.New("release does not match terminal attempt")
	}
	
	_, err = tx.Exec("INSERT OR IGNORE INTO actions_batch_releases VALUES (?,?,?,?,?)",
		runId, runAttempt, jobId, attemptId, int(time.Now().Unix()))
	return err
}

// RecordOutcome binds a terminal result to the original attempt, never a replacement
func RecordOutcome(runId, runAttempt int, jobId, attemptId, status string, result map[string]interface{}) (bool, error) {
	if status != "completed" && status != "failed" && status != "unknown" {
		return false, errors.New("invalid terminal status")
	}
	
	if status == "completed" && result == nil {
		return false, errors.New("completed attempt requires a result")
	}
	
	if status != "completed" && result != nil {
		return false, errors.New("only completed attempts have results")
	}
	
	var serialized string
	if result != nil {
		var err error
		serialized, _, err = canonical(result)
		if err != nil {
			return false, err
		}
	}
	
	db, err := connect()
	if err != nil {
		return false, err
	}
	defer db.Close()
	
	err = Initialize(db)
	if err != nil {
		return false, err
	}
	
	tx, err := db.Begin()
	if err != nil {
		return false, err
	}
	defer tx.Rollback()
	
	_, err = tx.Exec("BEGIN IMMEDIATE")
	if err != nil {
		return false, err
	}
	
	var existingStatus, existingResultJson, requestJson string
	err = tx.QueryRow("SELECT status,result_json,request_json FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=? AND attempt_id=?",
		runId, runAttempt, jobId, attemptId).Scan(&existingStatus, &existingResultJson, &requestJson)
	
	if err == sql.ErrNoRows {
		return false, errors.New("unknown attempt")
	} else if err != nil {
		return false, err
	}
	
	if existingStatus == status && existingResultJson == serialized {
		return false, nil
	}
	
	if existingStatus != "submitted" && existingStatus != "unknown" && !(existingStatus == "unknown" && status == "unknown") {
		return false, errors.New("invalid attempt transition")
	}
	
	if status == "completed" {
		var original map[string]interface{}
		err = json.Unmarshal([]byte(requestJson), &original)
		if err != nil {
			return false, err
		}
		
		if result["status"] != "ok" || 
		   (result["code"].(string) == "" || len(result["code"].(string)) == 0) ||
		   result["job_id"] != original["job_id"] ||
		   result["selected_node"] != original["selected_node"] ||
		   result["target_language"] != original["target_language"] {
			return false, errors.New("result does not match submitted job")
		}
	}
	
	_, err = tx.Exec("UPDATE actions_batch_jobs SET status=?,result_json=?,updated_at=? "+
		"WHERE run_id=? AND run_attempt=? AND job_id=? AND attempt_id=?",
		status, serialized, int(time.Now().Unix()), runId, runAttempt, jobId, attemptId)
	if err != nil {
		return false, err
	}
	
	return tx.Commit() == nil, nil
}

// ReassignPending moves only an unclaimed job; attempted or changed work is untouched
func ReassignPending(runId, runAttempt int, jobId, node, deviceId string) (map[string]interface{}, error) {
	if node == "" || deviceId == "" {
		return nil, errors.New("invalid node identity")
	}
	
	db, err := connect()
	if err != nil {
		return nil, err
	}
	defer db.Close()
	
	err = Initialize(db)
	if err != nil {
		return nil, err
	}
	
	tx, err := db.Begin()
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	
	_, err = tx.Exec("BEGIN IMMEDIATE")
	if err != nil {
		return nil, err
	}
	
	var status, requestJson, requestSha256 string
	err = tx.QueryRow("SELECT status,request_json,request_sha256 FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?",
		runId, runAttempt, jobId).Scan(&status, &requestJson, &requestSha256)
	
	if err != nil || status != "pending" {
		return nil, nil
	}
	
	var job map[string]interface{}
	err = json.Unmarshal([]byte(requestJson), &job)
	if err != nil {
		return nil, err
	}
	
	_, digest, err := canonical(job)
	if err != nil {
		return nil, err
	}
	
	if digest != requestSha256 {
		return nil, errors.New("persisted job integrity mismatch")
	}
	
	job["selected_node"] = node
	job["selected_device_id"] = deviceId
	
	payload, newDigest, err := canonical(job)
	if err != nil {
		return nil, err
	}
	
	result, err := tx.Exec("UPDATE actions_batch_jobs SET request_json=?,request_sha256=?,updated_at=? "+
		"WHERE run_id=? AND run_attempt=? AND job_id=? AND status=? AND request_sha256=?",
		payload, newDigest, int(time.Now().Unix()), runId, runAttempt, jobId, "pending", requestSha256)
	if err != nil {
		return nil, err
	}
	
	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return nil, err
	}
	
	if rowsAffected != 1 {
		return nil, nil
	}
	
	return job, tx.Commit()
}

func main() {
	// This would be used as a library, so main is empty
}
