<?php
// abstraction-provenance: {"artifact_sha256": "edaa9b7658868c9cfdf3ee8c77aad56a072f9d54f1f386ce698b65b5f4ae7e6a", "source_sha256": "128b137e5c7d86f81ea7fdb61718540c70e4ed38de4430ae6a23a5739962c024", "target_language": "php"}
// dispatch_job.py — portiert nach php
// Quelle: python, OpenClaw@gateway2:skills/multi-nodes-utils/scripts/dispatch_job.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * Job Dispatcher - Verteilt Jobs auf passende Nodes
 */

// Node-Konfiguration
const NODES = [
    "node1" => ["always_available" => true, "capacity" => "medium", "priority" => 2],
    "node2" => ["always_available" => true, "capacity" => "medium", "priority" => 3],
    "node3" => ["always_available" => false, "capacity" => "medium", "priority" => 4],
    "node5" => ["always_available" => false, "capacity" => "low", "priority" => 5, "device" => "Redmi Note 11S"],
    "node7" => ["always_available" => true, "capacity" => "high", "priority" => 1],
];

class JobDispatcher {
    /** Bewertet Job-Gewicht */
    public function getJobWeight($scriptPath, $targetLangsCount = 1) {
        if (!file_exists($scriptPath)) {
            return "medium";
        }
        
        $scriptSize = filesize($scriptPath);
        $totalWork = $scriptSize * $targetLangsCount;
        
        if ($totalWork > 50000) {  // > 50KB
            return "heavy";
        } elseif ($totalWork > 10000) {  // > 10KB
            return "medium";
        } else {
            return "light";
        }
    }
    
    /** Wählt besten Node basierend auf Job-Gewicht */
    public function selectNode($jobWeight) {
        if ($jobWeight === "heavy") {
            // Schwere Jobs → Node 7 (Docker), dann Node 2, dann Node 1
            $preferred = ["node7", "node2", "node1"];
        } elseif ($jobWeight === "medium") {
            // Mittlere Jobs → Stable Nodes
            $preferred = ["node2", "node1", "node7"];
        } else {  // light
            // Leichte Jobs → Mobile/verfügbare Nodes
            $preferred = ["node5", "node1", "node2"];
        }
        
        // Prüfe Verfügbarkeit
        foreach ($preferred as $nodeId) {
            if ($this->checkNodeAvailable($nodeId)) {
                return $nodeId;
            }
        }
        
        // Fallback
        return "node1";
    }
    
    /** Prüft ob Node erreichbar ist */
    public function checkNodeAvailable($nodeId) {
        if (!isset(NODES[$nodeId])) {
            return false;
        }
        
        $node = NODES[$nodeId];
        
        // Nicht immer-verfügbare Nodes nur wenn explizit requested
        if (!($node["always_available"] ?? false)) {
            // Für light-jobs prüfen wir ob online
            if ($nodeId === "node5") {  // Redmi
                return $this->_checkMobileOnline();
            }
            return false;
        }
        
        // Für immer-verfügbare Nodes: prüfe ob wirklich online
        try {
            $process = new Process(["openclaw", "nodes", "status", $nodeId]);
            $process->setTimeout(3);
            $process->run();
            return $process->isSuccessful();
        } catch (Exception $e) {
            return $node["always_available"] ?? false;
        }
    }
    
    /** Prüft ob Redmi (Node 5) Internet hat */
    private function _checkMobileOnline() {
        try {
            $process = new Process(["openclaw", "nodes", "status", "node5"]);
            $process->setTimeout(5);
            $process->run();
            return $process->isSuccessful() && strpos(strtolower($process->getOutput()), "online") !== false;
        } catch (Exception $e) {
            return false;
        }
    }
    
    /** Dispatched Job und gibt Info zurück */
    public function dispatch($jobScript, $targetLangs = null) {
        if ($targetLangs === null) {
            $targetLangs = ["perl5"];
        }
        
        $weight = $this->getJobWeight($jobScript, count($targetLangs));
        $selectedNode = $this->selectNode($weight);
        
        return [
            "job" => $jobScript,
            "weight" => $weight,
            "selected_node" => $selectedNode,
            "target_langs" => $targetLangs,
            "status" => "dispatched"
        ];
    }
}

