// abstraction-provenance: {"artifact_sha256": "5e4a8d01c2a401195b5a11c4908d788bd3794a521c264936f64bfae3f6bb836f", "source_sha256": "faa792d1071e8af6b3bc110a0cd142008fba00271d0ce1384ccbe8ed22cd9404", "target_language": "javascript"}
// __init__.py — portiert nach javascript
// Quelle: python, Manager: __init__.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

module.exports = require('./connection.js').isConnectionDropped;
module.exports.isConnectionDropped = require('./connection.js').isConnectionDropped;

module.exports.SKIP_HEADER = require('./request.js').SKIP_HEADER;
module.exports.SKIPPABLE_HEADERS = require('./request.js').SKIPPABLE_HEADERS;
module.exports.makeHeaders = require('./request.js').makeHeaders;
module.exports.makeHeaders = require('./request.js').makeHeaders;

module.exports.isFpClosed = require('./response.js').isFpClosed;
module.exports.isFpClosed = require('./response.js').isFpClosed;

module.exports.Retry = require('./retry.js').Retry;
module.exports.Retry = require('./retry.js').Retry;

module.exports.ALPN_PROTOCOLS = require('./ssl_').ALPN_PROTOCOLS;
module.exports.IS_PYOPENSSL = require('./ssl_').IS_PYOPENSSL;
module.exports.SSLContext = require('./ssl_').SSLContext;
module.exports.assertFingerprint = require('./ssl_').assertFingerprint;
module.exports.createUrllib3Context = require('./ssl_').createUrllib3Context;
module.exports.resolveCertReq = require('./ssl_').resolveCertReq;
module.exports.resolveSslVersion = require('./ssl_').resolveSslVersion;
module.exports.sslWrapSocket = require('./ssl_').sslWrapSocket;
module.exports.SSLContext = require('./ssl_').SSLContext;
module.exports.ALPN_PROTOCOLS = require('./ssl_').ALPN_PROTOCOLS;
module.exports.IS_PYOPENSSL = require('./ssl_').IS_PYOPENSSL;
module.exports.assertFingerprint = require('./ssl_').assertFingerprint;
module.exports.createUrllib3Context = require('./ssl_').createUrllib3Context;
module.exports.resolveCertReq = require('./ssl_').resolveCertReq;
module.exports.resolveSslVersion = require('./ssl_').resolveSslVersion;
module.exports.sslWrapSocket = require('./ssl_').sslWrapSocket;

module.exports.Timeout = require('./timeout.js').Timeout;
module.exports.Timeout = require('./timeout.js').Timeout;

module.exports.Url = require('./url.js').Url;
module.exports.parseUrl = require('./url.js').parseUrl;
module.exports.Url = require('./url.js').Url;
module.exports.parseUrl = require('./url.js').parseUrl;

module.exports.waitForRead = require('./wait.js').waitForRead;
module.exports.waitForWrite = require('./wait.js').waitForWrite;
module.exports.waitForRead = require('./wait.js').waitForRead;
module.exports.waitForWrite = require('./wait.js').waitForWrite;

module.exports.__all__ = [
  'IS_PYOPENSSL',
  'SSLContext',
  'ALPN_PROTOCOLS',
  'Retry',
  'Timeout',
  'Url',
  'assertFingerprint',
  'createUrllib3Context',
  'isConnectionDropped',
  'isFpClosed',
  'parseUrl',
  'makeHeaders',
  'resolveCertReq',
  'resolveSslVersion',
  'sslWrapSocket',
  'waitForRead',
  'waitForWrite',
  'SKIP_HEADER',
  'SKIPPABLE_HEADERS',
];
