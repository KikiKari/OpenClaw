// abstraction-provenance: {"artifact_sha256": "cac824135bfbedaee9ac509e8aa236f3e16ecc2a1520eddd2a9ca43660e08b9a", "source_sha256": "3177089a8ffd6d3b04f3ca48bcc29a682c424b2ffbfb6e2ad0ef938abb5ab6e0", "target_language": "javascript"}
// moduletest.py — portiert nach javascript
// Quelle: python, Manager: moduletest.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';
Object.defineProperty(exports, '__esModule', { value: true });
const fs = require('fs');
const path = require('path');

// Fodder for test_script, which parses files for emacs local variable
// declarations.  This one is supposed to have:
//    test-case-name: twisted.trial.test.test_log.
// in the first line
// The class declaration is irrelevant
class Foo {}

if (typeof require !== 'undefined' && require.main === module) {
  const file = path.join(__dirname, 'moduletest.py');
  const content = fs.readFileSync(file, 'utf8');
  const firstLine = content.split('\n')[0];
  console.log(firstLine);
}
