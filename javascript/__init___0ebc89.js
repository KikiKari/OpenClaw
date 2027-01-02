// abstraction-provenance: {"artifact_sha256": "0341fec25f8b82f864427fef19c48a6189ffd9e8a149599c13bd0e8b9b583e90", "source_sha256": "0ebc89e9ed78be9e1a2f0085f3fe6e4e232b2b55908ec5bf907a8662c7cb0eed", "target_language": "javascript"}
// __init__.py — portiert nach javascript
// Quelle: python, Manager: __init__.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

module.exports = {
  HookimplMarker: function (pluginName) {
    return function (name) {
      return {
        __plugin_name__: pluginName,
        __hookimpl__: name
      };
    };
  },
  __name__: "eggsample"
};
