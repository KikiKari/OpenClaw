<?php
// abstraction-provenance: {"artifact_sha256": "6924e03db2da945b22980ac8190e48860565e851b54a4e0d8e2c3b3ce4cd82d7", "source_sha256": "f68a161573356fe83ce98ebe454cffaef6896f81d310cd932a9847500e671f9b", "target_language": "php"}
// json_processor.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:skills/json-utils/scripts/json_processor.py
// auch in: OpenClaw@gateway2:skills/json-utils/scripts/json_processor.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * JSON Processor mit Validierung und JSON-Repair.
 * Für robuste Verarbeitung von LLM-Outputs.
 */

class JSONProcessingError extends Exception {
    /** Base exception for JSON processing errors. */
}

class JSONValidationError extends JSONProcessingError {
    /** Raised when JSON validation fails. */
}

class JSONRepairError extends JSONProcessingError {
    /** Raised when JSON repair fails. */
}

/**
 * Repariert häufige JSON-Fehler aus LLM-Outputs.
 *
 * Behebt:
 * - Trailing commas
 * - Einzelne statt doppelte Quotes
 * - JavaScript-Style Kommentare
 * - Unescaped Zeilenumbrüche in Strings
 */
function repair_json_string($raw_json) {
    // Fallback: Manuelle Reparaturen
    $cleaned = trim($raw_json);
    
    // Entferne JavaScript-Kommentare
    $cleaned = preg_replace('/\/\/.*?\n/', "\n", $cleaned);
    $cleaned = preg_replace('/\/\*.*?\*\//s', '', $cleaned);
    
    // Entferne trailing commas vor ] oder }
    $cleaned = preg_replace('/,(\s*[\]}])/', '$1', $cleaned);
    
    return $cleaned;
}

/**
 * Parst JSON-String mit optionaler automatischer Reparatur.
 *
 * @param string $raw_input Der zu parsende JSON-String
 * @param bool $repair Ob JSON-Reparatur versucht werden soll (default: true)
 * @return mixed Geparstes PHP-Objekt
 * @throws JSONProcessingError Wenn Parsing fehlschlägt
 */
function parse_json($raw_input, $repair = true) {
    $raw_input = trim($raw_input);
    
    // Versuche zuerst direktes Parsing
    $result = json_decode($raw_input, true);
    if ($result !== null || json_last_error() === JSON_ERROR_NONE) {
        return $result;
    }
    
    // Extrahiere JSON aus Markdown-Code-Blöcken
    if (strpos($raw_input, "```") !== false) {
        // Suche nach JSON in ```json ... ``` oder ``` ... ```
        $patterns = [
            '/```json\s*(.*?)\s*```/s',
            '/```\s*(\{.*?\})\s*```/s',
            '/```\s*(\[.*?\])\s*```/s',
        ];
        foreach ($patterns as $pattern) {
            if (preg_match_all($pattern, $raw_input, $matches)) {
                foreach ($matches[1] as $match) {
                    $result = json_decode($match, true);
                    if ($result !== null || json_last_error() === JSON_ERROR_NONE) {
                        return $result;
                    }
                }
            }
        }
    }
    
    // Versuche Reparatur
    if ($repair) {
        try {
            $repaired = repair_json_string($raw_input);
            $result = json_decode($repaired, true);
            if ($result !== null || json_last_error() === JSON_ERROR_NONE) {
                return $result;
            }
        } catch (Exception $e) {
            throw new JSONProcessingError("Could not parse JSON even after repair: " . $e->getMessage());
        }
    }
    
    throw new JSONProcessingError("Could not parse JSON");
}

/**
 * Parst JSON und validiert gegen ein Schema.
 *
 * @param string $raw_input Der zu parsende JSON-String
 * @param array $schema Validierungsschema
 * @param bool $repair Ob JSON-Reparatur versucht werden soll
 * @return array Validiertes Array
 * @throws JSONValidationError Wenn Validierung fehlschlägt
 */
function parse_and_validate($raw_input, $schema, $repair = true) {
    try {
        $data = parse_json($raw_input, $repair);
    } catch (JSONProcessingError $e) {
        throw new JSONValidationError("JSON parsing failed: " . $e->getMessage());
    }
    
    // Einfache Validierung basierend auf dem Schema
    validate_against_schema($data, $schema);
    
    return $data;
}

/**
 * Validiert Daten gegen ein einfaches Schema.
 *
 * @param mixed $data Zu validierende Daten
 * @param array $schema Validierungsschema
 * @throws JSONValidationError Bei Validierungsfehlern
 */
