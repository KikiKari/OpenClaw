#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "0a9356a719fadb391738ca9e72841d2ded0d2b2dd71fc2735d48c9415dded589", "source_sha256": "50f8c8ff0fff01fdee0fcf45fc9daca2d862fc9d17c0ef066ccf5d2e6b1bb5ac", "target_language": "javascript"}
// test_context.py — portiert nach javascript
// Quelle: python, Manager: test_context.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';
const assert = require('node:assert');
const context = require('./context.js');

class ContextTests {
    constructor() {
        this._cleanups = [];
    }

    testNotPresentIfNotSet() {
        assert.strictEqual(context.get('x'), null);
    }

    testSetByCall() {
        assert.strictEqual(context.call({ x: 'y' }, context.get, 'x'), 'y');
    }

    testUnsetAfterCall() {
        context.call({ x: 'y' }, () => undefined);
        assert.strictEqual(context.get('x'), null);
    }

    testSetDefault() {
        const key = {};
        this._cleanups.push(() => context.defaultContextDict.delete(key));
        context.setDefault(key, 'y');
        assert.strictEqual(context.get(key), 'y');
    }
}

const tests = new ContextTests();
for (const name of Object.keys(tests)) {
    if (name.startsWith('test_')) {
        tests[name]();
        console.log(`PASS: ${name}`);
    }
}
console.log('OK');
