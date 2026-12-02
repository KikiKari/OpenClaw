<?php
// abstraction-provenance: {"artifact_sha256": "008514cdbb7e2b7966f847d2490e78b2f0716c533d4e98db8d697ec222f37ee0", "source_sha256": "1b3d4270ebf1e5e7b0b5c73ef171b82d09fdbe43acc20a1e2f8a8359f379ef7a", "target_language": "php"}
// batch_preparer.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_preparer.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
/** Prepare authenticated, content-checked Gateway translation jobs. */

require_once '/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.php';

class SourceExcluded extends Exception {
    public $reason;

    public function __construct($reason) {
        $this->reason = $reason;
        parent::__construct($reason === "source_contains_credentials" ? "source contains excluded credentials" : $reason);
    }
}

function load_manager() {
    // In PHP, we assume ABSTRACTIONS_MANAGER is already included via require_once above
    return new AbstractionsManager();
}

function api_json($url, $token) {
    $context = stream_context_create([
        'http' => [
            'header' => "Authorization: Bearer $token\r\n" .
                        "User-Agent: PHP Script\r\n" .
                        "Accept: application/vnd.github.v3+json\r\n"
        ]
    ]);
    $response = file_get_contents("https://api.github.com$url", false, $context);
    return json_decode($response, true);
}

function fetch_source($item, $token, $manager) {
    $path = rawurlencode($item["source_path"]);
    $query = http_build_query(["ref" => $item["source_commit"]]);
    $data = api_json("/repos/{$item['source_repository']}/contents/$path?$query", $token);
    
    if (!isset($data["type"]) || $data["type"] !== "file" || !isset($data["encoding"]) || $data["encoding"] !== "base64") {
        throw new Exception("source content unavailable");
    }

    $raw = base64_decode($data["content"] ?? "");
    if (hash("sha256", $raw) !== $item["source_sha256"]) {
        throw new Exception("source identity mismatch");
    }

    $extension = strtolower(pathinfo($item["source_path"], PATHINFO_EXTENSION));
    if (($manager::QUELLSPRACHEN[$extension] ?? null) !== $item["source_language"]) {
        throw new Exception("source language mismatch");
    }

    // Simulating imports from Python modules
    // These would need to be implemented in PHP equivalents
    // from decision_policy import ArtifactEvidence, exclude_credential_source, is_credential_source_excluded, assess_source_exclusion
    // from observation_queue import connect
    
    $evidence = new ArtifactEvidence(
        $item["source_repository"],
        $item["source_path"],
        $item["source_commit"],
        $item["source_sha256"],
        "source_contains_credentials"
    );

    if (strlen($raw) > $manager::MAX_BYTES) {
        $large = new ArtifactEvidence(
            $evidence->repository,
            $evidence->path,
            $evidence->commit_sha,
            $evidence->content_sha256,
            "source_too_large"
        );
        // Assuming connect() returns a database connection object
        $db = connect();
        assess_source_exclusion($db, $large);
        throw new SourceExcluded("source_too_large");
    }

    $db = connect();
    if (is_credential_source_excluded($db, $evidence)) {
        throw new SourceExcluded("source_contains_credentials");
    }

    if ($manager->enthaelt_zugangsdaten($raw)) {
        exclude_credential_source($db, $evidence);
        throw new SourceExcluded("source_contains_credentials");
    }

    try {
        $text = mb_convert_encoding($raw, 'UTF-8', 'UTF-8');
    } catch (Exception $e) {
        $invalid = new ArtifactEvidence(
            $evidence->repository,
            $evidence->path,
            $evidence->commit_sha,
            $evidence->content_sha256,
            "source_invalid_utf8"
        );
        $db = connect();
        assess_source_exclusion($db, $invalid);
        throw new SourceExcluded("source_invalid_utf8");
    }

    if (trim($text) === "") {
        $empty = new ArtifactEvidence(
            $evidence->repository,
            $evidence->path,
            $evidence->commit_sha,
            $evidence->content_sha256,
            "source_empty"
        );
        $db = connect();
        assess_source_exclusion($db, $empty);
        throw new SourceExcluded("source_empty");
    }

    return $text;
}

