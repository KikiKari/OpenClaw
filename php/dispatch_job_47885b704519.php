<?php
// abstraction-provenance: {"artifact_sha256": "0c7f46c46cd2938aaabb4976554c338e135913b340189706035a1c041c8bd4af", "source_sha256": "748c0fc07a58caf07d4983d358cf0e1ce57c4e180b87ae617d598f53c61efcec", "target_language": "php"}
// dispatch_job.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:skills/multi-nodes-utils/scripts/dispatch_job.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * Job Dispatcher - Verteilt Jobs auf passende Nodes
 */

// Node-Konfiguration
const NODES = [
    "node1" => ["always_available" => true, "capacity" => "medium", "priority" => 3, "description" => "Gateway"],
    "node2" => ["always_available" => false, "capacity" => "high", "priority" => 1, "description" => "ARM Server"],
    "node3" => ["always_available" => false, "capacity" => "medium", "priority" => 4, "description" => "AMD Server"],
    "node4" => ["always_available" => false, "capacity" => "low", "priority" => 5, "device" => "Redmi Note 11S"],
    "node5" => ["always_available" => false, "capacity" => "high", "priority" => 2, "device" => "Lenovo"],
    "node6" => ["always_available" => false, "device" => "Lenovo (Docker)"],
];

const NODE_NAMES = [
    "node2" => ["openclaw-node2", "arm64-node", "v2202604104722449961", "v2202604104722449961.taild25fea.ts.net", "100.82.198.122"],
    "node3" => ["openclaw-node3", "openclaw-node3.taild25fea.ts.net", "100.73.154.125"],
    "node4" => ["openclaw-node4", "redmi-note-11s", "redmi-note-11s.taild25fea.ts.net", "100.94.134.39"],
    "node5" => ["openclaw-node5", "windows node (lenovo-7)"],
    "node6" => ["openclaw-node6"],
];

function _job_weight_bytes($script_path, $target_langs_count) {
    /** Arbeitsvolumen: Dateigröße × Anzahl der Zielsprachen. */
    return filesize($script_path) * $target_langs_count;
}

function fetch_node_status() {
    /** Return mapped OpenClaw connection states; NULL indicates lookup failure. */
    try {
        $descriptorspec = [
            0 => ["pipe", "r"],
            1 => ["pipe", "w"],
            2 => ["pipe", "w"]
        ];
        
        $process = proc_open("openclaw nodes status --json", $descriptorspec, $pipes);
        
        if (!is_resource($process)) {
            return null;
        }
        
        fclose($pipes[0]);
        $stdout = stream_get_contents($pipes[1]);
        fclose($pipes[1]);
        $stderr = stream_get_contents($pipes[2]);
        fclose($pipes[2]);
        
        $return_value = proc_close($process);
        
        if ($return_value !== 0) {
            return null;
        }
        
        $payload = json_decode($stdout, true);
        if (!is_array($payload) || !isset($payload["nodes"]) || !is_array($payload["nodes"])) {
            return null;
        }
        
        $states = [];
        foreach (array_keys(NODE_NAMES) as $node) {
            $states[$node] = false;
        }
        
        foreach ($payload["nodes"] as $item) {
            if (!is_array($item)) {
                continue;
            }
            
            $names = [];
            foreach (["displayName", "nodeId", "remoteIp"] as $key) {
                if (isset($item[$key])) {
                    $names[] = strtolower((string)$item[$key]);
                }
            }
            $names = array_unique($names);
            
            foreach (NODE_NAMES as $node => $aliases) {
                if (count(array_intersect($names, $aliases)) > 0 && isset($item["connected"]) && $item["connected"] === true) {
                    $states[$node] = true;
                }
            }
        }
        
        $states["node1"] = true; // successful Gateway status request
        return $states;
    } catch (Exception $e) {
        return null;
    }
}

class JobDispatcher {
    /** Dispatches jobs to appropriate nodes based on weight */
    
    public function getJobWeight($script_path, $target_langs_count = 1) {
        /** Bewertet Job-Gewicht */
        if (!file_exists($script_path)) {
            return "medium";
        }
        
        $total_work = _job_weight_bytes($script_path, $target_langs_count);
        
        if ($total_work > 50000) {  // > 50KB
            return "heavy";
        } elseif ($total_work > 10000) {  // > 10KB
            return "medium";
        } else {
            return "light";
        }
    }
    
