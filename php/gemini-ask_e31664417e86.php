<?php
// abstraction-provenance: {"artifact_sha256": "798c4328009ddba801b443293cbd7de8e8cad1a44a8535d20f602b4c64fda0f0", "source_sha256": "9411ee01f75190a7b3bf9f276fc6bb624d2c943629885c1ddfc9f71a0039070e", "target_language": "php"}
// gemini-ask.js — portiert nach php
// Quelle: javascript, OpenClaw@gateway1:scripts/gemini-ask.js
// auch in: OpenClaw@gateway2:scripts/gemini-ask.js
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * gemini-ask.php - CLI tool for Google Gemini API
 * 
 * Usage:
 *   php gemini-ask.php "Your question here"
 *   echo "Your question" | php gemini-ask.php
 *   php gemini-ask.php --file prompt.txt
 *   php gemini-ask.php --model gemini-pro "Your question"
 * 
 * Environment:
 *   GEMINI_API_KEY - Required API key
 *   GEMINI_MODEL   - Optional default model (default: gemini-pro)
 */

const DEFAULT_MODEL = 'gemini-pro';

function getEnv($key, $default = '') {
    $value = getenv($key);
    return $value !== false ? $value : $default;
}

function readStdin() {
    $input = '';
    while (!feof(STDIN)) {
        $input .= fread(STDIN, 1024);
    }
    return $input;
}

function main() {
    // Check API key
    $apiKey = getEnv('GEMINI_API_KEY');
    if (!$apiKey) {
        fwrite(STDERR, "Error: GEMINI_API_KEY environment variable is required\n");
        exit(1);
    }

    // Parse arguments
    $prompt = '';
    $modelName = getEnv('GEMINI_MODEL', DEFAULT_MODEL);
    $args = array_slice($argv, 1);
    
    // Check for --model flag
    $modelIndex = array_search('--model', $args);
    if ($modelIndex === false) {
        $modelIndex = array_search('-m', $args);
    }
    if ($modelIndex !== false && isset($args[$modelIndex + 1])) {
        $modelName = $args[$modelIndex + 1];
        array_splice($args, $modelIndex, 2);
    }

    // Check for --system flag (system prompt)
    $systemPrompt = '';
    $systemIndex = array_search('--system', $args);
    if ($systemIndex === false) {
        $systemIndex = array_search('-s', $args);
    }
    if ($systemIndex !== false && isset($args[$systemIndex + 1])) {
        $systemPrompt = $args[$systemIndex + 1];
        array_splice($args, $systemIndex, 2);
    }

    if (in_array('--file', $args) || in_array('-f', $args)) {
        $fileIndex = array_search('--file', $args);
        if ($fileIndex === false) {
            $fileIndex = array_search('-f', $args);
        }
        $filePath = $args[$fileIndex + 1] ?? null;
        if (!$filePath) {
            fwrite(STDERR, "Error: No file specified\n");
            exit(1);
        }
        if (!file_exists($filePath)) {
            fwrite(STDERR, "Error: File not found: $filePath\n");
            exit(1);
        }
        $prompt = file_get_contents($filePath);
        if ($prompt === false) {
            fwrite(STDERR, "Error: Could not read file: $filePath\n");
            exit(1);
        }
        // Remove --file and path from args
        array_splice($args, $fileIndex, 2);
    } elseif (count($args) > 0) {
        $prompt = implode(' ', $args);
    } elseif (!posix_isatty(STDIN)) {
        // Read from stdin
        $prompt = readStdin();
    }

    if (!trim($prompt)) {
        fwrite(STDERR, "Error: No prompt provided\n");
        fwrite(STDERR, "Usage: gemini-ask \"your question\"\n");
        fwrite(STDERR, "       gemini-ask --model gemini-pro \"your question\"\n");
        fwrite(STDERR, "       echo \"your question\" | gemini-ask\n");
        exit(1);
    }

    try {
        // Prepare generation config
        $generationConfig = [
            'maxOutputTokens' => 8192,
            'temperature' => 0.7,
            'topP' => 0.95,
        ];

        if ($systemPrompt) {
            // Use chat with system prompt
            $history = [
                ['role' => 'user', 'parts' => [['text' => $systemPrompt]]],
                ['role' => 'model', 'parts' => [['text' => 'Understood. I will follow that instruction.']]], 
            ];
            
            $chatData = [
                'contents' => array_merge($history, [['role' => 'user', 'parts' => [['text' => $prompt]]]]),
                'generationConfig' => $generationConfig,
            ];
            
            $result = callGeminiAPI($apiKey, $modelName, $chatData);
        } else {
            // Direct generation
            $data = [
                'contents' => [['role' => 'user', 'parts' => [['text' => $prompt]]]],
                'generationConfig' => $generationConfig,
            ];
            
            $result = callGeminiAPI($apiKey, $modelName, $data);
        }

        echo $result . "\n";
    } catch (Exception $error) {
        fwrite(STDERR, "Error: " . $error->getMessage() . "\n");
        if (strpos($error->getMessage(), 'API key') !== false) {
            fwrite(STDERR, "Make sure GEMINI_API_KEY is set correctly\n");
        }
        exit(1);
    }
}

function callGeminiAPI($apiKey, $modelName, $data) {
    $url = "https://generativelanguage.googleapis.com/v1beta/models/$modelName:generateContent?key=$apiKey";
    
    $options = [
        'http' => [
            'header' => "Content-Type: application/json\r\n",
            'method' => 'POST',
            'content' => json_encode($data),
        ],
    ];
    
    $context = stream_context_create($options);
    $response = file_get_contents($url, false, $context);
    
    if ($response === false) {
        throw new Exception("Failed to connect to Gemini API");
    }
    
    $responseData = json_decode($response, true);
    
    if (isset($responseData['error'])) {
        throw new Exception($responseData['error']['message'] ?? 'Unknown API error');
    }
    
    if (!isset($responseData['candidates'][0]['content']['parts'][0]['text'])) {
        throw new Exception("Unexpected API response format");
    }
    
    return $responseData['candidates'][0]['content']['parts'][0]['text'];
}

main();
?>