function prepare($manifest, $token, $transport) {
    validate_jobs($manifest["jobs"], $manifest["count"]);
    $manager = load_manager();
    $available = $transport->available();
    $node_ids = $available["node_ids"];
    
    if (!is_array($node_ids)) {
        throw new Exception("node identities unavailable");
    }

    $free = $manager->node_speicherstatus();
    $grouped = [];
    
    foreach ($manifest["jobs"] as $item) {
        $identity = [
            $item["source_repository"],
            $item["source_commit"],
            $item["source_path"],
            $item["source_sha256"],
            $item["source_language"]
        ];
        $key = implode("|", $identity);
        if (!isset($grouped[$key])) {
            $grouped[$key] = [];
        }
        $grouped[$key][] = $item;
    }

    $jobs = [];
    $assigned = [];

    $groups = array_values($grouped);
    $checked = [];

    if (!empty($groups)) {
        // Using parallel processing simulation - in real implementation you might use pthreads or ReactPHP
        foreach ($groups as $items) {
            try {
                $checked[] = [fetch_source($items[0], $token, $manager), null];
            } catch (SourceExcluded $error) {
                $checked[] = [null, $error];
            }
        }
    }

    foreach ($groups as $index => $items) {
        list($text, $error) = $checked[$index];
        
        if ($error !== null) {
            foreach ($items as $item) {
                $uuid_namespace = "openclaw-actions:{$manifest['run_id']}:{$manifest['run_attempt']}:{$item['job_id']}";
                $attempt_id = uuid5($uuid_namespace);
                $jobs[] = array_merge($item, ["attempt_id" => $attempt_id, "excluded_reason" => $error->reason]);
            }
            continue;
        }

        $permitted = $manager->zielsprachen_fuer($items[0]["source_language"], $text);
        $eligible_items = [];

        foreach ($items as $item) {
            if (in_array($item["target_language"], $permitted)) {
                $eligible_items[] = $item;
                continue;
            }

            // Simulating imports from Python modules
            // from decision_policy import ArtifactEvidence, assess_source_exclusion
            // from observation_queue import connect
            
            $evidence = new ArtifactEvidence(
                $item["source_repository"],
                $item["source_path"],
                $item["source_commit"],
                $item["source_sha256"],
                "source_target_ineligible"
            );
            
            $db = connect();
            assess_source_exclusion($db, $evidence);
            
            $uuid_namespace = "openclaw-actions:{$manifest['run_id']}:{$manifest['run_attempt']}:{$item['job_id']}";
            $attempt_id = uuid5($uuid_namespace);
            $jobs[] = array_merge($item, ["attempt_id" => $attempt_id, "excluded_reason" => "source_target_ineligible"]);
        }

        if (empty($eligible_items)) {
            continue;
        }

        $choices = ["node1", "node2", "node3", "node4", "node5", "node6"];
        $eligible = [];

        foreach ($choices as $n) {
            if (($available[$n] ?? false) === true && 
                isset($node_ids[$n]) && 
                is_string($node_ids[$n]) && 
                $node_ids[$n] && 
                $manager->node_hat_reserve($n, $node_ids[$n], $free)) {
                $eligible[] = $n;
            }
        }

        if (empty($eligible)) {
            throw new RuntimeException("no verified node has required storage reserve");
        }

        foreach ($eligible_items as $item) {
            $node = null;
            $min_assigned = PHP_INT_MAX;
            
            foreach ($eligible as $n) {
                $current_assigned = $assigned[$n] ?? 0;
                if ($current_assigned < $min_assigned) {
                    $min_assigned = $current_assigned;
                    $node = $n;
                }
            }

            $assigned[$node] = ($assigned[$node] ?? 0) + 1;

            if (!in_array($item["target_language"], $manager->zielsprachen_fuer($item["source_language"], $text))) {
                throw new Exception("target not eligible for source");
            }

            $language = $item["target_language"];
            $uuid_namespace = "openclaw-actions:{$manifest['run_id']}:{$manifest['run_attempt']}:{$item['job_id']}";
            $attempt_id = uuid5($uuid_namespace);

            $job = [
                "job_id" => $item["job_id"],
                "attempt_id" => $attempt_id,
                "selected_node" => $node,
                "selected_device_id" => $node_ids[$node],
                "source" => $item["source_path"],
                "source_name" => basename($item["source_path"]),
                "source_text" => $text,
                "source_sha256" => $item["source_sha256"],
                "source_language" => $item["source_language"],
                "target_language" => $language,
                "target_description" => $manager::ZIELSPRACHEN[$language]["bezeichnung"],
                "system_prompt" => $manager->system_anweisung($language),
                "model_settings" => [
                    "models" => array_keys($manager::MODELLE),
                    "attempts" => 2,
                    "timeout_seconds" => 60
                ],
                "markup_hint" => $manager->markup_hinweis($item["source_language"], $language)
            ];

            if (in_array($node, ["node2", "node3", "node4", "node6"])) {
                // from source_contract import propose
                $correction = propose($text, $item["source_sha256"], $item["source_language"]);
                if ($correction) {
                    $job = array_merge($job, $correction);
                }
            }

            $jobs[] = $job;
        }
    }

    return $jobs;
}

// Helper functions that would need to be implemented based on your specific needs
function validate_jobs($jobs, $count) {
    // Implementation needed
}

function uuid5($namespace) {
    // Simplified UUID v5 implementation
    return uniqid();
}

function connect() {
    // Database connection implementation
    return new stdClass();
}

function assess_source_exclusion($db, $evidence) {
    // Implementation needed
}

function is_credential_source_excluded($db, $evidence) {
    // Implementation needed
    return false;
}

function exclude_credential_source($db, $evidence) {
    // Implementation needed
}

function propose($text, $sha256, $language) {
    // Implementation needed
    return [];
}

class ArtifactEvidence {
    public $repository;
    public $path;
    public $commit_sha;
    public $content_sha256;
    public $reason;

    public function __construct($repository, $path, $commit_sha, $content_sha256, $reason) {
        $this->repository = $repository;
        $this->path = $path;
        $this->commit_sha = $commit_sha;
        $this->content_sha256 = $content_sha256;
        $this->reason = $reason;
    }
}
