<?php
// abstraction-provenance: {"artifact_sha256": "45de1994b6538e0f4137750e18e781ea253d387e24e8636a58ac8b870040100b", "source_sha256": "cc42f5ac5bb81f85f36374ef4f2b53d7c2f9837b601cde5059849a307c543c5b", "target_language": "php"}
// check-profile.js — portiert nach php
// Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-profile.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
// LEGACY PROTOTYPE: broad visual selectors may produce false positives.
// Use tiktok-monitor/tiktok_dispatch.py for account-scoped classification.

$username = $argv[1] ?? null;
if (!$username) {
    fwrite(STDERR, "Usage: php check-profile.php <username>\n");
    exit(1);
}

function fetchTikTokProfile($username) {
    $url = "https://www.tiktok.com/@{$username}";
    
    // Create a temporary file for cookies
    $cookieFile = tempnam(sys_get_temp_dir(), 'cookies');
    
    $ch = curl_init();
    curl_setopt_array($ch, [
        CURLOPT_URL => $url,
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_FOLLOWLOCATION => true,
        CURLOPT_MAXREDIRS => 5,
        CURLOPT_TIMEOUT => 30,
        CURLOPT_USERAGENT => 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
        CURLOPT_COOKIEJAR => $cookieFile,
        CURLOPT_COOKIEFILE => $cookieFile,
        CURLOPT_HTTPHEADER => [
            'Accept: text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,*/*;q=0.8',
            'Accept-Language: en-US,en;q=0.5',
            'Accept-Encoding: gzip, deflate',
            'Connection: keep-alive',
            'Upgrade-Insecure-Requests: 1'
        ]
    ]);
    
    $response = curl_exec($ch);
    $httpCode = curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);
    
    // Clean up cookie file
    unlink($cookieFile);
    
    if ($httpCode !== 200) {
        throw new Exception("HTTP {$httpCode}");
    }
    
    return $response;
}

function acceptCookies(&$html) {
    // This is a simplified approach - in reality we would need to simulate JS interactions
    // For now we just remove common cookie banner elements from the HTML
    $patterns = [
        '/<button[^>]*?Verstanden[^<]*<\/button>/i',
        '/<button[^>]*?Accept[^<]*<\/button>/i',
        '/<button[^>]*?Akzeptieren[^<]*<\/button>/i',
        '/<button[^>]*?Alle akzeptieren[^<]*<\/button>/i',
        '/<button[^>]*?Allow all[^<]*<\/button>/i',
        '/<button[^>]*?Accept all[^<]*<\/button>/i>',
        '/<div[^>]*?cookie-banner[^<]*<\/div>/i',
        '/<div[^>]*?gdpr[^<]*<\/div>/i'
    ];
    
    foreach ($patterns as $pattern) {
        $html = preg_replace($pattern, '', $html);
    }
    
    return $html;
}

function checkLiveStatus($html, $url) {
    global $username;
    
    // Simulate waiting for content to load
    sleep(3);
    
    // Accept cookies first
    $html = acceptCookies($html);
    
    // Check 1: data-e2e="live-icon"
    $liveIcon = strpos($html, 'data-e2e="live-icon"') !== false;
    
    // Check 2: LIVE Badge (exakter Text-Match, nicht substring)
    $liveBadgeVisible = preg_match('/\bLIVE\b/i', $html) > 0;
    
    // Check 3: Roter Rahmen um Profilbild
    $hasLiveBorder = false;
    $profileSelectors = [
        'img[data-e2e="avatar"]',
        'div[data-e2e="profile-avatar"] img',
        '[class*="avatar"] img'
    ];
    
    // Simplified CSS parsing - in reality this would be more complex
    foreach ($profileSelectors as $selector) {
        if (preg_match('/' . preg_quote($selector, '/') . '/', $html)) {
            // Look for red color indicators in inline styles or classes
            if (preg_match('/border-color.*?(255|fe2c55|#fe2c)/i', $html) ||
                preg_match('/outline-color.*?(255|fe2c55|#fe2c)/i', $html) ||
                preg_match('/box-shadow.*?(255|254)/i', $html)) {
                $hasLiveBorder = true;
                break;
            }
        }
    }
    
    // Check 4: Live-Link
    $hasLiveLink = strpos($html, 'href="/live"') !== false || preg_match('/href="[^"]*\/live/', $html);
    
    // Check 5: Live-Indikator Klasse
    $liveIndicator = preg_match('/class="[^"]*live-indicator|class="[^"]*LiveBadge/i', $html);
    
    $isLive = $liveIcon || $liveBadgeVisible || $hasLiveBorder || $hasLiveLink || $liveIndicator;
    
    return [
        'username' => $username,
        'isLive' => $isLive,
        'url' => $url,
        'timestamp' => date('c'),
        'indicators' => [
            'liveIcon' => $liveIcon,
            'liveBadge' => $liveBadgeVisible,
            'liveBorder' => $hasLiveBorder,
            'liveLink' => $hasLiveLink,
            'liveIndicator' => (bool)$liveIndicator
        ]
    ];
}

try {
    $html = fetchTikTokProfile($username);
    $result = checkLiveStatus($html, "https://www.tiktok.com/@{$username}");
    echo json_encode($result, JSON_PRETTY_PRINT) . "\n";
    exit($result['isLive'] ? 0 : 1);
} catch (Exception $e) {
    $errorResult = [
        'error' => true,
        'message' => $e->getMessage()
    ];
    fwrite(STDERR, json_encode($errorResult) . "\n");
    exit(1);
}
?>
