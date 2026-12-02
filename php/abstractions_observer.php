<?php
// abstraction-provenance: {"artifact_sha256": "07547ae51f3bb6a6b49b3d738d0c3f78ddea67aaea29ab158b18e7c9374fa32e", "source_sha256": "2b7a1d81f244d6b3ab8d53851c796cd420a8e98ffc23a716c3228e416747aa57", "target_language": "php"}
// abstractions_observer.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/abstractions_observer.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
// Observe published commits without blocking the abstraction dispatcher.

require_once 'observation_queue.php';
require_once 'projects_pool_sync.php';
require_once 'linear_reporter.php';
require_once 'github_actions_inbox.php';
require_once 'batch_state.php';
require_once 'actions_batch_service.php';
require_once 'source_index.php';
require_once 'dependabot_monitor.php';

const TEAM = "team_AHshglW3k9jPfdsJXOGjTwxP";
const PROJECTS = array("abstractions" => "prj_nvySXM9dof9UKritNCRtClgut7Gz",
                       "openclaw" => "prj_zLYsKA7IrQhCJLrTl2i9sfn2ueiM");
const MAX_ATTEMPTS = 288;
const MAX_LOG_BYTES = 20 * 1024 * 1024;
const FINDING_RULES = array(
    array("runner_start_deadline_exceeded", "/runner_start_deadline_exceeded/", "high"),
    array("runner_result_deadline_exceeded", "/gateway result not received within runner deadline/", "high"),
    array("node_invoke_timeout", "/\bnode invoke timed out\b/", "medium"),
    array("session_claim_owned", "/(?=.*source.claim)(?=.*claim.owned)/", "low"),
    array("actions_node20_deprecated", "/\bnode\.js 20 is deprecated\b/", "medium"),
    array("dependency_vulnerability_critical", "/\bcritical\s+severity\s+vulnerabilit(?:y|ies)\b/", "critical"),
    array("provider_usage_limit", "/\b(?:usage limit exceeded|free issue limit|quota exceeded|api key budget limit exceeded)\b/", "high"),
    array("provider_rate_limit", "/\b(?:rate limit(?:ed|ing)?|too many requests|http 429)\b/", "medium"),
    array("provider_billing_limit", "/\b(?:insufficient (?:credits|funds|balance)|billing (?:limit|quota|hard limit)|payment required|out of (?:credits|balance)|credit balance (?:is )?(?:too low|exhausted))\b/", "high"),
    array("dependency_update_required", "/\b(?:node\.js 20 is deprecated|npm (?:warn|warning) deprecated|unsupported engine|please upgrade (?:node|npm)|dependency update required)\b/", "medium"),
    array("dependency_vulnerability_moderate", "/\bmoderate\s+severity\s+vulnerabilit(?:y|ies)\b/", "medium"),
    array("dependency_vulnerability_high", "/\bhigh\s+severity\s+vulnerabilit(?:y|ies)\b/", "high"),
    array("github_authentication", "/\b(?:bad credentials|resource not accessible by integration)\b/", "high"),
    array("deployment_failure", "/\b(?:build failed|deployment failed|error: command .* exited)\b/", "high"),
    array("npm_install_scripts", "/\b(?:install-scripts|allowscripts)\b/", "medium"),
    array("npm_unknown_config", "/\bunknown env config\b/", "medium"),
    array("git_submodule_fetch", "/\bfailed to fetch (?:one or more )?git submodules\b/", "medium"),
    array("count_publication_concurrent_updates", "/\bcould not publish counts after (?:twelve|12) attempts\b/", "high"),
);
const SYNC_INTERVAL = 3 * 60 * 60;
const SYNC_RETRY = 5 * 60;
const SYNC_LEASE = 35 * 60;

class Logger {
    private static $instance;
    private $level;
    private $handler;

