#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "add6028b1c4dc67ca784dc358fd773cd3f575faa55963814afaeae9a0ff1529f", "source_sha256": "1ba5c61760052f88190b0231f73d6a51842efddff5aab782ffc780f4db88a3de", "target_language": "javascript"}
// export.py — portiert nach javascript
// Quelle: python, Manager: export.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';

const fs = require('node:fs');
const path = require('node:path');

const { Console } = require('console');
const { Table } = require('table');

const console = new Console({ record: true });

function printTable() {
  const table = new Table({ title: 'Star Wars Movies' });

  table.addColumn({
    label: 'Released',
    style: 'cyan',
    noWrap: true,
  });
  table.addColumn({
    label: 'Title',
    style: 'magenta',
  });
  table.addColumn({
    label: 'Box Office',
    justify: 'right',
    style: 'green',
  });

  table.addRow(['Dec 20, 2019', 'Star Wars: The Rise of Skywalker', '$952,110,690']);
  table.addRow(['May 25, 2018', 'Solo: A Star Wars Story', '$393,151,347']);
  table.addRow(['Dec 15, 2017', 'Star Wars Ep. V111: The Last Jedi', '$1,332,539,889']);
  table.addRow(['Dec 16, 2016', 'Rogue One: A Star Wars Story', '$1,332,439,889']);

  console.print(table);
}

printTable();

// Get console output as text
const file1 = 'table_export_plaintext.txt';
const text = console.exportText();
fs.writeFileSync(file1, text);
console.log(`Exported console output as plain text to ${file1}`);

// Calling printTable again because console output buffer
// is flushed once export function is called
printTable();

// Get console output as html
// use clear=false so output is not flushed after export
const file2 = 'table_export_html.html';
const html = console.exportHtml({ clear: false });
fs.writeFileSync(file2, html);
console.log(`Exported console output as html to ${file2}`);

// Export text output to table_export.txt
const file3 = 'table_export_plaintext2.txt';
console.saveText(file3, { clear: false });
console.log(`Exported console output as plain text to ${file3}`);

// Export html output to table_export.html
const file4 = 'table_export_html2.html';
console.saveHtml(file4);
console.log(`Exported console output as html to ${file4}`);
