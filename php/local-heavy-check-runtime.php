<?php
// abstraction-provenance: {"artifact_sha256": "80c52673f54dd9846b18b5b608d3b17388f864e651f7ac24cdf2c3a913991776", "source_sha256": "468c481d81e0f7be811c3a7f96c82b4c75d15e938a323338baaa6232a5d5235f", "target_language": "php"}
// local-heavy-check-runtime.mjs — portiert nach php
// Quelle: javascript, Manager: local-heavy-check-runtime.mjs
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py
const GIB = 1024 ** 3;
const DEFAULT_LOCAL_GO_GC = "30";
const DEFAULT_LOCAL_GO_MEMORY_LIMIT = "3GiB";
const DEFAULT_LOCAL_TSGO_BUILD_INFO_FILE = ".artifacts/tsgo-cache/root.tsbuildinfo";
const DEFAULT_LOCK_TIMEOUT_MS = 10 * 60 * 1000;
const DEFAULT_LOCK_POLL_MS = 500;
const DEFAULT_LOCK_PROGRESS_MS = 15 * 1000;
const DEFAULT_STALE_LOCK_MS = 30 * 1000;
const DEFAULT_FAST_LOCAL_CHECK_MIN_MEMORY_BYTES = 48 * GIB;
const DEFAULT_FAST_LOCAL_CHECK_MIN_CPUS = 12;

function isLocalCheckEnabled($env): bool
{
    $raw = getField($env, "OPENCLAW_LOCAL_CHECK");
    $raw = $raw === null ? null : strtolower(trim((string) $raw));
    return $raw !== "0" && $raw !== "false";
}

function hasFlag(array $args, string $name): bool
{
    foreach ($args as $arg) {
        $arg = (string) $arg;
        if ($arg === $name || str_starts_with($arg, $name . "=")) {
            return true;
        }
    }

    return false;
}

function applyLocalTsgoPolicy(array $args, $env, $hostResources): array
{
    $nextEnv = toArray($env);
    $nextArgs = array_values($args);
    $defaultProjectRun = count($nextArgs) === 0;

    if (!hasFlag($nextArgs, "--declaration") && !in_array("-d", $nextArgs, true)) {
        insertBeforeSeparator($nextArgs, "--declaration", "false");
    }

    if (!isLocalCheckEnabled($nextEnv)) {
        return ["env" => $nextEnv, "args" => $nextArgs];
    }

    if ($defaultProjectRun) {
        insertBeforeSeparator($nextArgs, "--incremental");
        insertBeforeSeparator(
            $nextArgs,
            "--tsBuildInfoFile",
            $nextEnv["OPENCLAW_TSGO_BUILD_INFO_FILE"] ?? DEFAULT_LOCAL_TSGO_BUILD_INFO_FILE
        );
    }

    if (shouldThrottleLocalHeavyChecks($nextEnv, $hostResources)) {
        insertBeforeSeparator($nextArgs, "--singleThreaded");
        insertBeforeSeparator($nextArgs, "--checkers", "1");

        if (empty($nextEnv["GOGC"])) {
            $nextEnv["GOGC"] = DEFAULT_LOCAL_GO_GC;
        }
        if (empty($nextEnv["GOMEMLIMIT"])) {
            $nextEnv["GOMEMLIMIT"] = DEFAULT_LOCAL_GO_MEMORY_LIMIT;
        }
    }

    if (!empty($nextEnv["OPENCLAW_TSGO_PPROF_DIR"]) && !hasFlag($nextArgs, "--pprofDir")) {
        insertBeforeSeparator($nextArgs, "--pprofDir", $nextEnv["OPENCLAW_TSGO_PPROF_DIR"]);
    }

    return ["env" => $nextEnv, "args" => $nextArgs];
}

function applyLocalOxlintPolicy(array $args, $env, $hostResources): array
{
    $nextEnv = toArray($env);
    $nextArgs = array_values($args);

    insertBeforeSeparator($nextArgs, "--type-aware");
    insertBeforeSeparator($nextArgs, "--tsconfig", "tsconfig.oxlint.json");

    if (
        !hasFlag($nextArgs, "--report-unused-disable-directives") &&
        !hasFlag($nextArgs, "--report-unused-disable-directives-severity")
    ) {
        insertBeforeSeparator($nextArgs, "--report-unused-disable-directives-severity", "error");
    }

    if (shouldThrottleLocalHeavyChecks($nextEnv, $hostResources)) {
        insertBeforeSeparator($nextArgs, "--threads=1");
    }

    return ["env" => $nextEnv, "args" => $nextArgs];
}

