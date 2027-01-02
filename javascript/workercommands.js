// abstraction-provenance: {"artifact_sha256": "8fc97711e2c634f6b1e261b02503d9c0c0ad37c1d383ec2f908b964d81687095", "source_sha256": "f238138180a3d0d32cfcd3bc3bc40042013d3a713dd6d2283a320a71a07b1cd5", "target_language": "javascript"}
// workercommands.py — portiert nach javascript
// Quelle: python, Manager: workercommands.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';
Object.defineProperty(exports, '__esModule', { value: true });

/**
 * Commands for telling a worker to load tests or run tests.
 *
 * @since: 12.3
 */
class Run {
    constructor() {
        this._arguments = [
            { name: 'testCase', type: 'string' },
        ];
        this._response = [
            { name: 'success', type: 'boolean' },
        ];
    }
    get arguments() {
        return this._arguments;
    }
    get response() {
        return this._response;
    }
}

class Start {
    constructor() {
        this._arguments = [
            { name: 'directory', type: 'string' },
        ];
        this._response = [
            { name: 'success', type: 'boolean' },
        ];
    }
    get arguments() {
        return this._arguments;
    }
    get response() {
        return this._response;
    }
}

exports.Run = Run;
exports.Start = Start;
