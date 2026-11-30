<?php
// abstraction-provenance: {"artifact_sha256": "a16aad956522804ec3be506b08a2edbc0b78a19b16aab39c6d72edf3e3a6394f", "source_sha256": "5bf001ff6b0527b1a03b42a9ae02210c2ace62c9ee2fe6a52ff79da926cb43ba", "target_language": "php"}
// model_phases.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py
/** Configured translation model chains for each execution phase. */

$PHASE_MODELS = [
    "external" => [
        "openai/gpt-6.1-terra", "openrouter/qwen/qwen3-coder",
        "openrouter/deepseek/deepseek-v3", "openrouter/qwen/qwen3-235b-a22b-2507",
        "openai/gpt-5.6-terra", "openrouter/meta-llama/llama-4-maverick",
        "openai/gpt-5.4-mini", "openai/gpt-5.6-luna", "openai/gpt-5.6-sol",
        "openrouter/auto",
    ],
    "hybrid" => [
        "openrouter/qwen/qwen3-235b-a22b-2507", "openrouter/qwen/qwen3-coder",
        "openrouter/deepseek/deepseek-v3", "openai/gpt-6.1-terra", "openai/gpt-5.6-terra",
        "ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
        "ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
        "ollama/nemotron-3-nano:4b", "openrouter/auto",
    ],
    "local" => [
        "ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
        "ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
        "ollama/qwen3:8b", "ollama/nemotron-3-nano:4b", "ollama/gemma4:e4b",
        "ollama/llama3.2:3b",
    ],
];

function models_for_phase($phase, $override = null) {
    global $PHASE_MODELS;
    if (!array_key_exists($phase, $PHASE_MODELS)) {
        throw new Exception("unknown translation phase");
    }
    return $override ? [$override] : array_values($PHASE_MODELS[$phase]);
}

function next_phase($node_state, $cycle_end, $now) {
    /** Return the next eligible phase for a node within a single cycle.

    The caller persists node_state and only records a phase after its pass has
    finished. Unknown in-flight attempts are reconciled by the transport, not
    by this scheduler.
     */
    if ($now >= $cycle_end) {
        return null;
    }
    if (!isset($node_state["external_finished"])) {
        return "external";
    }
    if (!isset($node_state["hybrid_finished"])) {
        return "hybrid";
    }
    return "local";
}

function finish_phase(&$node_state, $phase) {
    /** Mark an external or hybrid pass complete, including terminal failure. */
    if ($phase === "external") {
        $node_state["external_finished"] = true;
    } elseif ($phase === "hybrid") {
        if (!isset($node_state["external_finished"])) {
            throw new Exception("external phase has not finished");
        }
        $node_state["hybrid_finished"] = true;
    } elseif ($phase !== "local") {
        throw new Exception("unknown translation phase");
    }
}

function can_retry_failed($entry, $phase, $now = null) {
    if (!is_array($entry) || ($entry["status"] ?? null) !== "failed") {
        return false;
    }
    $job = $entry["job"] ?? null;
    if (!is_array($job)) {
        return false;
    }
    $old = $job["model_phase"] ?? null;
    if (($old === "external" && $phase === "hybrid") || ($old === "hybrid" && $phase === "local")) {
        return true;
    }
    $failed_at = $entry["failed_at"] ?? null;
    // Capacity rejection occurs before worker execution; retry after cooldown.
    $retryable_capacity = ($entry["failure_reason"] ?? null) === "worker_capacity";
    return ($old === $phase && ($phase === "local" || $retryable_capacity)
            && is_numeric($failed_at) && !is_bool($failed_at)
            && ($now ?? time()) - $failed_at >= 300);
}