function shouldThrottleLocalHeavyChecks($env, $hostResources): bool
{
    if (!isLocalCheckEnabled($env)) {
        return false;
    }

    $mode = readLocalCheckMode($env);
    if ($mode === "throttled") {
        return true;
    }
    if ($mode === "full") {
        return false;
    }

    $resolvedHostResources = resolveHostResources($hostResources);
    return getField($resolvedHostResources, "totalMemoryBytes") < DEFAULT_FAST_LOCAL_CHECK_MIN_MEMORY_BYTES
        || getField($resolvedHostResources, "logicalCpuCount") < DEFAULT_FAST_LOCAL_CHECK_MIN_CPUS;
}

function acquireLocalHeavyCheckLockSync($params): Closure
{
    $env = getField($params, "env") ?? getProcessEnvironment();

    if (!isLocalCheckEnabled($env)) {
        return static function (): void {
        };
    }

    $cwd = (string) getField($params, "cwd", "");
    $commonDir = resolveGitCommonDir($cwd);
    $locksDir = pathJoin($commonDir, "openclaw-local-checks");
    $lockName = getField($params, "lockName") ?? "heavy-check";
    $lockDir = pathJoin($locksDir, $lockName . ".lock");
    $ownerPath = pathJoin($lockDir, "owner.json");
    $timeoutMs = readPositiveInt(
        getField($env, "OPENCLAW_HEAVY_CHECK_LOCK_TIMEOUT_MS"),
        DEFAULT_LOCK_TIMEOUT_MS
    );
    $pollMs = readPositiveInt(
        getField($env, "OPENCLAW_HEAVY_CHECK_LOCK_POLL_MS"),
        DEFAULT_LOCK_POLL_MS
    );
    $progressMs = readPositiveInt(
        getField($env, "OPENCLAW_HEAVY_CHECK_LOCK_PROGRESS_MS"),
        DEFAULT_LOCK_PROGRESS_MS
    );
    $staleLockMs = readPositiveInt(
        getField($env, "OPENCLAW_HEAVY_CHECK_STALE_LOCK_MS"),
        DEFAULT_STALE_LOCK_MS
    );
    $startedAt = nowMilliseconds();
    $waitingLogged = false;
    $lastProgressAt = 0;

    mkdirRecursive($locksDir);
    if (empty(getField($params, "lockName"))) {
        cleanupLegacyLockDirs($locksDir, $staleLockMs);
    }

    while (true) {
        if (@mkdir($lockDir)) {
            try {
                writeOwnerFile($ownerPath, [
                    "pid" => getmypid(),
                    "tool" => getField($params, "toolName"),
                    "cwd" => getField($params, "cwd"),
                    "hostname" => gethostname() ?: "",
                    "createdAt" => gmdate("Y-m-d\TH:i:s") . "." . sprintf("%03d", (int) ((microtime(true) * 1000) % 1000)) . "Z",
                ]);
            } catch (Throwable $error) {
                throw $error;
            }

            return static function () use ($lockDir): void {
                removeRecursive($lockDir);
            };
        }

        if (!is_dir($lockDir)) {
            throw new RuntimeException("Unable to create local heavy-check lock directory: " . $lockDir);
        }

        $owner = readOwnerFile($ownerPath);
        if (shouldReclaimLock([
            "owner" => $owner,
            "lockDir" => $lockDir,
            "staleLockMs" => $staleLockMs,
        ])) {
            removeRecursive($lockDir);
            continue;
        }

        $elapsedMs = nowMilliseconds() - $startedAt;
        if ($elapsedMs >= $timeoutMs) {
            $ownerLabel = describeOwner($owner);
            throw new RuntimeException(
                "[" . getField($params, "toolName", "") . "] timed out waiting for the local heavy-check lock at "
                . $lockDir
                . ($ownerLabel !== "" ? " (" . $ownerLabel . ")" : "")
                . ". If no local heavy checks are still running, remove the stale lock and retry."
            );
        }

        if (!$waitingLogged) {
            $ownerLabel = describeOwner($owner);
            fwrite(
                STDERR,
                "[" . getField($params, "toolName", "") . "] queued behind the local heavy-check lock"
                . ($ownerLabel !== "" ? " held by " . $ownerLabel : "")
                . "...\n"
            );
            $waitingLogged = true;
            $lastProgressAt = nowMilliseconds();
        } elseif (nowMilliseconds() - $lastProgressAt >= $progressMs) {
            $ownerLabel = describeOwner($owner);
            fwrite(
                STDERR,
                "[" . getField($params, "toolName", "") . "] still waiting "
                . formatElapsedMs($elapsedMs)
                . " for the local heavy-check lock"
                . ($ownerLabel !== "" ? " held by " . $ownerLabel : "")
                . "...\n"
            );
            $lastProgressAt = nowMilliseconds();
        }

        usleep($pollMs * 1000);
    }
}

