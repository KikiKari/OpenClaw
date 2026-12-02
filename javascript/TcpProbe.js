#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "2c1705d41bf8fe1dabf98c2678b62f53840ccd44d42a52de135680258117bd96", "source_sha256": "c2b5c6193e772e1d85d1d38851933adae8efc85d22a8077ad5708434a5d6ad51", "target_language": "javascript"}
// TcpProbe.fs — portiert nach javascript
// Quelle: fsharp, OpenClaw@main:examples/TcpProbe.fs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

// OpenClaw TCP port probe (JavaScript) — checks gateway nodes
async function probe(host, port, timeoutMs) {
    const { Socket } = require('net');
    return new Promise((resolve) => {
        const socket = new Socket();
        const timer = setTimeout(() => {
            socket.destroy();
            resolve(false);
        }, timeoutMs);

        socket.connect(port, host, () => {
            clearTimeout(timer);
            socket.destroy();
            resolve(true);
        });

        socket.on('error', () => {
            clearTimeout(timer);
            socket.destroy();
            resolve(false);
        });
    });
}

async function main() {
    const nodes = [["localhost", 8080], ["localhost", 8081]];
    for (const [host, port] of nodes) {
        const success = await probe(host, port, 3000);
        const status = success ? "OK  " : "FAIL";
        console.log(`${status} ${host}:${port}`);
    }
}

main();