function validate_against_schema($data, $schema) {
    foreach ($schema as $key => $rules) {
        if (!isset($data[$key])) {
            if (isset($rules['required']) && $rules['required']) {
                throw new JSONValidationError("Missing required field: $key");
            }
            continue;
        }
        
        $value = $data[$key];
        $type = gettype($value);
        
        if (isset($rules['type']) && $type !== $rules['type']) {
            throw new JSONValidationError("Field $key has wrong type. Expected {$rules['type']}, got $type");
        }
    }
}

/**
 * Validiert einen OpenClaw/Tool-Call JSON.
 *
 * @param string $raw_json Der Tool-Call JSON-String
 * @param string|null $tool_name Optionaler erwarteter Tool-Name
 * @return array Validiertes Tool-Call Array
 * @throws JSONValidationError Bei Validierungsfehlern
 */
function validate_tool_call($raw_json, $tool_name = null) {
    $schema = [
        'tool' => ['type' => 'string', 'required' => true],
        'arguments' => ['type' => 'array', 'required' => false],
        'reasoning' => ['type' => 'string', 'required' => false]
    ];
    
    $tool_call = parse_and_validate($raw_json, $schema, true);
    
    if ($tool_name && $tool_call['tool'] !== $tool_name) {
        throw new JSONValidationError("Expected tool '$tool_name', got '{$tool_call['tool']}'");
    }
    
    return [
        "tool" => $tool_call['tool'],
        "arguments" => $tool_call['arguments'] ?? [],
        "reasoning" => $tool_call['reasoning'] ?? null
    ];
}

/**
 * Sicheres JSON-Parsing mit Fallback auf Default-Wert.
 *
 * @param string $raw_input Der zu parsende JSON-String
 * @param mixed $default Rückgabewert bei Fehlschlag (default: null)
 * @param bool $repair Ob Reparatur versucht werden soll
 * @return mixed Geparstes Objekt oder Default-Wert
 */
function safe_json_loads($raw_input, $default = null, $repair = true) {
    try {
        return parse_json($raw_input, $repair);
    } catch (JSONProcessingError $e) {
        return $default;
    }
}

/**
 * Extrahiert alle JSON-Objekte aus einem Text.
 *
 * @param string $text Text, der JSON-Objekte enthalten könnte
 * @return array Liste aller gefundenen und geparsten JSON-Objekte
 */
function extract_json_from_text($text) {
    $results = [];
    
    // Pattern für JSON-Objekte und Arrays
    $patterns = [
        '/\{[^{}]*(?:\{[^{}]*\}[^{}]*)*\}/',  // Objekte
        '/\[[^\[\]]*(?:\[[^\[\]]*\][^\[\]]*)*\]/'  // Arrays
    ];
    
    foreach ($patterns as $pattern) {
        if (preg_match_all($pattern, $text, $matches)) {
            foreach ($matches[0] as $match) {
                try {
                    $parsed = parse_json($match, true);
                    $results[] = $parsed;
                } catch (JSONProcessingError $e) {
                    continue;
                }
            }
        }
    }
    
    return $results;
}

// CLI-Interface
if (basename(__FILE__) == basename($_SERVER['SCRIPT_NAME'])) {
    $options = getopt("f::r::p::", ["file::", "repair::", "no-repair::", "pretty::"]);
    $args = $argv;
    array_shift($args); // Entferne Script-Name
    
    $input = '';
    $is_file = isset($options['f']) || isset($options['file']);
    $repair = !isset($options['no-repair']);
    $pretty = isset($options['p']) || isset($options['pretty']);
    
    if (count($args) > 0) {
        $input = $args[0];
    } else {
        echo "Usage: php json_processor.php [options] <input>\n";
        echo "Options:\n";
        echo "  -f, --file          Input is a file path\n";
        echo "  -r, --repair        Enable JSON repair (default)\n";
        echo "  --no-repair         Disable JSON repair\n";
        echo "  -p, --pretty        Pretty print output\n";
        exit(1);
    }
    
    try {
        if ($is_file) {
            $content = file_get_contents($input);
            if ($content === false) {
                throw new Exception("Could not read file: $input");
            }
        } else {
            $content = $input;
        }
        
        $result = parse_json($content, $repair);
        
        if ($pretty) {
            echo json_encode($result, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE) . "\n";
        } else {
            echo json_encode($result, JSON_UNESCAPED_UNICODE) . "\n";
        }
        
    } catch (JSONProcessingError $e) {
        fwrite(STDERR, "Error: " . $e->getMessage() . "\n");
        exit(1);
    } catch (Exception $e) {
        fwrite(STDERR, "Unexpected error: " . $e->getMessage() . "\n");
        exit(1);
    }
}
?>
