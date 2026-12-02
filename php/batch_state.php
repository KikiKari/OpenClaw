<?php
// abstraction-provenance: {"artifact_sha256": "33e50f0e81019dcec678ecbd3c70c2386be711be39773790486a7a443c687814", "source_sha256": "fbc9b14bbbce757360e6c05c67a411915546ad6a7c5efed935526475c756207b", "target_language": "php"}
// batch_state.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_state.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
/**
 * Durable gateway-side batch and per-attempt records for Actions requests.
 *
 * This module does not submit jobs or publish their results. A submitted attempt
 * is never automatically claimed for execution again after process interruption.
 */

class BatchState {
    private static function connect() {
        $dbPath = getenv('OBSERVATION_DB_PATH') ?: '/tmp/observation.db';
        $db = new SQLite3($dbPath);
        $db->busyTimeout(5000);
        return $db;
    }

    private static function initialize($db) {
        $db->exec("CREATE TABLE IF NOT EXISTS actions_batches (
            run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, workflow_sha TEXT NOT NULL,
            artifact_id INTEGER NOT NULL, request_json TEXT NOT NULL, request_sha256 TEXT NOT NULL,
            created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL,
            PRIMARY KEY (run_id, run_attempt))");
        $db->exec("CREATE TABLE IF NOT EXISTS actions_batch_jobs (
            run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, job_id TEXT NOT NULL,
            attempt_id TEXT NOT NULL, request_json TEXT NOT NULL, request_sha256 TEXT NOT NULL,
            status TEXT NOT NULL, result_json TEXT, updated_at INTEGER NOT NULL,
            PRIMARY KEY (run_id, run_attempt, job_id),
            UNIQUE (attempt_id))");
        $db->exec("CREATE TABLE IF NOT EXISTS actions_batch_releases (
            run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, job_id TEXT NOT NULL,
            attempt_id TEXT NOT NULL, released_at INTEGER NOT NULL,
            PRIMARY KEY (run_id, run_attempt, job_id))");
    }

    private static function canonical($value) {
        $text = json_encode($value, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_NUMERIC_CHECK);
        $digest = hash('sha256', $text);
        return [$text, $digest];
    }

    public static function register_batch($manifest) {
        list($payload, $digest) = self::canonical($manifest);
        $now = time();
        
        $db = self::connect();
        try {
            self::initialize($db);
            $db->exec("BEGIN IMMEDIATE");
            
            $stmt = $db->prepare("SELECT request_sha256 FROM actions_batches WHERE run_id=? AND run_attempt=?");
            $stmt->bindValue(1, $manifest["run_id"], SQLITE3_INTEGER);
            $stmt->bindValue(2, $manifest["run_attempt"], SQLITE3_INTEGER);
            $result = $stmt->execute();
            $row = $result->fetchArray(SQLITE3_ASSOC);
            
            if ($row) {
                if ($row["request_sha256"] !== $digest) {
                    throw new Exception("conflicting batch for workflow attempt");
                }
                return false;
            }
            
            $stmt = $db->prepare("INSERT INTO actions_batches VALUES (?,?,?,?,?,?,?,?)");
            $stmt->bindValue(1, $manifest["run_id"], SQLITE3_INTEGER);
            $stmt->bindValue(2, $manifest["run_attempt"], SQLITE3_INTEGER);
            $stmt->bindValue(3, $manifest["workflow_sha"], SQLITE3_TEXT);
            $stmt->bindValue(4, $manifest["artifact_id"], SQLITE3_INTEGER);
            $stmt->bindValue(5, $payload, SQLITE3_TEXT);
            $stmt->bindValue(6, $digest, SQLITE3_TEXT);
            $stmt->bindValue(7, $now, SQLITE3_INTEGER);
            $stmt->bindValue(8, $now, SQLITE3_INTEGER);
            $stmt->execute();
            
            $db->exec("COMMIT");
            return true;
        } catch (Exception $e) {
            $db->exec("ROLLBACK");
            throw $e;
        } finally {
            $db->close();
        }
    }

