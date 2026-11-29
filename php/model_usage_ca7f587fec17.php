<?php
// abstraction-provenance: {"artifact_sha256": "6ab79396def01dca35422af20e1a517de659af2b71c8ceacfcacf8ab67831eb3", "source_sha256": "502dcda47466a4ab74da59badbe4b12c4782ed031c43d5038f8bd8534373cd35", "target_language": "php"}
// model_usage.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:skills/model-usage/scripts/model_usage.py
// auch in: OpenClaw@gateway2:skills/model-usage/scripts/model_usage.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * Summarize CodexBar local cost usage by model.
 *
 * Defaults to current model (most recent daily entry), or list all models.
 */

function eprint($msg) {
    fwrite(STDERR, $msg . PHP_EOL);
}

function run_codexbar_cost($provider) {
    $cmd = ["codexbar", "cost", "--format", "json", "--provider", $provider];
    $process = proc_open(implode(' ', $cmd), [
        1 => ['pipe', 'w'],
        2 => ['pipe', 'w']
    ], $pipes);

    if ($process === false) {
        throw new RuntimeException("Failed to execute codexbar command.");
    }

    $output = stream_get_contents($pipes[1]);
    $errors = stream_get_contents($pipes[2]);
    fclose($pipes[1]);
    fclose($pipes[2]);
    $return_code = proc_close($process);

    if ($return_code !== 0) {
        throw new RuntimeException("codexbar cost failed (exit {$return_code}).");
    }

    $payload = json_decode($output, true);
    if (json_last_error() !== JSON_ERROR_NONE) {
        throw new RuntimeException("Failed to parse codexbar JSON output: " . json_last_error_msg());
    }

    if (!is_array($payload)) {
        throw new RuntimeException("Expected codexbar cost JSON array.");
    }

    return $payload;
}

function load_payload($input_path, $provider) {
    if ($input_path) {
        if ($input_path === "-") {
            $raw = file_get_contents("php://stdin");
        } else {
            $raw = file_get_contents($input_path);
        }
        $data = json_decode($raw, true);
    } else {
        $data = run_codexbar_cost($provider);
    }

    if (is_array($data) && isset($data['provider'])) {
        return $data;
    }

    if (is_array($data)) {
        foreach ($data as $entry) {
            if (is_array($entry) && isset($entry['provider']) && $entry['provider'] === $provider) {
                return $entry;
            }
        }
        throw new RuntimeException("Provider '{$provider}' not found in codexbar payload.");
    }

    throw new RuntimeException("Unsupported JSON input format.");
}

function parse_daily_entries($payload) {
    $daily = $payload['daily'] ?? [];
    if (!is_array($daily)) {
        return [];
    }
    return array_filter($daily, function($entry) {
        return is_array($entry);
    });
}

function parse_date($value) {
    $date = DateTime::createFromFormat('Y-m-d', $value);
    return $date ? $date->format('Y-m-d') : null;
}

function filter_by_days($entries, $days) {
    if (!$days) {
        return $entries;
    }
    $cutoff = new DateTime();
    $cutoff->sub(new DateInterval("P" . ($days - 1) . "D"));
    $filtered = [];
    foreach ($entries as $entry) {
        $day = $entry['date'] ?? null;
        if (!is_string($day)) {
            continue;
        }
        $parsed = parse_date($day);
        if ($parsed && $parsed >= $cutoff->format('Y-m-d')) {
            $filtered[] = $entry;
        }
    }
    return $filtered;
}

function aggregate_costs($entries) {
    $totals = [];
    foreach ($entries as $entry) {
        $breakdowns = $entry['modelBreakdowns'] ?? null;
        if (!is_array($breakdowns)) {
            continue;
        }
        foreach ($breakdowns as $item) {
            if (!is_array($item)) {
                continue;
            }
            $model = $item['modelName'] ?? null;
            $cost = $item['cost'] ?? null;
            if (!is_string($model) || !is_numeric($cost)) {
                continue;
            }
            if (!isset($totals[$model])) {
                $totals[$model] = 0.0;
            }
            $totals[$model] += (float)$cost;
        }
    }
    return $totals;
}

