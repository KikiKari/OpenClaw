<?php
// abstraction-provenance: {"artifact_sha256": "e4ad8f20f4f2594651f28f520ad29f334ba95488795f6c08ac673ee063f8b628", "source_sha256": "adf9a4091a19615b849b1c683d30174e607981f4fc0b5a5274e9dafd064e4643", "target_language": "php"}
// actions_batch_wakeup.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_batch_wakeup.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
/**
 * Wake the normal observer for active, undelivered Actions requests.
 */
declare(strict_types=1);

require_once 'github_actions_inbox.php';
require_once 'github_result_outbox.php';
require_once 'observation_queue.php';

class ActionsBatchWakeup {
    private $log;

    public function __construct() {
        $this->log = new class {
            public function debug($msg) { error_log("DEBUG: $msg"); }
            public function info($msg) { error_log("INFO: $msg"); }
            public function warning($msg) { error_log("WARNING: $msg"); }
            public function error($msg) { error_log("ERROR: $msg"); }
        };
    }

    private function pending($requests) {
        $db = connect();
        try {
            github_result_outbox_initialize($db);
            
            $pending_requests = [];
            foreach ($requests as $request) {
                $stmt = $db->prepare('SELECT 1 FROM actions_result_outbox WHERE run_id=? AND run_attempt=? AND status_confirmed=1');
                $stmt->bindValue(1, $request['run_id']);
                $stmt->bindValue(2, $request['run_attempt']);
                $result = $stmt->execute();
                
                if (!$result->fetchArray(SQLITE3_ASSOC)) {
                    $pending_requests[] = $request;
                }
            }
            
            return $pending_requests;
        } finally {
            $db->close();
        }
    }

    public function wake($token, $discover = null, $start = null) {
        if ($discover === null) {
            $discover = 'github_actions_inbox_discover';
        }
        if ($start === null) {
            $start = function($cmd, $options) {
                $process = proc_open($cmd, [
                    0 => ["pipe", "r"],
                    1 => ["pipe", "w"],
                    2 => ["pipe", "w"]
                ], $pipes);
                
                if (!is_resource($process)) {
                    throw new RuntimeException('Failed to start process');
                }
                
                fclose($pipes[0]);
                $stdout = stream_get_contents($pipes[1]);
                $stderr = stream_get_contents($pipes[2]);
                fclose($pipes[1]);
                fclose($pipes[2]);
                
                $return_code = proc_close($process);
                
                return (object)[
                    'returncode' => $return_code,
                    'stdout' => $stdout,
                    'stderr' => $stderr
                ];
            };
        }
        
        $requests = $this->pending($discover($token));
        if (empty($requests)) {
            return 'not_needed';
        }
        
        $result = $start(['systemctl', '--user', 'start', '--no-block', 'openclaw-actions-batch-observer.service'], [
            'capture_output' => true,
            'text' => true,
            'timeout' => 15,
            'check' => false
        ]);
        
        if ($result->returncode !== 0) {
            throw new RuntimeException('observer_wakeup_failed');
        }
        
        return 'requested';
    }
}

function pending($requests) {
    $instance = new ActionsBatchWakeup();
    return $instance->pending($requests);
}

function wake($token, $discover = null, $start = null) {
    $instance = new ActionsBatchWakeup();
    return $instance->wake($token, $discover, $start);
}
?>
