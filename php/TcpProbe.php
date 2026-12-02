<?php
// abstraction-provenance: {"artifact_sha256": "c2cd218cc1dd2626be0199f18180b7265db2c25bae45a15030a6174d8045d108", "source_sha256": "c2b5c6193e772e1d85d1d38851933adae8efc85d22a8077ad5708434a5d6ad51", "target_language": "php"}
// TcpProbe.fs — portiert nach php
// Quelle: fsharp, OpenClaw@main:examples/TcpProbe.fs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
// OpenClaw TCP port probe (PHP) — checks gateway nodes
function probe($host, $port, $timeoutMs) {
    // Convert timeout from milliseconds to seconds for stream_socket_client
    $timeoutSeconds = $timeoutMs / 1000;
    
    // Create socket connection with timeout
    $socket = @stream_socket_client("tcp://$host:$port", $errno, $errstr, $timeoutSeconds);
    
    if ($socket === false) {
        return false;
    }
    
    // Close the socket
    fclose($socket);
    return true;
}

function main() {
    $nodes = [
        ["localhost", 8080],
        ["localhost", 8081]
    ];
    
    foreach ($nodes as [$host, $port]) {
        $status = probe($host, $port, 3000) ? "OK  " : "FAIL";
        echo "$status $host:$port\n";
    }
    
    return 0;
}

exit(main());

?>
