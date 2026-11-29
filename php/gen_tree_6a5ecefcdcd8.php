<?php
// abstraction-provenance: {"artifact_sha256": "594e3e6b7ef756ebab85b2d52eedb07f80713a46a196bde58617c59d1052392d", "source_sha256": "0a55a33f11db266892b50c887fd8d01783f387e3072c8c5b9ed86ca6788a8c52", "target_language": "php"}
// gen_tree.py — portiert nach php
// Quelle: python, OpenClaw@gateway2:scripts/gen_tree.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * Replicates `tree -a -L 6` output for /workspace into important/openclaw-tree.txt
 * (used because the `tree` binary is unavailable in this sandbox).
 */

$ROOT = "/workspace";
$OUT = "/workspace/important/openclaw-tree.txt";
$MAX_DEPTH = 6;

function collect($path, $prefix = "", $depth = 1) {
    global $MAX_DEPTH;
    $lines = array();
    
    try {
        $entries = scandir($path);
        if ($entries === false) {
            return $lines;
        }
        
        // Filter out . and ..
        $entries = array_filter($entries, function($item) {
            return $item !== '.' && $item !== '..';
        });
        
        // Sort the entries
        sort($entries);
        
    } catch (Exception $e) {
        return $lines;
    }
    
    $total = count($entries);
    $index = 0;
    
    foreach ($entries as $name) {
        $is_last = ($index === $total - 1);
        $connector = $is_last ? "└── " : "├── ";
        $lines[] = $prefix . $connector . $name;
        
        $full = $path . DIRECTORY_SEPARATOR . $name;
        
        if ($depth < $MAX_DEPTH && is_dir($full) && !is_link($full)) {
            $next_prefix = $prefix . ($is_last ? "    " : "│   ");
            $sub_lines = collect($full, $next_prefix, $depth + 1);
            $lines = array_merge($lines, $sub_lines);
        }
        
        $index++;
    }
    
    return $lines;
}

$body = collect($ROOT);

$date = new DateTime();
$header = "# OpenClaw Workspace Tree\n" .
          "# Generiert: " . $date->format('c') . "\n" .
          "# Befehl: tree -a -L 6 " . $ROOT . " (emuliert via gen_tree.php)\n" .
          "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";

$content = $header . ".\n" . implode("\n", $body) . "\n";

file_put_contents($OUT, $content);

echo "written " . $OUT . ": " . (count($body) + 1) . " lines, " . strlen($content) . " bytes\n";
?>
