#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "f9b158ac03fbf247ecdd476b37d7b363eee45f659cc4ddaf90a7cfea5162048b", "source_sha256": "95f62a3e3f38308dd9be80e09ec85e4a14455ab95457febb8f915c0f54685141", "target_language": "javascript"}
// test_model_usage.py — portiert nach javascript
// Quelle: python, Manager: test_model_usage.py
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

// Tests for model usage helpers.

const { filterByDays, positiveInt } = require('./model_usage');
const assert = require('assert');

function runTests() {
    // Test positive_int accepts valid numbers
    assert.strictEqual(positiveInt("1"), 1);
    assert.strictEqual(positiveInt("7"), 7);

    // Test positive_int rejects zero and negative
    try {
        positiveInt("0");
        throw new Error('Should have thrown');
    } catch (e) {
        if (!(e instanceof TypeError)) {
            throw e;
        }
    }

    try {
        positiveInt("-3");
        throw new Error('Should have thrown');
    } catch (e) {
        if (!(e instanceof TypeError)) {
            throw e;
        }
    }

    // Test filter_by_days keeps recent entries
    const today = new Date();
    const entries = [
        { date: (new Date(today.getTime() - 5 * 24 * 60 * 60 * 1000)).toISOString().split('T')[0], modelBreakdowns: [] },
        { date: (new Date(today.getTime() - 1 * 24 * 60 * 60 * 1000)).toISOString().split('T')[0], modelBreakdowns: [] },
        { date: today.toISOString().split('T')[0], modelBreakdowns: [] },
    ];

    const filtered = filterByDays(entries, 2);

    assert.strictEqual(filtered.length, 2);
    assert.strictEqual(filtered[0].date, (new Date(today.getTime() - 1 * 24 * 60 * 60 * 1000)).toISOString().split('T')[0]);
    assert.strictEqual(filtered[1].date, today.toISOString().split('T')[0]);
}

// Run tests if executed directly
if (require.main === module) {
    runTests();
    process.exit(0);
}

module.exports = { filterByDays, positiveInt };
