#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "1f86bc37d8c6fead379d844d4294e2e102103414c1a9f36790f75b677f89ed49", "source_sha256": "aa351d92cf853be4b8f7baa0ba33784d26926db9cbafbcf3fcc5e2484dc6162d", "target_language": "javascript"}
// process_twisted.py — portiert nach javascript
// Quelle: python, Manager: process_twisted.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

import { createInterface } from 'node:readline';
import { EventEmitter } from 'node:events';
import { Writable, Readable } from 'node:stream';

// Simulating Twisted's logging to stderr
const log = {
  startLogging: (stream) => {
    // In Node.js, we can attach listeners to process.stdout/stderr directly or use a custom stream.
    // For simplicity and matching the original behavior of printing to stderr:
    const originalStderrWrite = process.stderr.write;
    process.stderr.write = function(chunk, encoding, callback) {
      if (typeof chunk === 'string') {
        console.error(chunk);
      } else {
        console.error(chunk.toString());
      }
      if (callback) callback();
      return true; // Indicate success
    };
  }
};

log.startLogging(process.stderr);

// Define the IHalfCloseableProtocol interface equivalent
const IHalfCloseableProtocol = Symbol('IHalfCloseableProtocol');

class Echo extends EventEmitter {
  constructor() {
    super();
    this.transport = null;
    this._closed = false;
  }

  connectionMade() {
    console.log("connection made");
    // Create a mock transport that mimics Twisted's behavior for stdin/stdout
    this.transport = new EchoTransport(this);
  }

  dataReceived(data) {
    if (!this._closed) {
      this.transport.write(data);
    }
  }

  readConnectionLost() {
    console.log("readConnectionLost");
    // In a half-closeable protocol, reading side lost connection usually triggers write side to close
    this.transport.loseConnection();
  }

  writeConnectionLost() {
    console.log("writeConnectionLost");
  }

  connectionLost(reason) {
    console.log("connectionLost", reason);
    // Stop the reactor equivalent: exit the process
    process.exit(0);
  }
}

// Mock Transport class to handle stdin/stdout interaction
class EchoTransport extends Writable {
  constructor(protocol) {
    super({ objectMode: true });
    this.protocol = protocol;
    this._closed = false;
    // Bind write method to ensure 'this' context is correct if needed, though we override it
    this.write = this._write.bind(this);
  }

  _write(chunk, encoding, callback) {
    if (this._closed) {
      return callback(new Error('Transport closed'));
    }
    
    // Echo the data back to stdout
    process.stdout.write(chunk.toString(), () => {
      if (!this._closed) {
        callback();
      } else {
        // If closed, we might still want to signal completion or ignore
        if (callback) callback(new Error('Transport closed'));
      }
    });
  }

  write(data) {
    if (!this._closed) {
      this._write(data, 'utf8', () => {});
    }
  }

  loseConnection() {
    this._closed = true;
    // In Twisted, losing connection on read side triggers writeConnectionLost and then connectionLost
    // Here we simulate the sequence: read lost -> write lost -> connection lost
    if (this.protocol) {
      this.protocol.readConnectionLost();
      this.protocol.writeConnectionLost();
      this.protocol.connectionLost('Connection lost');
    }
  }
}

// Main execution logic
const protocol = new Echo();

// Simulate Twisted's stdio.StandardIO setup
// In Twisted, StandardIO sets up a reactor loop. Here we manually set up the event loop.
protocol.connectionMade();

// We need to listen for input from stdin and pass it to the protocol
// Since we are using Node streams directly, we can pipe or listen to 'data' events on process.stdin
process.stdin.setEncoding('utf8');
process.stdin.on('data', (chunk) => {
  protocol.dataReceived(chunk);
});

// Handle EOF from stdin
process.stdin.on('end', () => {
  // In Twisted, when stdin closes, it triggers readConnectionLost
  protocol.readConnectionLost();
});

// Handle errors on stdin
process.stdin.on('error', (err) => {
  console.error("Stdin error:", err.message);
  process.exit(1);
});

// Start the event loop
// In Node.js, the event loop runs automatically when we start listening to events.
// However, to ensure everything is set up before the first data arrives, 
// we rely on the fact that connectionMade is called immediately and listeners are attached.
// The original script uses reactor.run() which blocks until stop(). 
// In Node.js, process.exit(0) in connectionLost will terminate the process naturally.

// Note: The original Twisted code runs indefinitely until connection lost.
// Our setup mimics this by keeping the event loop alive until stdin closes or an error occurs.
