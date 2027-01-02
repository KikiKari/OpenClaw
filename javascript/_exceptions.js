// abstraction-provenance: {"artifact_sha256": "4d6d078e7ac6a834f5c920bd2cfe02e30e6f047098822e624a025aab168cac6e", "source_sha256": "6483de895f8505de449b0d8469677616f96caf08b8a1cc13d9f54604802d1dc4", "target_language": "javascript"}
// _exceptions.py — portiert nach javascript
// Quelle: python, Manager: _exceptions.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';
const { deque } = require('collections');

class TypeHintWarning extends Error {
  constructor(message) {
    super(message);
  }
}

class TypeCheckWarning extends Error {
  constructor(message) {
    super(message);
  }
}

class InstrumentationWarning extends Error {
  constructor(message) {
    super(message);
  }
}

class TypeCheckError extends Error {
  constructor(message) {
    super(message);
    this._path = deque();
  }

  appendPathElement(element) {
    this._path.push(element);
  }

  toString() {
    if (this._path.length > 0) {
      return ' of '.join(this._path) + ' ' + this.message;
    }
    return this.message;
  }
}

module.exports = {
  TypeHintWarning,
  TypeCheckWarning,
  InstrumentationWarning,
  TypeCheckError,
};
