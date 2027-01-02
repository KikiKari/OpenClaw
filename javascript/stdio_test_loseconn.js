#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "1bba050894b2395c97ed9f41519c960194cd07cf29f3cf51433b7479978fbea1", "source_sha256": "f215f0846604939e4a2a69eb1005ac71bfc6d04fb76bb8949c115a6b9100c413", "target_language": "javascript"}
// stdio_test_loseconn.py — portiert nach javascript
// Quelle: python, Manager: stdio_test_loseconn.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

"use strict";
const { spawn } = require("node:child_process");
const fs = require("node:fs");
const path = require("node:path");
const os = require("node:os");

const {
  Protocol,
  StandardIO,
  ConnectionDone,
} = require("twisted");

class LoseConnChild extends Protocol {
  static #exitCode = 0;

  constructor() {
    super();
    this.exitCode = LoseConnChild.#exitCode;
  }

  connectionMade() {
    this.transport.loseConnection();
  }

  connectionLost(reason) {
    try {
      try {
        reason.trap(ConnectionDone);
      } catch (err) {
        // eslint-disable-next-line no-console
        console.error("Problem with reason passed to connectionLost");
        this.exitCode = 1;
      } finally {
        this.transport.close();
      }
    } catch (err) {
      // eslint-disable-next-line no-console
      console.error("Problem with reason passed to connectionLost");
      this.exitCode = 1;
    }
  }
}

if (require.main === module) {
  const [moduleName, logFilePath] = process.argv.slice(2);
  const modulePath = path.resolve(process.cwd(), moduleName);
  const module = require(modulePath);
  module.install();

  const logFile = fs.openSync(logFilePath, "w");
  const log = module.log.startLogging({
    write: (data) => {
      const buf = Buffer.from(data);
      const written = logFile.write(buf, 0, buf.length);
      if (written < buf.length) {
        logFile.write(buf.slice(written));
      }
    },
    close: () => {
      logFile.close();
    },
  });

  const child = spawn(process.execPath, [
    path.resolve(__dirname, "stdio_test_loseconn.js"),
    moduleName,
    logFilePath,
  ], { stdio: ["ignore", "pipe", "pipe"] });

  let stdout = "";
  let stderr = "";
  child.stdout.on("data", (chunk) => {
    stdout += chunk.toString();
  });
  child.stderr.on("data", (chunk) => {
    stderr += chunk.toString();
  });

  child.on("exit", (code) => {
    process.exit(code ?? 0);
  });
}
