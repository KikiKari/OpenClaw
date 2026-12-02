<?php
// abstraction-provenance: {"artifact_sha256": "2b6fb7a0d87a40952b73976cae7e537ce98aceb4990e62baa04f8dc26136524e", "source_sha256": "88a5f9a4aff0e1b8e6e4e360625cee96c265ef41648fe27846945d2aea686943", "target_language": "php"}
// check-profile.js — portiert nach php
// Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-profile.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
// @deprecated Legacy implementation. Use workspace/skills/tiktok-live*/.
// Current behavior: /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md

$username = $argv[1] ?? null;
if (!$username) {
    fwrite(STDERR, "Usage: php check-profile.php <username>\n");
    exit(1);
}

try {
    // Create temporary directory for browser data
    $tempDir = sys_get_temp_dir() . '/tiktok_check_' . uniqid();
    mkdir($tempDir, 0755, true);
    
    // Build command to launch Chromium with Playwright-like settings
    $userAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36';
    $command = sprintf(
        'google-chrome --headless=new --no-sandbox --disable-gpu --disable-dev-shm-usage ' .
        '--user-agent="%s" --window-size=1920,1080 --user-data-dir=%s ' .
        '--virtual-time-budget=30000 --enable-features=NetworkService,NetworkServiceInProcess ' .
        '--disable-features=TranslateUI --disable-extensions --dump-dom ' .
        '"https://www.tiktok.com/@%s" 2>/dev/null',
        escapeshellarg($userAgent),
        escapeshellarg($tempDir),
        escapeshellarg($username)
    );
    
    // Execute and capture HTML output
    $html = shell_exec($command);
    
    // Clean up temp directory
    exec('rm -rf ' . escapeshellarg($tempDir));
    
    if ($html === null) {
        throw new Exception("Failed to fetch TikTok profile page");
    }
    
    // Parse the DOM
    $dom = new DOMDocument();
    libxml_use_internal_errors(true);
    $dom->loadHTML($html);
    libxml_clear_errors();
    $xpath = new DOMXPath($dom);
    
    // DSGVO-Banner selectors (not actionable in headless but included for completeness)
    $consentSelectors = [
        '//button[contains(text(), "Verstanden")]',
        '//*[@data-e2e="cookie-banner-accept"]',
        '//button[contains(text(), "Accept")]',
        '//button[contains(text(), "Akzeptieren")]',
        '//button[contains(text(), "Alle akzeptieren")]',
        '//button[contains(text(), "Allow all")]',
        '//button[contains(text(), "Accept all")]'
    ];
    
    // Wait period simulation (not needed in this synchronous approach)
    usleep(5000000); // 5 seconds
    
    // Check 1: data-e2e="live-icon"
    $liveIcon = $xpath->query('//*[@data-e2e="live-icon"]')->length > 0;
    
    // Check 2: LIVE Badge (exact text match)
    $liveBadges = $xpath->query('//text()[normalize-space(.)="LIVE"]');
    $liveBadgeVisible = false;
    foreach ($liveBadges as $badge) {
        if (trim($badge->textContent) === 'LIVE') {
            $liveBadgeVisible = true;
            break;
        }
    }
    
    // Check 3: Red border around profile image
    $hasLiveBorder = false;
    $profileSelectors = [
        '//img[@data-e2e="avatar"]',
        '//div[@data-e2e="profile-avatar"]//img',
        '//*[contains(@class, "avatar")]//img'
    ];
    
    foreach ($profileSelectors as $selector) {
        $images = $xpath->query($selector);
        foreach ($images as $img) {
            // In real browser we'd check computed styles, here we look at attributes
            $style = $img->getAttribute('style') . ' ' . ($img->parentNode ? $img->parentNode->getAttribute('style') : '');
            if (preg_match('/(border|outline)-color.*(#fe2c|red|rgb.*255)/i', $style) ||
                preg_match('/box-shadow.*(#fe2c|red|rgb.*255)/i', $style)) {
                $hasLiveBorder = true;
                break 2;
            }
        }
    }
    
    // Check 4: Live link
    $liveLinks = $xpath->query('//a[contains(@href, "/live")]');
    $hasLiveLink = $liveLinks->length > 0;
    
    // Check 5: Live indicator class
    $liveIndicators = $xpath->query('//*[@class[contains(., "live-indicator")] or @class[contains(., "LiveBadge")]]');
    $liveIndicator = $liveIndicators->length > 0;
    
    $isLive = $liveIcon || $liveBadgeVisible || $hasLiveBorder || $hasLiveLink || $liveIndicator;
    $url = "https://www.tiktok.com/@$username";
    
    $result = [
        'username' => $username,
        'isLive' => $isLive,
        'url' => $url,
        'timestamp' => date('c'),
        'indicators' => [
            'liveIcon' => $liveIcon,
            'liveBadge' => $liveBadgeVisible,
            'liveBorder' => $hasLiveBorder,
            'liveLink' => $hasLiveLink,
            'liveIndicator' => $liveIndicator
        ]
    ];
    
    echo json_encode($result, JSON_PRETTY_PRINT) . "\n";
    exit($isLive ? 0 : 1);
    
} catch (Exception $e) {
    $errorResult = [
        'error' => true,
        'message' => $e->getMessage()
    ];
    fwrite(STDERR, json_encode($errorResult) . "\n");
    exit(1);
}
?>