// Da PHP keine eingebaute Prozessklasse hat, erstellen wir eine einfache Version
class Process {
    private $command;
    private $timeout;
    private $output;
    private $returnCode;
    
    public function __construct($command) {
        $this->command = $command;
    }
    
    public function setTimeout($seconds) {
        $this->timeout = $seconds;
    }
    
    public function run() {
        $descriptorspec = [
            0 => ["pipe", "r"],
            1 => ["pipe", "w"],
            2 => ["pipe", "w"]
        ];
        
        $process = proc_open($this->command, $descriptorspec, $pipes);
        
        if (is_resource($process)) {
            // Setze Timeout falls angegeben
            if ($this->timeout) {
                stream_set_blocking($pipes[1], false);
                stream_set_blocking($pipes[2], false);
                
                $start = time();
                while (time() - $start < $this->timeout) {
                    usleep(100000); // 0.1 Sekunde
                }
            }
            
            fclose($pipes[0]);
            $this->output = stream_get_contents($pipes[1]);
            fclose($pipes[1]);
            fclose($pipes[2]);
            
            $this->returnCode = proc_close($process);
        }
    }
    
    public function isSuccessful() {
        return $this->returnCode === 0;
    }
    
    public function getOutput() {
        return $this->output;
    }
}

function main() {
    global $argv;
    
    // Einfacher Argument Parser
    $args = parseArgs($argv);
    
    if (!isset($args['job'])) {
        echo "❌ Job argument is required\n";
        exit(1);
    }
    
    $jobPath = $args['job'];
    if (!file_exists($jobPath)) {
        echo "❌ Job not found: {$jobPath}\n";
        exit(1);
    }
    
    $dispatcher = new JobDispatcher();
    $targetLangs = isset($args['langs']) ? explode(",", $args['langs']) : ["perl5"];
    
    // Determine weight
    if (isset($args['weight'])) {
        $weight = $args['weight'];
    } else {
        $weight = $dispatcher->getJobWeight($jobPath, count($targetLangs));
    }
    
    // Select node
    $selectedNode = $dispatcher->selectNode($weight);
    
    // Output
    echo "📦 Job Dispatch Information\n";
    echo str_repeat("=", 50) . "\n";
    echo "Job: {$jobPath}\n";
    echo "Size: " . filesize($jobPath) . " bytes\n";
    echo "Target langs: " . implode(", ", $targetLangs) . "\n";
    echo "Job weight: {$weight}\n";
    echo "Selected node: {$selectedNode}\n";
    echo str_repeat("=", 50) . "\n";
    
    if (isset($args['execute'])) {
        echo "\n🚀 Executing on {$selectedNode}...\n";
        // TODO: Implement remote execution
        echo "(Remote execution not yet implemented)\n";
    } else {
        echo "\n💡 To execute: php " . basename(__FILE__) . " --job {$args['job']} --execute\n";
    }
}

function parseArgs($argv) {
    $args = [];
    for ($i = 1; $i < count($argv); $i++) {
        $arg = $argv[$i];
        if (strpos($arg, '--') === 0) {
            $key = substr($arg, 2);
            if ($key === 'execute' || $key === 'x') {
                $args['execute'] = true;
            } elseif (isset($argv[$i+1]) && strpos($argv[$i+1], '-') !== 0) {
                $args[$key] = $argv[$i+1];
                $i++;
            } else {
                $args[$key] = true;
            }
        } elseif (strpos($arg, '-') === 0) {
            $key = substr($arg, 1);
            if ($key === 'x') {
                $args['execute'] = true;
            } elseif (isset($argv[$i+1]) && strpos($argv[$i+1], '-') !== 0) {
                $args[$key] = $argv[$i+1];
                $i++;
            } else {
                $args[$key] = true;
            }
        }
    }
    return $args;
}

main();
?>
