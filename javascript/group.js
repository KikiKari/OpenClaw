// abstraction-provenance: {"artifact_sha256": "743110eda7e3f4e9d4f2df55b44f49e833a2412105c0ce5a859fde9537af144b", "source_sha256": "248ffe1620fcd2bb4dd4ceb27ef0ed6b25c8697025157ec02ce869d42638cf83", "target_language": "javascript"}
// group.py — portiert nach javascript
// Quelle: python, Manager: group.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const { Group, Panel } = require('rich');

const panelGroup = new Group(
  new Panel('Hello', { style: 'on blue' }),
  new Panel('World', { style: 'on red' }),
);

console.log(new Panel(panelGroup));
