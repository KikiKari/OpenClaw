// abstraction-provenance: {"artifact_sha256": "9182fc56f4388beff0937745201eb6c980389f0975773b0e6795652f179f697e", "source_sha256": "0704b9eff67565a202216848899d77a7d59aed4386c29e6b81585c8a9bb23f71", "target_language": "javascript"}
// hookspecs.py — portiert nach javascript
// Quelle: python, Manager: hookspecs.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

module.exports = require('pluggy');

const hookspec = new HookspecMarker('eggsample');

/**
 * Have a look at the ingredients and offer your own.
 *
 * @param {ReadonlyArray<string>} ingredients the ingredients, don't touch them!
 * @returns {string[]} a list of ingredients
 */
hookspec.addHook('eggsample_add_ingredients', function (ingredients) {
  return [];
});

/**
 * Reorganize the condiments tray to your heart's content.
 *
 * @param {Record<string, unknown>} condiments some sauces and stuff
 * @returns {string} a witty comment about your activity
 */
hookspec.addHook('egsamples_prep_condiments', function (condiments) {
  return '';
});
