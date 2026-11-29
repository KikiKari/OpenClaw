<?php
// abstraction-provenance: {"artifact_sha256": "676a050cbad751d4e9c94628d6664fa17c456b316ba47d9de06113883d11b0b4", "source_sha256": "40b902ee3739509c4b2ef72ed57b4d983e5b509f6e446d20ab14d630d9773322", "target_language": "php"}
// json_batch_processor.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:skills/json-utils/scripts/json_batch_processor.py
// auch in: OpenClaw@gateway2:skills/json-utils/scripts/json_batch_processor.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * Batch JSON Processor - Verarbeitet mehrere JSON-Dateien oder JSON-Lines (NDJSON).
 */

// Prüfe ob benötigte Funktionen vorhanden sind
if (!function_exists('json_decode')) {
    die("PHP JSON-Erweiterung ist nicht verfügbar.\n");
}

require_once 'json_processor.php';

class BatchResult {
    /** @var int */
    public $index;
    /** @var string */
    public $source;
    /** @var bool */
    public $success;
    /** @var mixed|null */
    public $data;
    /** @var string|null */
    public $error;

    /**
     * @param int $index
     * @param string $source
     * @param bool $success
     * @param mixed|null $data
     * @param string|null $error
     */
    public function __construct($index, $source, $success, $data = null, $error = null) {
        $this->index = $index;
        $this->source = $source;
        $this->success = $success;
        $this->data = $data;
        $this->error = $error;
    }

    /**
     * @return array
     */
    public function toDict() {
        return [
            "index" => $this->index,
            "source" => $this->source,
            "success" => $this->success,
            "data" => $this->data,
            "error" => $this->error
        ];
    }
}

/**
 * Liest JSON-Lines (NDJSON) Datei Zeile für Zeile.
 *
 * @param string $filePath Pfad zur .jsonl oder .ndjson Datei
 * @return Generator
 */
function readJsonl($filePath) {
    $handle = fopen($filePath, 'r');
    if (!$handle) {
        throw new Exception("Cannot open file: $filePath");
    }

    $lineNum = 1;
    while (($line = fgets($handle)) !== false) {
        $line = trim($line);
        if (empty($line)) {
            $lineNum++;
            continue;
        }

        $decoded = json_decode($line, true);
        if ($decoded === null && json_last_error() !== JSON_ERROR_NONE) {
            yield new BatchResult(
                $lineNum,
                "$filePath:$lineNum",
                false,
                null,
                "JSON decode error: " . json_last_error_msg()
            );
        } else {
            yield $decoded;
        }
        $lineNum++;
    }
    fclose($handle);
}

/**
 * Verarbeitet eine Liste von Inputs parallel.
 *
 * @param array $inputs Liste der zu verarbeitenden Eingaben (Strings oder Pfade)
 * @param callable $processor Funktion, die (input, index) -> BatchResult zurückgibt
 * @param int $maxWorkers Anzahl paralleler Worker
 * @return array Liste der BatchResult-Objekte
 */
function processBatch($inputs, $processor, $maxWorkers = 4) {
    // In PHP gibt es kein natives Thread-Pooling wie in Python.
    // Daher wird hier sequentielle Verarbeitung verwendet.
    $results = [];
    foreach ($inputs as $idx => $inp) {
        try {
            $results[] = call_user_func($processor, $inp, $idx);
        } catch (Exception $e) {
            $results[] = new BatchResult(
                $idx,
                (string)$inp,
                false,
                null,
                "Unexpected error: " . $e->getMessage()
            );
        }
    }

    usort($results, function($a, $b) {
        return $a->index - $b->index;
    });

    return $results;
}

/**
 * Verarbeitet mehrere JSON-Dateien im Batch.
 *
 * @param array $filePaths Liste der Datei-Pfade
 * @param bool $repair Ob JSON-Reparatur angewendet werden soll
 * @param mixed|null $validateModel Optionales Validierungsmodell
 * @param int $maxWorkers Parallele Worker
 * @return array Liste der BatchResult-Objekte
 */
function processFileBatch($filePaths, $repair = true, $validateModel = null, $maxWorkers = 4) {
    $processor = function($path, $idx) use ($repair, $validateModel) {
        try {
            $content = file_get_contents($path);
            if ($content === false) {
                throw new Exception("Could not read file: $path");
            }

            if ($validateModel !== null) {
                $data = parseAndValidate($content, $validateModel, $repair);
            } else {
                $data = parseJson($content, $repair);
            }

            return new BatchResult(
                $idx,
                (string)$path,
                true,
                $data
            );
        } catch (JSONProcessingError $e) {
            return new BatchResult(
                $idx,
                (string)$path,
                false,
                null,
                $e->getMessage()
            );
        } catch (Exception $e) {
            return new BatchResult(
                $idx,
                (string)$path,
                false,
                null,
                get_class($e) . ": " . $e->getMessage()
            );
        }
    };

    return processBatch($filePaths, $processor, $maxWorkers);
}

