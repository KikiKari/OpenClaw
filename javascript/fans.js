#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "7990075467b26476672159e8e1832cc1f05d3331a1e6fb3e7acca7fb733e3533", "source_sha256": "09090ae74b7066e9c0ff86676639eb187d461e94d077dedb1513aefb64cf003b", "target_language": "javascript"}
// fans.py — portiert nach javascript
// Quelle: python, Manager: fans.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

// Copyright (c) 2009, Giampaolo Rodola'. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

'use strict';

/**
 * Show fans information.
 *
 * $ node fans.js
 * asus
 *     cpu_fan              3200 RPM
 */

const psutil = require('psutil');

function main() {
  if (!psutil.sensors_fans) {
    return process.exit('platform not supported');
  }
  const fans = psutil.sensors_fans();
  if (!fans) {
    console.log('no fans detected');
    return;
  }
  for (const [name, entries] of Object.entries(fans)) {
    console.log(name);
    for (const entry of entries) {
      console.log(
        `    ${String(entry.label || name).padStart(20)} ${entry.current} RPM`
      );
    }
    console.log();
  }
}

main();
