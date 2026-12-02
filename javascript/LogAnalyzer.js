#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "6b0924ef6d72f96b44decd7bcdd050f397e94b35bf43e3703dea054711afd0ef", "source_sha256": "ec25e54f5742292c5e08814a4c0a4fcad165fd0f2eee4607e9d5fe063f54f92f", "target_language": "javascript"}
// LogAnalyzer.fs — portiert nach javascript
// Quelle: fsharp, OpenClaw@main:examples/LogAnalyzer.fs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

// OpenClaw log analyzer (JavaScript) — parses gateway access logs from stdin
const readline = require('readline');
const { Writable } = require('stream');

const pattern = /^(\S+)\s+(INFO|WARN|ERROR)\s+(\S+)\s+(.+)$/;

const counts = {
  "INFO": 0,
  "WARN": 0,
  "ERROR": 0
};

const rl = readline.createInterface({
  input: process.stdin,
  output: new Writable({
    write(chunk, encoding, callback) {
      callback();
    }
  }),
  terminal: false
});

rl.on('line', (line) => {
  const m = line.match(pattern);
  if (m) {
    const level = m[2];
    counts[level]++;
    if (level === "ERROR") {
      console.log(`⚠ ${m[1]} [${m[3]}] ${m[4]}`);
    }
  }
});

rl.on('close', () => {
  console.log("\n--- Summary ---");
  for (const level of ["ERROR", "INFO", "WARN"]) {
    console.log(`${level}: ${counts[level]}`);
  }
});
