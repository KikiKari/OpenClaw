<?php
// abstraction-provenance: {"artifact_sha256": "e3422979da6d13306a842c70b7aa670e9a8ea1e45fab64216dec8989d8b78e99", "source_sha256": "de38bfaec055c6550caf4521d2e1fce4a2568e662cd1d591a7577b0f5eb580c3", "target_language": "php"}
// tiktok-check-profile.js — portiert nach php
// Quelle: javascript, workspace@local:skills/tiktok-live/scripts/tiktok-check-profile.js
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
function isoTimestamp(): string
{
    $date = new DateTimeImmutable('now', new DateTimeZone('UTC'));
    return $date->format('Y-m-d\TH:i:s.v\Z');
}

function writeJson($value, bool $pretty = false): void
{
    $flags = JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE;
    if ($pretty) {
        $flags |= JSON_PRETTY_PRINT;
    }
    echo json_encode($value, $flags), PHP_EOL;
}

function rejectBusyNode(): void
{
    $rawLimit = getenv('TIKTOK_MAX_LOAD_PER_CPU');
    if ($rawLimit === false || trim($rawLimit) === '') {
        return;
    }

    if (!is_numeric($rawLimit)) {
        return;
    }

    $limit = (float) $rawLimit;
    if (!is_finite($limit) || $limit <= 0) {
        return;
    }

    $cpuCount = 0;
    if (is_readable('/proc/cpuinfo')) {
        $cpuInfo = file_get_contents('/proc/cpuinfo');
        if ($cpuInfo !== false) {
            $cpuCount = preg_match_all('/^processor\s*:/m', $cpuInfo);
        }
    }
    if ($cpuCount <= 0) {
        $cpuCount = 1;
    }

    $load = sys_getloadavg();
    $normalizedLoad = (($load[0] ?? 0) / max(1, $cpuCount));
    if ($normalizedLoad > $limit) {
        fwrite(STDERR, sprintf(
            "NODE_BUSY normalizedLoad=%.2f limit=%s\n",
            $normalizedLoad,
            number_format($limit, 2, '.', '')
        ));
        exit(75);
    }
}

final class ChromeDevTools
{
    private $process;
    private array $pipes = [];
    private $socket;
    private int $nextId = 1;
    private array $inflightRequests = [];
    private float $lastNetworkActivity = 0.0;
    private string $profileDirectory;

    public function __construct(string $username)
    {
        $executable = $this->findChromium();
        $port = random_int(20000, 55000);
        $this->profileDirectory = sys_get_temp_dir() . '/tiktok-profile-' . bin2hex(random_bytes(8));

        $command = [
            $executable,
            '--headless=new',
            '--no-sandbox',
            '--disable-dev-shm-usage',
            '--disable-gpu',
            '--no-first-run',
            '--no-default-browser-check',
            '--remote-debugging-address=127.0.0.1',
            '--remote-debugging-port=' . $port,
            '--user-data-dir=' . $this->profileDirectory,
            'about:blank',
        ];

        $descriptors = [
            0 => ['file', '/dev/null', 'r'],
            1 => ['file', '/dev/null', 'w'],
            2 => ['file', '/dev/null', 'w'],
        ];

        $this->process = proc_open($command, $descriptors, $this->pipes);
        if (!is_resource($this->process)) {
            throw new RuntimeException('Unable to start Chromium');
        }

        $version = null;
        $deadline = microtime(true) + 15;
        while (microtime(true) < $deadline) {
            $version = $this->httpJson("http://127.0.0.1:$port/json/version");
            if (is_array($version) && !empty($version['webSocketDebuggerUrl'])) {
                break;
            }
            usleep(100000);
        }

        if (!is_array($version) || empty($version['webSocketDebuggerUrl'])) {
            throw new RuntimeException('Timed out waiting for Chromium DevTools');
        }

        $target = $this->httpJson("http://127.0.0.1:$port/json/new?about:blank", 'PUT');
        if (!is_array($target) || empty($target['webSocketDebuggerUrl'])) {
            $targets = $this->httpJson("http://127.0.0.1:$port/json/list");
            if (is_array($targets)) {
                foreach ($targets as $candidate) {
                    if (($candidate['type'] ?? '') === 'page' && !empty($candidate['webSocketDebuggerUrl'])) {
                        $target = $candidate;
                        break;
                    }
                }
            }
        }

        if (!is_array($target) || empty($target['webSocketDebuggerUrl'])) {
            throw new RuntimeException('Unable to create a Chromium page');
        }

        $this->connectWebSocket($target['webSocketDebuggerUrl']);
        $this->command('Page.enable');
        $this->command('Runtime.enable');
        $this->command('Network.enable');
        $this->command('Network.setUserAgentOverride', [
            'userAgent' => 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
        ]);
        $this->command('Emulation.setDeviceMetricsOverride', [
            'width' => 1920,
            'height' => 1080,
            'deviceScaleFactor' => 1,
            'mobile' => false,
        ]);
    }