function run_gateway_cycle(&$state, $nodes, $local_nodes, $run_pass, $save, $options = []) {
    /** Run resumable per-node passes, then local passes within the cycle.

    A pass callback returns counters plus optional ``node_nicht_verfuegbar``
    and ``zeitfenster_abgelaufen`` flags. Completed translations and attempt
    identities remain owned by the manager/transport, not this scheduler.
     */
    $clock = $options["clock"] ?? "time";
    $sleep = $options["sleep"] ?? "sleep";
    $duration = $options["duration"] ?? 21600; // 6 * 60 * 60
    $pending_collection = $options["pending_collection"] ?? "auftraege";
    $priority = $options["priority"] ?? null;

    if ($duration <= 0) {
        throw new Exception("cycle duration must be positive");
    }
    $now = $clock();
    $cycle = $state["modellzyklus"] ?? null;
    if (!is_array($cycle) || $now >= ($cycle["ende"] ?? 0)) {
        $cycle = [
            "start" => $now,
            "ende" => $now + $duration,
            "nodes" => array_unique($nodes),
            "status" => []
        ];
        if ($priority !== null) {
            $cycle["prioritaet"] = $priority;
        }
        $state["modellzyklus"] = $cycle;
        $save($state);
    }

    $totals = ["erzeugt" => 0, "uebersprungen" => 0, "verworfen" => 0, "dateien" => 0];
    $unassigned = 0;

    $add = function($result) use (&$totals, &$unassigned) {
        foreach ($totals as $key => $value) {
            $totals[$key] += $result[$key] ?? 0;
        }
        $unassigned += $result["nicht_zugeordnet"] ?? 0;
    };

    $finish = function() use (&$state, &$cycle, &$totals, &$unassigned, $pending_collection) {
        $unresolved = 0;
        foreach (($state[$pending_collection] ?? []) as $entry) {
            if (!is_array($entry) || !is_array($entry["job"] ?? null)) {
                continue;
            }
            $job = $entry["job"];
            if (($job["model_cycle"] ?? null) !== $cycle["start"]) {
                continue;
            }
            if (($entry["status"] ?? null) !== "completed" || !($entry["accepted"] ?? false)) {
                $unresolved++;
            }
        }

        $unfinished_nodes = 0;
        foreach ($cycle["nodes"] as $node) {
            $node_status = $cycle["status"][$node] ?? [];
            $external_finished = $node_status["external_finished"] ?? false;
            $hybrid_finished = $node_status["hybrid_finished"] ?? false;
            if (!$external_finished || !$hybrid_finished) {
                $unfinished_nodes++;
            }
        }

        $totals["verworfen"] = $unassigned + $unresolved + $unfinished_nodes;
        return $totals;
    };

    while ($clock() < $cycle["ende"]) {
        foreach (["external", "hybrid"] as $phase) {
            foreach ($cycle["nodes"] as $node) {
                if ($clock() >= $cycle["ende"]) {
                    return $finish();
                }
                if (!isset($cycle["status"][$node])) {
                    $cycle["status"][$node] = [];
                }
                $node_state = &$cycle["status"][$node];
                if (!empty($node_state[$phase . "_finished"])) {
                    continue;
                }
                if ($phase === "hybrid" && empty($node_state["external_finished"])) {
                    continue;
                }
                $result = $run_pass($node, $phase, $cycle["ende"]);
                $add($result);
                if (!empty($result["zeitfenster_abgelaufen"])) {
                    return $finish();
                }
                if (empty($result["node_nicht_verfuegbar"]) && ($result["gestartet"] ?? 1) > 0) {
                    finish_phase($node_state, $phase);
                    $save($state);
                }
            }
        }

        $progress = 0;
        $failed = false;
        foreach ($cycle["nodes"] as $node) {
            if ($clock() >= $cycle["ende"]) {
                break;
            }
            if (!in_array($node, $local_nodes) || empty($cycle["status"][$node]["hybrid_finished"])) {
                continue;
            }
            $result = $run_pass($node, "local", $cycle["ende"]);
            $add($result);
            $progress += $result["erzeugt"] ?? 0;
            $failed |= !empty($result["verworfen"]) || !empty($result["node_nicht_verfuegbar"]);
            if (!empty($result["zeitfenster_abgelaufen"])) {
                return $finish();
            }
        }

        if (!$progress) {
            $pending = false;
            foreach (($state[$pending_collection] ?? []) as $entry) {
                if (is_array($entry) && ($entry["status"] ?? null) === "failed"
                    && is_array($entry["job"] ?? null)
                    && in_array(($entry["job"]["model_phase"] ?? null), ["external", "hybrid", "local"])
                    && is_numeric($entry["failed_at"] ?? null)
                    && $entry["failed_at"] >= $cycle["start"]
                ) {
                    $pending = true;
                    break;
                }
            }

            // A missing node is retained as unfinished, but must not hold the
            // manager lock for hours when no runnable work remains.
            if (!$failed && !$pending) {
                break;
            }
            $remaining = $cycle["ende"] - $clock();
            if ($remaining <= 0) {
                break;
            }
            $sleep(min(300, $remaining));
        }
    }

    return $finish();
}
