<?php
// abstraction-provenance: {"artifact_sha256": "deb64ddccddccf0c5de2945b1c989043dc3d0bf18ba5aa79c618112210553d1d", "source_sha256": "994170e8e95ae7e8bd7564512b31b67821e81c5b77b3b9fd41bad3d0fc2ee46c", "target_language": "php"}
// ios-pull-gateway-log.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/dev/ios-pull-gateway-log.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
$deviceUdid = ($argv[1] ?? '') !== '' ? $argv[1] : '00008130-000630CE0146001C';
$bundleId = ($argv[2] ?? '') !== '' ? $argv[2] : 'ai.openclaw.ios.dev.mariano.test';
$dest = ($argv[3] ?? '') !== '' ? $argv[3] : '/tmp/openclaw-gateway.log';

$command = 'xcrun devicectl device copy from'
    . ' --device ' . escapeshellarg($deviceUdid)
    . ' --domain-type appDataContainer'
    . ' --domain-identifier ' . escapeshellarg($bundleId)
    . ' --source ' . escapeshellarg('Documents/openclaw-gateway.log')
    . ' --destination ' . escapeshellarg($dest)
    . ' >/dev/null';

exec($command, $ignored, $exitCode);
if ($exitCode !== 0) {
    exit($exitCode);
}

echo "Pulled to: $dest\n";

exit(tailLines($dest, 200));

function tailLines(string $path, int $count): int
{
    $handle = @fopen($path, 'rb');
    if ($handle === false) {
        fwrite(STDERR, "tail: cannot open '$path' for reading\n");
        return 1;
    }

    $lines = [];
    while (($line = fgets($handle)) !== false) {
        $lines[] = $line;
        if (count($lines) > $count) {
            array_shift($lines);
        }
    }
    fclose($handle);

    foreach ($lines as $line) {
        echo $line;
    }

    return 0;
}
