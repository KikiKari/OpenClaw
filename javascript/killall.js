#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "7439e13f1ec88d64e4f10a3418858af26fd24383715bb5f251ed9e5a2c498977", "source_sha256": "424c4a1a2ed47aea56309a0c87333828d2d0905b75112aedfc75dc397233b5ce", "target_language": "javascript"}
// killall.py — portiert nach javascript
// Quelle: python, Manager: killall.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

// Copyright (c) 2009, Giampaolo Rodola'. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

/**
 * Kill a process by name.
 */

const process = require('node:process');
const ps = require('ps-node');

async function main() {
  if (process.argv.length !== 2) {
    process.exit(`usage: ${process.argv[0]} name`);
  } else {
    const name = process.argv[1];
  }

  const killed = [];
  for await (const proc of ps.nodes()) {
    if (proc.name() === name && proc.pid !== process.pid) {
      await proc.kill();
      killed.push(proc.pid);
    }
  }
  if (killed.length === 0) {
    process.exit(`${name}: no process found`);
  } else {
    process.exit(0);
  }
}

main();