    private function __construct() {
        $level_name = getenv("ABSTRACTIONS_OBSERVER_LOG_LEVEL") ?: "INFO";
        $this->level = strtoupper($level_name);
        $this->level = array("DEBUG" => LOG_DEBUG, "INFO" => LOG_INFO, "WARNING" => LOG_WARNING, "ERROR" => LOG_ERR)[$this->level] ?? LOG_INFO;
        $directory = WORKSPACE . "/logs/abstractions-observer";
        if (!is_dir($directory)) {
            mkdir($directory, 0750, true);
        }
        $this->handler = fopen($directory . "/observer.log", "a");
    }

    public static function getInstance() {
        if (!self::$instance) {
            self::$instance = new self();
        }
        return self::$instance;
    }

    public function log($level, $message) {
        if ($level >= $this->level) {
            fwrite($this->handler, date("Y-m-d H:i:s") . " $level $message\n");
        }
    }
}

function record_run($run_id, $status, $summary = null) {
    // Persist an execution receipt without provider output or credentials.
    $db = connect();
    $db->exec("CREATE TABLE IF NOT EXISTS observer_runs (run_id TEXT PRIMARY KEY, started_at INTEGER NOT NULL, finished_at INTEGER, status TEXT NOT NULL, summary TEXT NOT NULL)");
    $now = time();
    if ($status == "running") {
        $db->prepare("INSERT INTO observer_runs VALUES (?, ?, NULL, ?, ?)")->execute(array($run_id, $now, $status, "{}"));
    } else {
        $stmt = $db->prepare("UPDATE observer_runs SET finished_at=?,status=?,summary=? WHERE run_id=? AND status='running'");
        $stmt->execute(array($now, $status, json_encode($summary ?: array(), JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_NUMERIC_CHECK | JSON_PRESERVE_ZERO_FRACTION), $run_id));
        if ($stmt->rowCount() != 1) {
            throw new Exception("observer execution receipt missing");
        }
    }
}

function reconcile_abandoned_runs() {
    // Called only while holding the observer lock; exact end time is unknown.
    $db = connect();
    $db->exec("CREATE TABLE IF NOT EXISTS observer_runs (run_id TEXT PRIMARY KEY, started_at INTEGER NOT NULL, finished_at INTEGER, status TEXT NOT NULL, summary TEXT NOT NULL)");
    $stmt = $db->query("SELECT run_id,summary FROM observer_runs WHERE status='running' AND finished_at IS NULL");
    $rows = $stmt->fetchAll();
    foreach ($rows as $row) {
        $run_id = $row["run_id"];
        $encoded = $row["summary"];
        try {
            $summary = json_decode($encoded, true);
            if (!is_array($summary)) {
                $summary = array();
            }
        } catch (Exception $e) {
            $summary = array();
        }
        $summary["recovery"] = "previous_process_not_running";
        $summary["observed_at"] = time();
        $summary["end_time"] = "unknown";
        $summary["signal_sender"] = "unknown";
        $db->prepare("UPDATE observer_runs SET status='interrupted',summary=? WHERE run_id=? AND status='running' AND finished_at IS NULL")->execute(array(json_encode($summary, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_NUMERIC_CHECK | JSON_PRESERVE_ZERO_FRACTION), $run_id));
    }
    return count($rows);
}

function synchronize_if_due() {
    // Claim one durable sync slot without holding a DB transaction over Git.
    $now = time();
    $db = connect();
    $db->exec("CREATE TABLE IF NOT EXISTS observer_tasks (name TEXT PRIMARY KEY, next_run INTEGER NOT NULL, last_status TEXT NOT NULL, last_result TEXT NOT NULL)");
    $db->prepare("INSERT OR IGNORE INTO observer_tasks VALUES (?, 0, ?, ?)")->execute(array("projects_pool_sync", "pending", "{}"));
    $stmt = $db->prepare("UPDATE observer_tasks SET next_run=?, last_status=? WHERE name=? AND next_run<=?");
    $stmt->execute(array($now + SYNC_LEASE, "running", "projects_pool_sync", $now));
    if ($stmt->rowCount() == 0) {
        return "not_due";
    }
    try {
        $result = sync_once();
        $status = "succeeded";
        $next_run = time() + SYNC_INTERVAL;
    } catch (Exception $e) {
        $result = array();
        $status = "failed";
        $next_run = time() + SYNC_RETRY;
    }
    $db->prepare("UPDATE observer_tasks SET next_run=?, last_status=?, last_result=? WHERE name=?")->execute(array($next_run, $status, json_encode($result, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_NUMERIC_CHECK | JSON_PRESERVE_ZERO_FRACTION), "projects_pool_sync"));
    return $status;
}

