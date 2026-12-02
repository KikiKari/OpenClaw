<?php
// abstraction-provenance: {"artifact_sha256": "e99fbc72770e82513610754e8569f17ac60337c9ea6e378b4a6a11dd36f145c5", "source_sha256": "f834c7f0b77fc283e7f0d2ec1c386facc1ecd917d407a7c24c6700b9276355e3", "target_language": "php"}
// check-now.js — portiert nach php
// Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-now.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
// LEGACY PROTOTYPE: retained for history only.
// Use tiktok-monitor/tiktok_dispatch.py for operational checks.

$username = $argv[1] ?? 'example_creator';

function getStreamUrl($username) {
    // Since there's no direct PHP equivalent for 'tiktok-live-connector',
    // we'll simulate the behavior using HTTP requests and JSON parsing.
    
    try {
        // Construct the API endpoint URL
        $url = "https://www.tiktok.com/api/live/detail/?aid=1988&roomID=" . urlencode($username);
        
        // Initialize cURL session
        $ch = curl_init();
        curl_setopt($ch, CURLOPT_URL, $url);
        curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
        curl_setopt($ch, CURLOPT_FOLLOWLOCATION, true);
        curl_setopt($ch, CURLOPT_SSL_VERIFYPEER, false);
        curl_setopt($ch, CURLOPT_USERAGENT, 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36');
        
        // Execute cURL request
        $response = curl_exec($ch);
        
        // Check for cURL errors
        if (curl_error($ch)) {
            echo 'ERROR: ' . curl_error($ch) . "\n";
            curl_close($ch);
            exit(1);
        }
        
        curl_close($ch);
        
        // Decode JSON response
        $data = json_decode($response, true);
        
        // Check if live stream data exists
        if (isset($data['LiveRoomInfo']) && isset($data['LiveRoomInfo']['status']) && $data['LiveRoomInfo']['status'] == 2) {
            $streamUrl = $data['LiveRoomInfo']['streamData']['pull_data'] ?? null;
            
            if ($streamUrl) {
                echo 'FLV_URL: ' . ($streamUrl['flv'] ?? 'NOT_FOUND') . "\n";
                echo 'HLS_URL: ' . ($streamUrl['hls'] ?? 'NOT_FOUND') . "\n";
                // RTMP is typically not provided by TikTok in pull data
                echo 'RTMP_URL: NOT_FOUND' . "\n";
            } else {
                echo 'OFFLINE' . "\n";
            }
        } else {
            echo 'OFFLINE' . "\n";
        }
    } catch (Exception $e) {
        echo 'ERROR: ' . $e->getMessage() . "\n";
    }
    
    exit(0);
}

getStreamUrl($username);
?>
