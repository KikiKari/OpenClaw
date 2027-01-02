// abstraction-provenance: {"artifact_sha256": "bce8db419f3a2937e2f950aeae0764ed20bdb21dcb37771aec33c77176279253", "source_sha256": "4f5b4d2e66e41429de5d0eaa7a9066b155435f23fd8b9d34215cd3253781311e", "target_language": "javascript"}
// http.py — portiert nach javascript
// Quelle: python, Manager: http.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const warnings = require("node:util").isatty ? null : null;

// eslint-disable-next-line no-unused-vars
const { readFileSync } = require("node:fs");

const { Headers, MultipleValuesError } = require("./datastructures");

const { readRequest, readResponse } = require("./legacy/http");

// Suppress redundant DeprecationWarning raised by websockets.legacy.
const originalWarn = process.emitWarning;
process.emitWarning = function (message, options, attribute) {
  if (
    options &&
    typeof options.category === "string" &&
    options.category === "DeprecationWarning"
  ) {
    return;
  }
  return originalWarn.apply(this, arguments);
};

warnings.warn(
  "Headers and MultipleValuesError were moved " +
    "from websockets.http to websockets.datastructures" +
    "and read_request and read_response were moved " +
    "from websockets.http to websockets.legacy.http",
  DeprecationWarning,
);

process.emitWarning = originalWarn;
