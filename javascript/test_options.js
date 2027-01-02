// abstraction-provenance: {"artifact_sha256": "27ee54cd18b5241ae4075a8e72e48c17f2c23a1decf0604b5d5ee551297b8b7e", "source_sha256": "d691052cf038f08888fa1fa821f790c1fef5818942688e5e7cac0ed4b1ee5df9", "target_language": "javascript"}
// test_options.py — portiert nach javascript
// Quelle: python, Manager: test_options.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';
const assert = require('node:assert');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { WorkerOptions } = require('./_dist/options');

class WorkerOptionsTests {
  constructor() {
    this.options = new WorkerOptions();
  }

  setUp() {
    this.options = new WorkerOptions();
  }

  tearDown() {}

  testStandardOptions() {
    const recursionLimit = process.getrecursionlimit();
    const gcEnabled = process.getgcenabled();
    try {
      this.options.parseOptions(['--recursionlimit', '2000', '--disablegc']);
      assert.strictEqual(process.getrecursionlimit(), 2000);
      assert.strictEqual(process.getgcenabled(), false);
    } finally {
      process.setrecursionlimit(recursionLimit);
      if (gcEnabled) {
        process.enablegc();
      }
    }
  }

  testCoverage() {
    assert.strictEqual(
      path.resolve(process.cwd(), 'coverage'),
      this.options.coverdir().path,
    );
  }
}

const tests = new WorkerOptionsTests();
tests.setUp();
tests.testStandardOptions();
tests.testCoverage();
tests.tearDown();
