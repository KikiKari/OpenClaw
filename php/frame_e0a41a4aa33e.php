<?php
// abstraction-provenance: {"artifact_sha256": "c85717b4db795ffdb0d4f38a9ab5f08afa77bac0a6107f39c07b791b54bccb92", "source_sha256": "b339455e9e618c836ccf2e3732e4fec9897f079730d8814eadb716e2459df453", "target_language": "php"}
// frame.sh — portiert nach php
// Quelle: shell, OpenClaw@gateway1:skills/video-frames/scripts/frame.sh
// auch in: OpenClaw@gateway2:skills/video-frames/scripts/frame.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
function usage() {
    fwrite(STDERR, <<<EOF
Usage:
  frame.php <video-file> [--time HH:MM:SS] [--index N] --out /path/to/frame.jpg

Examples:
  frame.php video.mp4 --out /tmp/frame.jpg
  frame.php video.mp4 --time 00:00:10 --out /tmp/frame-10s.jpg
  frame.php video.mp4 --index 0 --out /tmp/frame0.png

EOF
    );
    exit(2);
}

if ($argc < 2 || $argv[1] === '-h' || $argv[1] === '--help') {
    usage();
}

$in = $argv[1];
array_shift($argv);

$time = '';
$index = '';
$out = '';

$i = 1;
while ($i < count($argv)) {
    switch ($argv[$i]) {
        case '--time':
            $time = $argv[$i + 1] ?? '';
            $i += 2;
            break;
        case '--index':
            $index = $argv[$i + 1] ?? '';
            $i += 2;
            break;
        case '--out':
            $out = $argv[$i + 1] ?? '';
            $i += 2;
            break;
        default:
            fwrite(STDERR, "Unknown arg: {$argv[$i]}\n");
            usage();
    }
}

if (!file_exists($in)) {
    fwrite(STDERR, "File not found: $in\n");
    exit(1);
}

if ($out === '') {
    fwrite(STDERR, "Missing --out\n");
    usage();
}

$dir = dirname($out);
if (!is_dir($dir)) {
    mkdir($dir, 0777, true);
}

if ($index !== '') {
    $cmd = "ffmpeg -hide_banner -loglevel error -y -i " . escapeshellarg($in) . 
           " -vf \"select=eq(n\\,$index)\" -vframes 1 " . escapeshellarg($out);
} elseif ($time !== '') {
    $cmd = "ffmpeg -hide_banner -loglevel error -y -ss " . escapeshellarg($time) . 
           " -i " . escapeshellarg($in) . " -frames:v 1 " . escapeshellarg($out);
} else {
    $cmd = "ffmpeg -hide_banner -loglevel error -y -i " . escapeshellarg($in) . 
           " -vf \"select=eq(n\\,0)\" -vframes 1 " . escapeshellarg($out);
}

exec($cmd, $output, $return_var);
if ($return_var !== 0) {
    exit($return_var);
}

echo "$out\n";
