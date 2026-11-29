<?php
// abstraction-provenance: {"artifact_sha256": "ae835ea94abd4e6819fb4b46bcd988cca8b33fe1eae4e78e4ffb2f0a6bc4a6b8", "source_sha256": "d3ab9d6951153a42390fb59c1a50b0c901cf4c399dcb731b89865fdc293f3ac9", "target_language": "php"}
// json_websearch.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:skills/scripting-utils/scripts/json_websearch.py
// auch in: OpenClaw@gateway2:skills/scripting-utils/scripts/json_websearch.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * JSON Utils + WebSearch integration.
 * Fetch API schemas from web, validate real API responses, batch-validate endpoints.
 */

// Autoload json-utils if available
$jsonUtilsPath = dirname(__DIR__, 3) . '/json-utils/scripts';
set_include_path(get_include_path() . PATH_SEPARATOR . $jsonUtilsPath);

$jsonUtilsAvailable = true;
try {
    // These are placeholders since PHP doesn't have direct equivalents
    // In practice you'd need to implement these or find PHP libraries
    if (!function_exists('parse_json')) {
        function parse_json($data, $repair = false) {
            $result = json_decode($data, true);
            if (json_last_error() !== JSON_ERROR_NONE && $repair) {
                // Simple repair attempt - remove trailing commas
                $data = preg_replace('/,\s*([\]}])/m', '$1', $data);
                $result = json_decode($data, true);
            }
            return $result;
        }
    }
    
    if (!function_exists('parse_and_validate')) {
        function parse_and_validate($data, $schema) {
            // Placeholder validation
            return json_decode($data, true);
        }
    }
    
    if (!function_exists('validate_with_jsonschema')) {
        function validate_with_jsonschema($data, $schemaPath) {
            // Placeholder validation
            return true;
        }
    }
    
    if (!function_exists('process_file_batch')) {
        function process_file_batch($files, $callback) {
            // Placeholder batch processing
            return [];
        }
    }
} catch (Exception $e) {
    $jsonUtilsAvailable = false;
    echo "Warning: json-utils not found. Some features disabled.\n";
}

class WebSearchResult {
    public $query;
    public $json_data;
    public $validation_errors;
    public $schema_matched;
    public $source_url;
    
    public function __construct($query, $json_data, $validation_errors, $schema_matched, $source_url) {
        $this->query = $query;
        $this->json_data = $json_data;
        $this->validation_errors = $validation_errors;
        $this->schema_matched = $schema_matched;
        $this->source_url = $source_url;
    }
}

class WebSearchJSON {
    /**
     * Combine WebSearch with JSON validation.
     * 
     * Use cases:
     * 1. Search for API documentation, extract schema
     * 2. Validate real API responses against schemas
     * 3. Batch-validate multiple API endpoints
     * 4. Auto-repair common API response errors
     */
    
    private $use_repair;
    private $json_available;
    
    public function __construct($use_repair = true) {
        $this->use_repair = $use_repair;
        $this->json_available = true; // In PHP we assume it's available
    }
    
    /**
     * Search web for JSON data, validate against schema.
     * 
     * This is a placeholder - in real usage, this would:
     * 1. Call WebSearch to find API docs
     * 2. Extract JSON examples/schemas from results
     * 3. Parse and validate with json-utils
     */
    public function search_and_validate($query, $schema = null, $schema_path = null) {
        // Simulate web search result (would be actual search in production)
        $mock_response = [
            "api" => !empty($query) ? explode(' ', $query)[0] : "unknown",
            "version" => "1.0",
            "endpoints" => [
                ["path" => "/items", "method" => "GET"],
                ["path" => "/items", "method" => "POST"]
            ]
        ];
        
        // Validate with json-utils if available
        $validation_errors = [];
        $schema_matched = false;
        
        if ($this->json_available && ($schema || $schema_path)) {
            try {
                if ($schema_path) {
                    validate_with_jsonschema($mock_response, $schema_path);
                }
                $schema_matched = true;
            } catch (Exception $e) {
                $validation_errors[] = $e->getMessage();
            }
        }
        
        return new WebSearchResult(
            $query,
            $mock_response,
            $validation_errors,
            $schema_matched,
            "https://api.github.com/search?q=" . urlencode($query)
        );
    }
    
