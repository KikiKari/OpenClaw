<?php
// abstraction-provenance: {"artifact_sha256": "b0557c3272d3b910e4276a45fd90723d78424c3d06cc3b1f4ac8bce3cf801310", "source_sha256": "facf6bb54fcde84e25cd756a9234dc124fd68f3d9f0f68da5c77c0d64f0dea9a", "target_language": "php"}
// model_phases.py — portiert nach php
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py
/** Configured translation model chains for each execution phase. */
const PHASE_MODELS = [
    'external' => [
        'openrouter/deepseek/deepseek-v4.1-flash-1017',
        'openrouter/z-ai/glm-5.3',
        'openrouter/qwen/qwen3-coder-next',
        'openai/gpt-6-luna',
    ],
    'hybrid' => [
        'ollama/gemma4:12b',
        'ollama/qwen3.5:9b',
        'openai/gpt-6-luna',
        'openrouter/auto-code',
    ],
    'local' => [
        'ollama/mimo-v2.6:9b',
        'ollama/qwen3.5:9b',
        'ollama/gemma4:12b',
        'ollama/qwen3.5:4b',
        'ollama/gemma4:e4b',
    ],
];

function model_phases_python_truthy($value)
{
    if ($value === null || $value === false) {
        return false;
    }
    if (is_int($value) || is_float($value)) {
        return $value != 0;
    }
    if (is_string($value)) {
        return $value !== '';
    }
    if (is_array($value)) {
        return count($value) > 0;
    }
    return true;
}

function models_for_phase($phase, $override = null)
{
    if (!array_key_exists($phase, PHASE_MODELS)) {
        throw new InvalidArgumentException('unknown translation phase');
    }

    return model_phases_python_truthy($override)
        ? [$override]
        : array_values(PHASE_MODELS[$phase]);
}

/**
 * Return the next eligible phase for a node within a single cycle.
 *
 * The caller persists node_state and only records a phase after its pass has
 * finished. Unknown in-flight attempts are reconciled by the transport, not
 * by this scheduler.
 */
function next_phase($node_state, $cycle_end, $now)
{
    if ($now >= $cycle_end) {
        return null;
    }
    if (empty($node_state['external_finished'])) {
        return 'external';
    }
    if (empty($node_state['hybrid_finished'])) {
        return 'hybrid';
    }
    return 'local';
}

/** Mark an external or hybrid pass complete, including terminal failure. */
function finish_phase(array &$node_state, $phase)
{
    if ($phase === 'external') {
        $node_state['external_finished'] = true;
    } elseif ($phase === 'hybrid') {
        if (empty($node_state['external_finished'])) {
            throw new InvalidArgumentException('external phase has not finished');
        }
        $node_state['hybrid_finished'] = true;
    } elseif ($phase !== 'local') {
        throw new InvalidArgumentException('unknown translation phase');
    }
}

function can_retry_failed($entry, $phase, $now = null)
{
    if (!is_array($entry) || ($entry['status'] ?? null) !== 'failed') {
        return false;
    }

    $job = $entry['job'] ?? null;
    if (!is_array($job)) {
        return false;
    }

    $old = $job['model_phase'] ?? null;
    if (($old === 'external' && $phase === 'hybrid')
        || ($old === 'hybrid' && $phase === 'local')) {
        return true;
    }

    $failedAt = $entry['failed_at'] ?? null;
    $retryableCapacity = ($entry['failure_reason'] ?? null) === 'worker_capacity';

    return $old === $phase
        && ($phase === 'local' || $retryableCapacity)
        && (is_int($failedAt) || is_float($failedAt))
        && ($now ?? microtime(true)) - $failedAt >= 300;
}

/**
 * Run resumable per-node passes, then local passes within the cycle.
 *
 * A pass callback returns counters plus optional node_nicht_verfuegbar and
 * zeitfenster_abgelaufen flags. Completed translations and attempt identities
 * remain owned by the manager/transport, not this scheduler.
 */
