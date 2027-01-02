#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "26c194f797382849a9bbb52481f204622e3eb6ff5bceb78217cf6ef3215bfda1", "source_sha256": "8132e203f0bc0bd99db723470650cc711affba0cc2e2ba92610661c8f30bb965", "target_language": "javascript"}
// stdio_test_lastwrite.py — portiert nach javascript
// Quelle: python, Manager: stdio_test_lastwrite.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';

const { spawnSync } = require('child_process');
const path = require('path');
const fs = require('fs');

const {
  Protocol,
  StandardIO,
} = require('twisted');

const { namedAny } = require('twisted.python.reflect');

class LastWriteChild extends Protocol {
  constructor(reactor, magicString) {
    super();
    this.reactor = reactor;
    this.magicString = magicString;
  }

  connectionMade() {
    this.transport.write(this.magicString);
    this.transport.loseConnection();
  }

  connectionLost(reason) {
    this.reactor.stop();
  }
}

function main(reactor, magicString) {
  const p = new LastWriteChild(reactor, magicString);
  StandardIO(p);
  reactor.run();
}

if (require.main === module) {
  namedAny(process.argv[1]).install();
  const reactor = require('twisted.internet').reactor;
  main(reactor, process.argv[2]);
}

module.exports = { LastWriteChild, main };
