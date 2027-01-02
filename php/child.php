<?php
// abstraction-provenance: {"artifact_sha256": "d561d1b435cbbf902bc9de7b42fdde7dad9dc5c051c1d2cc14683b9e602d9fb3", "source_sha256": "b8fa852757ea26959778992a4985b2fc0a35da72b550692b444ccd669260f014", "target_language": "php"}
// child.js — portiert nach php
// Quelle: javascript, Manager: child.js
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py
fwrite(STDOUT, "ready\n");

$keepAlive = null;
$shutdown = function () use (&$keepAlive) {
    if ($keepAlive !== null) {
        $keepAlive = null;
        pcntl_signal_dispatch();
    }
    exit(0);
};

pcntl_signal(SIGTERM, $shutdown);
pcntl_signal(SIGINT, $shutdown);

$keepAlive = pcntl_alarm(1000);

register_shutdown_function($shutdown);
pcntl_signal_dispatch();

exit(0);
?>