function resolveGitCommonDir(string $cwd): string
{
    $descriptors = [
        0 => ["file", "/dev/null", "r"],
        1 => ["pipe", "w"],
        2 => ["file", "/dev/null", "w"],
    ];

    $process = @proc_open(
        ["git", "rev-parse", "--git-common-dir"],
        $descriptors,
        $pipes,
        $cwd
    );

    if (is_resource($process)) {
        $stdout = stream_get_contents($pipes[1]);
        fclose($pipes[1]);
        $status = proc_close($process);

        if ($status === 0) {
            $raw = trim($stdout);
            if ($raw !== "") {
                return pathResolve($cwd, $raw);
            }
        }
    }

    return pathJoin($cwd, ".git");
}

function cleanupLegacyLockDirs(string $locksDir, int $staleLockMs): void
{
    foreach (["test"] as $legacyLockName) {
        $legacyLockDir = pathJoin($locksDir, $legacyLockName . ".lock");
        if (!file_exists($legacyLockDir) && !is_link($legacyLockDir)) {
            continue;
        }

        $owner = readOwnerFile(pathJoin($legacyLockDir, "owner.json"));
        if (shouldReclaimLock([
            "owner" => $owner,
            "lockDir" => $legacyLockDir,
            "staleLockMs" => $staleLockMs,
        ])) {
            removeRecursive($legacyLockDir);
        }
    }
}

function insertBeforeSeparator(array &$args, ...$items): void
{
    if (count($items) > 0 && hasFlag($args, (string) $items[0])) {
        return;
    }

    $separatorIndex = array_search("--", $args, true);
    $insertIndex = $separatorIndex === false ? count($args) : $separatorIndex;
    array_splice($args, $insertIndex, 0, $items);
}

function readLocalCheckMode($env): string
{
    $raw = getField($env, "OPENCLAW_LOCAL_CHECK_MODE");
    $raw = $raw === null ? null : strtolower(trim((string) $raw));

    if ($raw === "throttled" || $raw === "low-memory") {
        return "throttled";
    }
    if ($raw === "full" || $raw === "fast") {
        return "full";
    }

    // Keep local heavy checks conservative by default. Developers can still opt
    // into full-speed runs explicitly with OPENCLAW_LOCAL_CHECK_MODE=full.
    return "throttled";
}

function resolveHostResources($hostResources): array
{
    if ($hostResources) {
        return toArray($hostResources);
    }

    return [
        "totalMemoryBytes" => getTotalMemoryBytes(),
        "logicalCpuCount" => getLogicalCpuCount(),
    ];
}

function readPositiveInt($rawValue, int $fallback): int
{
    if ($rawValue === null || !preg_match('/^\s*([+-]?\d+)/', (string) $rawValue, $matches)) {
        return $fallback;
    }

    $parsed = (int) $matches[1];
    return $parsed > 0 ? $parsed : $fallback;
}

