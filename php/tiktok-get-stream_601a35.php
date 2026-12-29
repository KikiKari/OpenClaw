<?php
// abstraction-provenance: {"artifact_sha256": "067942e5a6817271fe00a34e66a328d398a9624686b0c4a91647957baf4f85e1", "source_sha256": "601a359ab9844f73b89e1e955e7b86d167e2f656a69150775789ece8be93b965", "target_language": "php"}
// tiktok-get-stream.js — portiert nach php
// Quelle: javascript, workspace@local:skills/tiktok-live/scripts/tiktok-get-stream.js
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
function timestampIso()
{
    $now = microtime(true);
    $seconds = (int) $now;
    $milliseconds = (int) (($now - $seconds) * 1000);

    return gmdate('Y-m-d\TH:i:s', $seconds) . sprintf('.%03dZ', $milliseconds);
}

function writeJson($data, $pretty = false, $stream = STDOUT)
{
    $flags = JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE;
    if ($pretty) {
        $flags |= JSON_PRETTY_PRINT;
    }

    fwrite($stream, json_encode($data, $flags) . PHP_EOL);
}

function runProcess($command, $workingDirectory, $timeoutSeconds, $maxOutputBytes = 1048576)
{
    $descriptors = [
        0 => ['pipe', 'r'],
        1 => ['pipe', 'w'],
        2 => ['pipe', 'w'],
    ];

    $process = @proc_open($command, $descriptors, $pipes, $workingDirectory);
    if (!is_resource($process)) {
        return [
            'stdout' => '',
            'stderr' => '',
            'exitCode' => -1,
            'timedOut' => false,
        ];
    }

    fclose($pipes[0]);
    stream_set_blocking($pipes[1], false);
    stream_set_blocking($pipes[2], false);

    $stdout = '';
    $stderr = '';
    $startedAt = microtime(true);
    $timedOut = false;
    $exitCode = null;

    while (true) {
        $stdout .= stream_get_contents($pipes[1]);
        $stderr .= stream_get_contents($pipes[2]);

        if (strlen($stdout) > $maxOutputBytes) {
            $stdout = substr($stdout, 0, $maxOutputBytes);
        }
        if (strlen($stderr) > $maxOutputBytes) {
            $stderr = substr($stderr, 0, $maxOutputBytes);
        }

        $status = proc_get_status($process);
        if (!$status['running']) {
            $exitCode = $status['exitcode'];
            break;
        }

        if (microtime(true) - $startedAt > $timeoutSeconds) {
            $timedOut = true;
            proc_terminate($process);
            usleep(100000);
            $status = proc_get_status($process);
            if ($status['running']) {
                proc_terminate($process, 9);
            }
            break;
        }

        usleep(100000);
    }

    $stdout .= stream_get_contents($pipes[1]);
    $stderr .= stream_get_contents($pipes[2]);
    fclose($pipes[1]);
    fclose($pipes[2]);

    $closeCode = proc_close($process);
    if ($exitCode === null || $exitCode < 0) {
        $exitCode = $closeCode;
    }

    return [
        'stdout' => substr($stdout, 0, $maxOutputBytes),
        'stderr' => substr($stderr, 0, $maxOutputBytes),
        'exitCode' => $exitCode,
        'timedOut' => $timedOut,
    ];
}

function verifyLiveStatus($username, $scriptDirectory)
{
    $result = runProcess(
        ['node', $scriptDirectory . DIRECTORY_SEPARATOR . 'tiktok-check-profile.js', $username],
        $scriptDirectory,
        60,
        1024 * 1024
    );

    $output = $result['stdout'];
    if ($result['timedOut'] || $output === '') {
        $output = $result['stderr'];
    }

    if ($output === '') {
        return false;
    }

    $decoded = json_decode($output, true);
    return is_array($decoded) && isset($decoded['isLive']) && $decoded['isLive'] === true;
}

