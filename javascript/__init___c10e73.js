// abstraction-provenance: {"artifact_sha256": "a8b21dbd21f514f1aecd3cdfa9712c72056bd949606688951a4daabdca8fc22e", "source_sha256": "c10e7344810d1944bfe5e28d017f42444ef1d53c0a6a92a29ab40515637d4b1b", "target_language": "javascript"}
// __init__.py — portiert nach javascript
// Quelle: python, Manager: __init__.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict'

const { warn } = require('node:console')

warn(
  'websockets.legacy is deprecated; ' +
  'see https://websockets.readthedocs.io/en/stable/howto/upgrade.html ' +
  'for upgrade instructions',
  'DeprecationWarning',
)
