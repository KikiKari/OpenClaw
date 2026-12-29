<?php
// abstraction-provenance: {"artifact_sha256": "495bb69f829a5c6fdd6ed9979ea9c1aa8652efe892f6aba827bad601731d97ce", "source_sha256": "0b3b4e977484499686a551fd17362105a07e941ccf1ee3c89f3678f47a91415e", "target_language": "php"}
// github_publisher.py — portiert nach php
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/github_publisher.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
const LANGUAGES = [
    "perl5", "powershell", "perl6", "tcl", "javascript", "ruby", "python",
    "lua", "shell", "go", "java", "c", "cpp", "php", "fsharp", "css"
];

function github_publisher_open($opener, array $request, int $timeout = 60)
{
    if ($opener !== null) {
        return $opener($request, $timeout);
    }

    $headers = [];
    foreach ($request["headers"] ?? [] as $name => $value) {
        $headers[] = $name . ": " . $value;
    }

    $options = [
        "http" => [
            "method" => $request["method"] ?? "GET",
            "header" => implode("\r\n", $headers),
            "timeout" => $timeout,
            "ignore_errors" => true,
        ],
    ];

    if (isset($request["body"])) {
        $options["http"]["content"] = $request["body"];
    }

    $context = stream_context_create($options);
    $body = @file_get_contents($request["url"], false, $context);
    if ($body === false) {
        throw new RuntimeException("HTTP request failed");
    }

    $status = 0;
    foreach ($http_response_header ?? [] as $header) {
        if (preg_match('/^HTTP\/\S+\s+(\d+)/', $header, $matches)) {
            $status = (int)$matches[1];
        }
    }

    return ["body" => $body, "status" => $status];
}

function github_publisher_response_body($response): string
{
    if (is_string($response)) {
        return $response;
    }
    if (is_array($response) && isset($response["body"]) && is_string($response["body"])) {
        return $response["body"];
    }
    if (is_object($response) && isset($response->body) && is_string($response->body)) {
        return $response->body;
    }
    if (is_resource($response)) {
        $body = stream_get_contents($response);
        return $body === false ? "" : $body;
    }
    if (is_object($response) && method_exists($response, "getBody")) {
        return (string)$response->getBody();
    }
    return "";
}

function github_publisher_response_status($response): int
{
    if (is_array($response) && isset($response["status"])) {
        return (int)$response["status"];
    }
    if (is_object($response) && isset($response->status)) {
        return (int)$response->status;
    }
    return 0;
}

function github_publisher_json($response)
{
    $decoded = json_decode(github_publisher_response_body($response), true);
    if (json_last_error() !== JSON_ERROR_NONE) {
        throw new UnexpectedValueException("Invalid JSON response");
    }
    return $decoded;
}

function flush_observer_outbox(&$state, $save): bool
{
    if (!isset($state["observer_commit_outbox"])) {
        $state["observer_commit_outbox"] = [];
    }
    $pending =& $state["observer_commit_outbox"];

    if (!is_array($pending) || (array_values($pending) !== $pending && $pending !== [])) {
        throw new ValueError("invalid observer outbox");
    }
    if (!$pending) {
        return true;
    }

    $modulePath = dirname(__DIR__, 3) . "/work/abstractions-observer/observation_queue.py";
    try {
        if (!is_file($modulePath)) {
            return false;
        }

        while ($pending) {
            $sha = (string)$pending[0];
            $script = <<<'PY'
import importlib.util
import sys
path, commit = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("abstractions_observation_queue", path)
if spec is None or spec.loader is None:
    raise RuntimeError("unable to load observation queue")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
module.enqueue("KikiKari/OpenClaw", commit, "gateway1-abstractions")
PY;
            $command = ["python3", "-c", $script, $modulePath, $sha];
            $process = @proc_open(
                $command,
                [0 => ["pipe", "r"], 1 => ["file", "/dev/null", "w"], 2 => ["file", "/dev/null", "w"]],
                $pipes
            );
            if (!is_resource($process)) {
                return false;
            }
            fclose($pipes[0]);
            $status = proc_close($process);
            if ($status !== 0) {
                return false;
            }

            array_shift($pending);
            $save($state);
        }
        return true;
    } catch (Throwable $error) {
        return false;
    }
}

