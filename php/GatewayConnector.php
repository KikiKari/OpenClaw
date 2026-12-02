<?php
// abstraction-provenance: {"artifact_sha256": "c80df4b1493643b5a90a98dbb9284ff461dc851fd2445dbdf2633cff1268a484", "source_sha256": "9dae1ae02d88adc12af0be33e04a09bc63a03cbd30c5de42bce72544cac8891d", "target_language": "php"}
// GatewayConnector.java — portiert nach php
// Quelle: java, OpenClaw@main:examples/GatewayConnector.java
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
class GatewayConnector {
    private $baseUrl;

    public function __construct($baseUrl) {
        $this->baseUrl = $baseUrl;
    }

    public function checkHealth() {
        $url = $this->baseUrl . "/health";
        
        $context = stream_context_create([
            'http' => [
                'method' => 'GET',
                'timeout' => 5,
                'ignore_errors' => true
            ]
        ]);
        
        $result = @file_get_contents($url, false, $context);
        $statusCode = 0;
        
        if ($result !== false) {
            $statusCode = $this->getStatusCode($http_response_header);
        }
        
        return $statusCode;
    }
    
    private function getStatusCode($headers) {
        if (empty($headers)) {
            return 0;
        }
        
        foreach ($headers as $header) {
            if (strpos($header, 'HTTP/') === 0) {
                list(, $code) = explode(' ', $header, 3);
                return (int)$code;
            }
        }
        
        return 0;
    }
}

function main($argv) {
    $url = count($argv) > 1 ? $argv[1] : "http://localhost:8080";
    $connector = new GatewayConnector($url);
    $status = $connector->checkHealth();
    echo "Gateway " . $url . " -> HTTP " . $status . "\n";
}

if (isset($argv)) {
    main($argv);
}

?>
