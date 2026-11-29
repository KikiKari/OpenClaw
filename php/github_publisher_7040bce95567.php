<?php
// abstraction-provenance: {"artifact_sha256": "10bdf03e9256c2fa371dc705da7e096ef253cd93701d426f1bdb9a99f16e8626", "source_sha256": "dfe62418dcbef9ea8aa7f18ada4f57d0ef73593432b7c7cefd85ee87eee622b4", "target_language": "php"}
// github_publisher.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/github_publisher.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * Publish queued, provenance-checked artifacts without staging unrelated files.
 */

const LANGUAGES = ["perl5", "powershell", "perl6", "tcl", "javascript", "ruby", "python", "lua", "shell", "go", "java", "c", "cpp", "php", "fsharp", "css"];

function synchronize_checkout($root, $remote = "https://github.com/KikiKari/OpenClaw.git", $branch = "gateway1-abstractions") {
    /**
     * Reconcile a remote snapshot into the checkout without changing its Git history.
     */
    $root = realpath($root);
    if (!$root) {
        throw new Exception("Invalid root path");
    }
    
    $tmp = tempnam(sys_get_temp_dir(), "abstractions-snapshot-");
    unlink($tmp);
    mkdir($tmp);
    
    try {
        $snapshot = $tmp . "/repo";
        $cmd = [
            "git", "clone", "--quiet", "--depth=1", "--single-branch",
            "--branch", $branch, "--", $remote, $snapshot
        ];
        
        $process = proc_open(
            implode(" ", array_map('escapeshellarg', $cmd)),
            [
                0 => ["pipe", "r"],
                1 => ["pipe", "w"],
                2 => ["pipe", "w"]
            ],
            $pipes
        );
        
        if (!is_resource($process)) {
            throw new Exception("Failed to start git clone process");
        }
        
        fclose($pipes[0]);
        fclose($pipes[1]);
        fclose($pipes[2]);
        
        $return_code = proc_close($process);
        if ($return_code !== 0) {
            throw new Exception("Git clone failed with code: " . $return_code);
        }
        
        // Get revision
        $revision_cmd = "git -C " . escapeshellarg($snapshot) . " rev-parse HEAD";
        $revision = trim(shell_exec($revision_cmd));
        
        $counts = [];
        foreach (LANGUAGES as $language) {
            $source = $snapshot . "/" . $language;
            $target = $root . "/" . $language;
            
            if (is_link($source) || is_link($target)) {
                throw new Exception("Language directory is a symlink");
            }
            
            if (file_exists($source) && !is_dir($source)) {
                throw new Exception("Invalid remote language directory");
            }
            
            if (!file_exists($target)) {
                mkdir($target, 0755, true);
            }
            
            $known = [];
            if (is_dir($target)) {
                $files = scandir($target);
                foreach ($files as $file) {
                    if ($file === '.' || $file === '..') continue;
                    $path = $target . "/" . $file;
                    if (is_file($path) && !is_link($path)) {
                        $known[hash_file('sha256', $path)] = true;
                    }
                }
            }
            
            $files = [];
            if (file_exists($source) && is_dir($source)) {
                $files = array_filter(scandir($source), function($item) use ($source) {
                    return $item !== '.' && $item !== '..';
                });
                
                foreach ($files as $file) {
                    $path = $source . "/" . $file;
                    if (is_link($path) || !is_file($path)) {
                        throw new Exception("Invalid remote abstraction");
                    }
                }
            }
            
            $counts[$language] = count($files);
            
            foreach ($files as $item) {
                $path = $source . "/" . $item;
                $data = file_get_contents($path);
                $digest = hash('sha256', $data);
                
                if (isset($known[$digest])) {
                    continue;
                }
                
                $destination = $target . "/" . $item;
                if (file_exists($destination) || is_link($destination)) {
                    $info = pathinfo($item);
                    $basename = $info['filename'] ?? '';
                    $extension = isset($info['extension']) ? '.' . $info['extension'] : '';
                    $destination = $target . "/" . $basename . "__pool_" . $digest . $extension;
                }
                
                if (file_exists($destination)) {
                    if (is_link($destination) || !is_file($destination) || file_get_contents($destination) !== $data) {
                        throw new Exception("Local abstraction conflict");
                    }
                } else {
                    file_put_contents($destination, $data);
                }
                
                $known[$digest] = true;
            }
        }
        
        return [$revision, $counts];
    } finally {
        // Cleanup
        if (file_exists($tmp)) {
            $iterator = new RecursiveIteratorIterator(
                new RecursiveDirectoryIterator($tmp, RecursiveDirectoryIterator::SKIP_DOTS),
                RecursiveIteratorIterator::CHILD_FIRST
            );
            
            foreach ($iterator as $file) {
                if ($file->isDir()) {
                    rmdir($file->getRealPath());
                } else {
                    unlink($file->getRealPath());
                }
            }
            rmdir($tmp);
        }
    }
}