function remember_publication($response, &$state, $save): bool
{
    $commit = is_array($response) ? ($response["commit"] ?? null) : null;
    $sha = is_array($commit) ? ($commit["sha"] ?? null) : null;
    if (!is_string($sha) || !preg_match('/^[0-9a-f]{40}$/', $sha)) {
        throw new ValueError("missing publication commit");
    }

    if (!isset($state["observer_commit_outbox"])) {
        $state["observer_commit_outbox"] = [];
    }
    if (!is_array($state["observer_commit_outbox"])) {
        throw new ValueError("invalid observer outbox");
    }
    if (!in_array($sha, $state["observer_commit_outbox"], true)) {
        $state["observer_commit_outbox"][] = $sha;
        $save($state);
    }

    return flush_observer_outbox($state, $save);
}

function reconcile_uncertain(&$state, $save, array $headers, $opener = null): void
{
    if (!isset($state["observer_uncertain_publications"])) {
        $state["observer_uncertain_publications"] = [];
    }
    $pending =& $state["observer_uncertain_publications"];
    if (!is_array($pending)) {
        throw new ValueError("invalid uncertain publications");
    }

    $base = "https://api.github.com/repos/KikiKari/OpenClaw/";
    foreach (array_keys($pending) as $name) {
        $digest = $pending[$name];
        try {
            $query = http_build_query(
                ["sha" => "gateway1-abstractions", "path" => $name, "per_page" => 1],
                "",
                "&",
                PHP_QUERY_RFC3986
            );
            $response = github_publisher_open($opener, [
                "url" => $base . "commits?" . $query,
                "headers" => $headers,
                "method" => "GET",
            ]);
            $commits = github_publisher_json($response);
            if (!$commits) {
                continue;
            }

            $sha = is_array($commits[0] ?? null) ? ($commits[0]["sha"] ?? "") : "";
            if (!is_string($sha) || !preg_match('/^[0-9a-f]{40}$/', $sha)) {
                continue;
            }

            $url = $base . "contents/" . str_replace("%2F", "/", rawurlencode($name)) . "?ref=" . $sha;
            $response = github_publisher_open($opener, [
                "url" => $url,
                "headers" => $headers,
                "method" => "GET",
            ]);
            $item = github_publisher_json($response);
            if (!is_array($item) || ($item["encoding"] ?? null) !== "base64") {
                continue;
            }

            $data = base64_decode((string)($item["content"] ?? ""), false);
            if ($data === false || hash("sha256", $data) !== $digest) {
                continue;
            }

            remember_publication(["commit" => ["sha" => $sha]], $state, $save);
            unset($pending[$name]);
            $save($state);
        } catch (Throwable $error) {
            continue;
        }
    }
}

function mark_uncertain(string $name, string $digest, &$state, $save): void
{
    if (!isset($state["observer_uncertain_publications"])) {
        $state["observer_uncertain_publications"] = [];
    }
    if (!is_array($state["observer_uncertain_publications"])) {
        throw new ValueError("invalid uncertain publications");
    }

    $markers =& $state["observer_uncertain_publications"];
    if (array_key_exists($name, $markers) && $markers[$name] !== $digest) {
        throw new ValueError("previous publication result remains unknown");
    }
    $markers[$name] = $digest;
    $save($state);
}

function clear_uncertain(string $name, &$state, $save): void
{
    if (!isset($state["observer_uncertain_publications"])) {
        $state["observer_uncertain_publications"] = [];
    }
    if (!is_array($state["observer_uncertain_publications"])) {
        throw new ValueError("invalid uncertain publications");
    }
    unset($state["observer_uncertain_publications"][$name]);
    $save($state);
}