function pick_current_model($entries) {
    if (empty($entries)) {
        return [null, null];
    }
    usort($entries, function($a, $b) {
        return strcmp($a['date'] ?? '', $b['date'] ?? '');
    });
    $entries = array_reverse($entries);
    foreach ($entries as $entry) {
        $breakdowns = $entry['modelBreakdowns'] ?? null;
        if (is_array($breakdowns) && !empty($breakdowns)) {
            $scored = [];
            foreach ($breakdowns as $item) {
                if (!is_array($item)) {
                    continue;
                }
                $model = $item['modelName'] ?? null;
                $cost = $item['cost'] ?? null;
                if (is_string($model) && is_numeric($cost)) {
                    $scored[] = ['model' => $model, 'cost' => (float)$cost];
                }
            }
            if (!empty($scored)) {
                usort($scored, function($a, $b) {
                    return $b['cost'] <=> $a['cost'];
                });
                return [$scored[0]['model'], $entry['date'] ?? null];
            }
        }
        $models_used = $entry['modelsUsed'] ?? null;
        if (is_array($models_used) && !empty($models_used)) {
            $last = end($models_used);
            if (is_string($last)) {
                return [$last, $entry['date'] ?? null];
            }
        }
    }
    return [null, null];
}

function usd($value) {
    if ($value === null) {
        return "—";
    }
    return "$" . number_format($value, 2, '.', ',');
}

function latest_day_cost($entries, $model) {
    if (empty($entries)) {
        return [null, null];
    }
    usort($entries, function($a, $b) {
        return strcmp($a['date'] ?? '', $b['date'] ?? '');
    });
    $entries = array_reverse($entries);
    foreach ($entries as $entry) {
        $breakdowns = $entry['modelBreakdowns'] ?? null;
        if (!is_array($breakdowns)) {
            continue;
        }
        foreach ($breakdowns as $item) {
            if (!is_array($item)) {
                continue;
            }
            if (($item['modelName'] ?? null) === $model) {
                $cost = is_numeric($item['cost'] ?? null) ? (float)$item['cost'] : null;
                $day = is_string($entry['date'] ?? null) ? $entry['date'] : null;
                return [$day, $cost];
            }
        }
    }
    return [null, null];
}

function render_text_current($provider, $model, $latest_date, $total_cost, $latest_cost, $latest_cost_date, $entry_count) {
    $lines = [
        "Provider: {$provider}",
        "Current model: {$model}"
    ];
    if ($latest_date) {
        $lines[] = "Latest model date: {$latest_date}";
    }
    $lines[] = "Total cost (rows): " . usd($total_cost);
    if ($latest_cost_date) {
        $lines[] = "Latest day cost: " . usd($latest_cost) . " ({$latest_cost_date})";
    }
    $lines[] = "Daily rows: {$entry_count}";
    return implode("\n", $lines);
}

function render_text_all($provider, $totals) {
    arsort($totals);
    $lines = ["Provider: {$provider}", "Models:"];
    foreach ($totals as $model => $cost) {
        $lines[] = "- {$model}: " . usd($cost);
    }
    return implode("\n", $lines);
}

function build_json_current($provider, $model, $latest_date, $total_cost, $latest_cost, $latest_cost_date, $entry_count) {
    return [
        "provider" => $provider,
        "mode" => "current",
        "model" => $model,
        "latestModelDate" => $latest_date,
        "totalCostUSD" => $total_cost,
        "latestDayCostUSD" => $latest_cost,
        "latestDayCostDate" => $latest_cost_date,
        "dailyRowCount" => $entry_count
    ];
}

function build_json_all($provider, $totals) {
    arsort($totals);
    $models = [];
    foreach ($totals as $model => $cost) {
        $models[] = ["model" => $model, "totalCostUSD" => $cost];
    }
    return [
        "provider" => $provider,
        "mode" => "all",
        "models" => $models
    ];
}