    private function findChromium(): string
    {
        $candidates = [
            '/snap/bin/chromium',
            '/usr/bin/chromium',
            '/usr/bin/chromium-browser',
            '/usr/bin/google-chrome',
            '/usr/bin/google-chrome-stable',
        ];

        foreach ($candidates as $candidate) {
            if (is_executable($candidate)) {
                return $candidate;
            }
        }

        foreach (['chromium', 'chromium-browser', 'google-chrome', 'google-chrome-stable'] as $candidate) {
            $path = trim((string) @shell_exec('command -v ' . escapeshellarg($candidate) . ' 2>/dev/null'));
            if ($path !== '' && is_executable($path)) {
                return $path;
            }
        }

        throw new RuntimeException('Chromium executable not found');
    }

    private function httpJson(string $url, string $method = 'GET')
    {
        $context = stream_context_create([
            'http' => [
                'method' => $method,
                'timeout' => 1,
                'ignore_errors' => true,
            ],
        ]);
        $response = @file_get_contents($url, false, $context);
        if ($response === false) {
            return null;
        }
        $decoded = json_decode($response, true);
        return is_array($decoded) ? $decoded : null;
    }

    private function connectWebSocket(string $url): void
    {
        $parts = parse_url($url);
        if (!$parts || empty($parts['host']) || empty($parts['port']) || empty($parts['path'])) {
            throw new RuntimeException('Invalid Chromium WebSocket URL');
        }

        $this->socket = @stream_socket_client(
            'tcp://' . $parts['host'] . ':' . $parts['port'],
            $errno,
            $errstr,
            10
        );
        if (!is_resource($this->socket)) {
            throw new RuntimeException("Unable to connect to Chromium DevTools: $errstr");
        }
        stream_set_timeout($this->socket, 10);

        $key = base64_encode(random_bytes(16));
        $path = $parts['path'] . (isset($parts['query']) ? '?' . $parts['query'] : '');
        $request = "GET $path HTTP/1.1\r\n"
            . "Host: {$parts['host']}:{$parts['port']}\r\n"
            . "Upgrade: websocket\r\n"
            . "Connection: Upgrade\r\n"
            . "Sec-WebSocket-Key: $key\r\n"
            . "Sec-WebSocket-Version: 13\r\n\r\n";
        fwrite($this->socket, $request);

        $status = fgets($this->socket);
        if ($status === false || strpos($status, ' 101 ') === false) {
            throw new RuntimeException('Chromium DevTools WebSocket handshake failed');
        }
        while (($line = fgets($this->socket)) !== false && trim($line) !== '') {
        }
    }

    private function readExact(int $length): string
    {
        $data = '';
        while (strlen($data) < $length) {
            $chunk = fread($this->socket, $length - strlen($data));
            if ($chunk === false || $chunk === '') {
                throw new RuntimeException('Chromium DevTools connection closed');
            }
            $data .= $chunk;
        }
        return $data;
    }

    private function sendFrame(string $payload): void
    {
        $length = strlen($payload);
        $frame = chr(0x81);
        if ($length < 126) {
            $frame .= chr(0x80 | $length);
        } elseif ($length <= 65535) {
            $frame .= chr(0x80 | 126) . pack('n', $length);
        } else {
            $frame .= chr(0x80 | 127) . pack('N2', 0, $length);
        }

        $mask = random_bytes(4);
        $frame .= $mask;
        for ($i = 0; $i < $length; $i++) {
            $frame .= $payload[$i] ^ $mask[$i % 4];
        }
        fwrite($this->socket, $frame);
    }