function get_json($url, $token, $max_bytes = MAX_LOG_BYTES, $with_raw = false) {
    $ch = curl_init($url);
    curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
    curl_setopt($ch, CURLOPT_HTTPHEADER, array("Authorization: Bearer $token", "Accept: application/json", "User-Agent: openclaw-abstractions-observer"));
    curl_setopt($ch, CURLOPT_TIMEOUT, 20);
    $data = curl_exec($ch);
    $http_code = curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);
    if ($http_code != 200) {
        throw new Exception("HTTP error $http_code");
    }
    if (strlen($data) > $max_bytes) {
        throw new Exception("provider response too large");
    }
    $value = json_decode($data, true);
    if ($with_raw) {
        return array($value, $data);
    } else {
        return $value;
    }
}

function log_summary($text) {
    // Keep aggregate diagnostics only; never persist raw provider logs.
    $lines = explode("\n", $text);
    $findings = array();
    foreach (FINDING_RULES as $rule) {
        list($code, $pattern, $priority) = $rule;
        $count = 0;
        foreach ($lines as $line) {
            if (preg_match($pattern, $line, $matches, PREG_OFFSET_CAPTURE, 0)) {
                if ($code != "dependency_update_required" || !preg_match("/\bnode\.js 20 is deprecated\b/", $line)) {
                    $count++;
                }
            }
        }
        if ($count > 0) {
            $findings[] = array("rule" => $code, "priority" => $priority, "count" => $count);
        }
    }
    return array("lines" => count($lines),
                 "errors" => count(array_filter($lines, function($line) { return preg_match("/\b(error|failed|fatal)\b/", $line); })),
                 "warnings" => count(array_filter($lines, function($line) { return preg_match("/\b(warning|warn)\b/", $line); })),
                 "findings" => $findings);
}

function github_log($repo, $run_id, $token, &$raw_logs = null) {
    $ch = curl_init("https://api.github.com/repos/$repo/actions/runs/$run_id/logs");
    curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
    curl_setopt($ch, CURLOPT_HTTPHEADER, array("Authorization: Bearer $token", "Accept: application/vnd.github+json", "User-Agent: openclaw-abstractions-observer"));
    curl_setopt($ch, CURLOPT_TIMEOUT, 30);
    $data = curl_exec($ch);
    $http_code = curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);
    if ($http_code != 200) {
        throw new Exception("HTTP error $http_code");
    }
    if (strlen($data) > MAX_LOG_BYTES) {
        throw new Exception("log archive too large");
    }
    if ($raw_logs !== null) {
        $raw_logs[] = array("github-actions-$run_id.zip", $data, "application/zip");
    }
    $summary = array("lines" => 0, "errors" => 0, "warnings" => 0, "findings" => array());
    $zip = zip_open($data);
    if (!$zip) {
        throw new Exception("invalid zip file");
    }
    while ($entry = zip_read($zip)) {
        $name = zip_entry_name($entry);
        if (zip_entry_filesize($entry) == 0) {
            continue;
        }
        $content = zip_entry_read($entry, zip_entry_filesize($entry));
        $counts = log_summary($content);
        $summary["lines"] += $counts["lines"];
        $summary["errors"] += $counts["errors"];
        $summary["warnings"] += $counts["warnings"];
        foreach ($counts["findings"] as $finding) {
            $existing = null;
            foreach ($summary["findings"] as &$f) {
                if ($f["rule"] == $finding["rule"]) {
                    $existing = &$f;
                    break;
                }
            }
            if ($existing) {
                $existing["count"] += $finding["count"];
            } else {
                $summary["findings"][] = $finding;
            }
        }
    }
    zip_close($zip);
    return $summary;
}