function main($argv) {
    $parser = new ArgumentParser([
        'description' => "Summarize CodexBar model usage from local cost logs."
    ]);
    $parser->addArgument('--provider', [
        'choices' => ['codex', 'claude'],
        'default' => 'codex'
    ]);
    $parser->addArgument('--mode', [
        'choices' => ['current', 'all'],
        'default' => 'current'
    ]);
    $parser->addArgument('--model', [
        'help' => "Explicit model name to report instead of auto-current."
    ]);
    $parser->addArgument('--input', [
        'help' => "Path to codexbar cost JSON (or '-' for stdin)."
    ]);
    $parser->addArgument('--days', [
        'type' => 'int',
        'help' => "Limit to last N days (based on daily rows)."
    ]);
    $parser->addArgument('--format', [
        'choices' => ['text', 'json'],
        'default' => 'text'
    ]);
    $parser->addArgument('--pretty', [
        'action' => 'store_true',
        'help' => "Pretty-print JSON output."
    ]);

    $args = $parser->parseArgs(array_slice($argv, 1));

    try {
        $payload = load_payload($args->input, $args->provider);
    } catch (Exception $exc) {
        eprint($exc->getMessage());
        return 1;
    }

    $entries = parse_daily_entries($payload);
    $entries = filter_by_days($entries, $args->days);

    if ($args->mode === "current") {
        $model = $args->model;
        $latest_date = null;
        if (!$model) {
            list($model, $latest_date) = pick_current_model($entries);
        }
        if (!$model) {
            eprint("No model data found in codexbar cost payload.");
            return 2;
        }
        $totals = aggregate_costs($entries);
        $total_cost = $totals[$model] ?? null;
        list($latest_cost_date, $latest_cost) = latest_day_cost($entries, $model);

        if ($args->format === "json") {
            $payload_out = build_json_current(
                $args->provider,
                $model,
                $latest_date,
                $total_cost,
                $latest_cost,
                $latest_cost_date,
                count($entries)
            );
            $options = $args->pretty ? JSON_PRETTY_PRINT : 0;
            echo json_encode($payload_out, $options) . "\n";
        } else {
            echo render_text_current(
                $args->provider,
                $model,
                $latest_date,
                $total_cost,
                $latest_cost,
                $latest_cost_date,
                count($entries)
            ) . "\n";
        }
        return 0;
    }

    $totals = aggregate_costs($entries);
    if (empty($totals)) {
        eprint("No model breakdowns found in codexbar cost payload.");
        return 2;
    }

    if ($args->format === "json") {
        $payload_out = build_json_all($args->provider, $totals);
        $options = $args->pretty ? JSON_PRETTY_PRINT : 0;
        echo json_encode($payload_out, $options) . "\n";
    } else {
        echo render_text_all($args->provider, $totals) . "\n";
    }
    return 0;
}

// Simple argument parser class
class ArgumentParser {
    private $description;
    private $arguments = [];

    public function __construct($options = []) {
        $this->description = $options['description'] ?? '';
    }

    public function addArgument($name, $options = []) {
        $this->arguments[$name] = $options;
    }

    public function parseArgs($argv) {
        $args = new stdClass();
        foreach ($this->arguments as $name => $options) {
            $args->{ltrim($name, '-')} = $options['default'] ?? null;
        }

        for ($i = 0; $i < count($argv); $i++) {
            $arg = $argv[$i];
            if (strpos($arg, '--') === 0) {
                $key = substr($arg, 2);
                if (isset($this->arguments["--{$key}"])) {
                    if (isset($this->arguments["--{$key}"]['action']) && $this->arguments["--{$key}"]['action'] === 'store_true') {
                        $args->$key = true;
                    } elseif ($i + 1 < count($argv) && strpos($argv[$i+1], '-') !== 0) {
                        $args->$key = $argv[$i+1];
                        $i++;
                    }
                }
            }
        }

        return $args;
    }
}

exit(main($argv));
