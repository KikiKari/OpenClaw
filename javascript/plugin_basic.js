// abstraction-provenance: {"artifact_sha256": "f46bd150c59fd96e47f67addfbbcd16e32b2be39776e089f023c5935cdb9be2c", "source_sha256": "3307e75285fadefba377de78ed2c57e71907bbc81090764ab7868b06188c5e2d", "target_language": "javascript"}
// plugin_basic.py — portiert nach javascript
// Quelle: python, Manager: plugin_basic.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const { provider } = require('zope.interface');

const { IPlugin } = require('twisted/plugin');
const { ITestPlugin, ITestPlugin2 } = require('twisted/test/test_plugin');

/**
 * I'm a test drop-in.  The plugin system's unit tests use me.  No one
 * else should.
 */
class TestPlugin {
  static test1() {}
}

provider(ITestPlugin, IPlugin)(TestPlugin);

/**
 * Another plugin used solely for testing purposes.
 */
class AnotherTestPlugin {
  static test() {}
}

provider(ITestPlugin2, IPlugin)(AnotherTestPlugin);

/**
 * Another plugin used solely for testing purposes.
 */
class ThirdTestPlugin {
  static test() {}
}

provider(ITestPlugin2, IPlugin)(ThirdTestPlugin);