function github_publisher_run(array $command, int $timeout, bool $capture = false): string
{
    $descriptors = [
        0 => ["pipe", "r"],
        1 => ["pipe", "w"],
        2 => ["pipe", "w"],
    ];
    $process = proc_open($command, $descriptors, $pipes);
    if (!is_resource($process)) {
        throw new RuntimeException("Unable to start process");
    }

    fclose($pipes[0]);
    stream_set_blocking($pipes[1], false);
    stream_set_blocking($pipes[2], false);
    $stdout = "";
    $stderr = "";
    $start = microtime(true);

    while (true) {
        $stdout .= stream_get_contents($pipes[1]);
        $stderr .= stream_get_contents($pipes[2]);
        $status = proc_get_status($process);
        if (!$status["running"]) {
            break;
        }
        if (microtime(true) - $start > $timeout) {
            proc_terminate($process, 9);
            fclose($pipes[1]);
            fclose($pipes[2]);
            proc_close($process);
            throw new RuntimeException("Process timed out");
        }
        usleep(10000);
    }

    $stdout .= stream_get_contents($pipes[1]);
    $stderr .= stream_get_contents($pipes[2]);
    fclose($pipes[1]);
    fclose($pipes[2]);
    $exitCode = proc_close($process);

    if ($exitCode !== 0) {
        throw new RuntimeException("Process failed: " . $stderr);
    }
    return $capture ? $stdout : "";
}

function github_publisher_is_symlink(string $path): bool
{
    return is_link($path);
}

function github_publisher_python_stem_suffix(string $name): array
{
    if ($name === "." || $name === "..") {
        return [$name, ""];
    }
    $dot = strrpos($name, ".");
    if ($dot === false || $dot === 0) {
        return [$name, ""];
    }
    return [substr($name, 0, $dot), substr($name, $dot)];
}

function synchronize_checkout($root, string $remote = "https://github.com/KikiKari/OpenClaw.git",
                              string $branch = "gateway1-abstractions"): array
{
    $resolvedRoot = realpath($root);
    if ($resolvedRoot === false || !is_dir($resolvedRoot)) {
        throw new ValueError("invalid checkout root");
    }

    $tmp = sys_get_temp_dir() . DIRECTORY_SEPARATOR . "abstractions-snapshot-" . bin2hex(random_bytes(8));
    if (!mkdir($tmp, 0700)) {
        throw new RuntimeException("Unable to create temporary directory");
    }

    try {
        $snapshot = $tmp . DIRECTORY_SEPARATOR . "repo";
        github_publisher_run([
            "git", "clone", "--quiet", "--depth=1", "--single-branch",
            "--branch", $branch, "--", $remote, $snapshot
        ], 300);

        $revision = trim(github_publisher_run(
            ["git", "-C", $snapshot, "rev-parse", "HEAD"],
            30,
            true
        ));

        $counts = [];
        $languages = LANGUAGES;
        sort($languages, SORT_STRING);

        foreach ($languages as $language) {
            $source = $snapshot . DIRECTORY_SEPARATOR . $language;
            $target = $resolvedRoot . DIRECTORY_SEPARATOR . $language;

            if (github_publisher_is_symlink($source) || github_publisher_is_symlink($target)) {
                throw new ValueError("language directory is a symlink");
            }
            if (file_exists($source) && !is_dir($source)) {
                throw new ValueError("invalid remote language directory");
            }
            if (!is_dir($target) && !mkdir($target, 0777, true) && !is_dir($target)) {
                throw new RuntimeException("Unable to create language directory");
            }

            $known = [];
            $targetEntries = scandir($target);
            if ($targetEntries === false) {
                throw new RuntimeException("Unable to read language directory");
            }
            foreach ($targetEntries as $entry) {
                if ($entry === "." || $entry === "..") {
                    continue;
                }
                $path = $target . DIRECTORY_SEPARATOR . $entry;
                if (is_file($path) && !is_link($path)) {
                    $digest = hash_file("sha256", $path);
                    if ($digest !== false) {
                        $known[$digest] = true;
                    }
                }
            }

            $files = [];
            if (is_dir($source)) {
                $entries = scandir($source);
                if ($entries === false) {
                    throw new RuntimeException("Unable to read remote language directory");
                }
                foreach ($entries as $entry) {
                    if ($entry !== "." && $entry !== "..") {
                        $files[] = $source . DIRECTORY_SEPARATOR . $entry;
                    }
                }
                sort($files, SORT_STRING);
            }

            foreach ($files as $file) {
                if (is_link($file) || !is_file($file)) {
                    throw new ValueError("invalid remote abstraction");
                }
            }

            $counts[$language] = count($files);
            foreach ($files as $file) {
                $data = file_get_contents($file);
                if ($data === false) {
                    throw new RuntimeException("Unable to read remote abstraction");
                }
                $digest = hash("sha256", $data);
                if (isset($known[$digest])) {
                    continue;
                }

                $name = basename($file);
                $destination = $target . DIRECTORY_SEPARATOR . $name;
                if (file_exists($destination) || is_link($destination)) {
                    [$stem, $suffix] = github_publisher_python_stem_suffix($name);
                    $destination = $target . DIRECTORY_SEPARATOR . $stem . "__pool_" . $digest . $suffix;
                }

                $output = @fopen($destination, "xb");
                if ($output !== false) {
                    $written = fwrite($output, $data);
                    fclose($output);
                    if ($written !== strlen($data)) {
                        throw new RuntimeException("Unable to write abstraction");
                    }
                } else {
                    $existing = is_file($destination) && !is_link($destination)
                        ? file_get_contents($destination)
                        : false;
                    if ($existing !== $data) {
                        throw new ValueError("local abstraction conflict");
                    }
                }
                $known[$digest] = true;
            }
        }

        return [$revision, $counts];
    } finally {
        $iterator = new RecursiveIteratorIterator(
            new RecursiveDirectoryIterator($tmp, FilesystemIterator::SKIP_DOTS),
            RecursiveIteratorIterator::CHILD_FIRST
        );
        foreach ($iterator as $item) {
            if ($item->isDir() && !$item->isLink()) {
                @rmdir($item->getPathname());
            } else {
                @unlink($item->getPathname());
            }
        }
        @rmdir($tmp);
    }
}