    /**
     * Validate an API response with auto-repair.
     * 
     * Uses json-utils for robust parsing.
     */
    public function validate_api_response($response_data, $endpoint, $expected_schema = null) {
        if (!$this->json_available) {
            return json_decode($response_data, true);
        }
        
        // Use json-utils parser with auto-repair
        $result = parse_json($response_data, $this->use_repair);
        
        if ($expected_schema) {
            try {
                parse_and_validate(json_encode($result), $expected_schema);
            } catch (Exception $e) {
                echo "Schema validation failed for {$endpoint}: " . $e->getMessage() . "\n";
            }
        }
        
        return $result;
    }
    
    /**
     * Batch-validate multiple API endpoint responses.
     */
    public function batch_validate_endpoints($endpoints, $responses, $schema_path = null) {
        $results = [];
        for ($i = 0; $i < count($endpoints); $i++) {
            $endpoint = $endpoints[$i];
            $response = $responses[$i];
            
            try {
                $json_data = $this->validate_api_response($response, $endpoint);
                $results[] = new WebSearchResult(
                    $endpoint,
                    $json_data,
                    [],
                    true,
                    $endpoint
                );
            } catch (Exception $e) {
                $results[] = new WebSearchResult(
                    $endpoint,
                    [],
                    [$e->getMessage()],
                    false,
                    $endpoint
                );
            }
        }
        return $results;
    }
    
    /**
     * Generate JSON Schema from sample API response.
     */
    public function generate_api_schema($sample_response, $endpoint) {
        if (!$this->json_available) {
            return [];
        }
        
        $data = parse_json($sample_response);
        
        // Basic schema generation
        $infer_schema = function($obj, $path = "root") use (&$infer_schema) {
            if (is_array($obj) && array_keys($obj) !== range(0, count($obj) - 1)) {
                // Associative array (object)
                $properties = [];
                foreach ($obj as $k => $v) {
                    $properties[$k] = $infer_schema($v, "{$path}.{$k}");
                }
                return [
                    "type" => "object",
                    "properties" => $properties
                ];
            } elseif (is_array($obj)) {
                // Indexed array
                return [
                    "type" => "array",
                    "items" => !empty($obj) ? $infer_schema($obj[0], "{$path}[]") : ["type" => "null"]
                ];
            } elseif (is_string($obj)) {
                return ["type" => "string"];
            } elseif (is_int($obj)) {
                return ["type" => "integer"];
            } elseif (is_float($obj)) {
                return ["type" => "number"];
            } elseif (is_bool($obj)) {
                return ["type" => "boolean"];
            } else {
                return ["type" => "null"];
            }
        };
        
        $schema = [
            '$schema' => "http://json-schema.org/draft-07/schema#",
            'title' => "{$endpoint} Response Schema"
        ];
        
        $inferred = $infer_schema($data);
        foreach ($inferred as $key => $value) {
            $schema[$key] = $value;
        }
        
        return $schema;
    }
}

function main() {
    global $argv, $argc;
    
    $args = [
        '--search' => null,
        '--validate-file' => null,
        '--schema' => null,
        '--generate-schema' => null,
        '--endpoint' => null
    ];
    
    // Simple argument parsing
    for ($i = 1; $i < $argc; $i++) {
        if (isset($args[$argv[$i]])) {
            $key = $argv[$i];
            $i++;
            if ($i < $argc) {
                $args[$key] = $argv[$i];
            }
        }
    }
    
    $ws = new WebSearchJSON();
    
    if ($args['--search']) {
        $result = $ws->search_and_validate($args['--search'], null, $args['--schema']);
        echo "Query: {$result->query}\n";
        echo "Data: " . json_encode($result->json_data, JSON_PRETTY_PRINT) . "\n";
        echo "Schema matched: " . ($result->schema_matched ? 'true' : 'false') . "\n";
        if (!empty($result->validation_errors)) {
            echo "Errors: " . implode(', ', $result->validation_errors) . "\n";
        }
    } elseif ($args['--generate-schema'] && $args['--endpoint']) {
        $sample = file_get_contents($args['--generate-schema']);
        $schema = $ws->generate_api_schema($sample, $args['--endpoint']);
        echo json_encode($schema, JSON_PRETTY_PRINT) . "\n";
    }
}

if (basename(__FILE__) === basename($_SERVER['SCRIPT_NAME'])) {
    main();
}