    public static function register_job($run_id, $run_attempt, $job) {
        if (!is_array($job) || !isset($job["job_id"]) || !is_string($job["job_id"]) || 
            !isset($job["attempt_id"]) || !is_string($job["attempt_id"])) {
            throw new Exception("job and attempt identity required");
        }
        
        list($payload, $digest) = self::canonical($job);
        $now = time();
        
        $db = self::connect();
        try {
            self::initialize($db);
            $db->exec("BEGIN IMMEDIATE");
            
            $stmt = $db->prepare("SELECT 1 FROM actions_batches WHERE run_id=? AND run_attempt=?");
            $stmt->bindValue(1, $run_id, SQLITE3_INTEGER);
            $stmt->bindValue(2, $run_attempt, SQLITE3_INTEGER);
            $result = $stmt->execute();
            $row = $result->fetchArray(SQLITE3_NUM);
            
            if (!$row) {
                throw new Exception("batch not registered");
            }
            
            $stmt = $db->prepare("SELECT request_sha256 FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?");
            $stmt->bindValue(1, $run_id, SQLITE3_INTEGER);
            $stmt->bindValue(2, $run_attempt, SQLITE3_INTEGER);
            $stmt->bindValue(3, $job["job_id"], SQLITE3_TEXT);
            $result = $stmt->execute();
            $row = $result->fetchArray(SQLITE3_ASSOC);
            
            if ($row) {
                if ($row["request_sha256"] !== $digest) {
                    throw new Exception("conflicting job identity");
                }
                return false;
            }
            
            $stmt = $db->prepare("INSERT INTO actions_batch_jobs VALUES (?,?,?,?,?,?,?,NULL,?)");
            $stmt->bindValue(1, $run_id, SQLITE3_INTEGER);
            $stmt->bindValue(2, $run_attempt, SQLITE3_INTEGER);
            $stmt->bindValue(3, $job["job_id"], SQLITE3_TEXT);
            $stmt->bindValue(4, $job["attempt_id"], SQLITE3_TEXT);
            $stmt->bindValue(5, $payload, SQLITE3_TEXT);
            $stmt->bindValue(6, $digest, SQLITE3_TEXT);
            $stmt->bindValue(7, "pending", SQLITE3_TEXT);
            $stmt->bindValue(8, $now, SQLITE3_INTEGER);
            $stmt->execute();
            
            $db->exec("COMMIT");
            return true;
        } catch (Exception $e) {
            $db->exec("ROLLBACK");
            throw $e;
        } finally {
            $db->close();
        }
    }

