<?php
// abstraction-provenance: {"artifact_sha256": "6e16824eb5248e43596661e301e30ed6dd25f3736f4af9c600b28ad3cfd42b56", "source_sha256": "50bb3fe2acd882b26beec86755b206d48c75bbe3836b8334e23872916c063ab9", "target_language": "php"}
// translation_worker.py — portiert nach php
// Quelle: python, workspace@local:plugins/abstractions-transport/translation_worker.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * Experimental JSON/stdin translation worker; not the historical runner.
 *
 * The launcher must execute this process on the authorized node. --node is an
 * operator configuration check, not cryptographic proof of execution location.
 */

require_once 'reconstructed_transport.php';
require_once 'model_provider.php';

const API_URL = "https://openrouter.ai/api/v1/chat/completions";
const MODELS = [
    "qwen/qwen3-coder", "deepseek/deepseek-chat-v3.1", "z-ai/glm-4.6",
    "mistralai/codestral-2508", "qwen/qwen-2.5-coder-32b-instruct",
];
const ATTEMPTS = 3;
const MODEL_TIMEOUT = 240;

class TranslationFailure extends Exception {
    public $category;

    public function __construct($category) {
        $this->category = $category;
        parent::__construct($category);
    }
}

function translate($job, $node, $api_key, $opener = null, $sleep = null) {
    if ($opener === null) {
        $opener = function($request, $timeout) {
            $context = stream_context_create([
                'http' => [
                    'method' => 'POST',
                    'header' => $request['headers'],
                    'content' => $request['body'],
                    'timeout' => $timeout,
                ]
            ]);
            $result = @file_get_contents($request['url'], false, $context);
            if ($result === false) {
                throw new Exception('HTTP request failed');
            }
            return ['body' => $result, 'headers' => $http_response_header];
        };
    }
    if ($sleep === null) {
        $sleep = function($seconds) { sleep($seconds); };
    }

    if (!is_array($job) || 
        array_any(IDENTITY + INPUTS, function($k) use ($job) {
            return !isset($job[$k]) || !is_string($job[$k]) || !trim($job[$k]);
        })) {
        throw new TranslationFailure("worker_invalid_job");
    }

    if ($job["selected_node"] !== $node) {
        throw new TranslationFailure("worker_node_mismatch");
    }

    $hint = $job["markup_hint"] ?? "";
    if (!is_string($hint)) {
        throw new TranslationFailure("worker_invalid_job");
    }

    $prompt = "Portiere die folgende Datei {$job['source_name']} von {$job['source_language']} nach {$job['target_description']}.\n";
    if ($hint) {
        $prompt .= "$hint\n";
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
            throw new TranslationFailure("worker_invalid_settings");
        }
        $models = $settings["models"] ?? null;
        $attempts = $settings["attempts"] ?? null;
        $model_timeout = $settings["timeout_seconds"] ?? null;

        if (!is_array($models) || !$models || count($models) > 16 ||
            array_any($models, function($model) { return !is_string($model) || !trim($model); }) ||
            !is_int($attempts) || $attempts < 1 || $attempts > 3 ||
            !is_int($model_timeout) || $model_timeout < 1 || $model_timeout > MODEL_TIMEOUT) {
            throw new TranslationFailure("worker_invalid_settings");
        }
    }

    $failures = [];
    foreach ($models as $model) {
        list($url, $provider_model, $credential, $provider) = resolve_model($model, $api_key);

        if (in_array($provider, ["openai", "openrouter"]) && !$credential) {
            $failures[] = "provider_authentication";
            continue;
        }

        for ($attempt = 1; $attempt <= $attempts; $attempt++) {
            $payload = [
                "model" => $provider_model,
                "messages" => [
                    ["role" => "system", "content" => $job["system_prompt"]],
                    ["role" => "user", "content" => $prompt]
                ],
                "temperature" => 0.1,
                "max_tokens" => 8000
            ];

            $headers = ["Content-Type: application/json"];
            if ($credential && in_array($provider, ["openai", "openrouter"])) {
                $headers[] = "Authorization: Bearer $credential";
            }
            if ($provider === "openrouter") {
                $headers[] = "HTTP-Referer: https://github.com/KikiKari/Projects";
                $headers[] = "X-Title: Abstractions Manager";
            }

            $request = [
                'url' => $url,
                'headers' => implode("\r\n", $headers),
                'body' => json_encode($payload)
            ];

            try {
                $result = $opener($request, $model_timeout);
                $raw = $result['body'];

                if (strlen($raw) > MAX_RESPONSE_BYTES) {
                    throw new TranslationFailure("provider_response_too_large");
                }

                $document = json_decode($raw, true);
                if (json_last_error() !== JSON_ERROR_NONE) {
                    throw new TranslationFailure("provider_invalid_json");
                }

                try {
                    $choice = $document["choices"][0];
                    $code = $choice["message"]["content"];
                    $finish = $choice["finish_reason"];
                } catch (Exception $e) {
                    throw new TranslationFailure("provider_missing_fields");
                }

                if ($finish !== "stop") {
                    throw new TranslationFailure("provider_incomplete_finish");
                }

                if (!is_string($code) || !trim($code)) {
                    throw new TranslationFailure("provider_empty_content");
                }

                $response = [];
                foreach (IDENTITY as $key) {
                    $response[$key] = $job[$key];
                }
                $response["status"] = "ok";
                $response["code"] = $code;
                return $response;

            } catch (Exception $error) {
                if ($error instanceof TranslationFailure) {
                    $failures[] = $error->category;
                } else {
                    $failures[] = "provider_server_error";
                }
                $sleep(min(pow(2, $attempt), 20));
            }
        }
    }

    $precedence = [
        "provider_usage_limit", "provider_billing", "provider_authentication", "provider_permission", "provider_rate_limit",
        "provider_invalid_request", "provider_model_unavailable", "provider_server_error",
        "provider_timeout", "provider_transport", "provider_response_too_large", "provider_invalid_json",
        "provider_missing_fields", "provider_incomplete_finish", "provider_empty_content",
        "provider_invalid_response", "provider_http_error"
    ];

    foreach ($precedence as $name) {
        if (in_array($name, $failures)) {
            throw new TranslationFailure($name);
        }
    }

    throw new TranslationFailure("worker_failed");
}

