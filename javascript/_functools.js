// abstraction-provenance: {"artifact_sha256": "6ac703b1c9b0cf2459b4befd0edc1c3aefd85e3af9a7b319eb7821dfb9217858", "source_sha256": "7fa2adf4bc59e1313e718d6525575748877799e9925e61fd21d80c6d4fbfc769", "target_language": "javascript"}
// _functools.py — portiert nach javascript
// Quelle: python, Manager: _functools.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';
const { namedTuple } = require('node:util');

/**
 * Wraps a method such that when it is called, the args and kwargs are
 * saved on the method.
 */
function saveMethodArgs(method) {
  const AttrName = namedTuple('argsAndKwargs', ['args', 'kwargs']);

  function wrapper(self, ...args) {
    const attrName = `_${method.name}`;
    const attr = AttrName({ args, kwargs: args });
    Object.defineProperty(self, attrName, {
      value: attr,
      enumerable: false,
      writable: true,
      configurable: true,
    });
    return method.apply(self, args);
  }

  return wrapper;
}

module.exports = { saveMethodArgs };
