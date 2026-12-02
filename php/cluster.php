<?php
// abstraction-provenance: {"artifact_sha256": "38736c2ced46021d7183a8d5472c0f464681fed5924e8a56192339b70150fa30", "source_sha256": "d273395243fc246e0a80abc9279dec1092f823c3ce3d8e63970024565a7391a2", "target_language": "php"}
// cluster.py — portiert nach php
// Quelle: python, OpenClaw@main:openclaw/cluster.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
require_once 'client.php';

class ClusterManager {
    /** Manages a pool of OpenClaw gateway nodes. */

    private $nodes;

    public function __construct($nodes) {
        $this->nodes = array_map(function($node) {
            return new GatewayClient($node);
        }, $nodes);
    }

    public function health_check() {
        $check = function($client) {
            try {
                $client->health();
                return ["url" => $client->url, "status" => "ok"];
            } catch (Exception $exc) {
                return ["url" => $client->url, "status" => "error", "error" => $exc->getMessage()];
            }
        };

        // Execute checks in parallel using curl_multi
        $mh = curl_multi_init();
        $requests = [];

        foreach ($this->nodes as $client) {
            $ch = curl_init();
            curl_setopt($ch, CURLOPT_URL, $client->url . "/health");
            curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
            curl_setopt($ch, CURLOPT_TIMEOUT, 5);
            curl_multi_add_handle($mh, $ch);
            $requests[] = ['ch' => $ch, 'client' => $client];
        }

        // Execute the handles
        $running = null;
        do {
            curl_multi_exec($mh, $running);
            curl_multi_select($mh);
        } while ($running > 0);

        // Collect results
        $results = [];
        foreach ($requests as $request) {
            $ch = $request['ch'];
            $client = $request['client'];
            $httpCode = curl_getinfo($ch, CURLINFO_HTTP_CODE);
            
            if ($httpCode >= 200 && $httpCode < 300) {
                $results[] = ["url" => $client->url, "status" => "ok"];
            } else {
                $error = curl_error($ch) ?: "HTTP Error: " . $httpCode;
                $results[] = ["url" => $client->url, "status" => "error", "error" => $error];
            }
            
            curl_multi_remove_handle($mh, $ch);
            curl_close($ch);
        }

        curl_multi_close($mh);
        return $results;
    }

    public function broadcast($payload) {
        $results = [];
        foreach ($this->nodes as $node) {
            $results[] = $node->send($payload);
        }
        return $results;
    }
}

?>
