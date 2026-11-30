<?php
// abstraction-provenance: {"artifact_sha256": "5841a7bfa028c2d9a953e4f24d26d899366c9429368b6e049c722319509ff96e", "source_sha256": "923bf738b8c9f14c94d67aa34e68042fd1e5d1a5fac0b6c318ef83a0b6dbeb0d", "target_language": "php"}
// github_publisher.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/github_publisher.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py
/** Publish queued, provenance-checked artifacts without staging unrelated files. */

const LANGUAGES = ["perl5", "powershell", "perl6", "tcl", "javascript", "ruby", "python", "lua", "shell", "go", "java", "c", "cpp", "php", "fsharp", "css"];

function flush_observer_outbox(&$state, $save) {
    /** Replay commit receipts without exposing provider credentials or logs. */
    $pending = &$state["observer_commit_outbox"];
    if (!is_array($pending)) {
        throw new Exception("invalid observer outbox");
    }
    if (!$pending) {
        return true;
    }
    $module_path = dirname(__DIR__, 3) . "/work/abstractions-observer/observation_queue.php";
    if (!file_exists($module_path)) {
        return false;
    }
    try {
        require_once $module_path;
        while ($pending) {
            enqueue("KikiKari/OpenClaw", $pending[0], "gateway1-abstractions");
            array_shift($pending);
            call_user_func($save, $state);
        }
        return true;
    } catch (Exception $e) {
        return false;
    }
}

function remember_publication($response, &$state, $save) {
    $commit = is_array($response) ? ($response["commit"] ?? null) : null;
    $sha = is_array($commit) ? ($commit["sha"] ?? null) : null;
    if (!is_string($sha) || !preg_match('/^[0-9a-f]{40}$/', $sha)) {
        throw new Exception("missing publication commit");
    }
    $pending = &$state["observer_commit_outbox"];
    if (!in_array($sha, $pending)) {
        $pending[] = $sha;
        call_user_func($save, $state);
    }
    return flush_observer_outbox($state, $save);
}

function reconcile_uncertain(&$state, $save, $headers, $opener) {
    /** Recover commit identity after an interrupted Contents API response. */
    $pending = &$state["observer_uncertain_publications"];
    if (!is_array($pending)) {
        throw new Exception("invalid uncertain publications");
    }
    $base = "https://api.github.com/repos/KikiKari/OpenClaw/";
    foreach ($pending as $name => $digest) {
        try {
            $query = http_build_query(["sha" => "gateway1-abstractions", "path" => $name, "per_page" => 1]);
            $url = $base . "commits?" . $query;
            $context = stream_context_create([
                "http" => [
                    "method" => "GET",
                    "header" => implode("\r\n", $headers),
                    "timeout" => 60
                ]
            ]);
            $response = @file_get_contents($url, false, $context);
            if ($response === false) {
                continue;
            }
            $commits = json_decode($response, true);
            if (!$commits) {
                continue;
            }
            $sha = $commits[0]["sha"] ?? "";
            if (!preg_match('/^[0-9a-f]{40}$/', $sha)) {
                continue;
            }
            $encodedName = rawurlencode($name);
            $url = $base . "contents/{$encodedName}?ref={$sha}";
            $context = stream_context_create([
                "http" => [
                    "method" => "GET",
                    "header" => implode("\r\n", $headers),
                    "timeout" => 60
                ]
            ]);
            $response = @file_get_contents($url, false, $context);
            if ($response === false) {
                continue;
            }
            $item = json_decode($response, true);
            if (($item["encoding"] ?? "") !== "base64") {
                continue;
            }
            $data = base64_decode($item["content"] ?? "");
            if (hash("sha256", $data) !== $digest) {
                continue;
            }
            remember_publication(["commit" => ["sha" => $sha]], $state, $save);
            unset($pending[$name]);
            call_user_func($save, $state);
        } catch (Exception $e) {
            continue;
        }
    }
}

function mark_uncertain($name, $digest, &$state, $save) {
    $markers = &$state["observer_uncertain_publications"];
    if (isset($markers[$name]) && $markers[$name] !== $digest) {
        throw new Exception("previous publication result remains unknown");
    }
    $markers[$name] = $digest;
    call_user_func($save, $state);
}

function clear_uncertain($name, &$state, $save) {
    unset($state["observer_uncertain_publications"][$name]);
    call_user_func($save, $state);
}

