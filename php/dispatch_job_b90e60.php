<?php
// abstraction-provenance: {"artifact_sha256": "0178ec64e1b06e8f95d9bb1a161e4ca44f5139d04d402a000e27995b537d1fe8", "source_sha256": "b90e6088073aafc8bfc77b52ab627566c84180d458ce85805f058c9c9482dc0a", "target_language": "php"}
// dispatch_job.py — portiert nach php
// Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/dispatch_job.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
/**
 * Job Dispatcher - Verteilt Jobs auf passende Nodes
 */

const NODES = [
    "node1" => ["always_available" => true, "capacity" => "medium", "priority" => 3, "description" => "Gateway"],
    "node2" => ["always_available" => false, "capacity" => "high", "priority" => 1, "description" => "ARM Server"],
    "node3" => ["always_available" => false, "capacity" => "medium", "priority" => 4, "description" => "AMD Server"],
    "node4" => ["always_available" => false, "capacity" => "low", "priority" => 5, "device" => "Redmi Note 11S"],
    "node5" => ["always_available" => false, "capacity" => "high", "priority" => 2, "device" => "openclaw-node5-abstractions (Lenovo)"],
    "node6" => ["always_available" => false, "device" => "Lenovo (Docker)"],
];

const NODE_NAMES = [
    "node2" => ["openclaw-node2", "arm64-node", "v2202604104722449961", "v2202604104722449961.taild25fea.ts.net", "100.82.198.122"],
    "node3" => ["openclaw-node3", "openclaw-node3.taild25fea.ts.net", "100.73.154.125"],
    "node4" => ["openclaw-node4", "redmi-note-11s", "redmi-note-11s.taild25fea.ts.net", "100.94.134.39"],
    "node5" => ["openclaw-node5-abstractions", "7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202"],
    "node6" => ["openclaw-node6"],
];

/** Arbeitsvolumen: Dateigröße × Anzahl der Zielsprachen. */
function _job_weight_bytes(string $script_path, int $target_langs_count): int
{
    $size = filesize($script_path);
    if ($size === false) {
        throw new RuntimeException("Unable to determine file size: " . $script_path);
    }
    return $size * $target_langs_count;
}

function python_string($value): string
{
    if ($value === null) {
        return "None";
    }
    if ($value === true) {
        return "True";
    }
    if ($value === false) {
        return "False";
    }
    if (is_array($value)) {
        return "Array";
    }
    if (is_object($value)) {
        return "Object";
    }
    return (string)$value;
}

