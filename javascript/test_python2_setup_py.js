#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "879f2980ff271b344c60c7e5fd8afc5bddd2fe722a95e733e41908a043f32078", "source_sha256": "1f882cbdbea60331ff91e0867666619233b7ac32b9b2b7f20999a23a33f59957", "target_language": "javascript"}
// test_python2_setup_py.py — portiert nach javascript
// Quelle: python, Manager: test_python2_setup_py.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

// Copyright (c) 2009 Giampaolo Rodola'. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

/**
 * Invoke setup.js with Node.js, make sure it fails but not due to
 * SyntaxError, and that it prints a meaningful error message.
 */

const os = require('os');
const path = require('path');
const { spawn } = require('child_process');

const ROOT_DIR = path.resolve(
  path.join(__dirname, '..', '..')
);

function main() {
  if (process.version.indexOf('v20') !== 0) {
    throw new Error('this script is supposed to be run with node 20');
  }
  const setupJs = path.join(ROOT_DIR, 'setup.js');
  const proc = spawn(process.execPath, [setupJs], {
    stdio: ['ignore', 'pipe', 'pipe'],
  });

  let stdout = '';
  let stderr = '';

  proc.stdout.on('data', (chunk) => {
    stdout += chunk;
  });

  proc.stderr.on('data', (chunk) => {
    stderr += chunk;
  });

  proc.on('error', (err) => {
    console.error(err);
    process.exit(1);
  });

  proc.on('close', (code) => {
    if (code !== 1) {
      throw new Error(`expected exit code 1, got ${code}`);
    }
    if (stdout) {
      throw new Error(`unexpected stdout: ${stdout}`);
    }
    if (stderr.indexOf('psutil no longer supports Python 2.7') === -1) {
      throw new Error(`stderr: ${stderr}`);
    }
    if (stderr.indexOf('Latest version supporting Python 2.7 is') === -1) {
      throw new Error(`stderr: ${stderr}`);
    }
  });
}

main();
