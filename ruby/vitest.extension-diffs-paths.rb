# abstraction-provenance: {"artifact_sha256": "1e9900a5a7efc19d69cb4f08d412e060e54c0cfc40b27326304d406c6b30dddb", "source_sha256": "772ccf243e38e74e8ff1dae4c030baec55ac363b783f983ab79831585dbefe61", "target_language": "ruby"}
# vitest.extension-diffs-paths.mjs — portiert nach ruby
# Quelle: javascript, Manager: vitest.extension-diffs-paths.mjs
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

DIFFS_EXTENSION_TEST_ROOTS = ["extensions/diffs"]

def is_diffs_extension_root?(root)
  DIFFS_EXTENSION_TEST_ROOTS.include?(root)
end
