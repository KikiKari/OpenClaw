// abstraction-provenance: {"artifact_sha256": "9cd619d95fbbd57efd812cdc2abc7dc2d55336914d5383bd3dc7960e610e6eba", "source_sha256": "46776f0cdb6e63b1f60fd79c9e7cdc3c1319f2665ce368265c3fc8c100175c01", "target_language": "javascript"}
// py313.py — portiert nach javascript
// Quelle: python, Manager: py313.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';
Object.defineProperty(exports, '__esModule', { value: true });
const sys = require('node:sys');

function identity(x) {
    return x;
}

function apply(transform) {
    function composeTwo(f1, f2) {
        return function (...args) {
            return f1(f2(...args));
        };
    }
    function compose(...funcs) {
        const reduce = (acc, fn) => (acc === null || acc === undefined ? fn : fn(acc));
        return funcs.reduce(reduce, null);
    }
    function replace(pattern) {
        return pattern.slice(0, -2) + pattern.slice(-2).replace('\\z', '\\Z');
    }
    return function wrap(func) {
        return compose(transform, func)(func);
    }
}

const legacyEndMarker = sys.versionInfo[0] < 3.14 ? apply(replace) : identity;
exports.legacyEndMarker = legacyEndMarker;
exports.identity = identity;
exports.apply = apply;
exports.compose = compose;
exports.replace = replace;
