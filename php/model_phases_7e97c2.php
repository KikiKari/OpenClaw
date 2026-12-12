<?php
// abstraction-provenance: {"artifact_sha256": "80c6309d1ad31e6700ec3a769083d150f0a102f38f435853dc1db9beabf9b50f", "source_sha256": "7e97c2943a2a98c7793d10409722083d11d54efdb0bda40c99be12efcff72f21", "target_language": "php"}
// model_phases.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-12-12 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

/** Configured translation model chains for each execution phase. */

use Closure;

const PHASE_MODELS = [
    'external' => [
        'openrouter/deepseek/deepseek-v4.1-flash-1017',
        'openrouter/z-ai/glm-5.3',
        'openrouter/qwen/qwen3-coder-next',
        'openrouter/nvidia/nemotron-3-ultra-550b-a55b:free',
        'openai/gpt-6-luna',
    ],
    'hybrid' => [
        'ollama/gemma4:12b',
        'ollama/qwen3.5:9b',
        'openai/gpt-6-luna',
        'openrouter/nvidia/nemotron-3-ultra-550b-a55b:free',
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

/**
 * @param string $phase
 * @param string|null $override
 * @return array<string>
 * @throws InvalidArgumentException
 */
function models_for_phase(string $phase, ?string $override = null): array
{
    if (!array_key_exists($phase, PHASE_MODELS)) {
        throw new InvalidArgumentException('unknown translation phase');
    }
    return $override !== null ? [$override] : PHASE_MODELS[$phase];
}

/**
 * Return the next eligible phase for a node within a single cycle.
 *
 * The caller persists node_state and only records a phase after its pass has
 * finished. Unknown in-flight attempts are reconciled by the transport, not
 * by this scheduler.
 *
 * @param array<string, mixed> $node_state
 * @param float|int $cycle_end
 * @param float|int|null $now
 * @return string|null
 */
function next_phase(array $node_state, $cycle_end, $now = null): ?string
{
    $now = $now ?? microtime(true);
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

/**
 * Mark an external or hybrid pass complete, including terminal failure.
 *
 * @param array<string, mixed> $node_state
 * @param string $phase
 * @throws InvalidArgumentException
 */
function finish_phase(array &$node_state, string $phase): void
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

/**
 * @param array<string, mixed> $entry
 * @param string $phase
 * @param float|int|null $now
 * @return bool
 */
function can_retry_failed(array $entry, string $phase, $now = null): bool
{
    if (!is_array($entry) || $entry['status'] ?? null !== 'failed') {
        return false;
    }
    $job = $entry['job'] ?? null;
    if (!is_array($job)) {
        return false;
    }
    $old = $job['model_phase'] ?? null;
    if (($old === 'external' && $phase === 'hybrid') || ($old === 'hybrid' && $phase === 'local')) {
        return true;
    }
    $failed_at = $entry['failed_at'] ?? null;
    $retryable_capacity = $entry['failure_reason'] ?? null === 'worker_capacity';
    $current_time = $now ?? microtime(true);
    return $old === $phase &&
        ($phase === 'local' || $retryable_capacity) &&
        is_numeric($failed_at) &&
        !is_bool($failed_at) &&
        $current_time - $failed_at >= 300;
}

/**
 * Run resumable per-node passes, then local passes within the cycle.
 *
 * A pass callback returns counters plus optional ``node_nicht_verfuegbar``
 * and ``zeitfenster_abgelaufen`` flags. Completed translations and attempt
 * identities remain owned by the manager/transport, not this scheduler.
 *
 * @param array<string, mixed> $state
 * @param array<string> $nodes
 * @param array<string> $local_nodes
 * @param callable $run_pass Function(node, phase, cycle_end): array{erzeugt:int, uebersprungen:int, verworfen:int, dateien:int, nicht_zugeordnet?:int, node_nicht_verfuegbar?:bool, zeitfenster_abgelaufen?:bool, gestartet?:int}
 * @param callable $save Function(array): void
 * @param Closure():float $clock
 * @param Closure(float):void $sleep
 * @param float $duration
 * @param string $pending_collection
 * @param string|null $priority
 * @return array{erzeugt:int, uebersprungen:int, verworfen:int, dateien:int}
 */
function run_gateway_cycle(
    array &$state,
    array $nodes,
    array $local_nodes,
    callable $run_pass,
    callable $save,
    Closure $clock = null,
    Closure $sleep = null,
    float $duration = 6 * 60 * 60,
    string $pending_collection = 'auftraege',
    ?string $priority = null
): array {
    if ($duration <= 0) {
        throw new InvalidArgumentException('cycle duration must be positive');
    }

    $clock = $clock ?? fn() => microtime(true);
    $sleep = $sleep ?? fn($t) => usleep((int)($t * 1_000_000));

    $now = $clock();
    $cycle = $state['modellzyklus'] ?? null;

    if (!is_array($cycle) || $now >= ($cycle['ende'] ?? 0)) {
        $cycle = [
            'start' => $now,
            'ende' => $now + $duration,
            'nodes' => array_values(array_unique($nodes)),
            'status' => [],
        ];
        if ($priority !== null) {
            $cycle['prioritaet'] = $priority;
        }
        $state['modellzyklus'] = $cycle;
        $save($state);
    }

    $totals = [
        'erzeugt' => 0,
        'uebersprungen' => 0,
        'verworfen' => 0,
        'dateien' => 0,
    ];
    $unassigned = 0;

    $add = function (array $result) use (&$totals, &$unassigned): void {
        foreach ($totals as $key => $_) {
            $totals[$key] += $result[$key] ?? 0;
        }
        $unassigned += $result['nicht_zugeordnet'] ?? 0;
    };

    $finish = function () use (&$state, $pending_collection, &$cycle, &$totals, &$unassigned): array {
        $unresolved = 0;
        $pending = $state[$pending_collection] ?? [];
        if (is_array($pending)) {
            foreach ($pending as $entry) {
                if (!is_array($entry) || !is_array($entry['job'] ?? null)) {
                    continue;
                }
                $job = $entry['job'];
                if ($job['model_cycle'] ?? null !== $cycle['start']) {
                    continue;
                }
                if ($entry['status'] !== 'completed' || !($entry['accepted'] ?? false)) {
                    $unresolved++;
                }
            }
        }

        $unfinished_nodes = 0;
        foreach ($cycle['nodes'] ?? [] as $node) {
            $nodeStatus = $cycle['status'][$node] ?? [];
            $externalDone = $nodeStatus['external_finished'] ?? false;
            $hybridDone = $nodeStatus['hybrid_finished'] ?? false;
            if (!$externalDone || !$hybridDone) {
                $unfinished_nodes++;
            }
        }

        $totals['verworfen'] = $unassigned + $unresolved + $unfinished_nodes;
        return $totals;
    };

    while ($clock() < $cycle['ende']) {
        foreach (['external', 'hybrid'] as $phase) {
            foreach ($cycle['nodes'] as $node) {
                if ($clock() >= $cycle['ende']) {
                    return $finish();
                }
                $nodeState = &$cycle['status'][$node];
                $nodeState = $nodeState ?? [];
                if (!empty($nodeState[$phase . '_finished'])) {
                    continue;
                }
                if ($phase === 'hybrid' && empty($nodeState['external_finished'])) {
                    continue;
                }

                $result = $run_pass($node, $phase, $cycle['ende']);
                $add($result);

                if ($result['zeitfenster_abgelaufen'] ?? false) {
                    return $finish();
                }

                if (!($result['node_nicht_verfuegbar'] ?? false) && ($result['gestartet'] ?? 1) > 0) {
                    finish_phase($nodeState, $phase);
                    $save($state);
                }
            }
        }

        $progress = 0;
        $failed = false;
        foreach ($cycle['nodes'] as $node) {
            if ($clock() >= $cycle['ende']) {
                break;
            }
            if (!in_array($node, $local_nodes, true) || empty($cycle['status'][$node]['hybrid_finished'])) {
                continue;
            }

            $result = $run_pass($node, 'local', $cycle['ende']);
            $add($result);
            $progress += $result['erzeugt'] ?? 0;
            $failed = $failed || !empty($result['verworfen'] ?? false) || !empty($result['node_nicht_verfuegbar'] ?? false);
            if ($result['zeitfenster_abgelaufen'] ?? false) {
                return $finish();
            }
        }

        if ($progress === 0) {
            $pending = false;
            foreach (($state[$pending_collection] ?? []) as $entry) {
                if (!is_array($entry) || !is_array($entry['job'] ?? null)) {
                    continue;
                }
                $job = $entry['job'];
                $phase = $job['model_phase'] ?? null;
                if (!in_array($phase, ['external', 'hybrid', 'local'], true)) {
                    continue;
                }
                $failedAt = $entry['failed_at'] ?? null;
                if (!is_numeric($failedAt) || is_bool($failedAt) || $failedAt < $cycle['start']) {
                    continue;
                }
                $pending = true;
                break;
            }

            if (!$failed && !$pending) {
                break;
            }

            $remaining = $cycle['ende'] - $clock();
            if ($remaining <= 0) {
                break;
            }
            $sleep(min(300.0, $remaining));
        }
    }

    return $finish();
}