    private function readFrame(): ?string
    {
        $header = $this->readExact(2);
        $first = ord($header[0]);
        $second = ord($header[1]);
        $opcode = $first & 0x0f;
        $length = $second & 0x7f;

        if ($length === 126) {
            $length = unpack('n', $this->readExact(2))[1];
        } elseif ($length === 127) {
            $parts = unpack('Nhigh/Nlow', $this->readExact(8));
            $length = ($parts['high'] * 4294967296) + $parts['low'];
        }

        $masked = ($second & 0x80) !== 0;
        $mask = $masked ? $this->readExact(4) : '';
        $payload = $length > 0 ? $this->readExact((int) $length) : '';

        if ($masked) {
            for ($i = 0; $i < strlen($payload); $i++) {
                $payload[$i] = $payload[$i] ^ $mask[$i % 4];
            }
        }

        if ($opcode === 0x8) {
            return null;
        }
        if ($opcode === 0x9) {
            $this->sendControlFrame(0xA, $payload);
            return '';
        }
        return $payload;
    }

    private function sendControlFrame(int $opcode, string $payload): void
    {
        $length = strlen($payload);
        $frame = chr(0x80 | $opcode) . chr(0x80 | $length);
        $mask = random_bytes(4);
        $frame .= $mask;
        for ($i = 0; $i < $length; $i++) {
            $frame .= $payload[$i] ^ $mask[$i % 4];
        }
        fwrite($this->socket, $frame);
    }

    private function trackEvent(array $message): void
    {
        $method = $message['method'] ?? '';
        $params = $message['params'] ?? [];

        if ($method === 'Network.requestWillBeSent') {
            $this->inflightRequests[$params['requestId'] ?? ''] = true;
            $this->lastNetworkActivity = microtime(true);
        } elseif (in_array($method, [
            'Network.loadingFinished',
            'Network.loadingFailed',
        ], true)) {
            unset($this->inflightRequests[$params['requestId'] ?? '']);
            $this->lastNetworkActivity = microtime(true);
        }
    }

    public function command(string $method, array $params = []): array
    {
        $id = $this->nextId++;
        $this->sendFrame(json_encode([
            'id' => $id,
            'method' => $method,
            'params' => $params,
        ], JSON_UNESCAPED_SLASHES));

        while (true) {
            $payload = $this->readFrame();
            if ($payload === null) {
                throw new RuntimeException('Chromium DevTools connection closed');
            }
            if ($payload === '') {
                continue;
            }

            $message = json_decode($payload, true);
            if (!is_array($message)) {
                continue;
            }

            if (isset($message['method'])) {
                $this->trackEvent($message);
            }
            if (($message['id'] ?? null) === $id) {
                if (isset($message['error'])) {
                    throw new RuntimeException($message['error']['message'] ?? 'Chromium DevTools command failed');
                }
                return $message['result'] ?? [];
            }
        }
    }

    public function evaluate(string $expression)
    {
        $result = $this->command('Runtime.evaluate', [
            'expression' => $expression,
            'returnByValue' => true,
            'awaitPromise' => true,
        ]);

        if (isset($result['exceptionDetails'])) {
            $description = $result['exceptionDetails']['exception']['description']
                ?? $result['exceptionDetails']['text']
                ?? 'JavaScript evaluation failed';
            throw new RuntimeException($description);
        }

        return $result['result']['value'] ?? null;
    }

    public function navigate(string $url): void
    {
        $this->command('Page.navigate', ['url' => $url]);

        $deadline = microtime(true) + 30;
        while (microtime(true) < $deadline) {
            $readyState = $this->evaluate('document.readyState');
            if ($readyState === 'interactive' || $readyState === 'complete') {
                return;
            }
            usleep(100000);
        }
        throw new RuntimeException('Navigation timeout');
    }

    public function waitForTimeout(int $milliseconds): void
    {
        usleep($milliseconds * 1000);
    }

    public function waitForNetworkIdle(int $timeoutMilliseconds): void
    {
        $deadline = microtime(true) + ($timeoutMilliseconds / 1000);
        while (microtime(true) < $deadline) {
            $this->evaluate('document.readyState');
            $now = microtime(true);
            if (count($this->inflightRequests) === 0 && $now - $this->lastNetworkActivity >= 0.5) {
                return;
            }
            usleep(200000);
        }
    }

    public function clickCookieButton(string $selectorExpression): bool
    {
        return (bool) $this->evaluate(
            "(function(){const el=($selectorExpression);if(!el)return false;el.click();return true;})()"
        );
    }

