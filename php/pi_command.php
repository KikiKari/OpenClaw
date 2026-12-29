<?php
// abstraction-provenance: {"artifact_sha256": "15b1cbe12eb78b86dd3c3a19c77fad8bc5d6dd24b14e034a9ad2a1fcda0a0847", "source_sha256": "ffeefa4ab4488135ad615b1dd416d3b5b02ee3adba3a07742169cf6b6617c943", "target_language": "php"}
// pi_command.go — portiert nach php
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/pi_command.go
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
const ENV_DOCS_PI_EXECUTABLE = "OPENCLAW_DOCS_I18N_PI_EXECUTABLE";
const ENV_DOCS_PI_ARGS = "OPENCLAW_DOCS_I18N_PI_ARGS";
const ENV_DOCS_PI_PACKAGE_VERSION = "OPENCLAW_DOCS_I18N_PI_PACKAGE_VERSION";
const ENV_DOCS_PI_OMIT_PROVIDER = "OPENCLAW_DOCS_I18N_PI_OMIT_PROVIDER";
const DEFAULT_PI_PACKAGE_VERSION = "0.58.3";

/**
 * Global state to simulate the mutex-protected variables in Go.
 * In PHP, this is per-request unless using a shared memory extension.
 */
$materializedPiRuntimeCommand = null;
$materializedPiRuntimeErr = null;

function resolveDocsPiCommand() {
    global $materializedPiRuntimeCommand, $materializedPiRuntimeErr;

    $executable = trim(getenv(ENV_DOCS_PI_EXECUTABLE));
    if ($executable !== "") {
        return [
            "Executable" => $executable,
            "Args" => preg_split('/\s+/', trim(getenv(ENV_DOCS_PI_ARGS)))
        ];
    }

    $piPath = shell_exec("which pi 2>/dev/null");
    if ($piPath !== null && $piPath !== false) {
        $piPath = trim($piPath);
        if (!shouldMaterializePiRuntime($piPath)) {
            return ["Executable" => $piPath, "Args" => []];
        }
    }

    return ensureMaterializedPiRuntime();
}

function shouldMaterializePiRuntime($piPath) {
    $realPath = $piPath;
    // Simulate filepath.EvalSymlinks
    if (is_link($piPath)) {
        $realPath = readlink($piPath);
    }

    $normalizedPath = str_replace('\\', '/', $realPath);
    return strpos($normalizedPath, "/Projects/pi-mono/") !== false;
}

function ensureMaterializedPiRuntime() {
    global $materializedPiRuntimeCommand, $materializedPiRuntimeErr;

    if ($materializedPiRuntimeErr === null && $materializedPiRuntimeCommand !== null && $materializedPiRuntimeCommand["Executable"] !== "") {
        return $materializedPiRuntimeCommand;
    }

    try {
        $runtimeDir = getMaterializedPiRuntimeDir();
        $cliPath = $runtimeDir . DIRECTORY_SEPARATOR . "node_modules" . DIRECTORY_SEPARATOR . "@mariozechner" . DIRECTORY_SEPARATOR . "pi-coding-agent" . DIRECTORY_SEPARATOR . "dist" . DIRECTORY_SEPARATOR . "cli.js";

        if (!file_exists($cliPath)) {
            if (!is_dir($runtimeDir)) {
                if (!mkdir($runtimeDir, 0755, true)) {
                    throw new Exception("Failed to create directory: $runtimeDir");
                }
            }

            $packageVersion = getMaterializedPiPackageVersion();
            $cmd = "npm install --silent --no-audit --no-fund @mariozechner/pi-coding-agent@$packageVersion";
            
            // Execute npm install in the specific directory
            $output = [];
            $returnVar = 0;
            exec(sprintf("cd %s && %s 2>&1", escapeshellarg($runtimeDir), $cmd), $output, $returnVar);

            if ($returnVar !== 0) {
                $errorMsg = "materialize pi runtime: exit code $returnVar (" . implode("\n", $output) . ")";
                $materializedPiRuntimeErr = $errorMsg;
                throw new Exception($errorMsg);
            }
        }

        $materializedPiRuntimeCommand = [
            "Executable" => "node",
            "Args" => [$cliPath]
        ];
        $materializedPiRuntimeErr = null;
        return $materializedPiRuntimeCommand;

    } catch (Exception $e) {
        $materializedPiRuntimeErr = $e->getMessage();
        throw $e;
    }
}

function getMaterializedPiRuntimeDir() {
    $cacheDir = sys_get_temp_dir();
    // PHP doesn't have a direct os.UserCacheDir(), but we can check common paths
    if (PHP_OS_FAMILY === 'Windows') {
        $cacheDir = getenv('LOCALAPPDATA') ?: sys_get_temp_dir();
    }

    $version = getMaterializedPiPackageVersion();
    return $cacheDir . DIRECTORY_SEPARATOR . "openclaw" . DIRECTORY_SEPARATOR . "docs-i18n" . DIRECTORY_SEPARATOR . "pi-runtime" . DIRECTORY_SEPARATOR . $version;
}

function getMaterializedPiPackageVersion() {
    $version = trim(getenv(ENV_DOCS_PI_PACKAGE_VERSION));
    if ($version !== "") {
        return $version;
    }
    return DEFAULT_PI_PACKAGE_VERSION;
}

function docsPiOmitProvider() {
    $val = strtolower(trim(getenv(ENV_DOCS_PI_OMIT_PROVIDER)));
    return in_array($val, ["1", "true", "yes", "on"]);
}
