#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "4e8482489acc6f865c8242b67e1e1f126851d168ac1f555f66933a56c32d5aa4", "source_sha256": "4194a48e0e2732aa79366232b4d7e1eabea97097d6b756a86140670cab72df34", "target_language": "javascript"}
// options.py — portiert nach javascript
// Quelle: python, Manager: options.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';

const path = require('path');

/**
 * Options handling specific to trial's workers.
 *
 * @since: 12.3
 */

class WorkerOptions {
    /**
     * Return a string representing the directory into which coverage
     * results should be written.
     *
     * In the original Python code, this returned a `FilePath` object wrapping
     * the string "coverage". Since Node.js does not have a direct equivalent
     * to Twisted's `FilePath` that is universally available without external
     * dependencies (like `path` module usage or specific libs), we return
     * the canonical path representation.
     */
    coverdir() {
        return 'coverage';
    }
}

module.exports = WorkerOptions;
