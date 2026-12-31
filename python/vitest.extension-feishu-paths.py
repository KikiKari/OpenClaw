# abstraction-provenance: {"artifact_sha256": "868df64c68e6ba71cb40d3d37a8a00e2aefc0ff528d81931f5bf2672976f9a68", "source_sha256": "90521ae881abed10794e200344b6aefc12868400b4261af9c6ca0e55ad69d9d2", "target_language": "python"}
# vitest.extension-feishu-paths.mjs — portiert nach python
# Quelle: javascript, Manager: vitest.extension-feishu-paths.mjs
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

from scripts.lib.bundled_plugin_paths import bundled_plugin_root

FEISHU_EXTENSION_IDS = ["feishu"]

FEISHU_EXTENSION_TEST_ROOTS = [bundled_plugin_root(id) for id in FEISHU_EXTENSION_IDS]


def is_feishu_extension_root(root: object) -> bool:
    return root in FEISHU_EXTENSION_TEST_ROOTS
