#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "13df6b0c9ffd50a9c5419193b1ac9fdcee5d7de49937c9879ef08deeaaf5d4ee", "source_sha256": "c56a06d280915cecb2026cc428960d0da65cc5f8dd6fa54845c66abc2c1f0a7d", "target_language": "javascript"}
// listdir.py — portiert nach javascript
// Quelle: python, Manager: listdir.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

"use strict";
const os = require("node:os");
const path = require("node:path");
const { Text, Columns } = require("rich");

const rootPath = process.argv[2];

if (rootPath === undefined) {
  console.log("Usage: python listdir.py DIRECTORY");
} else {
  const makeFilenameText = (filename) => {
    const filePath = path.resolve(rootPath, filename);
    const text = new Text(filename, {
      style: os.statSync(filePath).isDirectory() ? "bold blue" : "default",
    });
    text.stylize(`link file://${filePath}`);
    text.highlightRegex(/\.\w*?$/, "bold");
    return text;
  };

  const filenames = os
    .listdir(rootPath)
    .filter((filename) => !filename.startsWith("."))
    .sort((a, b) => a.toLowerCase().localeCompare(b.toLowerCase()));

  const filenameText = filenames.map(makeFilenameText);
  const columns = new Columns(filenameText, { equal: true, columnFirst: true });
  console.log(columns);
}
