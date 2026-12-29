<?php
// abstraction-provenance: {"artifact_sha256": "96230f9255441636884ca0695b13dc06fbefff72b3af9c37067d09051c897808", "source_sha256": "f14dd07801a5f5f6a495d9b6bc1d89254824016634afc3ae56166d3306dda47b", "target_language": "php"}
// pi_rpc_client.go — portiert nach php
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/pi_rpc_client.go
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
class DocsPiClientOptions
{
    public string $SystemPrompt;
    public string $Thinking;

    public function __construct(string $systemPrompt = '', string $thinking = '')
    {
        $this->SystemPrompt = $systemPrompt;
        $this->Thinking = $thinking;
    }
}

class PiEvent
{
    public string $Type;
    public string $Raw;

    public function __construct(string $type, string $raw)
    {
        $this->Type = $type;
        $this->Raw = $raw;
    }
}

class DocsPiClient
{
    private $process;
    private $stdin;
    private $stdout;
    private $stderrPipe;
    private string $stderr = '';
    private string $stdoutBuffer = '';
    private array $events = [];
    private bool $stdoutClosed = false;
    private bool $closed = false;
    private int $requestID = 0;

    private function __construct($process, $stdin, $stdout, $stderrPipe)
    {
        $this->process = $process;
        $this->stdin = $stdin;
        $this->stdout = $stdout;
        $this->stderrPipe = $stderrPipe;

        stream_set_blocking($this->stdout, false);
        stream_set_blocking($this->stderrPipe, false);
    }

    public static function startDocsPiClient($ctx, DocsPiClientOptions $options): self
    {
        $command = resolveDocsPiCommand($ctx);
        if (is_array($command)) {
            $executable = $command['Executable'] ?? $command['executable'] ?? '';
            $commandArgs = $command['Args'] ?? $command['args'] ?? [];
        } else {
            $executable = $command->Executable ?? $command->executable ?? '';
            $commandArgs = $command->Args ?? $command->args ?? [];
        }

        if (!is_string($executable) || $executable === '') {
            throw new RuntimeException('invalid pi command');
        }

        $args = array_values(is_array($commandArgs) ? $commandArgs : []);
        $args[] = '--mode';
        $args[] = 'rpc';

        $provider = docsPiProviderArg();
        if ($provider !== '' && !docsPiOmitProvider()) {
            $args[] = '--provider';
            $args[] = $provider;
        }

        $args[] = '--model';
        $args[] = docsPiModelRef();
        $args[] = '--thinking';
        $args[] = $options->Thinking;
        $args[] = '--no-session';

        if (trim($options->SystemPrompt) !== '') {
            $args[] = '--system-prompt';
            $args[] = $options->SystemPrompt;
        }

        $agentDir = resolveDocsPiAgentDir();
        $environment = getenv();
        if (!is_array($environment)) {
            $environment = [];
        }
        $environment['PI_CODING_AGENT_DIR'] = $agentDir;

        $spec = [
            0 => ['pipe', 'r'],
            1 => ['pipe', 'w'],
            2 => ['pipe', 'w'],
        ];

        $process = proc_open(array_merge([$executable], $args), $spec, $pipes, null, $environment);
        if (!is_resource($process)) {
            throw new RuntimeException('failed to start pi process');
        }

        return new self($process, $pipes[0], $pipes[1], $pipes[2]);
    }