    public static function register_excluded($run_id, $run_attempt, $job) {
        $validReasons = ["source_contains_credentials", "source_too_large", "source_invalid_utf8", "source_target_ineligible", "source_empty"];
        if (!isset($job["excluded_reason"]) || !in_array($job["excluded_reason"], $validReasons) ||
            !isset($job["job_id"]) || !is_string($job["job_id"]) ||
            !isset($job["attempt_id"]) || !is_string($job["attempt_id"])) {
            throw new Exception("invalid pre-submission exclusion");
        }
        
        list($payload, $digest) = self::canonical($job);
        $now = time();
        
        $db = self::connect();
        try {
            self::initialize($db);
            $db->exec("BEGIN IMMEDIATE");
            
            $stmt = $db->prepare("SELECT 1 FROM actions_batches WHERE run_id=? AND run_attempt=?");
            $stmt->bindValue(1, $run_id, SQLITE3_INTEGER);
            $stmt->bindValue(2, $run_attempt, SQLITE3_INTEGER);
            $result = $stmt->execute();
            $row = $result->fetchArray(SQLITE3_NUM);
            
            if (!$row) {
                throw new Exception("batch not registered");
            }
            
            $stmt = $db->prepare("SELECT request_sha256,status FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?");
            $stmt->bindValue(1, $run_id, SQLITE3_INTEGER);
            $stmt->bindValue(2, $run_attempt, SQLITE3_INTEGER);
            $stmt->bindValue(3, $job["job_id"], SQLITE3_TEXT);
            $result = $stmt->execute();
            $existing = $result->fetchArray(SQLITE3_NUM);
            
            if ($existing) {
                if ($existing[0] !== $digest || $existing[1] !== "failed") {
                    throw new Exception("conflicting excluded job");
                }
            } else {
                $stmt = $db->prepare("INSERT INTO actions_batch_jobs VALUES (?,?,?,?,?,?,?,NULL,?)");
                $stmt->bindValue(1, $run_id, SQLITE3_INTEGER);
                $stmt->bindValue(2, $run_attempt, SQLITE3_INTEGER);
                $stmt->bindValue(3, $job["job_id"], SQLITE3_TEXT);
                $stmt->bindValue(4, $job["attempt_id"], SQLITE3_TEXT);
                $stmt->bindValue(5, $payload, SQLITE3_TEXT);
                $stmt->bindValue(6, $digest, SQLITE3_TEXT);
                $stmt->bindValue(7, "failed", SQLITE3_TEXT);
                $stmt->bindValue(8, $now, SQLITE3_INTEGER);
                $stmt->execute();
            }
            
            $stmt = $db->prepare("INSERT OR IGNORE INTO actions_batch_releases VALUES (?,?,?,?,?)");
            $stmt->bindValue(1, $run_id, SQLITE3_INTEGER);
            $stmt->bindValue(2, $run_attempt, SQLITE3_INTEGER);
            $stmt->bindValue(3, $job["job_id"], SQLITE3_TEXT);
            $stmt->bindValue(4, $job["attempt_id"], SQLITE3_TEXT);
            $stmt->bindValue(5, $now, SQLITE3_INTEGER);
            $stmt->execute();
            
            $db->exec("COMMIT");
        } catch (Exception $e) {
            $db->exec("ROLLBACK");
            throw $e;
        } finally {
            $db->close();
        }
    }

    public static function claim_job($run_id, $run_attempt, $job_id) {
        $db = self::connect();
        try {
            self::initialize($db);
            $db->exec("BEGIN IMMEDIATE");
            
            $stmt = $db->prepare("UPDATE actions_batch_jobs SET status='submitted', updated_at=? WHERE run_id=? AND run_attempt=? AND job_id=? AND status='pending'");
            $stmt->bindValue(1, time(), SQLITE3_INTEGER);
            $stmt->bindValue(2, $run_id, SQLITE3_INTEGER);
            $stmt->bindValue(3, $run_attempt, SQLITE3_INTEGER);
            $stmt->bindValue(4, $job_id, SQLITE3_TEXT);
            $result = $stmt->execute();
            $changed = $db->changes();
            
            if (!$changed) {
                return null;
            }
            
            $stmt = $db->prepare("SELECT request_json FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?");
            $stmt->bindValue(1, $run_id, SQLITE3_INTEGER);
            $stmt->bindValue(2, $run_attempt, SQLITE3_INTEGER);
            $stmt->bindValue(3, $job_id, SQLITE3_TEXT);
            $result = $stmt->execute();
            $row = $result->fetchArray(SQLITE3_NUM);
            
            $db->exec("COMMIT");
            return json_decode($row[0], true);
        } catch (Exception $e) {
            $db->exec("ROLLBACK");
            throw $e;
        } finally {
            $db->close();
        }
    }