function update_status_counts($path, $revision, $counts) {
    $text = file_get_contents($path);
    $rows = [
        "## Bestand",
        "",
        "GitHub-Stand: `" . $revision . "`",
        "",
        "| Zielsprache | Dateien |",
        "|---|---:|"
    ];
    
    foreach (LANGUAGES as $language) {
        $rows[] = "| " . $language . " | " . $counts[$language] . " |";
    }
    
    $rows[] = "| **gesamt** | **" . array_sum($counts) . "** |";
    $rows[] = "";
    $rows[] = "";
    
    $replacement = implode("\n", $rows);
    $pattern = '/^## Bestand\n.*?(?=^## Quellen\n)/ms';
    
    $count = 0;
    $updated = preg_replace_callback($pattern, function($matches) use ($replacement, &$count) {
        $count++;
        return $replacement;
    }, $text, 1);
    
    if ($count !== 1) {
        throw new Exception("Status inventory section missing");
    }
    
    file_put_contents($path, $updated);
}

function queue_artifact(&$state, $root, $path) {
    $root = realpath($root);
    if (!$root) {
        throw new Exception("Invalid root path");
    }
    
    if (is_link($path)) {
        throw new Exception("Artifact must not be a symlink");
    }
    
    $real_path = realpath($path);
    if (!$real_path) {
        throw new Exception("Invalid path");
    }
    
    $relative = str_replace('\\', '/', substr($real_path, strlen($root) + 1));
    
    if ($relative !== 'STATUS.md' && (!explode('/', $relative) || !in_array(explode('/', $relative)[0], LANGUAGES))) {
        throw new Exception("Artifact is outside a language directory");
    }
    
    if (!isset($state["ausstehende_veroeffentlichungen"])) {
        $state["ausstehende_veroeffentlichungen"] = [];
    }
    
    $state["ausstehende_veroeffentlichungen"][$relative] = hash_file('sha256', $path);
}