function synchronize_checkout($root, $remote = "https://github.com/KikiKari/OpenClaw.git", $branch = "gateway1-abstractions") {
    /** Reconcile a remote snapshot into the checkout without changing its Git history. */
    $root = realpath($root);
    if (!$root) {
        throw new Exception("Invalid root path");
    }
    
    $tmp = sys_get_temp_dir();
    $snapshotDir = $tmp . "/abstractions-snapshot-" . uniqid();
    mkdir($snapshotDir);
    
    try {
        $snapshot = $snapshotDir . "/repo";
        
        // Clone repository
        $cmd = "git clone --quiet --depth=1 --single-branch --branch {$branch} -- {$remote} " . escapeshellarg($snapshot);
        exec($cmd, $output, $returnCode);
        if ($returnCode !== 0) {
            throw new Exception("Git clone failed");
        }
        
        // Get revision
        $revision = trim(shell_exec("git -C " . escapeshellarg($snapshot) . " rev-parse HEAD"));
        
        $counts = [];
        foreach (LANGUAGES as $language) {
            $source = $snapshot . "/" . $language;
            $target = $root . "/" . $language;
            
            if (is_link($source) || is_link($target)) {
                throw new Exception("language directory is a symlink");
            }
            
            if (file_exists($source) && !is_dir($source)) {
                throw new Exception("invalid remote language directory");
            }
            
            if (!file_exists($target)) {
                mkdir($target, 0755, true);
            }
            
            $known = [];
            $filesInTarget = glob($target . "/*");
            foreach ($filesInTarget as $p) {
                if (is_file($p) && !is_link($p)) {
                    $known[hash_file("sha256", $p)] = true;
                }
            }
            
            $files = file_exists($source) ? array_filter(glob($source . "/*"), function($p) { 
                return is_file($p) && !is_link($p); 
            }) : [];
            
            foreach ($files as $file) {
                if (is_link($file) || !is_file($file)) {
                    throw new Exception("invalid remote abstraction");
                }
            }
            
            $counts[$language] = count($files);
            
            foreach ($files as $item) {
                $data = file_get_contents($item);
                $digest = hash("sha256", $data);
                
                if (isset($known[$digest])) {
                    continue;
                }
                
                $destination = $target . "/" . basename($item);
                if (file_exists($destination) || is_link($destination)) {
                    $info = pathinfo($item);
                    $basename = $info["filename"];
                    $extension = isset($info["extension"]) ? "." . $info["extension"] : "";
                    $destination = $target . "/" . $basename . "__pool_" . $digest . $extension;
                }
                
                if (file_exists($destination)) {
                    if (is_link($destination) || !is_file($destination) || file_get_contents($destination) !== $data) {
                        throw new Exception("local abstraction conflict");
                    }
                } else {
                    file_put_contents($destination, $data, LOCK_EX);
                }
                
                $known[$digest] = true;
            }
        }
        
        return [$revision, $counts];
    } finally {
        // Clean up temp directory
        if (file_exists($snapshotDir)) {
            $iterator = new RecursiveIteratorIterator(
                new RecursiveDirectoryIterator($snapshotDir, RecursiveDirectoryIterator::SKIP_DOTS),
                RecursiveIteratorIterator::CHILD_FIRST
            );
            
            foreach ($iterator as $file) {
                if ($file->isDir()) {
                    rmdir($file->getPathname());
                } else {
                    unlink($file->getPathname());
                }
            }
            rmdir($snapshotDir);
        }
    }
}

function update_status_counts($path, $revision, $counts) {
    $text = file_get_contents($path);
    $rows = ["## Bestand", "", "GitHub-Stand: `{$revision}`", "", "| Zielsprache | Dateien |", "|---|---:|"];
    
    foreach (LANGUAGES as $language) {
        $rows[] = "| {$language} | {$counts[$language]} |";
    }
    
    $rows[] = "| **gesamt** | **" . array_sum($counts) . "** |";
    $rows[] = "";
    $rows[] = "";
    
    $replacement = implode("\n", $rows);
    $updated = preg_replace('/(?ms)^## Bestand\n.*?(?=^## (?:Geladene )?Quellen\n)/', $replacement, $text, 1, $count);
    
    if ($count !== 1) {
        throw new Exception("status inventory section missing");
    }
    
    file_put_contents($path, $updated);
}

function queue_artifact(&$state, $root, $path) {
    $root = realpath($root);
    if (is_link($path)) {
        throw new Exception("artifact must not be a symlink");
    }
    
    $realPath = realpath($path);
    if (!$realPath) {
        throw new Exception("Invalid path");
    }
    
    $relative = str_replace($root . "/", "", $realPath);
    
    if ($relative !== 'STATUS.md' && (!explode("/", $relative)[0] || !in_array(explode("/", $relative)[0], LANGUAGES))) {
        throw new Exception("artifact is outside a language directory");
    }
    
    $state["ausstehende_veroeffentlichungen"][$relative] = hash_file("sha256", $path);
}

