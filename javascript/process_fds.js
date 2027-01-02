#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "b38e04b908a010e5df07d2dc0800fde84b3262479887b415b01e7556cc6b9353", "source_sha256": "6a2b05a81319a3ea59d633ad1e5824bfbe2f6030eab7e99b79a7d05cfa3b6122", "target_language": "javascript"}
// process_fds.py — portiert nach javascript
// Quelle: python, Manager: process_fds.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const fs = require('fs');
const process = require('process');

if (process.argv[2] === '--debug') {
  const stderr = fs.createWriteStream(2);
  
  if (stderr) {
    stderr.write('this is stderr\n');
  }

  const abcd = fs.readSync(0, { buffer: Buffer.alloc(4), length: 4 });
  if (stderr) {
    stderr.write(`read(0): ${abcd}\n`);
  }
  if (abcd.toString() !== 'abcd') {
    process.exit(1);
  }

  if (stderr) {
    stderr.write('os.write(1, righto)\n');
  }
  fs.writeSync(1, Buffer.from('righto'));

  const efgh = fs.readSync(3, { buffer: Buffer.alloc(4), length: 4 });
  if (stderr) {
    stderr.write('read(3):\n');
  }
  if (efgh.toString() !== 'efgh') {
    process.exit(2);
  }

  if (stderr) {
    stderr.write('os.close(4)\n');
  }
  fs.closeSync(4);

  const eof = fs.readSync(5, { buffer: Buffer.alloc(4), length: 4 });
  if (stderr) {
    stderr.write(`read(5): ${eof}\n`);
  }
  if (eof.length !== 0) {
    process.exit(3);
  }

  if (stderr) {
    stderr.write('os.write(1, closed)\n');
  }
  fs.writeSync(1, Buffer.from('closed'));

  if (stderr) {
    stderr.write('sys.exit(0)\n');
  }
  process.exit(0);
}