    public static function get_job($run_id, $run_attempt, $job_id) {
        $db = self::connect();
        try {
            self::initialize($db);
            
            $stmt = $db->prepare("SELECT status,request_json,result_json, EXISTS (SELECT 1 FROM actions_batch_releases r WHERE r.run_id=j.run_id AND r.run_attempt=j.run_attempt AND r.job_id=j.job_id AND r.attempt_id=j.attempt_id) FROM actions_batch_jobs j WHERE run_id=? AND run_attempt=? AND job_id=?");
            $stmt->bindValue(1, $run_id, SQLITE3_INTEGER);
            $stmt->bindValue(2, $run_attempt, SQLITE3_INTEGER);
            $stmt->bindValue(3, $job_id, SQLITE3_TEXT);
            $result = $stmt->execute();
            $row = $result->fetchArray(SQLITE3_NUM);
            
            if (!$row) {
                return null;
            }
            
            return [
                "status" => $row[0],
                "job" => json_decode($row[1], true),
                "result" => $row[2] ? json_decode($row[2], true) : null,
                "released" => (bool)$row[3]
            ];
        } finally {
            $db->close();
        }
    }

    public static function record_release($run_id, $run_attempt, $job_id, $attempt_id) {
        $db = self::connect();
        try {
            self::initialize($db);
            $db->exec("BEGIN IMMEDIATE");
            
            $stmt = $db->prepare("SELECT status,attempt_id FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?");
            $stmt->bindValue(1, $run_id, SQLITE3_INTEGER);
            $stmt->bindValue(2, $run_attempt, SQLITE3_INTEGER);
            $stmt->bindValue(3, $job_id, SQLITE3_TEXT);
            $result = $stmt->execute();
            $row = $result->fetchArray(SQLITE3_NUM);
            
            if (!$row || !in_array($row[0], ["completed", "failed"]) || $row[1] !== $attempt_id) {
                throw new Exception("release does not match terminal attempt");
            }
            
            $stmt = $db->prepare("INSERT OR IGNORE INTO actions_batch_releases VALUES (?,?,?,?,?)");
            $stmt->bindValue(1, $run_id, SQLITE3_INTEGER);
            $stmt->bindValue(2, $run_attempt, SQLITE3_INTEGER);
            $stmt->bindValue(3, $job_id, SQLITE3_TEXT);
            $stmt->bindValue(4, $attempt_id, SQLITE3_TEXT);
            $stmt->bindValue(5, time(), SQLITE3_INTEGER);
            $stmt->execute();
            
            $db->exec("COMMIT");
        } catch (Exception $e) {
            $db->exec("ROLLBACK");
            throw $e;
        } finally {
            $db->close();
        }
    }

    public static function record_outcome($run_id, $run_attempt, $job_id, $attempt_id, $status, $result = null) {
        $validStatuses = ["completed", "failed", "unknown"];
        if (!in_array($status, $validStatuses)) {
            throw new Exception("invalid terminal status");
        }
        
        if ($status === "completed" && (!is_array($result))) {
            throw new Exception("completed attempt requires a result");
        }
        
        if ($status !== "completed" && $result !== null) {
            throw new Exception("only completed attempts have results");
        }
        
        list($serialized, ) = $result !== null ? self::canonical($result) : [null, null];
        $now = time();
        
        $db = self::connect();
        try {
            self::initialize($db);
            $db->exec("BEGIN IMMEDIATE");
            
            $stmt = $db->prepare("SELECT status,result_json,request_json FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=? AND attempt_id=?");
            $stmt->bindValue(1, $run_id, SQLITE3_INTEGER);
            $stmt->bindValue(2, $run_attempt, SQLITE3_INTEGER);
            $stmt->bindValue(3, $job_id, SQLITE3_TEXT);
            $stmt->bindValue(4, $attempt_id, SQLITE3_TEXT);
            $resultStmt = $stmt->execute();
            $row = $resultStmt->fetchArray(SQLITE3_NUM);
            
            if (!$row) {
                throw new Exception("unknown attempt");
            }
            
            if ($row[0] === $status && $row[1] === $serialized) {
                return false;
            }
            
            if (!in_array($row[0], ["submitted", "unknown"]) || ($row[0] === "unknown" && $status === "unknown")) {
                throw new Exception("invalid attempt transition");
            }
            
            if ($status === "completed") {
                $original = json_decode($row[2], true);
                if (!isset($result["status"]) || $result["status"] !== "ok" || 
                    !isset($result["code"]) || !is_string($result["code"]) || 
                    !trim($result["code"]) || 
                    (isset($result["job_id"]) && $result["job_id"] !== $original["job_id"]) ||
                    (isset($result["selected_node"]) && $result["selected_node"] !== $original["selected_node"]) ||
                    (isset($result["target_language"]) && $result["target_language"] !== $original["target_language"])) {
                    throw new Exception("result does not match submitted job");
                }
            }
            
            $stmt = $db->prepare("UPDATE actions_batch_jobs SET status=?,result_json=?,updated_at=? WHERE run_id=? AND run_attempt=? AND job_id=? AND attempt_id=?");
            $stmt->bindValue(1, $status, SQLITE3_TEXT);
            $stmt->bindValue(2, $serialized, SQLITE3_TEXT);
            $stmt->bindValue(3, $now, SQLITE3_INTEGER);
            $stmt->bindValue(4, $run_id, SQLITE3_INTEGER);
            $stmt->bindValue(5, $run_attempt, SQLITE3_INTEGER);
            $stmt->bindValue(6, $job_id, SQLITE3_TEXT);
            $stmt->bindValue(7, $attempt_id, SQLITE3_TEXT);
            $stmt->execute();
            
            $db->exec("COMMIT");
            return true;
        } catch (Exception $e) {
            $db->exec("ROLLBACK");
            throw $e;
        } finally {
            $db->close();
        }
    }

