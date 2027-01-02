#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "a8a56cfd6e79d838b1feec0744415241caa97bd3644ee4db9ea728af0b3bb3f5", "source_sha256": "05d81ac6c00bcae5935c98f13b5271f9b589646c30bff9ab39773a5e35dff959", "target_language": "javascript"}
// pidof.py — portiert nach javascript
// Quelle: python, Manager: pidof.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

// Copyright (c) 2009, Giampaolo Rodola', karthikrev. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

'use strict';

// A clone of 'pidof' cmdline utility.
//
// $ pidof python
// 1140 1138 1136 1134 1133 1129 1127 1125 1121 1120 1119

const { spawnSync } = require('node:child_process');

const USAGE = 'usage: %s pgname';

/**
 * Search for matches in the process name and cmdline.
 * @param {string} pgname - process name to look for
 * @returns {string[]} PIDs as strings
 */
function pidof(pgname) {
  const proc = spawnSync('ps', ['-o', 'pid=,comm=,args='], { encoding: 'utf8' });
  if (proc.status !== 0) {
    return [];
  }

  const pids = [];
  for (const line of proc.stdout.toString().trim().split('\n')) {
    if (!line) {
      continue;
    }
    const [pid, comm, args] = line.split('\t');
    if (comm === pgname || (args && args[0] === pgname)) {
      pids.push(pid);
    }
  }
  return pids;
}

function main() {
  if (process.argv.length !== 2) {
    process.exit(USAGE.replace('%s', process.argv[0]));
  }
  const pgname = process.argv[1];
  const pids = pidof(pgname);
  if (pids.length) {
    process.stdout.write(pids.join(' '));
  }
}

main();
