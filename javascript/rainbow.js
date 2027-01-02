// abstraction-provenance: {"artifact_sha256": "2476474abef3815dfd9af0d76370698e1dedcf681d81d32c08be33caeb956f8f", "source_sha256": "d5795e289d2835655ba6ae61e693e89ac7df8b1268444773998df54bf865c362", "target_language": "javascript"}
// rainbow.py — portiert nach javascript
// Quelle: python, Manager: rainbow.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';
const { randomInt } = require('crypto');

class RainbowHighlighter {
  highlight(text) {
    for (let index = 0; index < text.length; index++) {
      text.stylize(`color(${randomInt(16, 256)}`, index, index + 1);
    }
  }
}

const rainbow = new RainbowHighlighter();
rainbow('I must not fear. Fear is the mind-killer.');
