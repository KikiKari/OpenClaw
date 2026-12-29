<?php
// abstraction-provenance: {"artifact_sha256": "14781fd9ed92a460419b2b9c52d6029645e09a94d041b46e7aa5cc4f76cdc49c", "source_sha256": "346410da3c81dbcb8b9af0c9eb9c7f689cacedfa73123affe743e6334789d4ed", "target_language": "php"}
// check_nodes.py — portiert nach php
// Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/check_nodes.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
/**
 * Node-Status Checker - Prüft Verfügbarkeit aller Nodes
 */

$NODES = [
    "node1" => ["always_available" => true, "capacity" => "medium", "priority" => 3, "description" => "Gateway"],
    "node2" => ["always_available" => false, "capacity" => "high", "priority" => 1, "description" => "ARM Server"],
    "node3" => ["always_available" => false, "capacity" => "medium", "priority" => 4, "description" => "AMD Server"],
    "node4" => ["always_available" => false, "capacity" => "low", "priority" => 5, "device" => "Redmi Note 11S"],
    "node5" => ["always_available" => false, "capacity" => "high", "priority" => 2, "device" => "openclaw-node5-abstractions (Lenovo)"],
    "node6" => ["always_available" => false, "device" => "Lenovo (Docker)"],
];

$NODE_NAMES = [
    "node2" => ["openclaw-node2", "arm64-node", "v2202604104722449961", "v2202604104722449961.taild25fea.ts.net", "100.82.198.122"],
    "node3" => ["openclaw-node3", "openclaw-node3.taild25fea.ts.net", "100.73.154.125"],
    "node4" => ["openclaw-node4", "redmi-note-11s", "redmi-note-11s.taild25fea.ts.net", "100.94.134.39"],
    "node5" => ["openclaw-node5-abstractions", "7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202"],
    "node6" => ["openclaw-node6"],
];

function fetch_node_status(): ?array
{
    global $NODE_NAMES;

    $process = @proc_open(
        ["openclaw", "nodes", "status", "--json"],
        [
            0 => ["pipe", "r"],
            1 => ["pipe", "w"],
            2 => ["pipe", "w"],
        ],
        $pipes
    );

    if (!is_resource($process)) {
        return null;
    }

    fclose($pipes[0]);
    stream_set_blocking($pipes[1], false);
    stream_set_blocking($pipes[2], false);

    $stdout = "";
    $stderr = "";
    $timedOut = false;
    $exitCode = null;
    $start = microtime(true);

    while (true) {
        $stdout .= stream_get_contents($pipes[1]);
        $stderr .= stream_get_contents($pipes[2]);

        $status = proc_get_status($process);
        if (!$status["running"]) {
            $exitCode = $status["exitcode"];
            break;
        }

        if (microtime(true) - $start >= 10) {
            $timedOut = true;
            proc_terminate($process);
            break;
        }

        usleep(20000);
    }

    $stdout .= stream_get_contents($pipes[1]);
    $stderr .= stream_get_contents($pipes[2]);
    fclose($pipes[1]);
    fclose($pipes[2]);

    $closedExitCode = proc_close($process);
    if ($exitCode === null || $exitCode < 0) {
        $exitCode = $closedExitCode;
    }

    if ($timedOut || $exitCode !== 0) {
        return null;
    }

    $payload = json_decode($stdout);
    if (!is_object($payload) || !isset($payload->nodes) || !is_array($payload->nodes)) {
        return null;
    }

    $states = [];
    foreach ($NODE_NAMES as $node => $_aliases) {
        $states[$node] = false;
    }

    foreach ($payload->nodes as $item) {
        if (!is_object($item)) {
            continue;
        }

        $names = [];
        foreach (["displayName", "nodeId", "remoteIp"] as $key) {
            $value = $item->$key ?? "";
            if (is_string($value)) {
                $names[] = strtolower($value);
            } elseif (is_bool($value)) {
                $names[] = $value ? "true" : "false";
            } elseif (is_scalar($value)) {
                $names[] = strtolower((string)$value);
            } else {
                $names[] = "";
            }
        }

        foreach ($NODE_NAMES as $node => $aliases) {
            if (array_intersect($names, $aliases) && ($item->connected ?? null) === true) {
                $states[$node] = true;
            }
        }
    }

    $states["node1"] = true;
    return $states;
}

function check_node_status(string $node_id, ?array $states = null): array
{
    if ($states === null) {
        $states = fetch_node_status();
    }

    if ($states === null) {
        return [
            "id" => $node_id,
            "online" => false,
            "available" => false,
            "response" => "Status unbekannt",
        ];
    }

    $online = (bool)($states[$node_id] ?? false);
    return [
        "id" => $node_id,
        "online" => $online,
        "available" => $online,
        "response" => $online ? "Verbunden" : "Nicht verbunden",
    ];
}

function current_iso_timestamp(): string
{
    $seconds = time();
    $microseconds = (int)floor((microtime(true) - $seconds) * 1000000);
    $timestamp = date("Y-m-d\\TH:i:s", $seconds);

    if ($microseconds !== 0) {
        $timestamp .= "." . str_pad((string)$microseconds, 6, "0", STR_PAD_LEFT);
    }

    return $timestamp;
}

function unicode_length(string $value): int
{
    $result = preg_match_all('/./us', $value, $matches);
    return $result === false ? strlen($value) : $result;
}

function pad_right(string $value, int $width): string
{
    $missing = $width - unicode_length($value);
    return $missing > 0 ? $value . str_repeat(" ", $missing) : $value;
}

