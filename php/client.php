<?php
// abstraction-provenance: {"artifact_sha256": "6de85f8d067f12fb7265bcf9de39592056ebba4f9a1d3983fa767959019a0ebc", "source_sha256": "f7457ec6452a4969ad6708091f75664b03dee50579a9e0760734e91cbf81285d", "target_language": "php"}
// client.py — portiert nach php
// Quelle: python, OpenClaw@main:openclaw/client.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
class GatewayClient {
    /** HTTP client for a single OpenClaw gateway node. */

    private string $url;
    private int $timeout;

    public function __construct(string $url, int $timeout = 5) {
        $this->url = rtrim($url, "/");
        $this->timeout = $timeout;
    }

    public function health(): array {
        $context = stream_context_create([
            "http" => [
                "timeout" => $this->timeout,
            ]
        ]);
        $response = file_get_contents("{$this->url}/health", false, $context);
        return json_decode($response, true);
    }

    public function send(array $payload, string $endpoint = "/api/agent"): array {
        $data = json_encode($payload);
        $context = stream_context_create([
            "http" => [
                "method" => "POST",
                "header" => "Content-Type: application/json\r\n",
                "content" => $data,
                "timeout" => $this->timeout,
            ]
        ]);
        $response = file_get_contents("{$this->url}{$endpoint}", false, $context);
        return json_decode($response, true);
    }
}

?>
