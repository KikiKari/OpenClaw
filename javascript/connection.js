// abstraction-provenance: {"artifact_sha256": "a05e9b0834abbbeeede04d812caafb6a19afb3ebaf65cd8b8b8f041487303ad1", "source_sha256": "38b88c56435ddb9ffceac07c43b0ab0b00685f2f6703438281d80b440f16511f", "target_language": "javascript"}
// connection.py — portiert nach javascript
// Quelle: python, Manager: connection.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

module.exports = (() => {
  "use strict";

  const {
    SEND_EOF,
    Protocol: Connection,
    Side,
    State,
  } = require("./protocol.js");

  const deprecated = () => {
    process.emitWarning(
      "websockets.connection was renamed to websockets.protocol " +
        "and Connection was renamed to Protocol",
      { code: "DeprecationWarning" },
    );
  };

  deprecated();

  return {
    SEND_EOF,
    Connection,
    Side,
    State,
  };
})();
