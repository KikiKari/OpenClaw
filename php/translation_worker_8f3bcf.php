<?php
// abstraction-provenance: {"artifact_sha256": "c15fd462d8da65612e7100e4b5ad10b9b453fce0c78f61816545337daa51b080", "source_sha256": "8f3bcfeb907857210afe8682d8b39371aa2b135cef0d4ae2ff8cc04bbf3eef79", "target_language": "php"}
// translation_worker.py — portiert nach php
// Quelle: python, workspace@local:abstraction-manager/development/translation_worker.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * Experimental JSON/stdin translation worker; not the historical runner.
 *
 * The launcher must execute this process on the authorized node. --node is an
 * operator configuration check, not cryptographic proof of execution location.
 */

require_once 'reconstructed_transport.php';

const API_URL = "https://openrouter.ai/api/v1/chat/completions";
const MODELS = [
    "qwen/qwen3-coder", "deepseek/deepseek-chat-v3.1", "z-ai/glm-4.6",
    "mistralai/codestral-2508", "qwen/qwen-2.5-coder-32b-instruct",
];
const ATTEMPTS = 3;
const MODEL_TIMEOUT = 240;

function translate($job, $node, $api_key, $opener = null, $sleep = null) {
    if (!is_array($job) || 
        array_some(IDENTITY + INPUTS, function($k) use ($job) {
            return !isset($job[$k]) || !is_string($job[$k]) || !trim($job[$k]);
        })) {
        throw new ValueError("invalid job");
    }
    if ($job["selected_node"] !== $node) {
        throw new ValueError("job does not match configured node");
    }
    if (!is_string($api_key) || !trim($api_key)) {
        throw new ValueError("OPENROUTER_API_KEY is missing");
    }
    $hint = $job["markup_hint"] ?? "";
    if (!is_string($hint)) {
        throw new ValueError("invalid markup hint");
    }
    $prompt = "Portiere die folgende Datei {$job['source_name']} von {$job['source_language']} " .
              "nach {$job['target_description']}.\n";
    if ($hint) {
        $prompt .= $hint . "\n";
    }
    $prompt .= "\n----- Beginn {$job['source_name']} -----\n{$job['source_text']}\n----- Ende {$job['source_name']} -----";
    
    $settings = $job["model_settings"] ?? null;
    if ($settings === null) {
        $override = getenv("ABSTRACTIONS_MODELL");
        $models = $override ? [$override] : MODELS;
        $attempts = ATTEMPTS;
        $model_timeout = MODEL_TIMEOUT;
    } else {
        if (!is_array($settings)) {
            throw new ValueError("invalid model settings");
        }
        $models = $settings["models"] ?? null;
        $attempts = $settings["attempts"] ?? null;
        $model_timeout = $settings["timeout_seconds"] ?? null;
        
        if (!is_array($models) || empty($models) || count($models) > 10 ||
            array_some($models, function($model) {
                return !is_string($model) || !trim($model);
            }) ||
            !is_int($attempts) || $attempts < 1 || $attempts > 3 ||
            !is_int($model_timeout) || $model_timeout < 1 || $model_timeout > MODEL_TIMEOUT) {
            throw new ValueError("invalid model settings");
        }
    }
    
    foreach ($models as $model) {
        for ($attempt = 1; $attempt <= $attempts; $attempt++) {
            $payload = [
                "model" => $model,
                "messages" => [
                    ["role" => "system", "content" => $job["system_prompt"]],
                    ["role" => "user", "content" => $prompt]
                ],
                "temperature" => 0.1,
                "max_tokens" => 8000
            ];
            
            $context = stream_context_create([
                "http" => [
                    "method" => "POST",
                    "header" => [
                        "Authorization: Bearer " . trim($api_key),
                        "Content-Type: application/json",
                        "HTTP-Referer: https://github.com/KikiKari/Projects",
                        "X-Title: Abstractions Manager"
                    ],
                    "content" => json_encode($payload),
                    "timeout" => $model_timeout
                ]
            ]);
            
            try {
                if ($opener) {
                    $result = $opener(API_URL, false, $context);
                    if ($result === false) {
                        throw new Exception("Request failed");
                    }
                } else {
                    $result = file_get_contents(API_URL, false, $context);
                    if ($result === false) {
                        throw new Exception("Request failed");
                    }
                }
                
                if (strlen($result) > MAX_RESPONSE_BYTES) {
                    throw new ValueError("model response exceeds limit");
                }
                
                $data = json_decode($result, true);
                if (json_last_error() !== JSON_ERROR_NONE) {
                    throw new ValueError("Invalid JSON response");
                }
                
                $choice = $data["choices"][0];
                $code = $choice["message"]["content"];
                
                if (($choice["finish_reason"] ?? "") !== "stop" || 
                    !is_string($code) || !trim($code)) {
                    throw new ValueError("model response incomplete");
                }
                
                $response = [];
                foreach (IDENTITY as $key) {
                    $response[$key] = $job[$key];
                }
                $response["status"] = "ok";
                $response["code"] = $code;
                
                return $response;
            } catch (Exception $e) {
                // Handle HTTP errors and other exceptions
                if (strpos($e->getMessage(), '400') !== false ||
                    strpos($e->getMessage(), '401') !== false ||
                    strpos($e->getMessage(), '402') !== false ||
                    strpos($e->getMessage(), '404') !== false) {
                    break 2; // Break out of both loops
                }
            }
            
            if ($sleep) {
                $sleep(min(pow(2, $attempt), 20));
            } else {
                sleep(min(pow(2, $attempt), 20));
            }
        }
    }
    
    throw new ValueError("no model returned a complete response");
}

function array_some($array, $callback) {
    foreach ($array as $item) {
        if ($callback($item)) {
            return true;
        }
    }
    return false;
}

function main() {
    global $argv;
    
    $node = null;
    for ($i = 1; $i < count($argv); $i++) {
        if ($argv[$i] === "--node" && isset($argv[$i + 1])) {
            $node = $argv[$i + 1];
            break;
        }
    }
    
    if (!$node) {
        fwrite(STDERR, "translation worker failed\n");
        return 1;
    }
    
    try {
        $raw = fread(STDIN, MAX_REQUEST_BYTES + 1);
        if (strlen($raw) > MAX_REQUEST_BYTES) {
            throw new ValueError("request exceeds limit");
        }
        
        $job = json_decode($raw, true);
        if (json_last_error() !== JSON_ERROR_NONE) {
            throw new ValueError("Invalid JSON input");
        }
        
        $api_key = getenv("OPENROUTER_API_KEY") ?: "";
        $response = translate($job, $node, $api_key);
        $encoded = json_encode($response, JSON_UNESCAPED_UNICODE);
        
        if (strlen($encoded) > MAX_RESPONSE_BYTES) {
            throw new ValueError("response exceeds limit");
        }
        
        echo $encoded . "\n";
        return 0;
    } catch (Exception $e) {
        fwrite(STDERR, "translation worker failed\n");
        return 1;
    }
}

exit(main());
?>
