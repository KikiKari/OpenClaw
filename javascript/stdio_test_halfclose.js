#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "9dc70d3d7798faff680e5e5c8b7e53a144e3eaf807b79cb1adad514e18e40fe9", "source_sha256": "128c2f091a88a02aca98f5c4d53ca7a31e67a47871cc86875a8c8391fa2bd4ff", "target_language": "javascript"}
// stdio_test_halfclose.py — portiert nach javascript
// Quelle: python, Manager: stdio_test_halfclose.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

"use strict";
const { spawn } = require("node:child_process");
const fs = require("node:fs");
const path = require("node:path");
const process = require("node:process");

const {
  install,
  IHalfCloseableProtocol,
} = require("twisted");

const {
  Protocol,
} = require("twisted/internet/protocol");

const {
  log,
  reflect,
} = require("twisted/python");

const {
  StandardIO,
} = require("twisted/internet/stdio");

const {
  reactor,
} = require("twisted/internet");

class HalfCloseProtocol extends Protocol {
  constructor() {
    super();
    this.exitCode = null;
  }

  connectionMade() {
    // Signal the parent process that we're ready.
    this.transport.write("x");
  }

  readConnectionLost() {
    // This is the desired event. Once it has happened, stop the reactor so
    // the process will exit.
    this.exitCode = 0;
    reactor.stop();
  }

  connectionLost(reason) {
    // This may only be invoked after readConnectionLost. If it happens
    // otherwise, mark it as an error and shut down.
    if (this.exitCode === null) {
      this.exitCode = 1;
      log.err(reason, "Unexpected call to connectionLost");
    }
    reactor.stop();
  }

  writeConnectionLost() {
    // IHalfCloseableProtocol.writeConnectionLost
  }
}

if (require.main === module) {
  reflect.namedAny(process.argv[2]).install();
  log.startLogging(fs.openSync(process.argv[3], "wb"));

  const halfCloseProtocol = new HalfCloseProtocol();
  StandardIO(halfCloseProtocol);
  reactor.run();
  process.exit(halfCloseProtocol.exitCode);
}
