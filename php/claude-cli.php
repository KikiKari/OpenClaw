<?php
// abstraction-provenance: {"artifact_sha256": "a538a6641965676bbf89a6409682062c8cc81585a65460b18c45dff9f04de463", "source_sha256": "a14498ce13cd2173723c59f53c62b8fee2daa9a666a53d60c43897e117dd9cf8", "target_language": "php"}
// claude-cli.js — portiert nach php
// Quelle: javascript, OpenClaw@gateway1:network/claude-cli.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
/**
 * claude-cli.php - Command-line interface for Claude AI agent
 * 
 * Usage:
 *   php claude-cli.php "Your question here"
 *   echo "Your question" | php claude-cli.php
 *   php claude-cli.php --file prompt.txt
 * 
 * Environment:
 *   ANTHROPIC_API_KEY - Required API key
 *   CLAUDE_MODEL      - Optional model (default: claude-fable-5)
 */

// Check API key
if (!getenv('ANTHROPIC_API_KEY')) {
    fwrite(STDERR, "Error: ANTHROPIC_API_KEY environment variable is required\n");
    exit(1);
}

$MODEL = getenv('CLAUDE_MODEL') ?: 'claude-fable-5';

/**
 * Main function to handle CLI execution
 */
function main() {
    global $MODEL;
    
    // Parse arguments
    $prompt = '';
    $args = array_slice($argv, 1);
    
    $fileIndex = array_search('--file', $args) ?: array_search('-f', $args);
    if ($fileIndex !== false) {
        $filePath = $args[$fileIndex + 1] ?? null;
        if (!$filePath) {
            fwrite(STDERR, "Error: No file specified\n");
            exit(1);
        }
        if (!file_exists($filePath)) {
            fwrite(STDERR, "Error: File does not exist: $filePath\n");
            exit(1);
        }
        $prompt = file_get_contents($filePath);
        if ($prompt === false) {
            fwrite(STDERR, "Error: Could not read file: $filePath\n");
            exit(1);
        }
    } elseif (count($args) > 0) {
        $prompt = implode(' ', $args);
    } elseif (!posix_isatty(STDIN)) {
        // Read from stdin
        $prompt = stream_get_contents(STDIN);
    }
    
    if (trim($prompt) === '') {
        fwrite(STDERR, "Error: No prompt provided\n");
        fwrite(STDERR, "Usage: claude-cli \"your question\"\n");
        exit(1);
    }
    
    try {
        // Make API request
        $response = makeApiRequest($prompt, $MODEL);
        
        // Extract and print response text
        $texts = [];
        foreach ($response['content'] as $content) {
            if ($content['type'] === 'text') {
                $texts[] = $content['text'];
            }
        }
        echo implode("\n", $texts) . "\n";
        
    } catch (Exception $error) {
        fwrite(STDERR, "Error: " . $error->getMessage() . "\n");
        exit(1);
    }
}

/**
 * Make API request to Anthropic Claude
 * 
 * @param string $prompt The user's prompt
 * @param string $model The model to use
 * @return array The API response
 */
function makeApiRequest($prompt, $model) {
    $apiKey = getenv('ANTHROPIC_API_KEY');
    
    $data = [
        'model' => $model,
        'max_tokens' => 4096,
        'messages' => [
            ['role' => 'user', 'content' => $prompt]
        ]
    ];
    
    $json_data = json_encode($data);
    
    $context = stream_context_create([
        'http' => [
            'method' => 'POST',
            'header' => [
                'Content-Type: application/json',
                'x-api-key: ' . $apiKey,
                'anthropic-version: 2023-06-01'
            ],
            'content' => $json_data
        ]
    ]);
    
    $response = file_get_contents('https://api.anthropic.com/v1/messages', false, $context);
    
    if ($response === false) {
        throw new Exception("Failed to connect to API");
    }
    
    $http_response_header_array = $http_response_header;
    $status_line = $http_response_header_array[0];
    preg_match('/HTTP\/\d\.\d\s+(\d+)/', $status_line, $matches);
    $status_code = intval($matches[1]);
    
    if ($status_code >= 400) {
        throw new Exception("API request failed with status $status_code");
    }
    
    $result = json_decode($response, true);
    
    if (json_last_error() !== JSON_ERROR_NONE) {
        throw new Exception("Invalid JSON response from API");
    }
    
    return $result;
}

main();
?>