    public function selectNode($job_weight) {
        /** Wählt besten Node basierend auf Job-Gewicht */
        
        if ($job_weight == "heavy") {
            $preferred = ["node1", "node2", "node5", "node6"];
        } elseif ($job_weight == "medium") {
            $preferred = ["node1", "node2", "node3", "node6"];
        } elseif ($job_weight == "light") {
            $preferred = ["node2", "node1", "node3", "node4"];
        } else {
            throw new InvalidArgumentException("Unknown job weight: " . $job_weight);
        }

        $states = fetch_node_status();
        foreach ($preferred as $node_id) {
            if ($states && isset($states[$node_id]) && $states[$node_id]) {
                return $node_id;
            }
        }
        return null;  // no verified reachable node
    }

    public function checkNodeAvailable($node_id) {
        /** Use the live connection state rather than static availability. */
        $states = fetch_node_status();
        return !!($states && isset($states[$node_id]) && $states[$node_id]);
    }

    public function executeTranslation($job, $transport) {
        return execute_translation($job, $transport);
    }

    public function _checkMobileOnline() {
        /** Check Node4 (Redmi). */
        return $this->checkNodeAvailable("node4");
    }

    public function dispatch($job_script, $target_langs = null, $source_text = null, $source_language = null) {
        /** Dispatched Job und gibt Info zurück */
        if ($target_langs === null) {
            $target_langs = ["perl5"];
        }
        
        $weight = $this->getJobWeight($job_script, count($target_langs));
        $selected_node = $this->selectNode($weight);
        $translation_jobs = [];
        foreach ($target_langs as $language) {
            $job = [
                "job_id" => uniqid(),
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
            "status" => $selected_node ? "selected" : "unavailable"
        ];
    }
}

function execute_translation($job, $transport) {
    /** Execute via a supplied transport and verify its result belongs to the job. */
    if (!isset($job["selected_node"]) || $transport === null) {
        throw new RuntimeException("no verified node or authorized translation transport");
    }
    $response = call_user_func($transport, $job);
    if (!is_array($response)) {
        throw new InvalidArgumentException("invalid transport response");
    }
    foreach (["job_id", "selected_node", "target_language"] as $key) {
        if (!isset($response[$key]) || $response[$key] != $job[$key]) {
            throw new InvalidArgumentException("transport response does not match job");
        }
    }
    $code = isset($response["code"]) ? $response["code"] : null;
    if (!isset($response["status"]) || $response["status"] != "ok" || !is_string($code) || !trim($code)) {
        throw new InvalidArgumentException("translation did not complete with code");
    }
    return $code;
}

function dispatch_abstraction_job($job_script, $target_langs) {
    /** Erstellt eine Node-Auswahl und je (Skript, Sprache) einen Auftrag. */
    $dispatcher = new JobDispatcher();
    return $dispatcher->dispatch($job_script, $target_langs);
}

function main() {
    global $argv;
    
    $options = getopt("j:l:w:x", ["job:", "langs:", "weight:", "execute"]);
    
    if (!isset($options["j"]) && !isset($options["job"])) {
        echo "❌ Job argument is required\n";
        return 1;
    }
    
    $job_path = isset($options["j"]) ? $options["j"] : $options["job"];
    if (!file_exists($job_path)) {
        echo "❌ Job not found: " . $job_path . "\n";
        return 1;
    }
    
    $dispatcher = new JobDispatcher();
    $target_langs_str = isset($options["l"]) ? $options["l"] : (isset($options["langs"]) ? $options["langs"] : "perl5");
    $target_langs = explode(",", $target_langs_str);
    
    // Determine weight
    if (isset($options["w"])) {
        $weight = $options["w"];
    } elseif (isset($options["weight"])) {
        $weight = $options["weight"];
    } else {
        $weight = $dispatcher->getJobWeight($job_path, count($target_langs));
    }
    
    // Select node
    $selected_node = $dispatcher->selectNode($weight);
    
    // Output
    echo "📦 Job Dispatch Information\n";
    echo str_repeat("=", 50) . "\n";
    echo "Job: " . $job_path . "\n";
    echo "Size: " . filesize($job_path) . " bytes\n";
    echo "Target langs: " . implode(", ", $target_langs) . "\n";
    echo "Job weight: " . $weight . "\n";
    echo "Selected node: " . ($selected_node ?? "none") . "\n";
    echo str_repeat("=", 50) . "\n";
    
    if (isset($options["x"]) || isset($options["execute"])) {
        echo "\nTranslation dispatch on " . $selected_node . " is not implemented.\n";
        return 1;
    } else {
        echo "\n💡 To execute: php " . $argv[0] . " --job " . $job_path . " --execute\n";
    }
    return 0;
}

exit(main());

?>
