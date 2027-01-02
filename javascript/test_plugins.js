// abstraction-provenance: {"artifact_sha256": "b89d779e45dc78df79203cc6d37d9b4692f8148b35e2ede0f0321b46b33c64cb", "source_sha256": "0fbbc0166b91ab9e12c849a507516cb07672cb37ad7931d47f23d3e56fbe3240", "target_language": "javascript"}
// test_plugins.py — portiert nach javascript
// Quelle: python, Manager: test_plugins.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const { getPlugins } = require('twisted/plugin');
const { SynchronousTestCase } = require('twisted/trial/unittest');
const { IReporter } = require('twisted/trial/itrial');

class PluginsTests extends SynchronousTestCase {
  /**
   * Return the Trial reporter plugin with the given long option.
   *
   * If more than one is found, raise ValueError. If none are found, raise
   * IndexError.
   */
  getPluginsByLongOption(longOption) {
    const plugins = getPlugins(IReporter)
      .filter(plugin => plugin.longOpt === longOption);
    if (plugins.length > 1) {
      throw new Error(
        `More than one plugin found with long option ${JSON.stringify(longOption)}: ${JSON.stringify(plugins)}`
      );
    }
    return plugins[0];
  }

  test_subunitPlugin() {
    const subunitPlugin = this.getPluginsByLongOption('subunit');
    this.assertEqual('Subunit Reporter', subunitPlugin.name);
    this.assertEqual('twisted.trial.reporter', subunitPlugin.module);
    this.assertEqual('subunit', subunitPlugin.longOpt);
    this.assertIdentical(null, subunitPlugin.shortOpt);
    this.assertEqual('SubunitReporter', subunitPlugin.klass);
  }
}

module.exports = PluginsTests;
