<?php
// abstraction-provenance: {"artifact_sha256": "4286e1697c7dea4275ed2210706360010371a820421ee262d216160be818fc07", "source_sha256": "eb21431dabeaafc82a1e3ccf24278616e46ed082eca1de4d328c758ee82ee2c7", "target_language": "php"}
// language_validator.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:skills/scripting-utils/scripts/language_validator.py
// auch in: OpenClaw@gateway2:skills/scripting-utils/scripts/language_validator.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * Multi-language script validator supporting 8+ languages.
 * WebSearch integration for documentation lookup.
 */

class ValidationResult {
    public string $language;
    public bool $valid;
    public array $errors;
    public array $warnings;
    public ?string $doc_url;

    public function __construct(string $language, bool $valid, array $errors, array $warnings, ?string $doc_url = null) {
        $this->language = $language;
        $this->valid = $valid;
        $this->errors = $errors;
        $this->warnings = $warnings;
        $this->doc_url = $doc_url;
    }
}

class LanguageValidator {
    private const LANGUAGES = [
        "bash" => ["cmd" => "bash", "args" => ["-n"], "linter" => "shellcheck"],
        "sh" => ["cmd" => "sh", "args" => ["-n"], "linter" => "shellcheck"],
        "python" => ["cmd" => "python3", "args" => ["-m", "py_compile"], "linter" => "pylint"],
        "perl" => ["cmd" => "perl", "args" => ["-c"], "linter" => "perlcritic"],
        "raku" => ["cmd" => "raku", "args" => ["-c"], "linter" => null],
        "powershell" => ["cmd" => "pwsh", "args" => ["-Command", "Get-Command"], "linter" => null],
        "javascript" => ["cmd" => "node", "args" => ["--check"], "linter" => "eslint"],
        "tcl" => ["cmd" => "tclsh", "args" => [], "linter" => null],
    ];

    private string $language;
    private bool $use_websearch;
    private array $config;

    public function __construct(string $language, bool $use_websearch = true) {
        $this->language = strtolower($language);
        $this->use_websearch = $use_websearch;
        if (!array_key_exists($this->language, self::LANGUAGES)) {
            throw new InvalidArgumentException("Unsupported language: $language");
        }
        $this->config = self::LANGUAGES[$this->language];
    }

    public function validate(string $script_path): ValidationResult {
        $errors = [];
        $warnings = [];

        // Syntax check
        try {
            $command = array_merge([$this->config["cmd"]], $this->config["args"], [$script_path]);
            $process = proc_open(
                implode(' ', array_map('escapeshellarg', $command)),
                [
                    0 => ["pipe", "r"],
                    1 => ["pipe", "w"],
                    2 => ["pipe", "w"]
                ],
                $pipes
            );

            if (is_resource($process)) {
                fclose($pipes[0]);
                $stdout = stream_get_contents($pipes[1]);
                $stderr = stream_get_contents($pipes[2]);
                fclose($pipes[1]);
                fclose($pipes[2]);

                $return_code = proc_close($process);

                if ($return_code !== 0) {
                    $errors[] = $stderr ?: "Process failed with code $return_code";
                }
            } else {
                $errors[] = "Failed to start process";
            }
        } catch (Exception $e) {
            $errors[] = "Validation error: " . $e->getMessage();
        }

        // Linter check if available
        if ($this->config["linter"]) {
            $linter_warnings = $this->_run_linter($script_path);
            $warnings = array_merge($warnings, $linter_warnings);
        }

        return new ValidationResult(
            $this->language,
            count($errors) === 0,
            $errors,
            $warnings,
            $this->_fetch_docs()
        );
    }

    private function _run_linter(string $script_path): array {
        $linter = $this->config["linter"];
        $warnings = [];

        try {
            if ($linter === "shellcheck") {
                $command = ["shellcheck", "-f", "gcc", $script_path];
                $process = proc_open(
                    implode(' ', array_map('escapeshellarg', $command)),
                    [
                        0 => ["pipe", "r"],
                        1 => ["pipe", "w"],
                        2 => ["pipe", "w"]
                    ],
                    $pipes
                );

                if (is_resource($process)) {
                    fclose($pipes[0]);
                    $stdout = stream_get_contents($pipes[1]);
                    fclose($pipes[1]);
                    fclose($pipes[2]);
                    proc_close($process);

                    if (!empty($stdout)) {
                        $warnings = explode("\n", trim($stdout));
                    }
                }
            } elseif ($linter === "pylint") {
                $command = ["pylint", "--output-format=parseable", $script_path];
                $process = proc_open(
                    implode(' ', array_map('escapeshellarg', $command)),
                    [
                        0 => ["pipe", "r"],
                        1 => ["pipe", "w"],
                        2 => ["pipe", "w"]
                    ],
                    $pipes
                );

                if (is_resource($process)) {
                    fclose($pipes[0]);
                    $stdout = stream_get_contents($pipes[1]);
                    fclose($pipes[1]);
                    fclose($pipes[2]);
                    proc_close($process);

                    if (!empty($stdout)) {
                        $warnings = explode("\n", trim($stdout));
                    }
                }
            }
        } catch (Exception $e) {
            $warnings[] = "Linter error: " . $e->getMessage();
        }

        return $warnings;
    }

    private function _fetch_docs(): ?string {
        if (!$this->use_websearch) {
            return null;
        }

        // Return known good documentation URLs
        $docs = [
            "powershell" => "https://docs.microsoft.com/powershell/",
            "raku" => "https://docs.raku.org/",
            "tcl" => "https://www.tcl.tk/",
        ];

        return $docs[$this->language] ?? null;
    }
}

function main() {
    global $argv, $argc;

    if ($argc < 3) {
        echo "Usage: php language_validator.php <script> --lang=<language>\n";
        exit(1);
    }

    $script_path = $argv[1];
    $language = null;
    $use_websearch = true;

    for ($i = 2; $i < $argc; $i++) {
        if (strpos($argv[$i], '--lang=') === 0) {
            $language = substr($argv[$i], 7);
        } elseif ($argv[$i] === '--no-websearch') {
            $use_websearch = false;
        }
    }

    if (!$language) {
        echo "Error: --lang is required\n";
        exit(1);
    }

    try {
        $validator = new LanguageValidator($language, $use_websearch);
        $result = $validator->validate($script_path);

        echo "Language: " . $result->language . "\n";
        echo "Valid: " . ($result->valid ? "true" : "false") . "\n";

        if (!empty($result->errors)) {
            echo "Errors: " . count($result->errors) . "\n";
            foreach (array_slice($result->errors, 0, 5) as $err) {
                echo "  - $err\n";
            }
        }

        if (!empty($result->warnings)) {
            echo "Warnings: " . count($result->warnings) . "\n";
            foreach (array_slice($result->warnings, 0, 5) as $warn) {
                echo "  - $warn\n";
            }
        }

        if ($result->doc_url) {
            echo "Docs: " . $result->doc_url . "\n";
        }

        exit($result->valid ? 0 : 1);
    } catch (Exception $e) {
        echo "Error: " . $e->getMessage() . "\n";
        exit(1);
    }
}

main();
