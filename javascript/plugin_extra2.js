// abstraction-provenance: {"artifact_sha256": "cb3705911e54a45cbe37385f916c7f55cd4acbd67c1f72764d6f347ebc3c3c67", "source_sha256": "95c6c8da3ce183c7b44c8b378efe2e34d572706946818591a500d0556abc50d8", "target_language": "javascript"}
// plugin_extra2.py — portiert nach javascript
// Quelle: python, Manager: plugin_extra2.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const { provider } = require('zope.interface');

const { IPlugin } = require('twisted/plugin');
const { ITestPlugin } = require('twisted/test/test_plugin');

class FourthTestPlugin {
  static test1() {
    return undefined;
  }
}

provider(IPlugin, ITestPlugin)(FourthTestPlugin);

class FifthTestPlugin {
  static test1() {
    return undefined;
  }
}

provider(IPlugin, ITestPlugin)(FifthTestPlugin);

module.exports = { FourthTestPlugin, FifthTestPlugin };
