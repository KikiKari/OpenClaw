// abstraction-provenance: {"artifact_sha256": "a47a4db97dd0b03f4de49f409e451568797e7facb0f90b1bfbceb08b25d2d6a5", "source_sha256": "e441bc40cfce5ed57b835b8a1a36b550ede7acd5c47ba800834248290870f4b9", "target_language": "javascript"}
// suppress.py — portiert nach javascript
// Quelle: python, Manager: suppress.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';
Object.defineProperty(exports, '__esModule', { value: true });

const { default: click } = require('click');

if (typeof click === 'undefined') {
  console.log('Please install click for this example');
  console.log('    npm install click');
  process.exit(0);
}

const install = require('rich:traceback/install');

install({ suppress: [click] });

const { default: hello } = require('./hello');

if (require.main === module) {
  hello();
}

module.exports = { click, install, hello };
