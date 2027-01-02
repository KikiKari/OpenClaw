// abstraction-provenance: {"artifact_sha256": "e82ad97e55dea0e757751e6c34920ca21a7f9afb1d430208dadf524c374142b0", "source_sha256": "a042060276ebf321a3b8a4eb5523b60727b03ee8bbd6ea696d7d7c04b9d84ca1", "target_language": "javascript"}
// overlay.py — portiert nach javascript
// Quelle: python, Manager: overlay.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';
Object.defineProperty(exports, '__esModule', { value: true });

const importlib = require('importlib');
const sys = require('sys');
const types = require('types');
const zipp = require('zipp');

class HashableNamespace extends types.SimpleNamespace {
  hash(value) {
    return hash(tuple(vars(this)));
  }
}

const zipfile = new HashableNamespace(...Object.values(importlib.importModule('zipfile')));
zipfile.Path = zipp.Path;
zipfile._path = zipp;

sys.modules[__name + '.zipfile'] = zipfile; // type: ignore[assignment]