function load_provider_environment($path = null) {
    if ($path === null) {
        $state_dir = getenv('OPENCLAW_STATE_DIR') ?: (getenv('HOME') . '/.openclaw');
        $path = $state_dir . '/.env';
    }

    $allowed = ['OPENROUTER_API_KEY', 'OPENAI_API_KEY', 'OLLAMA_API_KEY',
                'ABSTRACTIONS_LOCAL_PROVIDER', 'ABSTRACTIONS_LOCAL_API_BASE'];

    if (!file_exists($path)) {
        return;
    }

    $lines = file($path, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES);
    foreach ($lines as $line) {
        if (strpos($line, '#') === 0) continue;
        $parts = explode('=', $line, 2);
        if (count($parts) === 2) {
            $key = trim($parts[0]);
            $value = trim($parts[1]);
            if (in_array($key, $allowed) && $value && !getenv($key)) {
                putenv("$key=$value");
            }
        }
    }
}

function array_any($array, $callback) {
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
        if ($argv[$i] === '--node' && isset($argv[$i + 1])) {
            $node = $argv[$i + 1];
            break;
        }
    }

    if (!$node) {
        fwrite(STDERR, "Error: --node argument is required\n");
        return 1;
    }

    try {
        if ($node === 'node5' && strtoupper(substr(PHP_OS, 0, 3)) === 'WIN' && getenv('LOCALAPPDATA')) {
            $env_path = getenv('LOCALAPPDATA') . '/OpenClawNode5Abstractions/.env';
            load_provider_environment($env_path);
        } else {
            load_provider_environment();
        }

        $raw = fread(STDIN, MAX_REQUEST_BYTES + 1);
        if (strlen($raw) > MAX_REQUEST_BYTES) {
            throw new Exception("request exceeds limit");
        }

        $job = json_decode($raw, true);
        if (json_last_error() !== JSON_ERROR_NONE) {
            throw new Exception("invalid JSON");
        }

        $response = translate($job, $node, getenv("OPENROUTER_API_KEY") ?: "");
        $response["diagnostic_contract"] = "provider-errors-v2";

        $encoded = json_encode($response, JSON_UNESCAPED_UNICODE);
        if (strlen($encoded) > MAX_RESPONSE_BYTES) {
            throw new Exception("response exceeds limit");
        }

        echo $encoded . "\n";
        return 0;

    } catch (Exception $error) {
        $reason = $error instanceof TranslationFailure ? $error->category : "worker_input_or_system";
        echo json_encode([
            "status" => "error",
            "reason" => $reason,
            "diagnostic_contract" => "provider-errors-v2"
        ]) . "\n";
        return 1;
    }
}

exit(main());
?>
