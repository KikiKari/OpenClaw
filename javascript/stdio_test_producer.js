#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "bd7a49f6c6ad2e1843da8867e658c0d47625514c14ea1d19e989fce96bd92f18", "source_sha256": "2eb34dda5dafdb170172d971b7890270799fc09477e9892c0cb51e32739d27ee", "target_language": "javascript"}
// stdio_test_producer.py — portiert nach javascript
// Quelle: python, Manager: stdio_test_producer.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';

const readline = require('readline');
const util = require('util');

let paused = false;
let buffer = '';

class ProducerChild {
    constructor() {
        this.buffer = '';
    }

    onConnectionLost(reason) {
        console.log('*****OVER*****');
        process.exit(0);
    }

    onDataReceived(data) {
        this.buffer += data;

        if (paused) {
            console.error('dataReceived while transport paused!');
            process.exit(1);
        } else {
            process.stdout.write(data);

            if (this.buffer.endsWith('\n0\n')) {
                process.exit(0);
            } else {
                this.pause();
            }
        }
    }

    pause() {
        paused = true;
        // Simulate transport pause by not processing further data until unpause is called
        // In a real Node.js stream context, we might need to stop the flow or wait for input
        // Here we just set the flag and return. The actual "pause" mechanism in Twisted
        // controls the producer side. We'll simulate it by waiting briefly before resuming.
        setTimeout(() => {
            this.unpause();
        }, 10);
    }

    unpause() {
        paused = false;
    }
}

const rl = readline.createInterface({
    inputType: 'tty',
    outputType: 'tty'
});

rl.on('line', (data) => {
    const dataBuffer = Buffer.from(data);
    if (!paused) {
        process.stdout.write(dataBuffer);
        if (dataBuffer.toString().endsWith('\n0\n')) {
            process.exit(0);
        } else {
            new ProducerChild().pause();
        }
    }
});

rl.on('close', () => {
    // This handles the case where the connection is lost or closed
    const child = new ProducerChild();
    child.onConnectionLost({ reason: 'closed' });
});

// Start the producer loop if input is available
if (process.stdin.isTTY) {
    rl.resume();
} else {
    // If not a TTY, we might need to handle stdin differently depending on how it's fed
    // For this test case, usually data is piped in.
    process.stdin.on('data', (chunk) => {
        onDataReceived(chunk);
    });
}

// Handle the scenario where data comes via pipe directly
process.stdin.on('data', (chunk) => {
    const child = new ProducerChild();
    onDataReceived(chunk);
});