/**
 * Verarbeitet eine JSON-Lines Datei.
 *
 * @param string $filePath Pfad zur .jsonl Datei
 * @param bool $repair Ob Reparatur angewendet werden soll
 * @param mixed|null $validateModel Optionales Validierungsmodell
 * @return array Liste der BatchResult-Objekte
 */
function processJsonlFile($filePath, $repair = true, $validateModel = null) {
    $results = [];
    $handle = fopen($filePath, 'r');
    if (!$handle) {
        throw new Exception("Cannot open file: $filePath");
    }

    $lineNum = 1;
    while (($line = fgets($handle)) !== false) {
        $line = trim($line);
        if (empty($line)) {
            $lineNum++;
            continue;
        }

        try {
            if ($validateModel !== null) {
                $data = parseAndValidate($line, $validateModel, $repair);
            } else {
                $data = parseJson($line, $repair);
            }

            $results[] = new BatchResult(
                $lineNum,
                "$filePath:$lineNum",
                true,
                $data
            );
        } catch (JSONProcessingError $e) {
            $results[] = new BatchResult(
                $lineNum,
                "$filePath:$lineNum",
                false,
                null,
                $e->getMessage()
            );
        }

        $lineNum++;
    }
    fclose($handle);

    return $results;
}

/**
 * Schreibt BatchResult-Liste als JSON-Lines.
 *
 * @param array $results Liste der Ergebnisse
 * @param string $outputPath Ausgabedatei
 * @param bool $onlySuccessful Nur erfolgreiche Ergebnisse schreiben
 * @return void
 */
function writeJsonl($results, $outputPath, $onlySuccessful = true) {
    $handle = fopen($outputPath, 'w');
    if (!$handle) {
        throw new Exception("Cannot write to file: $outputPath");
    }

    foreach ($results as $result) {
        if ($onlySuccessful && !$result->success) {
            continue;
        }
        fwrite($handle, json_encode($result->toDict(), JSON_UNESCAPED_UNICODE) . "\n");
    }
    fclose($handle);
}

/**
 * Hauptprogramm
 */
function main() {
    global $argv, $argc;

    // Einfacher Argumentparser
    $options = getopt("lrswo:", ["jsonl", "repair", "summary", "workers:", "output:"]);
    $inputs = array_slice($argv, 1);

    // Filtere Optionen aus den Inputs
    $filteredInputs = [];
    for ($i = 1; $i < count($argv); $i++) {
        if (strpos($argv[$i], '-') === 0) {
            // Überspringe Optionen und ihre Werte
            if (in_array($argv[$i], ['-w', '--workers', '-o', '--output'])) {
                $i++; // Wert überspringen
            }
            continue;
        }
        $filteredInputs[] = $argv[$i];
    }

    $isJsonl = isset($options['l']) || isset($options['jsonl']);
    $repair = isset($options['r']) || isset($options['repair']);
    $workers = isset($options['w']) ? (int)$options['w'] : (isset($options['workers']) ? (int)$options['workers'] : 4);
    $output = $options['o'] ?? ($options['output'] ?? null);
    $summary = isset($options['s']) || isset($options['summary']);

    if (count($filteredInputs) === 0) {
        fwrite(STDERR, "Keine Eingabedateien angegeben.\n");
        exit(1);
    }

    $allResults = [];

    if ($isJsonl) {
        // JSON-Lines Modus
        foreach ($filteredInputs as $inputPath) {
            try {
                $results = processJsonlFile($inputPath, $repair);
                $allResults = array_merge($allResults, $results);
            } catch (Exception $e) {
                fwrite(STDERR, "Fehler beim Verarbeiten von $inputPath: " . $e->getMessage() . "\n");
                exit(1);
            }
        }
    } else {
        // Standard JSON Batch
        $allResults = processFileBatch($filteredInputs, $repair, null, $workers);
    }

    // Statistiken berechnen
    $successful = 0;
    $failed = 0;
    foreach ($allResults as $result) {
        if ($result->success) {
            $successful++;
        } else {
            $failed++;
        }
    }

    if ($summary) {
        echo "Processed: " . count($allResults) . "\n";
        echo "Successful: $successful\n";
        echo "Failed: $failed\n";
    } else {
        foreach ($allResults as $result) {
            if ($result->success) {
                echo json_encode($result->data, JSON_UNESCAPED_UNICODE) . "\n";
            } else {
                fwrite(STDERR, "ERROR [{$result->source}]: {$result->error}\n");
            }
        }
    }

    // Optional: JSONL Output
    if ($output) {
        try {
            writeJsonl($allResults, $output, false);
            fwrite(STDERR, "\nResults written to: $output\n");
        } catch (Exception $e) {
            fwrite(STDERR, "Fehler beim Schreiben der Ausgabedatei: " . $e->getMessage() . "\n");
            exit(1);
        }
    }

    exit($failed === 0 ? 0 : 1);
}

// Wenn das Skript direkt aufgerufen wird
if (basename(__FILE__) === basename($_SERVER['SCRIPT_NAME'])) {
    main();
}
?>