function nodeBrowserScript()
{
    return <<<'JAVASCRIPT'
const { chromium } = require('playwright');

(async () => {
    let browser;
    try {
        browser = await chromium.launch({
            headless: true,
            executablePath: require('fs').existsSync('/snap/bin/chromium')
                ? '/snap/bin/chromium'
                : undefined
        });

        const context = await browser.newContext({
            userAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'
        });
        const page = await context.newPage();
        const flvUrls = [];

        page.on('request', request => {
            const url = request.url();
            if (url.includes('.flv') || url.includes('pull-flv')) {
                flvUrls.push({
                    url,
                    type: request.resourceType(),
                    timestamp: new Date().toISOString()
                });
            }
        });

        const username = process.argv[1];

        await page.goto(`https://www.tiktok.com/@${username}/live`, {
            waitUntil: 'load',
            timeout: 60000
        });

        await page.waitForTimeout(3000);

        const acceptButton = await page.$('button[data-e2e="cookie-banner-accept"]');
        if (acceptButton) {
            await acceptButton.click();
            await page.waitForTimeout(1000);
        }

        await page.waitForTimeout(8000);
        await page.waitForTimeout(10000);

        const video = await page.$('video');
        if (video) {
            await video.evaluate(v => v.play()).catch(() => {});
            await page.waitForTimeout(3000);
        }

        try {
            const advertised = await page.evaluate(expected => {
                const node = document.querySelector('#SIGI_STATE');
                const info = node && JSON.parse(node.textContent)?.LiveRoom?.liveRoomUserInfo;
                if (String(info?.user?.uniqueId || '').toLowerCase() !== expected.toLowerCase() ||
                    Number(info?.liveRoom?.status) !== 2) {
                    return [];
                }

                const urls = new Set();
                let visited = 0;
                const domains = [
                    'tiktokcdn.com',
                    'tiktokcdn-eu.com',
                    'tiktokcdn-us.com',
                    'tiktokcdn-in.com',
                    'ttlivecdn.com'
                ];

                function visit(value, depth) {
                    if (depth > 20 || ++visited > 50000 || urls.size >= 100) return;

                    if (typeof value === 'string') {
                        if (value.length < 524288 && /^[{[]/.test(value)) {
                            try {
                                visit(JSON.parse(value), depth + 1);
                            } catch (_) {}
                        }

                        try {
                            const u = new URL(value);
                            const host = u.hostname.toLowerCase();
                            const exp = Number(u.searchParams.get('expire'));

                            if (
                                u.protocol === 'https:' &&
                                !u.username &&
                                !u.password &&
                                domains.some(d => host === d || host.endsWith('.' + d)) &&
                                /\.(flv|m3u8)(?:$|\?)/i.test(u.pathname + u.search) &&
                                (!exp || exp * 1000 > Date.now())
                            ) {
                                urls.add(u.href);
                            }
                        } catch (_) {}
                    } else if (value && typeof value === 'object') {
                        for (const item of Object.values(value)) {
                            visit(item, depth + 1);
                        }
                    }
                }

                visit(info.liveRoom, 0);
                return [...urls];
            }, username);

            for (const url of advertised) {
                flvUrls.push({
                    url,
                    type: 'metadata',
                    timestamp: new Date().toISOString()
                });
            }
        } catch (_) {
            // Die Netzwerkerfassung bleibt verfügbar, wenn keine Metadaten vorliegen.
        }

        await browser.close();
        browser = null;
        process.stdout.write(JSON.stringify({ flvUrls }));
    } catch (error) {
        if (browser) {
            try {
                await browser.close();
            } catch (_) {}
        }
        process.stdout.write(JSON.stringify({
            error: {
                message: error && error.message ? error.message : String(error)
            }
        }));
    }
})().catch(error => {
    process.stdout.write(JSON.stringify({
        error: {
            message: error && error.message ? error.message : String(error)
        }
    }));
});
JAVASCRIPT;
}

function getQuality($url)
{
    $suffixRanks = [
        '_origin.' => 600,
        '_uhd_60.' => 550,
        '_uhd.' => 540,
        '_hd_60.' => 500,
        '_hd.' => 450,
        '_sd.' => 350,
        '_ld.' => 250,
    ];

    foreach ($suffixRanks as $suffix => $rank) {
        if (strpos($url, $suffix) !== false) {
            return $rank;
        }
    }

    if (preg_match('/(\d+)p/', $url, $match)) {
        return (int) $match[1];
    }

    return 0;
}

$rawUsername = isset($argv[1]) ? $argv[1] : null;
if (!$rawUsername) {
    fwrite(STDERR, "Usage: php tiktok-get-stream.php <username>" . PHP_EOL);
    exit(1);
}

$username = preg_replace('/^@+/', '', $rawUsername);
if (!$username) {
    fwrite(STDERR, "Username must not be empty" . PHP_EOL);
    exit(1);
}

$limitValue = getenv('TIKTOK_MAX_LOAD_PER_CPU');
$limit = false;
if ($limitValue !== false) {
    $trimmedLimit = trim($limitValue);
    if (preg_match('/^0[xX][0-9a-fA-F]+$/', $trimmedLimit)) {
        $limit = (float) hexdec(substr($trimmedLimit, 2));
    } elseif (is_numeric($trimmedLimit)) {
        $limit = (float) $trimmedLimit;
    } elseif ($trimmedLimit === '') {
        $limit = 0.0;
    }
}

if ($limit !== false && is_finite($limit) && $limit > 0) {
    $load = sys_getloadavg();
    $cpuCount = 1;
    $cpuInfo = @file_get_contents('/proc/cpuinfo');
    if ($cpuInfo !== false && preg_match_all('/^processor\s*:/m', $cpuInfo, $matches)) {
        $cpuCount = max(1, count($matches[0]));
    }

    $normalizedLoad = $load[0] / $cpuCount;
    if ($normalizedLoad > $limit) {
        fwrite(
            STDERR,
            sprintf("NODE_BUSY normalizedLoad=%.2f limit=%s", $normalizedLoad, number_format($limit, 2, '.', '')) . PHP_EOL
        );
        exit(75);
    }
}

$scriptDirectory = __DIR__;

if (!verifyLiveStatus($username, $scriptDirectory)) {
    writeJson([
        'username' => $username,
        'isLive' => false,
        'error' => 'User is not currently live.',
        'timestamp' => timestampIso(),
    ], false, STDERR);
    exit(1);
}

$result = runProcess(
    ['node', '-e', nodeBrowserScript(), $username],
    $scriptDirectory,
    180,
    16 * 1024 * 1024
);

$browserResult = json_decode($result['stdout'], true);

if ($result['timedOut']) {
    $message = 'Browser process timed out.';
    writeJson([
        'error' => true,
        'message' => $message,
        'timestamp' => timestampIso(),
    ], false, STDERR);
    exit(1);
}

if (!is_array($browserResult)) {
    $message = trim($result['stderr']);
    if ($message === '') {
        $message = 'Unable to read browser result.';
    }
    writeJson([
        'error' => true,
        'message' => $message,
        'timestamp' => timestampIso(),
    ], false, STDERR);
    exit(1);
}

if (isset($browserResult['error'])) {
    writeJson([
        'error' => true,
        'message' => $browserResult['error']['message'] ?? 'Unknown browser error',
        'timestamp' => timestampIso(),
    ], false, STDERR);
    exit(1);
}

$flvUrls = isset($browserResult['flvUrls']) && is_array($browserResult['flvUrls'])
    ? $browserResult['flvUrls']
    : [];

if (count($flvUrls) > 0) {
    $uniqueUrls = [];
    foreach ($flvUrls as $item) {
        if (isset($item['url'])) {
            $uniqueUrls[$item['url']] = $item;
        }
    }

    $uniqueUrls = array_values($uniqueUrls);
    usort($uniqueUrls, function ($a, $b) {
        return getQuality($b['url']) <=> getQuality($a['url']);
    });

    writeJson([
        'username' => $username,
        'isLive' => true,
        'streamCount' => count($uniqueUrls),
        'streams' => $uniqueUrls,
        'vlcCommand' => 'vlc "' . $uniqueUrls[0]['url'] . '"',
        'timestamp' => timestampIso(),
    ], true);
    exit(0);
}

writeJson([
    'username' => $username,
    'isLive' => false,
    'error' => 'No stream URLs found - user may not be live',
    'timestamp' => timestampIso(),
], false, STDERR);
exit(1);
