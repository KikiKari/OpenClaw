// abstraction-provenance: {"artifact_sha256": "98b6e4548f9e27d2351a4769d0c7b28495171e6919bcfd3536c41cda2b1b16e5", "source_sha256": "926cc0cd10e5d0619d6eaa9616808324e76b5de467e81f8641c3f1e59402da04", "target_language": "javascript"}
// plugin_extra1.py — portiert nach javascript
// Quelle: python, Manager: plugin_extra1.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const { provider } = require('zope.interface');
const { IPlugin } = require('twisted/plugin');
const { ITestPlugin } = require('twisted/test/test_plugin');

/**
 * Test plugin used in twisted.test.test_plugin.
 */
class FourthTestPlugin extends provider(ITestPlugin, IPlugin) {
    /**
     * Static method that does nothing.
     */
    static test1() {
        // Implementation intentionally empty as per original Python code
    }
}

module.exports = { FourthTestPlugin };
