<?php
// abstraction-provenance: {"artifact_sha256": "216175aaf2a0adb189bdc76d0e20eebfbb62f3c253677d63a2f7c2f5a43e1ed1", "source_sha256": "5081f9f0745ca8b2223c2de657aa97d48e58ccf61c24467e46c9d562803e34a6", "target_language": "php"}
// log_collector.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:skills/log-collector/scripts/log_collector.py
// auch in: OpenClaw@gateway2:skills/log-collector/scripts/log_collector.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * Log Collector Sub-Agent
 * Sammelt Logs von allen Nodes via SSH/VPN alle 3 Stunden
 */

$workspace = "/home/openclaw/.openclaw/workspace";
$dbPath = $workspace . "/db/logs.db";
$logDir = $workspace . "/logs/log-collector";

if (!file_exists($logDir)) {
    mkdir($logDir, 0755, true);
}

class Logger {
    private $logFile;
    
    public function __construct() {
        $today = date('Y-m-d');
        $this->logFile = $GLOBALS['logDir'] . "/{$today}.log";
    }
    
    public function log($level, $msg) {
        $ts = date('c');
        $line = "[{$ts}] [{$level}] {$msg}\n";
        echo $line;
        file_put_contents($this->logFile, $line, FILE_APPEND | LOCK_EX);
    }
    
    public function info($msg) { $this->log('INFO', $msg); }
    public function error($msg) { $this->log('ERROR', $msg); }
}

class LogCollector {
    private $logger;
    private $pdo;
    
    public function __construct() {
        $this->logger = new Logger();
    }
    
    public function connectDb() {
        global $dbPath, $workspace;
        $this->pdo = new PDO("sqlite:{$dbPath}");
        $this->pdo->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
        $this->pdo->setAttribute(PDO::ATTR_DEFAULT_FETCH_MODE, PDO::FETCH_ASSOC);
        
        // Schema initialisieren falls nicht existiert
        $this->_initSchema();
        return $this->pdo;
    }
    
    private function _initSchema() {
        global $workspace;
        $stmt = $this->pdo->query("SELECT name FROM sqlite_master WHERE type='table'");
        if (!$stmt->fetch()) {
            $schemaPath = $workspace . "/db/logs.db.schema.sql";
            if (file_exists($schemaPath)) {
                $sql = file_get_contents($schemaPath);
                $this->pdo->exec($sql);
            }
        }
    }
    
    public function getNodes() {
        $stmt = $this->pdo->query("SELECT * FROM nodes");
        return $stmt->fetchAll();
    }
    
    public function checkVpn($ip) {
        $command = "ping -c 1 -W 3 " . escapeshellarg($ip);
        $descriptorspec = [
            0 => ["pipe", "r"],
            1 => ["pipe", "w"],
            2 => ["pipe", "w"]
        ];
        
        $process = proc_open($command, $descriptorspec, $pipes);
        if (is_resource($process)) {
            $status = proc_get_status($process);
            $startTime = time();
            
            while ($status['running'] && (time() - $startTime) < 10) {
                usleep(100000);
                $status = proc_get_status($process);
            }
            
            if ($status['running']) {
                proc_terminate($process);
                proc_close($process);
                return false;
            }
            
            $returnCode = proc_close($process);
            return $returnCode === 0;
        }
        return false;
    }
    
    public function sshConnectAndCollect($node) {
        $nodeId = $node['node_id'];
        $vpnIp = $node['vpn_ip'] ?? $node['tailscale_ip'] ?? $node['wireguard_ip'] ?? null;
        
        if (!$vpnIp) {
            $this->logger->error("{$nodeId}: Keine VPN-IP konfiguriert");
            return null;
        }
        
        // 1. VPN-Check
        $this->logger->info("{$nodeId}: Prüfe VPN {$vpnIp}...");
        if (!$this->checkVpn($vpnIp)) {
            $this->logger->error("{$nodeId}: VPN nicht erreichbar");
            $this->_logSshConnection($nodeId, 'tailscale', false, 'VPN unreachable');
            return null;
        }
        
        // 2. SSH-Verbindung
        $this->logger->info("{$nodeId}: Verbinde via SSH...");
        try {
            // Logs abholen (ohne cd wegen exec-Beschränkungen)
            $logCommands = [
                "journalctl -n 500 --no-pager",
                "tail -n 200 /var/log/syslog 2>/dev/null || echo 'no syslog'",
                "tail -n 200 ~/.openclaw/logs/*.log 2>/dev/null || echo 'no openclaw logs'"
            ];
            
            $logsCollected = [];
            foreach ($logCommands as $cmd) {
                $fullCommand = "ssh -o ConnectTimeout=10 -o StrictHostKeyChecking=no openclaw@" . escapeshellarg($vpnIp) . " " . escapeshellarg($cmd);
                
                $descriptorspec = [
                    0 => ["pipe", "r"],
                    1 => ["pipe", "w"],
                    2 => ["pipe", "w"]
                ];
                
                $process = proc_open($fullCommand, $descriptorspec, $pipes);
                if (is_resource($process)) {
                    $startTime = time();
                    $output = "";
                    $errors = "";
                    
                    while (!feof($pipes[1]) || !feof($pipes[2])) {
                        if (!feof($pipes[1])) {
                            $output .= fread($pipes[1], 8192);
                        }
                        if (!feof($pipes[2])) {
                            $errors .= fread($pipes[2], 8192);
                        }
                        
                        if ((time() - $startTime) > 30) {
                            proc_terminate($process);
                            throw new Exception("SSH command timeout");
                        }
                        
                        usleep(100000);
                    }
                    
                    $returnCode = proc_close($process);
                    
                    if ($returnCode === 0) {
                        $logsCollected[] = [
                            'command' => $cmd,
                            'output' => $output,
                            'timestamp' => date('c')
                        ];
                    }
                }
            }
            
            // Erfolg loggen
            $this->_logSshConnection($nodeId, 'ssh', true, null);
            
            // In DB speichern
            $this->_insertLogs($nodeId, $logsCollected);
            
            return count($logsCollected);
            
        } catch (Exception $e) {
            if (strpos($e->getMessage(), 'timeout') !== false) {
                $this->logger->error("{$nodeId}: SSH Timeout");
                $this->_logSshConnection($nodeId, 'ssh', false, 'Timeout');
            } else {
                $this->logger->error("{$nodeId}: SSH Fehler: " . $e->getMessage());
                $this->_logSshConnection($nodeId, 'ssh', false, $e->getMessage());
            }
            return null;
        }
    }
    
