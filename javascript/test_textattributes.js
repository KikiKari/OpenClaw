#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "cd3d0f0192eba754454fb5e9578cdf859b6c87b6fc5561ee6c0d240d228fd87c", "source_sha256": "f157cfe5aae8ba18549dd9f7d138ca6d0b488dffdfa512eefa5cd0fe1f1ae9d4", "target_language": "javascript"}
// test_textattributes.py — portiert nach javascript
// Quelle: python, Manager: test_textattributes.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const assert = require('assert');

class DefaultFormattingState {
    constructor() {}
}

function main() {
    const state1 = new DefaultFormattingState();
    const state2 = new DefaultFormattingState();
    const string = "hello";

    // Test equality between two instances
    assert.strictEqual(state1, state2);

    // Test inequality with a non-instance
    assert.notStrictEqual(state1, string);

    console.log('All tests passed.');
}

main();
