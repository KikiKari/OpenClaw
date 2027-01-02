// abstraction-provenance: {"artifact_sha256": "7f52f82bf6ad2f0aa14f96b9c1a7302f048c129ace68e089c8e8397483b298e6", "source_sha256": "c73ac0487ed1e4035190f24ea2de651a70133aadca2aec97cc8e36adc9f09aab", "target_language": "javascript"}
// __init__.py — portiert nach javascript
// Quelle: python, Manager: __init__.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

module.exports = (() => {
  "use strict";

  const __all__ = [
    "inject_into_urllib3",
    "extract_from_urllib3",
  ];

  let orig_HTTPSConnection = null;

  function inject_into_urllib3() {
    // First check if h2 version is valid
    const h2Version = require("h2/package.json").version;
    if (!h2Version.startsWith("4.")) {
      throw new Error(
        `urllib3 v2 supports h2 version 4.x.x, currently ` +
          `the 'h2' module is compiled with ${JSON.stringify(h2Version)}. ` +
          "See: https://github.com/urllib3/urllib3/issues/3290"
      );
    }

    // Import here to avoid circular dependencies.
    const urllib3Connection = require("../connection");
    const urllib3Util = require("../util");
    const { HTTPSConnectionPool } = require("../connectionpool");
    const urllib3UtilSSL = require("../util/ssl_");
    const { HTTP2Connection } = require("./connection");

    globalThis.orig_HTTPSConnection = urllib3Connection.HTTPSConnection;

    HTTPSConnectionPool.ConnectionCls = HTTP2Connection;
    urllib3Connection.HTTPSConnection = HTTP2Connection;

    // TODO: Offer 'http/1.1' as well, but for testing purposes this is handy.
    urllib3Util.ALPN_PROTOCOLS = ["h2"];
    urllib3UtilSSL.ALPN_PROTOCOLS = ["h2"];
  }

  function extract_from_urllib3() {
    const urllib3Connection = require("../connection");
    const urllib3Util = require("../util");
    const { HTTPSConnectionPool } = require("../connectionpool");
    const urllib3UtilSSL = require("../util/ssl_");

    HTTPSConnectionPool.ConnectionCls = orig_HTTPSConnection;
    urllib3Connection.HTTPSConnection = orig_HTTPSConnection;

    urllib3Util.ALPN_PROTOCOLS = ["http/1.1"];
    urllib3UtilSSL.ALPN_PROTOCOLS = ["http/1.1"];
  }

  module.exports.inject_into_urllib3 = inject_into_urllib3;
  module.exports.extract_from_urllib3 = extract_from_urllib3;
})();