    public function isVisible(string $selectorExpression): bool
    {
        return (bool) $this->evaluate(
            "(function(){const el=($selectorExpression);if(!el)return false;"
            . "const s=getComputedStyle(el),r=el.getBoundingClientRect();"
            . "return s.visibility!=='hidden'&&s.display!=='none'&&r.width>0&&r.height>0;})()"
        );
    }

    public function screenshot(string $path): void
    {
        $result = $this->command('Page.captureScreenshot', [
            'format' => 'png',
            'captureBeyondViewport' => false,
        ]);
        if (!empty($result['data'])) {
            file_put_contents($path, base64_decode($result['data']));
        }
    }

    public function close(): void
    {
        if (is_resource($this->socket)) {
            try {
                $this->command('Browser.close');
            } catch (Throwable $e) {
            }
            fclose($this->socket);
            $this->socket = null;
        }

        if (is_resource($this->process)) {
            $status = proc_get_status($this->process);
            if (!empty($status['running'])) {
                proc_terminate($this->process);
            }
            proc_close($this->process);
            $this->process = null;
        }

        if (isset($this->profileDirectory) && is_dir($this->profileDirectory)) {
            $this->removeDirectory($this->profileDirectory);
        }
    }

    private function removeDirectory(string $directory): void
    {
        $items = @scandir($directory);
        if (!is_array($items)) {
            return;
        }
        foreach ($items as $item) {
            if ($item === '.' || $item === '..') {
                continue;
            }
            $path = $directory . '/' . $item;
            if (is_dir($path) && !is_link($path)) {
                $this->removeDirectory($path);
            } else {
                @unlink($path);
            }
        }
        @rmdir($directory);
    }

    public function __destruct()
    {
        $this->close();
    }
}