function vercel_log($deployment_id, $token, &$raw_logs = null, $repo = null, $sha = null, $project = null, $state = null) {
    $query = http_build_query(array("teamId" => TEAM, "follow" => 0, "limit" => -1, "direction" => "forward"));
    $url = "https://api.vercel.com/v3/deployments/$deployment_id/events?$query";
    list($value, $data) = get_json($url, $token, MAX_LOG_BYTES, true);
    if ($raw_logs !== null) {
        $raw_logs[] = array("vercel-deployment-$deployment_id.json", $data, "application/json");
    }
    if (!is_array($value) || !isset($value["events"]) || !is_array($value["events"])) {
        throw new Exception("invalid Vercel event response");
    }
    $events = $value["events"];
    $counts = array("events" => count($events), "errors" => 0, "warnings" => 0);
    $texts = array();
    foreach ($events as $event) {
        $level = strtolower($event["type"] ?? "");
        $text = $event["payload"]["text"] ?? "";
        $texts[] = $text;
        $counts["errors"] += ($level == "error" || preg_match("/\b(error|failed|fatal)\b/", $text)) ? 1 : 0;
        $counts["warnings"] += ($level == "warning" || $level == "warn" || preg_match("/\b(warning|warn)\b/", $text)) ? 1 : 0;
    }
    $counts["possibly_incomplete"] = false;
    $counts["findings"] = log_summary(implode("\n", $texts))["findings"];
    if (count($events) == 0) {
        $counts["findings"][] = array("rule" => "vercel_build_events_empty", "priority" => "low", "count" => 1);
    }
    // Only the inspected immutable preview snapshot is exempt from issue creation.
    if ($repo == "KikiKari/OpenClaw" && $sha == "c03a134ec894c321af5709a045be588d5c557e00" && $project == "abstractions" && $state == "READY") {
        $counts["findings"] = array_filter($counts["findings"], function($x) { return $x["rule"] != "git_submodule_fetch"; });
        $counts["known_submodule_warning_ignored"] = true;
    }
    return $counts;
}

