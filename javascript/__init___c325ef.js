// abstraction-provenance: {"artifact_sha256": "f5e74da73ade7a0419c1ad41e5badefac242e8c5ccf73d2719cbe1f443c50c50", "source_sha256": "c325ef7bcae6a97eecd8aa91401c43e56978f23cd63e7e7ed6efd7a100442d57", "target_language": "javascript"}
// __init__.py — portiert nach javascript
// Quelle: python, Manager: __init__.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const { HTTPConnectionPool, HTTPSConnectionPool } = require('../connectionpool');
const { EmscriptenHTTPConnection, EmscriptenHTTPSConnection } = require('./connection');

function injectIntoUrllib3() {
    // override connection classes to use emscripten specific classes
    // n.b. mypy complains about the overriding of classes below
    // if it isn't ignored
    HTTPConnectionPool.ConnectionCls = EmscriptenHTTPConnection;
    HTTPSConnectionPool.ConnectionCls = EmscriptenHTTPSConnection;
    
    const urllib3 = require('urllib3');
    urllib3.connection.HTTPConnection = EmscriptenHTTPConnection;
    urllib3.connection.HTTPSConnection = EmscriptenHTTPSConnection;
    urllib3.connection.VerifiedHTTPSConnection = EmscriptenHTTPSConnection;
}

module.exports = { injectIntoUrllib3 };