/** Return mapped OpenClaw connection states; null indicates lookup failure. */
function fetch_node_status(): ?array
{
    $descriptors = [
        0 => ["pipe", "r"],
        1 => ["pipe", "w"],
        2 => ["pipe", "w"],
    ];

    $process = @proc_open(
        ["openclaw", "nodes", "status", "--json"],
        $descriptors,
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
    $start = microtime(true);
    $timedOut = false;
    $exitCode = null;

    while (true) {
        $status = proc_get_status($process);
        if (!$status["running"] && $exitCode === null && $status["exitcode"] !== -1) {
            $exitCode = $status["exitcode"];
        }

        $read = [];
        if (!feof($pipes[1])) {
            $read[] = $pipes[1];
        }
        if (!feof($pipes[2])) {
            $read[] = $pipes[2];
        }

        if (!$status["running"] && count($read) === 0) {
            break;
        }

        if (microtime(true) - $start >= 10) {
            $timedOut = true;
            proc_terminate($process);
            break;
        }

        if (count($read) > 0) {
            $write = null;
            $except = null;
            $selected = @stream_select($read, $write, $except, 0, 200000);
            if ($selected !== false && $selected > 0) {
                foreach ($read as $stream) {
                    $chunk = fread($stream, 8192);
                    if ($chunk !== false && $chunk !== "") {
                        if ($stream === $pipes[1]) {
                            $stdout .= $chunk;
                        } else {
                            $stderr .= $chunk;
                        }
                    }
                }
            }
        } else {
            usleep(10000);
        }
    }

    if ($timedOut) {
        usleep(100000);
        proc_terminate($process, 9);
    }

    foreach ([1, 2] as $index) {
        if (is_resource($pipes[$index])) {
            $remaining = stream_get_contents($pipes[$index]);
            if ($remaining !== false) {
                if ($index === 1) {
                    $stdout .= $remaining;
                } else {
                    $stderr .= $remaining;
                }
            }
            fclose($pipes[$index]);
        }
    }

    $closeCode = proc_close($process);
    if ($exitCode === null) {
        $exitCode = $closeCode;
    }

    if ($timedOut || $exitCode !== 0) {
        return null;
    }

    $payload = json_decode($stdout);
    if (!is_object($payload) || !isset($payload->nodes) || !is_array($payload->nodes)) {
        return null;
    }

    $states = [];
    foreach (NODE_NAMES as $node => $_aliases) {
        $states[$node] = false;
    }

    foreach ($payload->nodes as $item) {
        if (!is_object($item)) {
            continue;
        }

        $names = [];
        foreach (["displayName", "nodeId", "remoteIp"] as $key) {
            $value = property_exists($item, $key) ? $item->$key : "";
            $names[] = strtolower(python_string($value));
        }

        foreach (NODE_NAMES as $node => $aliases) {
            if (count(array_intersect($names, $aliases)) > 0
                && property_exists($item, "connected")
                && $item->connected === true) {
                $states[$node] = true;
            }
        }
    }

    $states["node1"] = true; // successful Gateway status request
    return $states;
}

class JobDispatcher
{
    /** Bewertet Job-Gewicht */
    public function get_job_weight(string $script_path, int $target_langs_count = 1): string
    {
        if (!file_exists($script_path)) {
            return "medium";
        }

        $total_work = _job_weight_bytes($script_path, $target_langs_count);

        if ($total_work > 50000) { // > 50KB
            return "heavy";
        } elseif ($total_work > 10000) { // > 10KB
            return "medium";
        }
        return "light";
    }

    /** Wählt besten Node basierend auf Job-Gewicht */
    public function select_node(string $job_weight): ?string
    {
        if ($job_weight === "heavy") {
            $preferred = ["node1", "node2", "node5", "node6"];
        } elseif ($job_weight === "medium") {
            $preferred = ["node1", "node2", "node3", "node6"];
        } elseif ($job_weight === "light") {
            $preferred = ["node2", "node1", "node3", "node4"];
        } else {
            throw new ValueError("Unknown job weight: " . $job_weight);
        }

        $states = fetch_node_status();
        foreach ($preferred as $node_id) {
            if ($states !== null && ($states[$node_id] ?? false)) {
                return $node_id;
            }
        }
        return null; // no verified reachable node
    }

    /** Use the live connection state rather than static availability. */
    public function check_node_available(string $node_id): bool
    {
        $states = fetch_node_status();
        return (bool)($states !== null && ($states[$node_id] ?? false));
    }

    public function execute_translation(array $job, $transport): string
    {
        return execute_translation($job, $transport);
    }

    /** Check Node4 (Redmi). */
    public function _check_mobile_online(): bool
    {
        return $this->check_node_available("node4");
    }

    /** Dispatched Job und gibt Info zurück */
    public function dispatch(
        string $job_script,
        ?array $target_langs = null,
        ?string $source_text = null,
        ?string $source_language = null
    ): array {
        if ($target_langs === null) {
            $target_langs = ["perl5"];
        }

        $weight = $this->get_job_weight($job_script, count($target_langs));
        $selected_node = $this->select_node($weight);
        $translation_jobs = [];

        foreach ($target_langs as $language) {
            $job = [
                "job_id" => generate_uuid_v4(),
                "source" => $job_script,
                "target_language" => $language,
                "selected_node" => $selected_node,
            ];
            if ($source_text !== null) {
                $job["source_text"] = $source_text;
            }
            if ($source_language !== null) {
                $job["source_language"] = $source_language;
            }
            $translation_jobs[] = $job;
        }

        return [
            "job" => $job_script,
            "weight" => $weight,
            "selected_node" => $selected_node,
            "target_langs" => $target_langs,
            "translation_jobs" => $translation_jobs,
            "status" => $selected_node ? "selected" : "unavailable",
        ];
    }
}

function generate_uuid_v4(): string
{
    $bytes = random_bytes(16);
    $bytes[6] = chr((ord($bytes[6]) & 0x0f) | 0x40);
    $bytes[8] = chr((ord($bytes[8]) & 0x3f) | 0x80);
    $hex = bin2hex($bytes);
    return substr($hex, 0, 8) . "-" .
        substr($hex, 8, 4) . "-" .
        substr($hex, 12, 4) . "-" .
        substr($hex, 16, 4) . "-" .
        substr($hex, 20);
}

/** Execute via a supplied transport and verify its result belongs to the job. */
function execute_translation(array $job, $transport): string
{
    if (empty($job["selected_node"]) || $transport === null) {
        throw new RuntimeException("no verified node or authorized translation transport");
    }
    if (!is_callable($transport)) {
        throw new TypeError("transport must be callable");
    }

    $response = $transport($job);
    if (!is_array($response)) {
        throw new ValueError("invalid transport response");
    }

    foreach (["job_id", "selected_node", "target_language"] as $key) {
        if (($response[$key] ?? null) !== ($job[$key] ?? null)) {
            throw new ValueError("transport response does not match job");
        }
    }

    $code = $response["code"] ?? null;
    if (($response["status"] ?? null) !== "ok"
        || !is_string($code)
        || trim($code) === "") {
        throw new ValueError("translation did not complete with code");
    }

    return $code;
}

/** Erstellt eine Node-Auswahl und je (Skript, Sprache) einen Auftrag. */
function dispatch_abstraction_job(string $job_script, array $target_langs): array
{
    $dispatcher = new JobDispatcher();
    return $dispatcher->dispatch($job_script, $target_langs);
}

function print_cli_usage(string $program): void
{
    echo "usage: {$program} --job JOB [--langs LANGS] [--weight {light,medium,heavy}] [--execute]\n";
    echo "Dispatch job to optimal node\n\n";
    echo "options:\n";
    echo "  -h, --help            show this help message and exit\n";
    echo "  -j JOB, --job JOB     Path to job script\n";
    echo "  -l LANGS, --langs LANGS\n";
    echo "                        Comma-separated target languages (default: perl5)\n";
    echo "  -w WEIGHT, --weight WEIGHT\n";
    echo "                        Force job weight (light, medium, heavy)\n";
    echo "  -x, --execute         Actually execute on selected node\n";
}

function cli_error(string $message, string $program): int
{
    fwrite(STDERR, "{$program}: error: {$message}\n");
    return 2;
}

function main(array $argv): int
{
    $program = $argv[0] ?? "dispatch_job.php";
    $job = null;
    $langs = "perl5";
    $weight = null;
    $execute = false;

    for ($i = 1; $i < count($argv); $i++) {
        $arg = $argv[$i];

        if ($arg === "--help" || $arg === "-h") {
            print_cli_usage($program);
            return 0;
        } elseif ($arg === "--execute" || $arg === "-x") {
            $execute = true;
        } elseif (in_array($arg, ["--job", "-j", "--langs", "-l", "--weight", "-w"], true)) {
            if (!isset($argv[$i + 1])) {
                return cli_error("argument {$arg}: expected one argument", $program);
            }
            $value = $argv[++$i];

            if ($arg === "--job" || $arg === "-j") {
                $job = $value;
            } elseif ($arg === "--langs" || $arg === "-l") {
                $langs = $value;
            } else {
                if (!in_array($value, ["light", "medium", "heavy"], true)) {
                    return cli_error("argument {$arg}: invalid choice: '{$value}' (choose from 'light', 'medium', 'heavy')", $program);
                }
                $weight = $value;
            }
        } elseif (str_starts_with($arg, "--job=")) {
            $job = substr($arg, 6);
        } elseif (str_starts_with($arg, "--langs=")) {
            $langs = substr($arg, 8);
        } elseif (str_starts_with($arg, "--weight=")) {
            $value = substr($arg, 9);
            if (!in_array($value, ["light", "medium", "heavy"], true)) {
                return cli_error("argument --weight: invalid choice: '{$value}' (choose from 'light', 'medium', 'heavy')", $program);
            }
            $weight = $value;
        } else {
            return cli_error("unrecognized arguments: {$arg}", $program);
        }
    }

    if ($job === null) {
        return cli_error("the following arguments are required: --job/-j", $program);
    }

    if (!file_exists($job)) {
        echo "❌ Job not found: {$job}\n";
        return 1;
    }

    $dispatcher = new JobDispatcher();
    $target_langs = explode(",", $langs);

    if ($weight === null) {
        $weight = $dispatcher->get_job_weight($job, count($target_langs));
    }

    $selected_node = $dispatcher->select_node($weight);
    $size = filesize($job);
    if ($size === false) {
        $size = 0;
    }

    echo "📦 Job Dispatch Information\n";
    echo str_repeat("=", 50) . "\n";
    echo "Job: {$job}\n";
    echo "Size: {$size} bytes\n";
    echo "Target langs: " . implode(", ", $target_langs) . "\n";
    echo "Job weight: {$weight}\n";
    echo "Selected node: " . ($selected_node ?? "None") . "\n";
    echo str_repeat("=", 50) . "\n";

    if ($execute) {
        fwrite(STDERR, "\nTranslation dispatch on " . ($selected_node ?? "None") . " is not implemented.\n");
        return 1;
    }

    echo "\n💡 To execute: {$program} --job {$job} --execute\n";
    return 0;
}

/** Only count live, device-bound attempts, never historic completions. */
function gateway_pass_limit($node, $available, $current, $busy): int
{
    if (!array_key_exists($node, NODES)
        || !is_array($available)
        || !array_key_exists($node, $available)
        || $available[$node] !== true) {
        return 0;
    }

    $nodeIds = $available["node_ids"] ?? [];
    $device = is_array($nodeIds) ? ($nodeIds[$node] ?? null) : null;
    if (!$device || $device !== $current
        || !(is_int($busy) || is_bool($busy))
        || $busy < 0) {
        return 0;
    }

    return max(0, 4 - (int)$busy);
}

if (PHP_SAPI === "cli"
    && isset($_SERVER["SCRIPT_FILENAME"])
    && realpath($_SERVER["SCRIPT_FILENAME"]) === __FILE__) {
    exit(main($argv));
}
