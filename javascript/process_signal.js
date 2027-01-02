#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "4fc504b0d354edd5f1270ae6acac65796c27c00ff7bb67344a765fd664f2ccf7", "source_sha256": "8ee5fc37c3228ea5a1b5b3ebf9fe8ad1efbaf0a906e934f2ab1a625faa6285d0", "target_language": "javascript"}
// process_signal.py — portiert nach javascript
// Quelle: python, Manager: process_signal.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

import process from "node:process";

process.on("SIGINT", () => {});
if (process.getsigdef("SIGHUP") !== null) {
  process.on("SIGHUP", () => {});
}
console.log("ok, signal us");
process.stdin.on("data", () => {});
process.exit(1);
