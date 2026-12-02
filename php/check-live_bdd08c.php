<?php
// abstraction-provenance: {"artifact_sha256": "f1f201f87ca0ee7e7e8ec8be457512eb861dc61ab7c8cd42c0559b8208734d92", "source_sha256": "bdd08cb7cb317990edf3c4e23730ea74210ea701ec4672659edbcc854c321666", "target_language": "php"}
// check-live.js — portiert nach php
// Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-live.js
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py
// LEGACY-PROTOTYP: nur aus historischen Gründen behalten.
// Für operative Prüfungen tiktok-monitor/tiktok_dispatch.py verwenden.

class WebcastPushConnection
{
    private string $username;
    private string $userAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36';

    public function __construct(string $username)
    {
        $this->username = $username;
    }

    /**
     * Liefert den Live-Status des Nutzers.
     *
     * @return array{isLive: bool, roomId: ?string, viewerCount: int|string|null}
     */
    public function getRoomInfo(): array
    {
        $roomId = $this->fetchRoomId();

        if ($roomId === null) {
            return [
                'isLive' => false,
                'roomId' => null,
                'viewerCount' => null,
            ];
        }

        $data = $this->fetchRoomInfo($roomId);
        $isLive = isset($data['status']) && (int) $data['status'] === 2;
        $viewerCount = $data['stats']['total_user'] ?? $data['user_count'] ?? null;

        return [
            'isLive' => $isLive,
            'roomId' => $roomId,
            'viewerCount' => $viewerCount,
        ];
    }

    private function fetchRoomId(): ?string
    {
        $url = 'https://www.tiktok.com/api-live/user/room/?aid=1988&sourceType=54&uniqueId='
            . rawurlencode($this->username);

        $json = $this->requestJson($url);
        $roomId = $json['data']['user']['roomId'] ?? null;

        if ($roomId === null || $roomId === '' || $roomId === 0 || $roomId === '0') {
            return null;
        }

        return (string) $roomId;
    }

    private function fetchRoomInfo(string $roomId): array
    {
        $url = 'https://webcast.tiktok.com/webcast/room/info/?aid=1988&room_id='
            . rawurlencode($roomId);

        $json = $this->requestJson($url);

        return is_array($json['data'] ?? null) ? $json['data'] : [];
    }

    private function requestJson(string $url): array
    {
        $ch = curl_init($url);

        if ($ch === false) {
            throw new RuntimeException('cURL konnte nicht initialisiert werden.');
        }

        curl_setopt_array($ch, [
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_FOLLOWLOCATION => true,
            CURLOPT_TIMEOUT => 15,
            CURLOPT_CONNECTTIMEOUT => 10,
            CURLOPT_USERAGENT => $this->userAgent,
            CURLOPT_HTTPHEADER => [
                'Accept: application/json, text/plain, */*',
                'Accept-Language: de-DE,de;q=0.9,en;q=0.8',
                'Referer: https://www.tiktok.com/',
            ],
        ]);

        $body = curl_exec($ch);

        if ($body === false) {
            $message = curl_error($ch);
            throw new RuntimeException('HTTP-Anfrage fehlgeschlagen: ' . $message);
        }

        $status = (int) curl_getinfo($ch, CURLINFO_RESPONSE_CODE);

        if ($status >= 400) {
            throw new RuntimeException('HTTP-Anfrage fehlgeschlagen: Status ' . $status);
        }

        $json = json_decode($body, true);

        if (!is_array($json)) {
            throw new RuntimeException('Ungültige JSON-Antwort von TikTok.');
        }

        return $json;
    }
}

function checkLiveStatus(WebcastPushConnection $connection, string $username): void
{
    try {
        $state = $connection->getRoomInfo();

        if (!empty($state['isLive'])) {
            echo "✅ @{$username} IST LIVE!\n";
            echo "Stream ID: {$state['roomId']}\n";
            $viewerCount = $state['viewerCount'] ?? null;
            echo 'Zuschauer: ' . ($viewerCount ?: 'unbekannt') . "\n";
            echo 'Startzeit: ' . date('d.m.Y, H:i:s') . "\n";
        } else {
            echo "❌ @{$username} ist NICHT live.\n";
        }

        exit(0);
    } catch (Throwable $error) {
        fwrite(STDERR, 'Fehler beim Prüfen des Status: ' . $error->getMessage() . "\n");
        exit(1);
    }
}

$username = $argv[1] ?? 'example_creator';
$connection = new WebcastPushConnection($username);

checkLiveStatus($connection, $username);
