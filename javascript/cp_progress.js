#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "cf7c3008eb96762aeabbc69b85d54f9d1c7850780fa3e32edd4b842842180430", "source_sha256": "29eec0b1a7a6704d08a8c7dcd41a693d54b94868b70b3332f6b94019f91b57f6", "target_language": "javascript"}
// cp_progress.py — portiert nach javascript
// Quelle: python, Manager: cp_progress.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { stdin } = require('node:process');

function main() {
  const args = process.argv.slice(2);

  if (args.length !== 2) {
    console.log('Copy a file with a progress bar.');
    console.log('Usage:\n\tcp_progress.js SRC DST');
    return;
  }

  const src = args[0];
  const dst = args[1];
  const desc = path.basename(src);

  const srcFd = fs.openSync(src, 'rb');
  const dstFd = fs.openSync(dst, 'wb');

  try {
    const buf = Buffer.alloc(64 * 1024);
    let total = 0;

    for (;;) {
      const read = fs.readSync(srcFd, buf, 0, buf.length, total);
      if (read === 0) break;
      total += read;
      fs.writeSync(dstFd, buf, 0, read);
    }
  } finally {
    fs.closeSync(srcFd);
    fs.closeSync(dstFd);
  }
}

main();
