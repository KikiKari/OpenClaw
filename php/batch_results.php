<?php
// abstraction-provenance: {"artifact_sha256": "cec2c36f4e49ca970f891211352a9f07338522c5590cdd6bd8a95a9bbbe468cc", "source_sha256": "f33feebe4dabe04351b324235b781146d07d5be8d440981249c7bee83dc6d768", "target_language": "php"}
// batch_results.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_results.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
/**
 * Versioned, run-bound result envelopes for the Projects runner.
 */

function _canonical($value) {
    return json_encode($value, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_NUMERIC_CHECK);
}

function build($manifest, $records) {
    // Serialize terminal results; incomplete batches must stay pending.
    validate_jobs($manifest["jobs"], $manifest["count"]);
    if (count($records) !== count($manifest["jobs"])) {
        throw new ValueError("batch result count mismatch");
    }
    $outputs = [];
    foreach (array_map(null, $manifest["jobs"], $records) as [$request, $record]) {
        if (!is_array($record) || !in_array($record["status"] ?? null, ["completed", "failed"])) {
            throw new ValueError("batch has unresolved jobs");
        }
        if (($record["released"] ?? null) !== true) {
            throw new ValueError("batch has unconfirmed releases");
        }
        $job = $record["job"] ?? [];
        foreach (["job_id", "source_sha256", "source_language", "target_language"] as $key) {
            if (($job[$key] ?? null) !== ($request[$key] ?? null)) {
                throw new ValueError("result does not match request");
            }
        }
        $entry = [
            "job_id" => $request["job_id"],
            "source_sha256" => $request["source_sha256"],
            "target_language" => $request["target_language"],
            "status" => $record["status"]
        ];
        if ($record["status"] === "completed") {
            $result = $record["result"] ?? [];
            $code = $result["code"] ?? null;
            foreach (["job_id", "target_language", "selected_node"] as $key) {
                if (($result[$key] ?? null) !== ($job[$key] ?? null)) {
                    throw new ValueError("invalid node result");
                }
            }
            if (($result["status"] ?? null) !== "ok" || !is_string($code) || !trim($code)) {
                throw new ValueError("invalid node result");
            }
            $entry = array_merge($entry, [
                "code" => $code,
                "code_sha256" => hash("sha256", $code),
                "selected_node" => $job["selected_node"],
                "attempt_id" => $job["attempt_id"]
            ]);
        }
        $outputs[] = $entry;
    }
    $value = [
        "version" => 1,
        "run_id" => $manifest["run_id"],
        "run_attempt" => $manifest["run_attempt"],
        "workflow_sha" => $manifest["workflow_sha"],
        "results" => $outputs
    ];
    return _canonical($value);
}

function verify($data, $manifest) {
    // Check run, job identity and content hashes before runner validation.
    if (!is_string($data) || strlen($data) > 100 * 1024 * 1024) {
        throw new ValueError("invalid result envelope size");
    }
    validate_jobs($manifest["jobs"], $manifest["count"]);
    $value = json_decode($data, true);
    if (!is_array($value) || array_keys($value) !== ["version", "run_id", "run_attempt", "workflow_sha", "results"]) {
        throw new ValueError("invalid result envelope");
    }
    if ($value["version"] !== 1) {
        throw new ValueError("result run mismatch");
    }
    foreach (["run_id", "run_attempt", "workflow_sha"] as $key) {
        if (($value[$key] ?? null) !== ($manifest[$key] ?? null)) {
            throw new ValueError("result run mismatch");
        }
    }
    $results = $value["results"];
    if (!is_array($results) || count($results) !== count($manifest["jobs"])) {
        throw new ValueError("result count mismatch");
    }
    foreach (array_map(null, $manifest["jobs"], $results) as [$expected, $actual]) {
        foreach (["job_id", "source_sha256", "target_language"] as $key) {
            if (($actual[$key] ?? null) !== ($expected[$key] ?? null)) {
                throw new ValueError("result identity mismatch");
            }
        }
        if (($actual["status"] ?? null) === "failed") {
            if (array_keys($actual) !== ["job_id", "source_sha256", "target_language", "status"]) {
                throw new ValueError("invalid failed result");
            }
        } elseif (($actual["status"] ?? null) === "completed") {
            $requiredKeys = ["job_id", "source_sha256", "target_language", "status", "code", "code_sha256", "selected_node", "attempt_id"];
            if (array_keys($actual) !== $requiredKeys) {
                throw new ValueError("invalid completed result");
            }
            $code = $actual["code"] ?? null;
            if (!is_string($code) || !trim($code) || hash("sha256", $code) !== ($actual["code_sha256"] ?? null) ||
                !is_string($actual["selected_node"] ?? null) || !($actual["selected_node"] ?? null) ||
                !is_string($actual["attempt_id"] ?? null) || !($actual["attempt_id"] ?? null)) {
                throw new ValueError("invalid result content");
            }
        } else {
            throw new ValueError("nonterminal result");
        }
    }
    return $value;
}
