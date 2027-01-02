// abstraction-provenance: {"artifact_sha256": "126c9a0d4b9730e0041b75eaeec9752f0a5898edb7a75040bbb1c878834d17ab", "source_sha256": "e6dc87fdf4de63fd556488080b343c2596a5136b457fc36ed5248ef6dba04d1b", "target_language": "javascript"}
// recursive_error.py — portiert nach javascript
// Quelle: python, Manager: recursive_error.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';

const { Console } = require('console');

function foo(n) {
  return bar(n);
}

function bar(n) {
  return foo(n);
}

const console_ = new Console();

try {
  foo(1);
} catch (error) {
  console_.printException({ maxFrames: 20 });
}