function update_status_counts(string $path, string $revision, array $counts): void
{
    $text = file_get_contents($path);
    if ($text === false) {
        throw new RuntimeException("Unable to read status file");
    }

    $languages = LANGUAGES;
    sort($languages, SORT_STRING);
    $rows = [
        "## Bestand",
        "",
        "GitHub-Stand: `" . $revision . "`",
        "",
        "| Zielsprache | Dateien |",
        "|---|---:|",
    ];
    foreach ($languages as $language) {
        $rows[] = "| " . $language . " | " . ($counts[$language] ?? 0) . " |";
    }
    $rows[] = "| **gesamt** | **" . array_sum($counts) . "** |";
    $rows[] = "";
    $rows[] = "";

    $pattern = '/^## Bestand\n.*?(?=^## (?:Geladene )?Quellen\n)/ms';
    $updated = preg_replace_callback($pattern, function () use ($rows) {
        return implode("\n", $rows);
    }, $text, 1, $count);

    if ($count !== 1 || $updated === null) {
        throw new ValueError("status inventory section missing");
    }
    if (file_put_contents($path, $updated) === false) {
        throw new RuntimeException("Unable to write status file");
    }
}

function preserve_status_model_section(string $localData, string $remoteData): string
{
    $pattern = '/^## Modellphasen und Node-Zuordnung\s*\n.*?(?=^## |\z)/ms';
    if (!preg_match($pattern, $remoteData, $matches)) {
        return $localData;
    }

    $section = $matches[0];
    $updated = preg_replace_callback($pattern, function () use ($section) {
        return $section;
    }, $localData, 1, $count);

    if ($updated === null) {
        return $localData;
    }
    if ($count === 0) {
        $updated = rtrim($localData) . "\n\n" . $section;
    }
    return $updated;
}