function checkLiveStatus(string $username): bool
{
    $browser = null;

    try {
        $browser = new ChromeDevTools($username);
        $browser->navigate('https://www.tiktok.com/@' . $username);

        $browser->waitForTimeout(2000);

        $firstCookieButton = <<<'JS'
(function(){
    const buttons=[...document.querySelectorAll('button,[data-e2e="cookie-banner-accept"]')];
    return buttons.find(el=>{
        const text=(el.innerText||el.textContent||'').trim();
        return /verstanden/i.test(text)||el.matches('[data-e2e="cookie-banner-accept"]')||/accept/i.test(text);
    })||null;
})()
JS;
        if ($browser->clickCookieButton($firstCookieButton)) {
            $browser->waitForTimeout(1000);
        }

        $cookieTexts = [
            'Akzeptieren',
            'Alle akzeptieren',
            'Allow all',
            'Accept all',
        ];
        $clicked = false;
        foreach ($cookieTexts as $text) {
            $encodedText = json_encode($text, JSON_UNESCAPED_UNICODE);
            $expression = "(function(){const buttons=[...document.querySelectorAll('button')];"
                . "return buttons.find(el=>(el.innerText||el.textContent||'').toLowerCase()"
                . ".includes($encodedText.toLowerCase()))||null;})()";
            if ($browser->clickCookieButton($expression)) {
                $browser->waitForTimeout(500);
                $clicked = true;
                break;
            }
        }

        if (!$clicked) {
            $otherCookieButton = <<<'JS'
(function(){
    const selectors=['button.TUXButton','[data-testid="cookie-policy-banner-accept"]'];
    for(const selector of selectors){
        const elements=[...document.querySelectorAll(selector)];
        const el=elements.find(item=>{
            const text=(item.innerText||item.textContent||'').trim();
            return selector.includes('data-testid')||/accept/i.test(text);
        });
        if(el)return el;
    }
    return null;
})()
JS;
            if ($browser->clickCookieButton($otherCookieButton)) {
                $browser->waitForTimeout(500);
            }
        }

        $browser->waitForTimeout(3000);
        try {
            $browser->waitForNetworkIdle(5000);
        } catch (Throwable $e) {
            // Ignorieren – die Seite sollte trotzdem ausreichend geladen sein.
        }
        $browser->waitForTimeout(2000);

        if (getenv('DEBUG') === '1') {
            $browser->screenshot('/tmp/tiktok-' . $username . '.png');
        }

        $profileScope = '[data-e2e="creator-page-header"], [data-e2e="profile-avatar"]';

        $liveIconVisible = $browser->isVisible(
            "document.querySelector('$profileScope')?.querySelector('[data-e2e=\"live-icon\"]')"
        );

        $liveBadgeVisible = (bool) $browser->evaluate(
            "(function(){const roots=[...document.querySelectorAll(" . json_encode($profileScope) . ")];"
            . "return roots.some(root=>[...root.querySelectorAll('*')].some(el=>"
            . "(el.innerText||el.textContent||'').trim().toLowerCase()==='live'"
            . "&&getComputedStyle(el).visibility!=='hidden'&&getComputedStyle(el).display!=='none'"
            . "&&el.getBoundingClientRect().width>0&&el.getBoundingClientRect().height>0));})()"
        );

        $profileSelectors = [
            'img[data-e2e="avatar"]',
            'div[data-e2e="profile-avatar"] img',
            '[data-e2e="creator-page-header"] img[alt*="profile"]',
        ];

        $hasLiveBorder = false;
        foreach ($profileSelectors as $selector) {
            $encodedSelector = json_encode($selector);
            $styles = $browser->evaluate(
                "(function(){const el=document.querySelector($encodedSelector);if(!el)return null;"
                . "const c=getComputedStyle(el),p=el.parentElement?getComputedStyle(el.parentElement):null;"
                . "return {borderColor:c.borderColor,borderStyle:c.borderStyle,borderWidth:c.borderWidth,"
                . "outlineColor:c.outlineColor,boxShadow:c.boxShadow,"
                . "parentBorderColor:p?p.borderColor:null,parentBorderStyle:p?p.borderStyle:null,"
                . "parentBorderWidth:p?p.borderWidth:null};})()"
            );

            if (!is_array($styles)) {
                continue;
            }

            foreach ([
                $styles['borderColor'] ?? null,
                $styles['outlineColor'] ?? null,
                $styles['parentBorderColor'] ?? null,
            ] as $color) {
                if ($color !== null && (
                    strpos($color, '255') !== false
                    || strpos($color, 'red') !== false
                    || strpos($color, 'rgb(254') !== false
                    || strpos($color, 'fe2c55') !== false
                    || strpos($color, '#fe2c') !== false
                )) {
                    $hasLiveBorder = true;
                    break;
                }
            }

            $boxShadow = $styles['boxShadow'] ?? '';
            if (strpos($boxShadow, '255') !== false || strpos($boxShadow, '254') !== false) {
                $hasLiveBorder = true;
            }

            if ($hasLiveBorder) {
                break;
            }
        }

        $liveLinkSelector = json_encode('a[href*="/@' . $username . '/live"]');
        $hasLiveLink = (bool) $browser->evaluate(
            "document.querySelector($liveLinkSelector)!==null"
        );

        $liveIndicatorVisible = $browser->isVisible(
            "document.querySelector(" . json_encode($profileScope) . ")"
            . "?.querySelector('[class*=\"live-indicator\"], div[class*=\"LiveBadge\"]')"
        );

        $isLive = $liveIconVisible
            || $liveBadgeVisible
            || $hasLiveBorder
            || $hasLiveLink
            || $liveIndicatorVisible;

        writeJson([
            'username' => $username,
            'isLive' => $isLive,
            'timestamp' => isoTimestamp(),
            'indicators' => [
                'liveIcon' => $liveIconVisible,
                'liveBadge' => $liveBadgeVisible,
                'liveBorder' => $hasLiveBorder,
                'liveLink' => $hasLiveLink,
                'liveIndicator' => $liveIndicatorVisible,
            ],
        ], true);

        $browser->close();
        return $isLive;
    } catch (Throwable $error) {
        if ($browser !== null) {
            $browser->close();
        }

        writeJson([
            'error' => true,
            'message' => $error->getMessage(),
            'stack' => $error->getTraceAsString(),
            'timestamp' => isoTimestamp(),
        ]);
        exit(1);
    }
}

$rawUsername = $argv[1] ?? null;
if (!$rawUsername) {
    fwrite(STDERR, "Usage: php tiktok-check-profile.php <username>\n");
    exit(1);
}

$username = ltrim($rawUsername, '@');
if ($username === '') {
    fwrite(STDERR, "Username must not be empty\n");
    exit(1);
}

rejectBusyNode();

$isLive = checkLiveStatus($username);
exit($isLive ? 0 : 1);
