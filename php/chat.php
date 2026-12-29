<?php
// abstraction-provenance: {"artifact_sha256": "6267b9926e30ca5502dfd90cde26b720e813a83481c1838ee9b79d0155ef807a", "source_sha256": "f1fb75db28e47070c42c0b401c9bdae5ac468bcd98550232038e409983691fad", "target_language": "php"}
// chat.css — portiert nach php
// Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/chat.css
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
$ziel = $argv[1] ?? null;

if ($ziel === null) {
    fwrite(STDERR, "Verwendung: php chat.php <Zieldatei>\n");
    exit(1);
}

$importe = [
    '@import "./chat/layout.css";',
    '@import "./chat/text.css";',
    '@import "./chat/grouped.css";',
    '@import "./chat/tool-cards.css";',
    '@import "./chat/sidebar.css";',
];

$dokument = implode("\n", $importe) . "\n";

if (file_put_contents($ziel, $dokument) === false) {
    fwrite(STDERR, "Die Datei konnte nicht geschrieben werden: {$ziel}\n");
    exit(1);
}