    public function Prompt($ctx, string $message): string
    {
        if ($this->closed) {
            throw new RuntimeException('pi process closed');
        }

        $command = [
            'type' => 'prompt',
            'id' => 'req-' . (++$this->requestID),
            'message' => $message,
        ];
        $payload = json_encode($command, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
        if ($payload === false) {
            throw new RuntimeException(json_last_error_msg());
        }

        $written = 0;
        $line = $payload . "\n";
        $length = strlen($line);
        while ($written < $length) {
            $count = @fwrite($this->stdin, substr($line, $written));
            if ($count === false || $count === 0) {
                throw new RuntimeException('failed to write pi prompt');
            }
            $written += $count;
        }
        fflush($this->stdin);

        while (true) {
            $contextError = self::contextError($ctx);
            if ($contextError !== null) {
                throw $contextError;
            }
            if ($this->closed) {
                throw new RuntimeException('pi process closed');
            }

            $event = $this->nextEvent($ctx);
            if ($event === null) {
                throw new RuntimeException('pi event stream closed');
            }

            if ($event->Type === 'response') {
                $response = self::decodeRpcResponse($event->Raw);
                if (empty($response['success'])) {
                    $error = trim((string)($response['error'] ?? ''));
                    throw new RuntimeException($error !== '' ? $error : 'pi prompt failed');
                }
                continue;
            }

            if ($event->Type === 'agent_end') {
                return self::extractTranslationResult($event->Raw);
            }
        }
    }

    public function Stderr(): string
    {
        $this->drainStderr();
        return $this->stderr;
    }

    public function Close(): ?Throwable
    {
        if ($this->closed) {
            return null;
        }

        $this->closed = true;

        if (is_resource($this->stdin)) {
            @fclose($this->stdin);
        }

        if (is_resource($this->process)) {
            @proc_terminate($this->process, 15);
            $deadline = microtime(true) + 2.0;

            while (microtime(true) < $deadline) {
                $status = @proc_get_status($this->process);
                if (!is_array($status) || !$status['running']) {
                    break;
                }
                usleep(20000);
            }

            $status = @proc_get_status($this->process);
            if (is_array($status) && $status['running']) {
                @proc_terminate($this->process, 9);
            }

            @proc_close($this->process);
        }

        if (is_resource($this->stdout)) {
            @fclose($this->stdout);
        }
        if (is_resource($this->stderrPipe)) {
            @fclose($this->stderrPipe);
        }

        return null;
    }

    private function nextEvent($ctx): ?PiEvent
    {
        while (count($this->events) === 0) {
            $contextError = self::contextError($ctx);
            if ($contextError !== null) {
                throw $contextError;
            }

            $read = [];
            if (!$this->stdoutClosed && is_resource($this->stdout)) {
                $read[] = $this->stdout;
            }
            if (is_resource($this->stderrPipe)) {
                $read[] = $this->stderrPipe;
            }

            if (count($read) === 0) {
                return null;
            }

            $write = null;
            $except = null;
            $selected = @stream_select($read, $write, $except, 0, 100000);
            if ($selected === false) {
                continue;
            }

            foreach ($read as $stream) {
                if ($stream === $this->stderrPipe) {
                    $this->drainStderr();
                    continue;
                }

                if ($stream === $this->stdout) {
                    $chunk = @fread($this->stdout, 8192);
                    if ($chunk !== false && $chunk !== '') {
                        $this->stdoutBuffer .= $chunk;
                        $this->parseStdoutLines();
                    }
                    if (feof($this->stdout)) {
                        $this->stdoutClosed = true;
                        if ($this->stdoutBuffer !== '') {
                            $this->parseLine(trim($this->stdoutBuffer));
                            $this->stdoutBuffer = '';
                        }
                    }
                }
            }

            if ($this->stdoutClosed && count($this->events) === 0) {
                return null;
            }
        }

        return array_shift($this->events);
    }

    private function parseStdoutLines(): void
    {
        while (($position = strpos($this->stdoutBuffer, "\n")) !== false) {
            $line = trim(substr($this->stdoutBuffer, 0, $position));
            $this->stdoutBuffer = substr($this->stdoutBuffer, $position + 1);
            $this->parseLine($line);
        }
    }

    private function parseLine(string $line): void
    {
        if ($line === '') {
            return;
        }

        try {
            $envelope = json_decode($line, true, 512, JSON_THROW_ON_ERROR);
        } catch (JsonException $exception) {
            return;
        }

        if (!is_array($envelope) || !isset($envelope['type']) || !is_string($envelope['type']) || $envelope['type'] === '') {
            return;
        }

        $this->events[] = new PiEvent($envelope['type'], $line);
    }

    private function drainStderr(): void
    {
        if (!is_resource($this->stderrPipe)) {
            return;
        }

        while (!feof($this->stderrPipe)) {
            $chunk = @fread($this->stderrPipe, 8192);
            if ($chunk === false || $chunk === '') {
                break;
            }
            $this->stderr .= $chunk;
        }
    }

    private static function contextError($ctx): ?Throwable
    {
        if (is_callable($ctx)) {
            $result = $ctx();
            if ($result instanceof Throwable) {
                return $result;
            }
            if ($result) {
                return new RuntimeException(is_string($result) ? $result : 'context canceled');
            }
        }

        if (is_object($ctx)) {
            foreach (['Err', 'err', 'getError'] as $method) {
                if (method_exists($ctx, $method)) {
                    $result = $ctx->$method();
                    if ($result instanceof Throwable) {
                        return $result;
                    }
                    if (is_string($result) && $result !== '') {
                        return new RuntimeException($result);
                    }
                }
            }

            foreach (['isCancelled', 'isCanceled', 'isDone'] as $method) {
                if (method_exists($ctx, $method) && $ctx->$method()) {
                    return new RuntimeException('context canceled');
                }
            }
        }

        return null;
    }

    private static function decodeRpcResponse(string $raw): array
    {
        $response = json_decode($raw, true, 512, JSON_THROW_ON_ERROR);
        if (!is_array($response)) {
            throw new UnexpectedValueException('invalid pi rpc response');
        }
        return $response;
    }

    private static function extractTranslationResult(string $raw): string
    {
        $payload = json_decode($raw, true, 512, JSON_THROW_ON_ERROR);
        if (!is_array($payload)) {
            throw new UnexpectedValueException('invalid agent_end payload');
        }

        $messages = $payload['messages'] ?? [];
        if (!is_array($messages)) {
            throw new UnexpectedValueException('invalid agent messages');
        }

        for ($index = count($messages) - 1; $index >= 0; $index--) {
            $message = $messages[$index];
            if (!is_array($message) || ($message['role'] ?? '') !== 'assistant') {
                continue;
            }

            $stopReason = (string)($message['stopReason'] ?? '');
            $errorMessage = (string)($message['errorMessage'] ?? '');

            if ($errorMessage !== '' || self::isTerminalPiStopReason($stopReason)) {
                try {
                    $text = self::extractContentText($message['content'] ?? null);
                } catch (Throwable $exception) {
                    $text = '';
                }
                throw self::formatPiAgentError($errorMessage, $stopReason, $text);
            }

            return self::extractContentText($message['content'] ?? null);
        }

        throw new RuntimeException('assistant message not found');
    }

    private static function isTerminalPiStopReason(string $stopReason): bool
    {
        return in_array(strtolower(trim($stopReason)), [
            'error',
            'terminated',
            'cancelled',
            'canceled',
            'aborted',
        ], true);
    }

    private static function formatPiAgentError(string $errorMessage, string $stopReason, string $assistantText): RuntimeException
    {
        $parts = [];

        $message = trim($errorMessage);
        if ($message !== '') {
            $parts[] = $message;
        }

        $stop = trim($stopReason);
        if ($stop !== '') {
            $parts[] = 'stopReason=' . $stop;
        }

        $preview = self::previewPiAssistantText($assistantText);
        if ($preview !== '') {
            $parts[] = 'assistant=' . $preview;
        }

        if (count($parts) === 0) {
            $parts[] = 'unknown error';
        }

        return new RuntimeException('pi error: ' . implode('; ', $parts));
    }

    private static function previewPiAssistantText(string $text): string
    {
        $trimmed = trim($text);
        if ($trimmed === '') {
            return '';
        }

        $trimmed = str_replace("\n", ' ', $trimmed);
        $trimmed = preg_replace('/\s+/', ' ', $trimmed) ?? $trimmed;

        if (strlen($trimmed) <= 160) {
            return $trimmed;
        }

        return substr($trimmed, 0, 160) . '...';
    }

    private static function extractContentText($content): string
    {
        if ($content === null) {
            return '';
        }

        if (is_string($content)) {
            return $content;
        }

        if (!is_array($content)) {
            throw new UnexpectedValueException('invalid content');
        }

        $parts = [];
        foreach ($content as $block) {
            if (is_array($block) && ($block['type'] ?? '') === 'text') {
                $text = (string)($block['text'] ?? '');
                if ($text !== '') {
                    $parts[] = $text;
                }
            }
        }

        return implode('', $parts);
    }
}

function startDocsPiClient($ctx, DocsPiClientOptions $options): DocsPiClient
{
    return DocsPiClient::startDocsPiClient($ctx, $options);
}

function getDocsPiAgentDir(): string
{
    $cacheDir = getenv('XDG_CACHE_HOME');
    if (!is_string($cacheDir) || $cacheDir === '') {
        $home = getenv('HOME');
        $cacheDir = is_string($home) && $home !== ''
            ? $home . DIRECTORY_SEPARATOR . '.cache'
            : sys_get_temp_dir();
    }

    $dir = $cacheDir . DIRECTORY_SEPARATOR . 'openclaw'
        . DIRECTORY_SEPARATOR . 'docs-i18n'
        . DIRECTORY_SEPARATOR . 'agent';

    if (!is_dir($dir) && !@mkdir($dir, 0700, true) && !is_dir($dir)) {
        throw new RuntimeException('failed to create pi agent directory');
    }
    @chmod($dir, 0700);

    return $dir;
}

function resolveDocsPiAgentDir(): string
{
    $override = getenv('PI_CODING_AGENT_DIR');
    if (is_string($override) && trim($override) !== '') {
        $override = trim($override);
        if (!is_dir($override) && !@mkdir($override, 0700, true) && !is_dir($override)) {
            throw new RuntimeException('failed to create pi agent directory');
        }
        @chmod($override, 0700);
        return $override;
    }

    return getDocsPiAgentDir();
}