function queue_artifact(&$state, $root, $path): void
{
    $resolvedRoot = realpath($root);
    if ($resolvedRoot === false) {
        throw new ValueError("invalid root");
    }

    $pathString = (string)$path;
    if (is_link($pathString)) {
        throw new ValueError("artifact must not be a symlink");
    }
    $resolvedPath = realpath($pathString);
    if ($resolvedPath === false || !is_file($resolvedPath)) {
        throw new ValueError("artifact does not exist");
    }

    $prefix = rtrim($resolvedRoot, DIRECTORY_SEPARATOR) . DIRECTORY_SEPARATOR;
    if (strpos($resolvedPath, $prefix) !== 0) {
        throw new ValueError("artifact is outside root");
    }
    $relative = str_replace(DIRECTORY_SEPARATOR, "/", substr($resolvedPath, strlen($prefix)));
    $firstPart = explode("/", $relative)[0] ?? "";
    if ($relative !== "STATUS.md" && !in_array($firstPart, LANGUAGES, true)) {
        throw new ValueError("artifact is outside a language directory");
    }

    if (!isset($state["ausstehende_veroeffentlichungen"])) {
        $state["ausstehende_veroeffentlichungen"] = [];
    }
    if (!is_array($state["ausstehende_veroeffentlichungen"])) {
        throw new ValueError("invalid publication queue");
    }
    $data = file_get_contents($resolvedPath);
    if ($data === false) {
        throw new RuntimeException("Unable to read artifact");
    }
    $state["ausstehende_veroeffentlichungen"][$relative] = hash("sha256", $data);
}