    public static function reassign_pending($run_id, $run_attempt, $job_id, $node, $device_id) {
        if (!is_string($node) || !$node || !is_string($device_id) || !$device_id) {
            throw new Exception('invalid node identity');
        }
        
        $db = self::connect();
        try {
            self::initialize($db);
            $db->exec('BEGIN IMMEDIATE');
            
            $stmt = $db->prepare('SELECT status,request_json,request_sha256 FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?');
            $stmt->bindValue(1, $run_id, SQLITE3_INTEGER);
            $stmt->bindValue(2, $run_attempt, SQLITE3_INTEGER);
            $stmt->bindValue(3, $job_id, SQLITE3_TEXT);
            $result = $stmt->execute();
            $row = $result->fetchArray(SQLITE3_NUM);
            
            if (!$row || $row[0] !== 'pending') {
                return null;
            }
            
            $job = json_decode($row[1], true);
            list(, $digest) = self::canonical($job);
            
            if ($digest !== $row[2]) {
                throw new Exception('persisted job integrity mismatch');
            }
            
            $job['selected_node'] = $node;
            $job['selected_device_id'] = $device_id;
            list($payload, $newDigest) = self::canonical($job);
            
            $stmt = $db->prepare('UPDATE actions_batch_jobs SET request_json=?,request_sha256=?,updated_at=? WHERE run_id=? AND run_attempt=? AND job_id=? AND status=? AND request_sha256=?');
            $stmt->bindValue(1, $payload, SQLITE3_TEXT);
            $stmt->bindValue(2, $newDigest, SQLITE3_TEXT);
            $stmt->bindValue(3, time(), SQLITE3_INTEGER);
            $stmt->bindValue(4, $run_id, SQLITE3_INTEGER);
            $stmt->bindValue(5, $run_attempt, SQLITE3_INTEGER);
            $stmt->bindValue(6, $job_id, SQLITE3_TEXT);
            $stmt->bindValue(7, 'pending', SQLITE3_TEXT);
            $stmt->bindValue(8, $row[2], SQLITE3_TEXT);
            $stmt->execute();
            $changed = $db->changes();
            
            $db->exec("COMMIT");
            return $changed === 1 ? $job : null;
        } catch (Exception $e) {
            $db->exec("ROLLBACK");
            throw $e;
        } finally {
            $db->close();
        }
    }
}