function publish_pending($root, &$state, $save, $token, $opener = null, $sync = null) {
    flush_observer_outbox($state, $save);
    $pending = $state["ausstehende_veroeffentlichungen"] ?? [];
    
    if (!is_array($pending)) {
        throw new Exception("invalid publication queue");
    }
    
    if (!$pending && $sync === null && !($state["observer_uncertain_publications"] ?? [])) {
        return true;
    }
    
    if (!$token || !trim($token)) {
        return false;
    }
    
    $root = realpath($root);
    $headers = [
        "Authorization: Bearer " . trim($token),
        "Accept: application/vnd.github+json",
        "X-GitHub-Api-Version: 2022-11-28",
        "User-Agent: abstractions-manager"
    ];
    
    reconcile_uncertain($state, $save, $headers, $opener);
    $success = true;
    $entries = array_map(null, array_keys($pending), array_values($pending));
    usort($entries, function($a, $b) {
        return ($a[0] === 'STATUS.md') <=> ($b[0] === 'STATUS.md');
    });
    
    $synced = false;
    
    foreach ($entries as [$name, $expected]) {
        try {
            $path = $root . "/" . $name;
            if (is_link($path) || str_replace($root . "/", "", realpath($path)) !== $name) {
                throw new Exception("invalid queued path");
            }
            
            $data = file_get_contents($path);
            if (hash("sha256", $data) !== $expected) {
                throw new Exception("queued artifact changed");
            }
            
            if ($name === 'STATUS.md' && $sync !== null) {
                if (!$success) {
                    throw new Exception("artifact publication incomplete");
                }
                [$revision, $counts] = call_user_func($sync, $root);
                $synced = true;
                update_status_counts($path, $revision, $counts);
                $data = file_get_contents($path);
                $expected = hash("sha256", $data);
                $pending[$name] = $expected;
                call_user_func($save, $state);
            }
            
            $lookup = function($remote_name) use ($headers, $opener) {
                $endpoint = "https://api.github.com/repos/KikiKari/OpenClaw/contents/" . rawurlencode($remote_name);
                $url = $endpoint . "?ref=gateway1-abstractions";
                $context = stream_context_create([
                    "http" => [
                        "method" => "GET",
                        "header" => implode("\r\n", $headers),
                        "timeout" => 60
                    ]
                ]);
                $response = @file_get_contents($url, false, $context);
                if ($response === false) {
                    return [$endpoint, null];
                }
                return [$endpoint, json_decode($response, true)];
            };
            
            $same = function($existing) use ($data) {
                return (is_array($existing) && 
                        ($existing["encoding"] ?? "") === "base64" && 
                        base64_decode($existing["content"] ?? "") === $data);
            };
            
            [$endpoint, $existing] = $lookup($name);
            
            if ($name === 'STATUS.md' && $existing !== null && !$same($existing)) {
                $sha = is_array($existing) ? ($existing["sha"] ?? null) : null;
                if (!is_string($sha) || !$sha) {
                    throw new Exception('missing remote status version');
                }
                $body = json_encode([
                    'message' => 'Update abstraction status',
                    'branch' => 'gateway1-abstractions',
                    'content' => base64_encode($data),
                    'sha' => $sha
                ]);
                $context = stream_context_create([
                    "http" => [
                        "method" => "PUT",
                        "header" => implode("\r\n", $headers) . "\r\nContent-Type: application/json",
                        "content" => $body,
                        "timeout" => 60
                    ]
                ]);
                mark_uncertain($name, $expected, $state, $save);
                $response = @file_get_contents($endpoint, false, $context);
                if ($response === false) {
                    throw new Exception("Failed to update status");
                }
                $receipt = json_decode($response, true);
                remember_publication($receipt, $state, $save);
                clear_uncertain($name, $state, $save);
            } elseif ($existing !== null && !$same($existing)) {
                $candidate = pathinfo($name);
                $alternate = ($candidate["dirname"] !== "." ? $candidate["dirname"] . "/" : "") . 
                            $candidate["filename"] . "_" . substr($expected, 0, 12) . 
                            (isset($candidate["extension"]) ? "." . $candidate["extension"] : "");
                [$endpoint, $existing] = $lookup($alternate);
                if ($existing !== null && !$same($existing)) {
                    throw new Exception("remote artifact conflict");
                }
            }
            
            if ($existing === null) {
                $published_name = rawurldecode(substr($endpoint, strpos($endpoint, "/contents/") + 10));
                $body = json_encode([
                    "message" => "Publish script abstraction",
                    "branch" => "gateway1-abstractions",
                    "content" => base64_encode($data)
                ]);
                $context = stream_context_create([
                    "http" => [
                        "method" => "PUT",
                        "header" => implode("\r\n", $headers) . "\r\nContent-Type: application/json",
                        "content" => $body,
                        "timeout" => 60
                    ]
                ]);
                mark_uncertain($published_name, $expected, $state, $save);
                $response = @file_get_contents($endpoint, false, $context);
                if ($response === false) {
                    throw new Exception("Failed to publish");
                }
                $receipt = json_decode($response, true);
                remember_publication($receipt, $state, $save);
                clear_uncertain($published_name, $state, $save);
            }
            
            unset($pending[$name]);
            call_user_func($save, $state);
        } catch (Exception $e) {
            $success = false;
        }
    }
    
    if ($sync !== null && !$synced) {
        try {
            call_user_func($sync, $root);
        } catch (Exception $e) {
            $success = false;
        }
    }
    
    return $success;
}
?>