function publish_pending($root, &$state, $save, $token, $opener = null, $sync = null): bool
{
    flush_observer_outbox($state, $save);

    $pending = $state["ausstehende_veroeffentlichungen"] ?? [];
    if (!is_array($pending)) {
        throw new ValueError("invalid publication queue");
    }
    if (!$pending && $sync === null && empty($state["observer_uncertain_publications"])) {
        return true;
    }
    if (!is_string($token) || trim($token) === "") {
        return false;
    }

    $resolvedRoot = realpath($root);
    if ($resolvedRoot === false) {
        throw new ValueError("invalid checkout root");
    }

    $headers = [
        "Authorization" => "Bearer " . trim($token),
        "Accept" => "application/vnd.github+json",
        "X-GitHub-Api-Version" => "2022-11-28",
        "User-Agent" => "abstractions-manager",
    ];

    reconcile_uncertain($state, $save, $headers, $opener);
    $success = true;

    $entries = [];
    foreach ($pending as $name => $expected) {
        $entries[] = [$name, $expected];
    }
    usort($entries, function ($left, $right) {
        $leftStatus = $left[0] === "STATUS.md";
        $rightStatus = $right[0] === "STATUS.md";
        return $leftStatus <=> $rightStatus;
    });

    $synced = false;

    foreach ($entries as [$name, $expected]) {
        try {
            $path = $resolvedRoot . DIRECTORY_SEPARATOR . str_replace("/", DIRECTORY_SEPARATOR, $name);
            if (is_link($path)) {
                throw new ValueError("invalid queued path");
            }
            $resolvedPath = realpath($path);
            $prefix = rtrim($resolvedRoot, DIRECTORY_SEPARATOR) . DIRECTORY_SEPARATOR;
            if ($resolvedPath === false || strpos($resolvedPath, $prefix) !== 0) {
                throw new ValueError("invalid queued path");
            }

            $relativeResolved = str_replace(DIRECTORY_SEPARATOR, "/", substr($resolvedPath, strlen($prefix)));
            if ($relativeResolved !== $name) {
                throw new ValueError("invalid queued path");
            }

            $data = file_get_contents($resolvedPath);
            if ($data === false) {
                throw new RuntimeException("Unable to read queued artifact");
            }
            if (hash("sha256", $data) !== $expected) {
                throw new ValueError("queued artifact changed");
            }

            if ($name === "STATUS.md" && $sync !== null) {
                if (!$success) {
                    throw new ValueError("artifact publication incomplete");
                }
                [$revision, $counts] = $sync($resolvedRoot);
                $synced = true;
                update_status_counts($resolvedPath, $revision, $counts);
                $data = file_get_contents($resolvedPath);
                if ($data === false) {
                    throw new RuntimeException("Unable to read status file");
                }
                $expected = hash("sha256", $data);
                $state["ausstehende_veroeffentlichungen"][$name] = $expected;
                $save($state);
            }

            $lookup = function (string $remoteName) use ($opener, $headers) {
                $endpoint = "https://api.github.com/repos/KikiKari/OpenClaw/contents/"
                    . str_replace("%2F", "/", rawurlencode($remoteName));
                $response = github_publisher_open($opener, [
                    "url" => $endpoint . "?ref=gateway1-abstractions",
                    "headers" => $headers,
                    "method" => "GET",
                ]);

                $status = github_publisher_response_status($response);
                if ($status === 404) {
                    return [$endpoint, null];
                }
                if ($status >= 400) {
                    throw new RuntimeException("GitHub API request failed");
                }
                return [$endpoint, github_publisher_json($response)];
            };

            $same = function ($existing) use (&$data): bool {
                if (!is_array($existing) || ($existing["encoding"] ?? null) !== "base64") {
                    return false;
                }
                $decoded = base64_decode((string)($existing["content"] ?? ""), false);
                return $decoded !== false && $decoded === $data;
            };

            [$endpoint, $existing] = $lookup($name);

            if ($name === "STATUS.md" && is_array($existing) && ($existing["encoding"] ?? null) === "base64") {
                $remoteData = base64_decode((string)($existing["content"] ?? ""), false);
                if ($remoteData !== false) {
                    $merged = preserve_status_model_section($data, $remoteData);
                    if ($merged !== $data) {
                        if (file_put_contents($resolvedPath, $merged) === false) {
                            throw new RuntimeException("Unable to update status file");
                        }
                        $data = $merged;
                        $expected = hash("sha256", $data);
                        $state["ausstehende_veroeffentlichungen"][$name] = $expected;
                        $save($state);
                    }
                }
            }

            if ($name === "STATUS.md" && $existing !== null && !$same($existing)) {
                $sha = is_array($existing) ? ($existing["sha"] ?? null) : null;
                if (!is_string($sha) || $sha === "") {
                    throw new ValueError("missing remote status version");
                }
                $body = json_encode([
                    "message" => "Update abstraction status",
                    "branch" => "gateway1-abstractions",
                    "content" => base64_encode($data),
                    "sha" => $sha,
                ], JSON_UNESCAPED_SLASHES);
                if ($body === false) {
                    throw new RuntimeException("Unable to encode request");
                }

                $request = [
                    "url" => $endpoint,
                    "headers" => $headers,
                    "method" => "PUT",
                    "body" => $body,
                ];
                mark_uncertain($name, $expected, $state, $save);
                $receipt = github_publisher_json(github_publisher_open($opener, $request));
                remember_publication($receipt, $state, $save);
                clear_uncertain($name, $state, $save);
            } elseif ($existing !== null && !$same($existing)) {
                $pathInfo = pathinfo($name);
                $directory = ($pathInfo["dirname"] ?? ".") === "." ? "" : $pathInfo["dirname"] . "/";
                $stem = $pathInfo["filename"] ?? basename($name);
                $suffix = isset($pathInfo["extension"]) ? "." . $pathInfo["extension"] : "";
                $alternate = $directory . $stem . "_" . substr($expected, 0, 12) . $suffix;

                [$endpoint, $existing] = $lookup($alternate);
                if ($existing !== null && !$same($existing)) {
                    throw new ValueError("remote artifact conflict");
                }
            }

            if ($existing === null) {
                $encodedName = substr($endpoint, strpos($endpoint, "/contents/") + strlen("/contents/"));
                $publishedName = rawurldecode($encodedName);
                $body = json_encode([
                    "message" => "Publish script abstraction",
                    "branch" => "gateway1-abstractions",
                    "content" => base64_encode($data),
                ], JSON_UNESCAPED_SLASHES);
                if ($body === false) {
                    throw new RuntimeException("Unable to encode request");
                }

                $request = [
                    "url" => $endpoint,
                    "headers" => $headers,
                    "method" => "PUT",
                    "body" => $body,
                ];
                mark_uncertain($publishedName, $expected, $state, $save);
                $receipt = github_publisher_json(github_publisher_open($opener, $request));
                remember_publication($receipt, $state, $save);
                clear_uncertain($publishedName, $state, $save);
            }

            unset($state["ausstehende_veroeffentlichungen"][$name]);
            $save($state);
        } catch (Throwable $error) {
            error_log("Publication failed for " . $name . " (" . get_class($error) . ")");
            $success = false;
        }
    }

    if ($sync !== null && !$synced) {
        try {
            $sync($resolvedRoot);
        } catch (Throwable $error) {
            $success = false;
        }
    }

    return $success;
}
?>
