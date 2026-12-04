// abstraction-provenance: {"artifact_sha256": "a4b4ff1ab12f94884a1b214374374bc3c1c452d6619a72167f3292f03400ef74", "source_sha256": "d5650cfb8db68c031d8713854213c5cf622d344b7896036c45c4dbb2560b1314", "target_language": "java"}
// run-bundled-extension-oxlint.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/run-bundled-extension-oxlint.mjs
// Erzeugt: 2026-12-04 durch ABSTRACTIONS_MANAGER.py

public class RunBundledExtensionOxlint {
    public static void main(String[] args) {
        RunExtensionOxlint.runExtensionOxlint(new RunExtensionOxlint.Config() {{
            roots = new String[]{"extensions"};
            toolName = "oxlint-bundled-extensions";
            lockName = "oxlint-bundled-extensions";
            tempDirPrefix = "openclaw-bundled-extension-oxlint-";
            emptyMessage = "No bundled extension files found.";
        }});
    }
}
