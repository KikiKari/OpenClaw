#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "91be79957a59d750802106d87ccb4fbb2d6003e590731f3e1f5fcda5abc23310", "source_sha256": "59573d210522b1a11da91b17230d6cc5a79614883553c23f4ab1bd4c5fe96b19", "target_language": "javascript"}
// meminfo.py — portiert nach javascript
// Quelle: python, Manager: meminfo.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

// Copyright (c) 2009, Giampaolo Rodola'. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

'use strict';

// Print system memory information.
//
// $ node scripts/meminfo.js
// MEMORY
// ------
// Total      :    9.7G
// Available  :    4.9G
// Percent    :    49.0
// Used       :    8.2G
// Free       :    1.4G
// Active     :    5.6G
// Inactive   :    2.1G
// Buffers    :  341.2M
// Cached     :    3.2G
//
// SWAP
// ----
// Total      :      0B
// Used       :      0B
// Free       :      0B
// Percent    :     0.0
// Sin        :      0B
// Sout       :      0B

const psutil = require('psutil');

/**
 * Print a namedtuple-like object, converting bytes to human-readable format
 * for all fields except 'percent'.
 */
function pprintNTuple(nt) {
  for (const name of Object.keys(nt)) {
    let value = nt[name];
    if (name !== 'percent') {
      value = bytes2human(value);
    }
    console.log(`${name.padEnd(10)} : ${value.padStart(7)}`);
  }
}

/**
 * Convert bytes to a human-readable string.
 */
function bytes2human(bytes) {
  if (bytes === 0) {
    return '0B';
  }
  const units = ['B', 'KB', 'MB', 'GB', 'TB', 'PB'];
  const i = Math.floor(Math.log(bytes) / Math.log(1024));
  const value = bytes / Math.pow(1024, i);
  return `${value.toFixed(1)}${units[i]}`;
}

function main() {
  console.log('MEMORY\n------');
  pprintNTuple(psutil.virtualMemory());
  console.log('\nSWAP\n----');
  pprintNTuple(psutil.swapMemory());
}

main();