function print_table(array $nodes_status): void
{
    global $NODES;

    echo "\n" . str_repeat("=", 90) . "\n";
    echo pad_right("Node", 8) . " " .
        pad_right("Status", 12) . " " .
        pad_right("Verfügbar", 12) . " " .
        pad_right("Kapazität", 10) . " " .
        pad_right("Priorität", 10) . " Gerät/Beschreibung\n";
    echo str_repeat("=", 90) . "\n";

    foreach ($nodes_status as $status) {
        $node_id = $status["id"];
        $config = $NODES[$node_id];

        $status_icon = $status["online"] ? "🟢 Online" : "🔴 Offline";
        $avail_icon = $status["available"] ? "✅ Ja" : "❌ Nein";
        $capacity = $config["capacity"] ?? "unknown";
        $priority = $config["priority"] ?? "-";
        $device = $config["device"] ?? $config["description"] ?? "";

        echo pad_right($node_id, 8) . " " .
            pad_right($status_icon, 12) . " " .
            pad_right($avail_icon, 12) . " " .
            pad_right((string)$capacity, 10) . " " .
            pad_right((string)$priority, 10) . " " .
            $device . "\n";
    }

    echo str_repeat("=", 90) . "\n";
    echo "\nGeprüft am: " . date("Y-m-d H:i:s") . "\n";
}

function python_style_json($value): string
{
    $json = json_encode($value, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES);
    if ($json === false) {
        return "null";
    }

    return preg_replace_callback(
        '/^( +)/m',
        static function ($matches) {
            return str_repeat(" ", intdiv(strlen($matches[1]), 2));
        },
        $json
    );
}

function print_json(array $nodes_status): void
{
    global $NODES;

    $nodes = new stdClass();
    foreach ($nodes_status as $status) {
        $node_id = $status["id"];
        $entry = new stdClass();
        $entry->status = (object)$status;
        $entry->config = (object)$NODES[$node_id];
        $nodes->$node_id = $entry;
    }

    $output = new stdClass();
    $output->timestamp = current_iso_timestamp();
    $output->nodes = $nodes;

    echo python_style_json($output) . "\n";
}

function usage(): string
{
    return "usage: check_nodes.php [-h] [--format {table,json}] [--save SAVE]\n";
}

function parse_arguments(array $argv): array
{
    $format = "table";
    $save = null;
    $count = count($argv);

    for ($i = 1; $i < $count; $i++) {
        $argument = $argv[$i];

        if ($argument === "-h" || $argument === "--help") {
            echo usage();
            exit(0);
        }

        if ($argument === "--format" || $argument === "-f" || str_starts_with($argument, "--format=")) {
            if (str_starts_with($argument, "--format=")) {
                $value = substr($argument, strlen("--format="));
            } else {
                if (!isset($argv[$i + 1])) {
                    fwrite(STDERR, usage() . "check_nodes.php: error: argument --format/-f: expected one argument\n");
                    exit(2);
                }
                $value = $argv[++$i];
            }

            if (!in_array($value, ["table", "json"], true)) {
                fwrite(STDERR, usage() . "check_nodes.php: error: argument --format/-f: invalid choice: " . escapeshellarg($value) . " (choose from 'table', 'json')\n");
                exit(2);
            }
            $format = $value;
            continue;
        }

        if ($argument === "--save" || $argument === "-s" || str_starts_with($argument, "--save=")) {
            if (str_starts_with($argument, "--save=")) {
                $save = substr($argument, strlen("--save="));
            } else {
                if (!isset($argv[$i + 1])) {
                    fwrite(STDERR, usage() . "check_nodes.php: error: argument --save/-s: expected one argument\n");
                    exit(2);
                }
                $save = $argv[++$i];
            }
            continue;
        }

        fwrite(STDERR, usage() . "check_nodes.php: error: unrecognized arguments: " . $argument . "\n");
        exit(2);
    }

    return [$format, $save];
}

function main(array $argv): void
{
    global $NODES;

    [$format, $save] = parse_arguments($argv);

    echo "🔍 Prüfe Node-Status...\n";

    $nodes_status = [];
    $node_ids = array_keys($NODES);
    sort($node_ids, SORT_STRING);

    foreach ($node_ids as $node_id) {
        echo "  → " . $node_id . "... ";
        flush();

        $status = check_node_status($node_id);
        $nodes_status[] = $status;
        echo $status["online"] ? "✓\n" : "✗\n";
    }

    if ($format === "table") {
        print_table($nodes_status);
    } else {
        print_json($nodes_status);
    }

    if ($save !== null) {
        $nodes = new stdClass();
        foreach ($nodes_status as $status) {
            $nodes->{$status["id"]} = (object)$status;
        }

        $output = new stdClass();
        $output->timestamp = current_iso_timestamp();
        $output->nodes = $nodes;

        $json = json_encode($output, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES);
        if ($json === false || file_put_contents($save, $json) === false) {
            fwrite(STDERR, "Fehler beim Speichern der Datei: " . $save . "\n");
            exit(1);
        }

        echo "\n💾 Gespeichert: " . $save . "\n";
    }

    $online_count = 0;
    foreach ($nodes_status as $status) {
        if ($status["online"]) {
            $online_count++;
        }
    }

    echo "\n📊 Zusammenfassung: " . $online_count . "/" . count($nodes_status) . " Nodes online\n";
}

main($argv);
