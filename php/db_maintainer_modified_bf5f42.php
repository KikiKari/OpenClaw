<?php
// abstraction-provenance: {"artifact_sha256": "7d7be758d890063b5b7c9428d74e528fcf4eaf9cacb8ed45318ce6294ebb85d5", "source_sha256": "bf5f42b163736e39ac6cc25962a1fa20d11c1e128ce31df62325be06a905b8bb", "target_language": "php"}
// db_maintainer_modified.py — portiert nach php
// Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_modified.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py
/**
 * Database Maintainer Sub-Agent
 * Automated database maintenance with 30min checks, hourly backups (3 days retention),
 * band tree command execution for important/openclaw-tree.txt
 */

// Updated workspace path for current sandbox environment
define('WORKSPACE', '/workspace');
define('DB_DIR', WORKSPACE . '/db');
define('BACKUP_DIR', DB_DIR . '/backups');
define('LOG_DIR', WORKSPACE . '/logs/db-maintainer');
define('IMPORTANT_DIR', WORKSPACE . '/important');

// Verzeichnisse erstellen
if (!is_dir(BACKUP_DIR)) {
    @mkdir(BACKUP_DIR, 0777, true);
}
if (!is_dir(LOG_DIR)) {
    @mkdir(LOG_DIR, 0777, true);
}


class Logger
{
    /** Einfacher Logger mit Datei-Ausgabe */
    private $logFile;

    public function __construct()
    {
        $today = date('Y-m-d');
        $this->logFile = LOG_DIR . '/' . $today . '.log';
    }

    public function log($level, $message)
    {
        $timestamp = date('Y-m-d H:i:s');
        $line = '[' . $timestamp . '] [' . $level . '] ' . $message;
        echo $line . PHP_EOL;
        file_put_contents($this->logFile, $line . "\n", FILE_APPEND);
    }

    public function info($msg)
    {
        $this->log('INFO', $msg);
    }

    public function warn($msg)
    {
        $this->log('WARN', $msg);
    }

    public function error($msg)
    {
        $this->log('ERROR', $msg);
    }
}


class DatabaseMaintainer
{
    private $logger;
    private $stateFile;
    private $retentionDays;

    public function __construct()
    {
        $this->logger = new Logger();
        $this->stateFile = DB_DIR . '/maintainer_state.json';
        $this->retentionDays = 3; // 3 Tage Backup-Aufbewahrung
    }

    /**
     * Lädt letzten Check-Zustand
     */
    public function loadState()
    {
        if (file_exists($this->stateFile)) {
            $raw = file_get_contents($this->stateFile);
            $data = json_decode($raw, true);
            if (is_array($data)) {
                return $data;
            }
        }
        return [
            'last_check' => null,
            'last_backup' => null,
            'last_tree_update' => null,
            'file_hashes' => new stdClass(),
        ];
    }

    /**
     * Speichert aktuellen Zustand
     */
    public function saveState($state)
    {
        file_put_contents(
            $this->stateFile,
            json_encode($state, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES)
        );
    }

    /**
     * Berechnet MD5-Hash einer Datei
     */
    public function getFileHash($filepath)
    {
        try {
            $hash = @md5_file($filepath);
            return $hash === false ? null : $hash;
        } catch (Throwable $e) {
            return null;
        }
    }

    /**
     * Führt tree -a -L 8 auf workspace aus und gibt Ergebnis zurück
     */
    public function runTreeCommand()
    {
        try {
            $descriptors = [
                0 => ['pipe', 'r'],
                1 => ['pipe', 'w'],
                2 => ['pipe', 'w'],
            ];

            $process = proc_open(['tree', '-a', '-L', '8', WORKSPACE], $descriptors, $pipes);
            if (!is_resource($process)) {
                $this->logger->error('tree command konnte nicht gestartet werden');
                return null;
            }

            fclose($pipes[0]);
            stream_set_blocking($pipes[1], false);
            stream_set_blocking($pipes[2], false);

            $stdout = '';
            $stderr = '';
            $start = microtime(true);
            $timedOut = false;
            $exitCode = null;

            while (true) {
                $status = proc_get_status($process);

                if (!$status['running']) {
                    $exitCode = $status['exitcode'];
                    $stdout .= stream_get_contents($pipes[1]);
                    $stderr .= stream_get_contents($pipes[2]);
                    break;
                }

                if ((microtime(true) - $start) > 60) {
                    $timedOut = true;
                    proc_terminate($process, 9);
                    break;
                }

                $read = [$pipes[1], $pipes[2]];
                $write = null;
                $except = null;
                $ready = @stream_select($read, $write, $except, 0, 100000);

                if ($ready > 0) {
                    foreach ($read as $stream) {
                        $chunk = fread($stream, 8192);
                        if ($chunk === false || $chunk === '') {
                            continue;
                        }
                        if ($stream === $pipes[1]) {
                            $stdout .= $chunk;
                        } else {
                            $stderr .= $chunk;
                        }
                    }
                }
            }

            if ($timedOut) {
                @fclose($pipes[1]);
                @fclose($pipes[2]);
                proc_close($process);
                $this->logger->error('tree command Timeout nach 60 Sekunden');
                return null;
            }

            @fclose($pipes[1]);
            @fclose($pipes[2]);
            proc_close($process);

            if ($exitCode === 0) {
                $this->logger->info('tree -a -L 8 erfolgreich ausgeführt');
                return $stdout;
            }

            $this->logger->error('tree command fehlgeschlagen: ' . trim($stderr));
            return null;
        } catch (Throwable $e) {
            $this->logger->error('tree command Fehler: ' . $e->getMessage());
            return null;
        }
    }
}
