#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "54f127ffbb1f775c0538ca8bacc6630b603fcc4b344edd32c27cde28ca9075fd", "source_sha256": "2b34b8db9195bb9e88cd01de5e27ec41a550ba2174e9da31bfb9fd9c144b262c", "target_language": "javascript"}
// stdio_test_hostpeer.py — portiert nach javascript
// Quelle: python, Manager: stdio_test_hostpeer.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

"use strict";
const { spawn } = require("node:child_process");
const path = require("node:path");
const os = require("node:os");

const {
  Protocol,
  ConnectionMade,
  ConnectionLost,
  Transport,
  Host,
  Peer,
  ConnectionLostReason,
} = require("twisted");

const {
  install,
  namedAny,
  reflect,
} = require("twisted.python.reflect");

const {
  StandardIO,
} = require("twisted.internet.stdio");

const {
  reactor,
  stop,
  run,
} = require("twisted.internet.reactor");

class HostPeerChild extends Protocol {
  connectionMade() {
    this.transport.write(
      [
        String(this.transport.getHost()),
        String(this.transport.getPeer()),
      ].join("\n")
    );
    this.transport.loseConnection();
  }

  connectionLost(reason) {
    reactor.stop();
  }
}

if (require.main === module) {
  install(namedAny(process.argv[1]));
  reactor.run();
}