function writeOwnerFile(string $ownerPath, array $owner): void
{
    $json = json_encode($owner, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
    if ($json === false || file_put_contents($ownerPath, $json . "\n") === false) {
        throw new RuntimeException("Unable to write lock owner file: " . $ownerPath);
    }
}

function readOwnerFile(string $ownerPath)
{
    $contents = @file_get_contents($ownerPath);
    if ($contents === false) {
        return null;
    }

    $owner = json_decode($contents);
    return json_last_error() === JSON_ERROR_NONE ? $owner : null;
}

function shouldReclaimLock($params): bool
{
    $owner = getField($params, "owner");
    $lockDir = (string) getField($params, "lockDir", "");
    $staleLockMs = (int) getField($params, "staleLockMs", DEFAULT_STALE_LOCK_MS);

    if ($owner !== null && is_numeric(getField($owner, "pid")) && is_int(getField($owner, "pid"))) {
        return !isProcessAlive(getField($owner, "pid"));
    }

    $stats = @stat($lockDir);
    if ($stats !== false) {
        return nowMilliseconds() - ($stats["mtime"] * 1000) >= $staleLockMs;
    }

    return true;
}

function isProcessAlive(int $pid): bool
{
    if (function_exists("posix_kill")) {
        if (@posix_kill($pid, 0)) {
            return true;
        }

        return function_exists("posix_get_last_error") && posix_get_last_error() === 1;
    }

    return is_dir("/proc/" . $pid);
}

function describeOwner($owner): string
{
    if ($owner === null || (!is_object($owner) && !is_array($owner))) {
        return "";
    }

    $toolValue = getField($owner, "tool");
    $pidValue = getField($owner, "pid");
    $cwdValue = getField($owner, "cwd");

    $tool = is_string($toolValue) ? $toolValue : "unknown-tool";
    $pid = is_numeric($pidValue) && !is_string($pidValue) ? "pid " . $pidValue : "unknown pid";
    $cwd = is_string($cwdValue) ? $cwdValue : "unknown cwd";

    return $tool . ", " . $pid . ", cwd " . $cwd;
}

function formatElapsedMs(int $elapsedMs): string
{
    if ($elapsedMs < 1000) {
        return $elapsedMs . "ms";
    }

    $seconds = $elapsedMs / 1000;
    if ($seconds < 60) {
        $decimals = $seconds >= 10 ? 0 : 1;
        return number_format($seconds, $decimals, ".", "") . "s";
    }

    $minutes = (int) floor($seconds / 60);
    $remainderSeconds = (int) floor(($seconds % 60) + 0.5);
    return $minutes . "m " . $remainderSeconds . "s";
}

function getField($value, string $key, $default = null)
{
    if (is_array($value)) {
        return array_key_exists($key, $value) ? $value[$key] : $default;
    }

    if (is_object($value)) {
        return property_exists($value, $key) ? $value->$key : $default;
    }

    return $default;
}

function toArray($value): array
{
    if (is_array($value)) {
        return $value;
    }

    if (is_object($value)) {
        return get_object_vars($value);
    }

    return [];
}

function getProcessEnvironment(): array
{
    $environment = getenv();
    if (!is_array($environment)) {
        $environment = [];
    }

    return array_merge($environment, $_ENV ?? [], $_SERVER ?? []);
}

function getTotalMemoryBytes(): int
{
    if (is_readable("/proc/meminfo")) {
        $contents = file_get_contents("/proc/meminfo");
        if ($contents !== false && preg_match('/^MemTotal:\s+(\d+)\s+kB/im', $contents, $matches)) {
            return (int) $matches[1] * 1024;
        }
    }

    return 0;
}

function getLogicalCpuCount(): int
{
    if (is_readable("/proc/cpuinfo")) {
        $contents = file_get_contents("/proc/cpuinfo");
        if ($contents !== false) {
            preg_match_all('/^processor\s*:/m', $contents, $matches);
            if (count($matches[0]) > 0) {
                return count($matches[0]);
            }
        }
    }

    return 1;
}

function nowMilliseconds(): int
{
    return (int) floor(microtime(true) * 1000);
}

function pathJoin(string ...$parts): string
{
    $path = implode(DIRECTORY_SEPARATOR, array_filter($parts, static fn($part) => $part !== ""));
    return preg_replace('#' . preg_quote(DIRECTORY_SEPARATOR, '#') . '+#', DIRECTORY_SEPARATOR, $path) ?? $path;
}

function pathResolve(string $base, string $path): string
{
    if ($path === "" || $path[0] !== DIRECTORY_SEPARATOR) {
        $path = rtrim($base, DIRECTORY_SEPARATOR) . DIRECTORY_SEPARATOR . $path;
    }

    $segments = [];
    foreach (explode(DIRECTORY_SEPARATOR, $path) as $segment) {
        if ($segment === "" || $segment === ".") {
            continue;
        }
        if ($segment === "..") {
            array_pop($segments);
        } else {
            $segments[] = $segment;
        }
    }

    return DIRECTORY_SEPARATOR . implode(DIRECTORY_SEPARATOR, $segments);
}

function mkdirRecursive(string $directory): void
{
    if (is_dir($directory)) {
        return;
    }

    if (!@mkdir($directory, 0777, true) && !is_dir($directory)) {
        throw new RuntimeException("Unable to create directory: " . $directory);
    }
}

function removeRecursive(string $path): void
{
    if (is_link($path) || is_file($path)) {
        @unlink($path);
        return;
    }

    if (!is_dir($path)) {
        return;
    }

    $iterator = new FilesystemIterator($path, FilesystemIterator::SKIP_DOTS);
    foreach ($iterator as $entry) {
        removeRecursive($entry->getPathname());
    }

    @rmdir($path);
}
