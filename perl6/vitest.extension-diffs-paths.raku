#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "21d669e58d1fff5bc4336635640b0e7a2d578c8593aba40afe106445e02a5c55", "source_sha256": "772ccf243e38e74e8ff1dae4c030baec55ac363b783f983ab79831585dbefe61", "target_language": "perl6"}
# vitest.extension-diffs-paths.mjs — portiert nach perl6
# Quelle: javascript, Manager: vitest.extension-diffs-paths.mjs
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

use v6.d;

sub MAIN() {
    # This file is a module export, so it does not have a main execution block.
    # The functions below are exported for use by other modules.
}

constant @diffs-extension-test-roots = <extensions/diffs>;

sub is-diffs-extension-root ($root) {
    return @diffs-extension-test-roots.elems > 0 and @diffs-extension-test-roots.contains($root);
}
