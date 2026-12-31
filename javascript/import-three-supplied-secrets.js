#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "a515fc5587a082d58024798585b093512462b73220d5ff19b16491423cb901ac", "source_sha256": "6da2ae66917d8b555cc83f4ac75518a06847a1958663a861ccc73ef6b1bf7242", "target_language": "javascript"}
// import-three-supplied-secrets.py — portiert nach javascript
// Quelle: python, Manager: import-three-supplied-secrets.py
// Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

/**
 * Store three user-supplied values without printing them.
 */

const { execSync } = require('child_process');
const os = require('os');

const names = ['VECTEEZY_API', 'AIRTABLE_KEY', 'FIGMA_API'];

// Retrieve values from environment variables prefixed with IMPORT_
const values = {};
for (const name of names) {
  values[name] = process.env[`IMPORT_${name}`];
}

// Validate that all values are present
if (!values.VECTEEZY_API || !values.AIRTABLE_KEY || !values.FIGMA_API) {
  process.exit('A supplied value is missing; nothing imported.');
}

// Construct the payload string
const payload = names.map(name => `${name}=${JSON.stringify(values[name])}`).join('\n');

try {
  // Execute the openclaw command with the payload
  execSync(`openclaw secrets store import --from - --kind secret --yes`, {
    stdio: 'pipe',
    input: payload,
    encoding: 'utf8'
  });
  
  // Print success message
  console.log('Imported: ' + names.join(', '));
} catch (error) {
  // Exit with error message if the command fails
  process.exit('Import failed; values withheld.');
}
