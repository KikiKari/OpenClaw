#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "e5a4fe0591f3b9c44d15a83c36acf5c8d26a52de7af1337b8fd9791258841e6c", "source_sha256": "afcca7f7afbab867d6ceddf97e3e8f214a011fb1ac32b04a8bb69257a4fb84d4", "target_language": "javascript"}
// test_procmontap.py — portiert nach javascript
// Quelle: python, Manager: test_procmontap.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const { assert } = require('assert');
const { UsageError } = require('twisted/python/usage');
const { Options } = require('twisted/runner/procmontap');
const { ProcessMonitor } = require('twisted/runner/procmon');
const { TestCase } = require('twisted/trial/unittest');

class ProcessMonitorTapTests extends TestCase {
    /**
     * Tests for L{twisted.runner.procmontap}'s option parsing and makeService
     * method.
     */

    /**
     * The command line arguments must be provided.
     */
    test_commandLineRequired() {
        const opt = new Options();
        assert.throws(() => opt.parseOptions([]), UsageError);
    }

    /**
     * The threshold option is recognised as a parameter and coerced to
     * float.
     */
    test_threshold() {
        const opt = new Options();
        opt.parseOptions(['--threshold', '7.5', 'foo']);
        assert.strictEqual(opt['threshold'], 7.5);
    }

    /**
     * The killtime option is recognised as a parameter and coerced to
     * float.
     */
    test_killTime() {
        const opt = new Options();
        opt.parseOptions(['--killtime', '7.5', 'foo']);
        assert.strictEqual(opt['killtime'], 7.5);
    }

    /**
     * The minrestartdelay option is recognised as a parameter and coerced to
     * float.
     */
    test_minRestartDelay() {
        const opt = new Options();
        opt.parseOptions(['--minrestartdelay', '7.5', 'foo']);
        assert.strictEqual(opt['minrestartdelay'], 7.5);
    }

    /**
     * The maxrestartdelay option is recognised as a parameter and coerced to
     * float.
     */
    test_maxRestartDelay() {
        const opt = new Options();
        opt.parseOptions(['--maxrestartdelay', '7.5', 'foo']);
        assert.strictEqual(opt['maxrestartdelay'], 7.5);
    }

    /**
     * The parameters all have default values
     */
    test_parameterDefaults() {
        const opt = new Options();
        opt.parseOptions(['foo']);
        assert.strictEqual(opt['threshold'], 1);
        assert.strictEqual(opt['killtime'], 5);
        assert.strictEqual(opt['minrestartdelay'], 1);
        assert.strictEqual(opt['maxrestartdelay'], 3600);
    }

    /**
     * The command line gets added as a process to the ProcessMontor.
     */
    test_makeService() {
        const opt = new Options();
        opt.parseOptions(['ping', '-c', '3', '8.8.8.8']);
        const s = Options.makeService(opt);
        assert.ok(s instanceof ProcessMonitor);
        assert.ok(s.processes.includes('ping -c 3 8.8.8.8'));
    }
}

module.exports = { ProcessMonitorTapTests };
