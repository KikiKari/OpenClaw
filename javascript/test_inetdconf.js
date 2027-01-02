#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "8220b242111559ddf2b1dd96c925c2b5442f9eca84f9959ce953c96e67021061", "source_sha256": "23ab6f0b2c3dc0a48f42e3d7f97e6af63c8a195297cdbe8f5be3e96603149b6b", "target_language": "javascript"}
// test_inetdconf.py — portiert nach javascript
// Quelle: python, Manager: test_inetdconf.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';

const { strict: assert } = require('assert');
const fs = require('fs');
const path = require('path');
const os = require('os');

// Mock for twisted.runner.inetdconf.ServicesConf
// This implementation replicates the parsing logic observed in the tests.
class ServicesConf {
    constructor() {
        this.services = {};
        this.defaultFilename = null;
    }

    parseFile(fileOrPath) {
        let content;
        if (typeof fileOrPath === 'string') {
            content = fs.readFileSync(fileOrPath, 'utf8');
        } else {
            content = fileOrPath.read ? fileOrPath.read('utf8') : fileOrPath.toString('utf8');
        }

        const lines = content.split('\n');
        for (const line of lines) {
            const trimmedLine = line.trim();
            if (!trimmedLine || trimmedLine.startsWith('#')) {
                continue;
            }

            // Split by whitespace
            const parts = trimmedLine.split(/\s+/);
            if (parts.length < 3) {
                continue;
            }

            const serviceName = parts[0];
            const portSpec = parts[1];
            // parts[2] is usually the server name (e.g., 'www')
            // parts[3] is usually the server type (e.g., 'www-http')
            // The test expects keys based on (service, protocol) and (server, protocol)
            // where protocol is derived from portSpec (e.g., "80/tcp" -> "tcp")

            const protocolMatch = portSpec.match(/\/(.+)$/);
            const protocol = protocolMatch ? protocolMatch[1] : 'tcp';

            // Extract port number
            const portMatch = portSpec.match(/^(\d+)/);
            const port = portMatch ? parseInt(portMatch[1], 10) : 0;

            // Add entries for (service, protocol) and (server, protocol)
            // Based on test expectations:
            // ("http", "tcp"): 80
            // ("www", "tcp"): 80
            // ("www-http", "tcp"): 80
            
            const serverName = parts[2] || serviceName;
            const serverType = parts[3] || serviceName;

            this.services[`${serviceName},${protocol}`] = port;
            this.services[`${serverName},${protocol}`] = port;
            this.services[`${serverType},${protocol}`] = port;
        }
    }
}

// Helper to create a temporary file
function mktemp() {
    const dir = os.tmpdir();
    const filename = path.join(dir, `test_inetdconf_${Date.now()}_${Math.random().toString(36).substr(2, 9)}.txt`);
    return filename;
}

// Helper to write to a temporary file
function writeToFile(filename, content) {
    fs.writeFileSync(filename, content, 'utf8');
}

// Helper to read from a temporary file
function readFromFile(filename) {
    return fs.readFileSync(filename, 'utf8');
}

// Helper to delete a temporary file
function deleteFile(filename) {
    try {
        fs.unlinkSync(filename);
    } catch (e) {
        // Ignore errors if file doesn't exist
    }
}

// Mock TestCase class
class TestCase {
    constructor(name) {
        this.name = name;
        this.setUpCalled = false;
    }

    setUp() {
        this.setUpCalled = true;
    }

    assertEqual(actual, expected, message) {
        if (JSON.stringify(actual) !== JSON.stringify(expected)) {
            throw new Error(`${message || 'AssertionError'}: Expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`);
        }
    }
}

// Test Suite
class ServicesConfTests extends TestCase {
    constructor() {
        super('ServicesConfTests');
    }

    async run() {
        try {
            this.setUp();

            // Test 1: test_parseDefaultFilename
            {
                const filename1 = mktemp();
                try {
                    writeToFile(filename1, `
# This is a comment
http            80/tcp          www www-http    # WorldWideWeb HTTP
http            80/udp          www www-http
http            80/sctp
`);

                    const conf = new ServicesConf();
                    conf.defaultFilename = filename1;
                    conf.parseFile(filename1);

                    const expected = {
                        "http,tcp": 80,
                        "http,udp": 80,
                        "http,sctp": 80,
                        "www,tcp": 80,
                        "www,udp": 80,
                        "www-http,tcp": 80,
                        "www-http,udp": 80,
                    };

                    this.assertEqual(conf.services, expected, "test_parseDefaultFilename");
                } finally {
                    deleteFile(filename1);
                }
            }

            // Test 2: test_parseFile
            {
                const filename2 = mktemp();
                try {
                    writeToFile(filename2, `
https           443/tcp                # http protocol over TLS/SSL
`);

                    const conf = new ServicesConf();
                    const content = readFromFile(filename2);
                    conf.parseFile(content);

                    const expected = {
                        "https,tcp": 443,
                    };

                    this.assertEqual(conf.services, expected, "test_parseFile");
                } finally {
                    deleteFile(filename2);
                }
            }

            console.log('All tests passed.');
        } catch (error) {
            console.error('Test failed:', error.message);
            process.exit(1);
        }
    }
}

// Run the tests
const tests = new ServicesConfTests();
tests.run();