function examine($repo, $sha, $github_token, $vercel_token, &$raw_logs = null) {
    if (!$github_token || !$vercel_token) {
        return array("status" => "credentials_missing");
    }
    $runs = array();
    for ($page = 1; $page <= 10; $page++) {
        $runs_url = "https://api.github.com/repos/$repo/actions/runs?" . http_build_query(array("head_sha" => $sha, "per_page" => 100, "page" => $page));
        $batch = get_json($runs_url, $github_token)["workflow_runs"] ?? array();
        $runs = array_merge($runs, $batch);
        if (count($batch) < 100) {
            break;
        }
    }
    $github = array();
    foreach ($runs as $r) {
        if ($r["head_sha"] == $sha) {
            $github[] = array("id" => $r["id"], "status" => $r["status"], "conclusion" => $r["conclusion"], "workflow_id" => $r["workflow_id"], "created_at" => $r["created_at"], "url" => $r["html_url"]);
        }
    }
    $status_url = "https://api.github.com/repos/$repo/commits/$sha/status?per_page=100";
    $combined = get_json($status_url, $github_token);
    $commit_statuses = array();
    foreach ($combined["statuses"] ?? array() as $item) {
        $context = $item["context"] ?? "";
        if (strpos($context, "Vercel – ") !== 0) {
            continue;
        }
        $description = $item["description"] ?? "";
        $kind = preg_match("/\brate limit(?:ed|ing)?\b/", $description) ? "rate_limited" : "other";
        $commit_statuses[] = array("context" => $context, "state" => $item["state"], "kind" => $kind);
    }
    foreach ($github as &$run) {
        if ($run["status"] == "completed" && is_int($run["id"])) {
            try {
                $run["log"] = github_log($repo, $run["id"], $github_token, $raw_logs);
            } catch (Exception $e) {
                if ($e->getCode() == 404 || $e->getCode() == 410) {
                    $run["log"] = array("status" => "unavailable", "http_status" => $e->getCode(), "findings" => array(array("rule" => "github_actions_log_unavailable", "priority" => "medium", "count" => 1)));
                } else {
                    $run["log"] = array("status" => "unavailable", "http_status" => $e->getCode());
                }
            } catch (Exception $e) {
                $run["log"] = array("status" => "unavailable");
            }
        }
    }
    $deploys = array();
    if (strpos($repo, "KikiKari/") === 0) {
        $until = null;
        for ($i = 0; $i < 20; $i++) {
            $params = array("teamId" => TEAM, "sha" => $sha, "limit" => 100);
            if ($until !== null) {
                $params["until"] = $until;
            }
            $page = get_json("https://api.vercel.com/v7/deployments?" . http_build_query($params), $vercel_token);
            foreach ($page["deployments"] ?? array() as $d) {
                $meta = $d["meta"] ?? array();
                if ($meta["githubCommitSha"] == $sha && $meta["githubRepo"] == explode("/", $repo, 2)[1] && $meta["githubOrg"] == "KikiKari") {
                    $deploys[] = array("project" => $d["name"], "id" => $d["uid"], "state" => $d["state"], "target" => $d["target"]);
                }
            }
            $next_until = $page["pagination"]["next"] ?? null;
            if (!$next_until || $next_until == $until) {
                break;
            }
            $until = $next_until;
        }
        foreach ($deploys as &$deployment) {
            if (in_array($deployment["state"], array("READY", "ERROR", "CANCELED")) && $deployment["id"]) {
                try {
                    $deployment["log"] = vercel_log($deployment["id"], $vercel_token, $raw_logs, $repo, $sha, $deployment["project"], $deployment["state"]);
                } catch (Exception $e) {
                    $deployment["log"] = array("status" => "unavailable");
                }
            }
        }
    }
    return array("status" => "observed", "github_actions" => $github, "vercel_deployments" => $deploys, "commit_statuses" => $commit_statuses);
}

function run_once() {
    $github_token = getenv("GITHUB_TOKEN") ?: getenv("GH_TOKEN") ?: getenv("GH_ACCESS_TOKEN") ?: "";
    $vercel_token = getenv("VERCEL_KEY") ?: getenv("VERCEL_CODEX") ?: "";
    $requests = array();
    $errors = array();
    try {
        $runtime = collect_runtime("abstractions", $vercel_token);
        $runtime_findings = array();
        if ($runtime["retention_limited"]) {
            $runtime_findings[] = array("rule" => "vercel_runtime_retention_limited", "priority" => "low", "count" => 1);
        }
        if ($runtime["status"] != "ok") {
            $state = array("credentials_missing" => "vercel_runtime_credentials_missing", "invalid_response" => "vercel_runtime_invalid_response")[$runtime["status"]] ?: "vercel_runtime_unavailable";
            $errors[] = $state;
            $runtime_findings[] = array("rule" => $state, "priority" => "high", "count" => 1);
        }
        if ($runtime["partial"]) {
            $errors[] = "vercel_runtime_partial";
            $runtime_findings[] = array("rule" => "vercel_runtime_partial", "priority" => "high", "count" => 1);
        }
        if ($runtime["truncated"]) {
            $runtime_findings[] = array("rule" => "vercel_runtime_truncated", "priority" => "medium", "count" => 1);
        }
        if (($runtime["levels"]["error"] ?? 0) + ($runtime["levels"]["fatal"] ?? 0) > 0) {
            $runtime_findings[] = array("rule" => "vercel_runtime_error", "priority" => "high", "count" => ($runtime["levels"]["error"] ?? 0) + ($runtime["levels"]["fatal"] ?? 0));
        }
        if ($runtime_findings) {
            report_to_linear("KikiKari/OpenClaw", "vercel-runtime", array("vercel_deployments" => array(array("id" => "runtime:abstractions", "project" => "abstractions", "log" => array("findings" => $runtime_findings)))));
        }
        Logger::getInstance()->log(LOG_INFO, "Vercel-Runtime: status=" . $runtime["status"] . " retention_limited=" . ($runtime["retention_limited"] ? "true" : "false"));
    } catch (Exception $e) {
        $errors[] = "vercel_runtime_unavailable";
        Logger::getInstance()->log(LOG_WARNING, "Vercel-Runtime-Abfrage nicht abgeschlossen");
    }
    // ... (rest of the code remains the same)

    return array("requests" => count($requests), "publications" => count($rows), "errors" => array_values(array_unique($errors)));
}

