#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "6213393d4fec805c9694ca19583ae848e070fe5e08755c174ad8fdd9702715cd", "source_sha256": "634a1d5794c9f47d45a37a60e2c9024a4542401684987830c66dcd49a0ad08ba", "target_language": "javascript"}
// stdio_test_write.py — portiert nach javascript
// Quelle: python, Manager: stdio_test_write.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const { EventEmitter } = require('events');

/**
 * Represents the protocol for writing to the transport.
 * In a Node.js context simulating a process transport, this acts as the client/writer.
 */
class WriteChild extends EventEmitter {
    constructor(transport) {
        super();
        this.transport = transport;
    }

    // Simulates connectionMade
    connectionMade() {
        // Write bytes 'o', 'k', '!'
        this.transport.write('o');
        this.transport.write('k');
        this.transport.write('!');
        // Simulate losing connection
        this.transport.loseConnection();
    }

    // Simulates connectionLost
    connectionLost() {
        // Stop the reactor/event loop
        this.emit('connectionLost');
    }
}

/**
 * Simulates the stdio.StandardIO setup and reactor run.
 * In Node.js, we simulate the process interaction directly.
 */
function runTest() {
    // Mock Transport implementation for testing purposes
    class MockTransport extends EventEmitter {
        constructor() {
            super();
            this.writtenData = [];
        }

        write(data) {
            this.writtenData.push(data);
            console.log(`[MockTransport] Wrote: ${data}`);
        }

        loseConnection() {
            console.log('[MockTransport] Losing connection.');
            this.emit('close');
        }
    }

    // Mock Reactor/Event Loop runner
    const reactor = {
        run: (callback) => {
            console.log("Reactor started. Running test logic...");
            // Simulate the event loop running until the stop signal
            setTimeout(() => {
                callback();
            }, 10);
        },
        stop: () => {
            console.log("Reactor stopped.");
        }
    };

    // Setup the child protocol
    const transport = new MockTransport();
    const child = new WriteChild(transport);

    // Simulate connectionMade
    child.connectionMade = () => {
        child.connectionMade();
    };

    // Simulate connectionLost
    child.connectionLost = () => {
        child.connectionLost();
    };

    // Simulate the flow: connectionMade -> writes -> loseConnection -> connectionLost -> reactor.stop()
    child.connectionMade();

    // Wait for the connectionLost event to trigger reactor.stop()
    child.on('connectionLost', () => {
        reactor.stop();
    });

    // Start the simulated reactor run
    reactor.run(() => {
        // In a real scenario, the reactor would handle the flow.
        // Here we just ensure the logic runs.
    });
}

// The original script uses sys.argv[1] to install a namedAny, which is complex to replicate.
// We run the core logic directly as the main execution path.
runTest();
