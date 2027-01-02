// abstraction-provenance: {"artifact_sha256": "16b8425f35178e7eca33f7e8be0a9b2d0af70ce4ae55aa33ecbe39e2f166fb2b", "source_sha256": "8f795b64ad633f28b00f7e13f08809cdd5846554fee04fb4bd82098bd52378d0", "target_language": "javascript"}
// util.py — portiert nach javascript
// Quelle: python, Manager: util.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';
Object.defineProperty(exports, '__esModule', { value: true });

const util_1 = require('util');

function toBytes(x, encoding = null, errors = null) {
    if (Buffer.isBuffer(x)) {
        return x;
    }
    else if (!(typeof x === 'string')) {
        throw new TypeError(`not expecting type ${typeof x}`);
    }
    if (encoding || errors) {
        return x.encode(encoding || 'utf-8', errors || 'strict');
    }
    return x.encode();
}

function toStr(x, encoding = null, errors = null) {
    if (typeof x === 'string') {
        return x;
    }
    else if (!(typeof x === 'string')) {
        throw new TypeError(`not expecting type ${typeof x}`);
    }
    if (encoding || errors) {
        return x.decode(encoding || 'utf-8', errors || 'strict');
    }
    return x.decode();
}

function reraise(tp, value, tb = null) {
    try {
        if (value.__traceback !== tb) {
            throw value.with_traceback(tb);
        }
        throw value;
    }
    finally {
        value = null;
        tb = null;
    }
}

exports.toBytes = toBytes;
exports.toStr = toStr;
exports.reraise = reraise;