function run_gateway_cycle(
    array &$state,
    $nodes,
    $local_nodes,
    $run_pass,
    $save,
    $clock = null,
    $sleep = null,
    $duration = 6 * 60 * 60,
    $pending_collection = 'auftraege',
    $priority = null,
    $repeat_external = []
) {
    if ($duration <= 0) {
        throw new InvalidArgumentException('cycle duration must be positive');
    }

    if ($clock === null) {
        $clock = function () {
            return microtime(true);
        };
    }
    if ($sleep === null) {
        $sleep = function ($seconds) {
            usleep((int) round($seconds * 1000000));
        };
    }

    $now = $clock();
    $existingCycle = $state['modellzyklus'] ?? null;
    if (!is_array($existingCycle) || $now >= ($existingCycle['ende'] ?? 0)) {
        $uniqueNodes = [];
        foreach ($nodes as $node) {
            if (!in_array($node, $uniqueNodes, true)) {
                $uniqueNodes[] = $node;
            }
        }

        $newCycle = [
            'start' => $now,
            'ende' => $now + $duration,
            'nodes' => $uniqueNodes,
            'status' => [],
        ];
        if ($priority !== null) {
            $newCycle['prioritaet'] = $priority;
        }

        $state['modellzyklus'] = $newCycle;
        $save($state);
    }

    $cycle =& $state['modellzyklus'];
    $totals = [
        'erzeugt' => 0,
        'uebersprungen' => 0,
        'verworfen' => 0,
        'dateien' => 0,
    ];
    $unassigned = 0;

    $add = function ($result) use (&$totals, &$unassigned) {
        foreach ($totals as $key => $value) {
            $totals[$key] += $result[$key] ?? 0;
        }
        $unassigned += $result['nicht_zugeordnet'] ?? 0;
    };

    $finish = function () use (&$state, &$cycle, &$totals, &$unassigned, $pending_collection) {
        $unresolved = 0;
        $pending = $state[$pending_collection] ?? [];
        if (is_array($pending)) {
            foreach ($pending as $entry) {
                if (!is_array($entry) || !is_array($entry['job'] ?? null)) {
                    continue;
                }
                $job = $entry['job'];
                if (($job['model_cycle'] ?? null) != $cycle['start']) {
                    continue;
                }
                if (($entry['status'] ?? null) !== 'completed'
                    || !model_phases_python_truthy($entry['accepted'] ?? null)) {
                    $unresolved++;
                }
            }
        }

        $unfinishedNodes = 0;
        foreach ($cycle['nodes'] as $node) {
            $nodeStatus = $cycle['status'][$node] ?? [];
            if (!is_array($nodeStatus)
                || !model_phases_python_truthy($nodeStatus['external_finished'] ?? null)
                || !model_phases_python_truthy($nodeStatus['hybrid_finished'] ?? null)) {
                $unfinishedNodes++;
            }
        }

        $totals['verworfen'] = $unassigned + $unresolved + $unfinishedNodes;
        return $totals;
    };

    $idleRounds = 0;
    while ($clock() < $cycle['ende']) {
        $started = 0;

        foreach (['external', 'hybrid'] as $phase) {
            foreach ($cycle['nodes'] as $node) {
                if ($clock() >= $cycle['ende']) {
                    return $finish();
                }

                if (!isset($cycle['status'][$node]) || !is_array($cycle['status'][$node])) {
                    $cycle['status'][$node] = [];
                }
                $nodeState =& $cycle['status'][$node];

                if (model_phases_python_truthy($nodeState[$phase . '_finished'] ?? null)) {
                    unset($nodeState);
                    continue;
                }
                if ($phase === 'hybrid'
                    && !model_phases_python_truthy($nodeState['external_finished'] ?? null)) {
                    unset($nodeState);
                    continue;
                }

                $result = $run_pass($node, $phase, $cycle['ende']);
                $started += $result['gestartet'] ?? 0;
                $add($result);

                if (model_phases_python_truthy($result['zeitfenster_abgelaufen'] ?? null)) {
                    unset($nodeState);
                    return $finish();
                }
                if (!model_phases_python_truthy($result['node_nicht_verfuegbar'] ?? null)) {
                    finish_phase($nodeState, $phase);
                    $save($state);
                }
                unset($nodeState);
            }
        }

        $progress = 0;
        $failed = false;

        foreach ($cycle['nodes'] as $node) {
            if ($clock() >= $cycle['ende']) {
                break;
            }

            $nodeStatus = $cycle['status'][$node] ?? [];
            if ((!in_array($node, $local_nodes, true)
                    && !in_array($node, $repeat_external, true))
                || !is_array($nodeStatus)
                || !model_phases_python_truthy($nodeStatus['hybrid_finished'] ?? null)) {
                continue;
            }

            $phase = in_array($node, $local_nodes, true) ? 'local' : 'external';
            $result = $run_pass($node, $phase, $cycle['ende']);
            $started += $result['gestartet'] ?? 0;
            $add($result);
            $progress += $result['erzeugt'] ?? 0;
            $failed = $failed
                || model_phases_python_truthy($result['verworfen'] ?? null)
                || model_phases_python_truthy($result['node_nicht_verfuegbar'] ?? null);

            if (model_phases_python_truthy($result['zeitfenster_abgelaufen'] ?? null)) {
                return $finish();
            }
        }

        if ($progress) {
            $idleRounds = 0;
        }
        if (!$progress) {
            // Ignore historical failures. Allow one further pass for late results.
            $idleRounds = $started ? 0 : $idleRounds + 1;
            if ($idleRounds >= 2) {
                break;
            }
            if (!$started) {
                $sleep(min(15, max(0, $cycle['ende'] - $clock())));
                continue;
            }

            $remaining = $cycle['ende'] - $clock();
            if ($remaining <= 0) {
                break;
            }
            $sleep(min(30, $remaining));
        }
    }

    return $finish();
}
