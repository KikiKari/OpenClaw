<?php
// abstraction-provenance: {"artifact_sha256": "48f63752678b0fa6dc19300ffc6ca86707ba7c1ddae3223b901557eb424cdbda", "source_sha256": "38476e9a299fa7e2f81820028a4b70ddb0e2fc16410a97cd30c4d688dca56843", "target_language": "php"}
// claude-cli.js — portiert nach php
// Quelle: javascript, OpenClaw@gateway2:tools/claude-cli.js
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
 *   CLAUDE_MODEL      - Optional model (default: claude-haiku-4-5)
 */

// Check API key
if (!getenv('ANTHROPIC_API_KEY')) {
    fwrite(STDERR, "Error: ANTHROPIC_API_KEY environment variable is required\n");
    exit(1);
}

$MODEL = getenv('CLAUDE_MODEL') ?: 'claude-haiku-4-5';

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
        $prompt = file_get_contents($filePath);
        if ($prompt === false) {
            fwrite(STDERR, "Error: Could not read file '$filePath'\n");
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
        $response = callAnthropicAPI($prompt, $MODEL);
        echo $response . "\n";
    } catch (Exception $error) {
        fwrite(STDERR, "Error: " . $error->getMessage() . "\n");
        exit(1);
    }
}

/**
 * Call the Anthropic API to get a response
 *
 * @param string $prompt The user's prompt
 * @param string $model The model to use
 * @return string The response text
 * @throws Exception If the API call fails
 */
function callAnthropicAPI($prompt, $model) {
    $apiKey = getenv('ANTHROPIC_API_KEY');
    
    $data = [
        'model' => $model,
        'max_tokens' => 4096,
        'messages' => [
            ['role' => 'user', 'content' => $prompt]
        ]
    ];
    
    $context = stream_context_create([
        'http' => [
            'method' => 'POST',
            'header' => [
                'Content-Type: application/json',
                'x-api-key: ' . $apiKey,
                'anthropic-version: 2023-06-01'
            ],
            'content' => json_encode($data),
            'timeout' => 30
        ]
    ]);
    
    $result = file_get_contents('https://api.anthropic.com/v1/messages', false, $context);
    
    if ($result === false) {
        throw new Exception("Failed to connect to API");
    }
    
    $response = json_decode($result, true);
    
    if (json_last_error() !== JSON_ERROR_NONE) {
        throw new Exception("Invalid JSON response from API");
    }
    
    if (isset($response['error'])) {
        throw new Exception($response['error']['message'] ?? 'Unknown API error');
    }
    
    // Extract and return response text
    $texts = [];
    foreach ($response['content'] as $content) {
        if ($content['type'] === 'text') {
            $texts[] = $content['text'];
        }
    }
    
    return implode("\n", $texts);
}

main();
?>