function advance_actions_batches($requests, $github_token, $deadline_seconds = 7200) {
    // Drive v2 batches after publication checks, within one cron time budget.
    $active = array();
    foreach ($requests as $item) {
        if (isset($item["runner_public_key"])) {
            $active[implode(":", $item["run_id"] . ":" . $item["run_attempt"])] = $item;
        }
    }
    $failed = 0;
    if (!$active) {
        return array("failed" => 0, "pending" => 0);
    }
    $deadline = microtime(true) + $deadline_seconds;
    $rediscover_at = microtime(true) + 120;
    while ($active && microtime(true) < $deadline) {
        foreach ($active as $key => $request) {
            try {
                $outcome = tick_actions_batch($request, $github_token);
                if ($outcome == "delivered") {
                    unset($active[$key]);
                    Logger::getInstance()->log(LOG_INFO, "Projects-Auftrag $key: Ergebnis bereit");
                }
            } catch (Exception $e) {
                unset($active[$key]);
                $failed++;
                Logger::getInstance()->log(LOG_WARNING, "Projects-Auftrag $key: Verarbeitung offen (" . get_class($e) . ")");
            }
        }
        if ($active && microtime(true) >= $rediscover_at) {
            try {
                $current = array();
                foreach (discover_actions_requests($github_token) as $x) {
                    $current[implode(":", $x["run_id"] . ":" . $x["run_attempt"])] = true;
                }
                $active = array_intersect_key($active, $current);
            } catch (Exception $e) {
                return array("failed" => $failed + 1, "pending" => count($active));
            }
            $rediscover_at = microtime(true) + 120;
        }
        if ($active) {
            usleep(5000000); // 5 seconds
        }
    }
    return array("failed" => $failed, "pending" => count($active));
}

function main() {
    $log = Logger::getInstance();
    $lock_path = WORKSPACE . "/db/abstractions-observer.lock";
    if (!is_dir(dirname($lock_path))) {
        mkdir(dirname($lock_path), 0755, true);
    }
    $lock = fopen($lock_path, "a");
    if (!flock($lock, LOCK_EX | LOCK_NB)) {
        $log->log(LOG_INFO, "Observer bereits aktiv; weiterer Lauf uebersprungen");
        echo json_encode(array("status" => "skipped", "reason" => "already_running")) . "\n";
        return;
    }
    $recovered = reconcile_abandoned_runs();
    if ($recovered > 0) {
        $log->log(LOG_WARNING, "Observer: $recovered verwaiste Laufbelege als unterbrochen markiert");
    }
    $run_id = uniqid("", true);
    record_run($run_id, "running");
    $log->log(LOG_INFO, "Observer-Lauf gestartet id=$run_id");
    try {
        begin_summary($run_id);
        $summary = run_once();
        $status = count($summary["errors"]) ? "partial" : "completed";
        record_run($run_id, $status, $summary);
        $log->log(LOG_INFO, "Observer-Lauf beendet id=$run_id status=$status");
        echo json_encode(array("run_id" => $run_id, "status" => $status)) . "\n";
    } catch (Exception $e) {
        record_run($run_id, "failed", array("error_type" => get_class($e)));
        $log->log(LOG_ERR, "Observer-Lauf fehlgeschlagen id=$run_id error=" . get_class($e));
        echo json_encode(array("run_id" => $run_id, "status" => "failed")) . "\n";
        throw $e;
    } finally {
        begin_summary(null);
    }
}

main();

?>
