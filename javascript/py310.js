// abstraction-provenance: {"artifact_sha256": "84780efa913623b247893c6f33017eda38fc9381ae0a8bad0d7e53f2cf3e7e57", "source_sha256": "4bb8ba37d993a049f76ac35bd882f28e7cef213397ac04c3fc9e1e9a3c816c35", "target_language": "javascript"}
// py310.py — portiert nach javascript
// Quelle: python, Manager: py310.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';
Object.defineProperty(exports, '__esModule', { value: true });
const io = require('node:io');
const sys = require('node:sys');
function _text_encoding(encoding, stacklevel = 2) {
    return encoding;
}
const text_encoding = sys.version_info > (3, 10)
    ? io.text_encoding
    : _text_encoding;