    private function _logSshConnection($nodeId, $connType, $success, $error) {
        $stmt = $this->pdo->prepare('
            INSERT INTO ssh_connections (node_id, connection_type, success, error_message)
            VALUES (?, ?, ?, ?)
        ');
        $stmt->execute([$nodeId, $connType, $success ? 1 : 0, $error]);
    }
    
    private function _insertLogs($nodeId, $logs) {
        $stmt = $this->pdo->prepare('
            INSERT INTO logs (node_id, log_type, source, content, severity, 
                            collected_by, collection_method, retention_until)
            VALUES (?, "system", ?, ?, "info", ?, "ssh", ?)
        ');
        
        $retention = date('c', strtotime('+30 days'));
        $insertCount = 0;
        
        foreach ($logs as $logEntry) {
            $source = substr($logEntry['command'], 0, 50);
            $content = substr($logEntry['output'], 0, 10000);
            $stmt->execute([$nodeId, $source, $content, 'node1', $retention]);
            $insertCount++;
        }
        
        $this->logger->info("{$nodeId}: {$insertCount} Log-Einträge gespeichert");
    }
    
    public function cleanupRetention() {
        $stmt = $this->pdo->prepare('DELETE FROM logs WHERE retention_until < datetime("now")');
        $stmt->execute();
        $deleted = $stmt->rowCount();
        $this->logger->info("Retention-Cleanup: {$deleted} alte Logs gelöscht");
        return $deleted;
    }
    
    public function runCollectionCycle() {
        $this->logger->info(str_repeat("=", 60));
        $this->logger->info("LOG COLLECTOR CYCLE START");
        $this->logger->info(str_repeat("=", 60));
        
        $this->connectDb();
        
        // 1. Nodes holen
        $nodes = $this->getNodes();
        $this->logger->info("Gefunden: " . count($nodes) . " Nodes");
        
        // 2. Collection-Run starten
        $stmt = $this->pdo->prepare('
            INSERT INTO collection_runs (started_at, nodes_total)
            VALUES (CURRENT_TIMESTAMP, ?)
        ');
        $stmt->execute([count($nodes)]);
        $runId = $this->pdo->lastInsertId();
        
        // 3. Für jeden Node sammeln
        $successCount = 0;
        $failedCount = 0;
        $totalLogs = 0;
        
        foreach ($nodes as $node) {
            if ($node['node_id'] === 'node1') {
                // Lokale Logs (Gateway selbst)
                $this->logger->info("node1: Lokale Collection (Gateway)");
                $successCount++;
            } else {
                // Remote-Node abfragen
                $result = $this->sshConnectAndCollect($node);
                if ($result !== null) {
                    $successCount++;
                    $totalLogs += $result;
                } else {
                    $failedCount++;
                }
            }
        }
        
        // 4. Run abschließen
        $stmt = $this->pdo->prepare('
            UPDATE collection_runs SET
                finished_at = CURRENT_TIMESTAMP,
                nodes_success = ?,
                nodes_failed = ?,
                logs_collected = ?
            WHERE run_id = ?
        ');
        $stmt->execute([$successCount, $failedCount, $totalLogs, $runId]);
        
        // 5. Retention-Cleanup
        $this->logger->info("Retention-Cleanup (30 Tage)...");
        $this->cleanupRetention();
        
        $this->logger->info(str_repeat("=", 60));
        $this->logger->info("SUMMARY: {$successCount} OK, {$failedCount} Failed, {$totalLogs} Logs");
        $this->logger->info(str_repeat("=", 60));
    }
}

function main() {
    echo str_repeat("=", 60) . "\n";
    echo "LOG COLLECTOR\n";
    echo str_repeat("=", 60) . "\n";
    
    $collector = new LogCollector();
    
    try {
        $collector->runCollectionCycle();
    } catch (Exception $e) {
        echo "CRITICAL ERROR: " . $e->getMessage() . "\n";
        echo $e->getTraceAsString() . "\n";
        exit(1);
    }
}

main();
