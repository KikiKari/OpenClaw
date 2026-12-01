// abstraction-provenance: {"artifact_sha256": "d659f6eecb6fb9ae876568dbb8be685ba13f37039e77812a0308ce65b8667d23", "source_sha256": "3b9927517aad75abcf1d27d3b40827fd972142596a540cc9b6ca17fc537e6e38", "target_language": "java"}
// npm-update-compat-sidecars.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/npm-update-compat-sidecars.mjs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.util.*;

public class NpmUpdateCompat {
    public static final List<Map<String, String>> NPM_UPDATE_COMPAT_SIDECARS = Arrays.asList(
        new HashMap<String, String>() {{
            put("path", "dist/extensions/qa-channel/runtime-api.js");
            put("content", "// Compatibility stub for older OpenClaw updaters. The QA channel implementation is not packaged.\nexport {};\n");
        }},
        new HashMap<String, String>() {{
            put("path", "dist/extensions/qa-lab/runtime-api.js");
            put("content", "// Compatibility stub for older OpenClaw updaters. The QA lab implementation is not packaged.\nexport {};\n");
        }}
    );

    public static final Set<String> NPM_UPDATE_COMPAT_SIDECAR_PATHS = new HashSet<>(Arrays.asList(
        "dist/extensions/qa-channel/runtime-api.js",
        "dist/extensions/qa-lab/runtime-api.js"
    ));
}