function publish_pending($root, &$state, $save, $token, $opener = null, $sync = null) {
    $pending = $state["ausstehende_veroeffentlichungen"] ?? [];
    
    if (!is_array($pending)) {
        throw new Exception("Invalid publication queue");
    }
    
    if (empty($pending) && $sync === null) {
        return true;
    }
    
    if (!$token || !trim($token)) {
        return false;
    }
    
    $root = realpath($root);
    if (!$root) {
        throw new Exception("Invalid root path");
    }
    
    $headers = [
        "Authorization: Bearer " . trim($token),
        "Accept: application/vnd.github+json",
        "X-GitHub-Api-Version: 2022-11-28",
        "User-Agent: abstractions-manager"
    ];
    
    $success = true;
    $entries = [];
    
    // Sort entries with STATUS.md last
    $status_entries = [];
    $other_entries = [];
    
    foreach ($pending as $name => $expected) {
        if ($name === 'STATUS.md') {
            $status_entries[] = [$name, $expected];
        } else {
            $other_entries[] = [$name, $expected];
        }
    }
    
    $entries = array_merge($other_entries, $status_entries);
    
    $synced = false;
    
    foreach ($entries as [$name, $expected]) {
        try {
            $path = $root . "/" . $name;
            
            if (is_link($path) || str_replace('\\', '/', substr(realpath($path), strlen($root) + 1)) !== $name) {
                throw new Exception("Invalid queued path");
            }
            
            $data = file_get_contents($path);
            if (hash('sha256', $data) !== $expected) {
                throw new Exception("Queued artifact changed");
            }
            
            if ($name === 'STATUS.md' && $sync !== null) {
                if (!$success) {
                    throw new Exception("Artifact publication incomplete");
                }
                
                $result = $sync($root);
                $revision = $result[0];
                $counts = $result[1];
                $synced = true;
                
                update_status_counts($path, $revision, $counts);
                $data = file_get_contents($path);
                $expected = hash('sha256', $data);
                $pending[$name] = $expected;
                $save($state);
            }
            
            $lookup = function($remote_name) use ($headers, $opener) {
                $endpoint = "https://api.github.com/repos/KikiKari/OpenClaw/contents/" . rawurlencode($remote_name);
                $context_options = [
                    "http" => [
                        "method" => "GET",
                        "header" => implode("\r\n", $headers),
                        "timeout" => 60
                    ]
                ];
                
                $context = stream_context_create($context_options);
                $url = $endpoint . "?ref=gateway1-abstractions";
                
                $response = @file_get_contents($url, false, $context);
                if ($response === false) {
                    $error = error_get_last();
                    if (strpos($error['message'], '404') !== false) {
                        return [$endpoint, null];
                    }
                    throw new Exception("HTTP Error: " . $error['message']);
                }
                
                return [$endpoint, json_decode($response, true)];
            };
            
            $same = function($existing, $data) {
                return (
                    is_array($existing) && 
                    isset($existing["encoding"]) && 
                    $existing["encoding"] === "base64" &&
                    base64_decode($existing["content"] ?? "") === $data
                );
            };
            
            $result = $lookup($name);
            $endpoint = $result[0];
            $existing = $result[1];
            
            if ($name === 'STATUS.md' && $existing !== null && !$same($existing, $data)) {
                $sha = $existing['sha'] ?? null;
                if (!is_string($sha) || !$sha) {
                    throw new Exception('Missing remote status version');
                }
                
                $body = json_encode([
                    'message' => 'Update abstraction status',
                    'branch' => 'gateway1-abstractions',
                    'content' => base64_encode($data),
                    'sha' => $sha
                ]);
                
                $context_options = [
                    "http" => [
                        "method" => "PUT",
                        "header" => implode("\r\n", $headers),
                        "content" => $body,
                        "timeout" => 60
                    ]
                ];
                
                $context = stream_context_create($context_options);
                $response = @file_get_contents($endpoint, false, $context);
                if ($response === false) {
                    throw new Exception("Failed to update status");
                }
                
                json_decode($response, true);
            } elseif ($existing !== null && !$same($existing, $data)) {
                // Independent managers can derive different results for one
                // source. Preserve both without overwriting the remote file.
                $parts = pathinfo($name);
                $alternate_parts = explode('/', $name);
                $last_part = array_pop($alternate_parts);
                $info = pathinfo($last_part);
                $alternate = implode('/', $alternate_parts) . '/' . 
                           ($info['filename'] ?? '') . "_" . substr($expected, 0, 12) . 
                           (isset($info['extension']) ? '.' . $info['extension'] : '');
                
                $result = $lookup($alternate);
                $endpoint = $result[0];
                $existing = $result[1];
                
                if ($existing !== null && !$same($existing, $data)) {
                    throw new Exception("Remote artifact conflict");
                }
            }
            
            if ($existing === null) {
                $body = json_encode([
                    "message" => "Publish script abstraction",
                    "branch" => "gateway1-abstractions",
                    "content" => base64_encode($data)
                ]);
                
                $context_options = [
                    "http" => [
                        "method" => "PUT",
                        "header" => implode("\r\n", $headers),
                        "content" => $body,
                        "timeout" => 60
                    ]
                ];
                
                $context = stream_context_create($context_options);
                $response = @file_get_contents($endpoint, false, $context);
                if ($response === false) {
                    throw new Exception("Failed to publish artifact");
                }
                
                json_decode($response, true);
            }
            
            unset($pending[$name]);
            $save($state);
        } catch (Exception $e) {
            $success = false;
        }
    }
    
    if ($sync !== null && !$synced) {
        try {
            $sync($root);
        } catch (Exception $e) {
            $success = false;
        }
    }
    
    return $success;
}
?>
