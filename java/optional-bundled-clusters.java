// abstraction-provenance: {"artifact_sha256": "c8caf45c614a27ba8e6b4dca8ab178dab42dff12511f70b7f4f118c864abee43", "source_sha256": "1b90e1d479c2d5fb3d2b435b4a12791fdfbff655a7a4622a62acf9d90fac6a41", "target_language": "java"}
// optional-bundled-clusters.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/optional-bundled-clusters.mjs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.util.Arrays;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;

public class OptionalBundledClusters {
    private static final Set<String> OPTIONAL_BUNDLED_CLUSTERS = new HashSet<>(
        Arrays.asList(
            "acpx",
            "diagnostics-otel",
            "diffs",
            "googlechat",
            "matrix",
            "memory-lancedb",
            "msteams",
            "nostr",
            "tlon",
            "twitch",
            "ui",
            "whatsapp",
            "zalouser"
        )
    );

    private static final String OPTIONAL_BUNDLED_BUILD_ENV = "OPENCLAW_INCLUDE_OPTIONAL_BUNDLED";

    public static boolean isOptionalBundledCluster(String cluster) {
        return OPTIONAL_BUNDLED_CLUSTERS.contains(cluster);
    }

    public static boolean shouldIncludeOptionalBundledClusters(Map<String, String> env) {
        // Release artifacts should preserve the last shipped upgrade surface by
        // default. Specific size-sensitive lanes can still opt out explicitly.
        return !"0".equals(env.get(OPTIONAL_BUNDLED_BUILD_ENV));
    }

    public static boolean hasReleasedBundledInstall(Map<String, Object> packageJson) {
        Map<String, Object> openclaw = (Map<String, Object>) packageJson.get("openclaw");
        if (openclaw == null) {
            return false;
        }
        Map<String, Object> install = (Map<String, Object>) openclaw.get("install");
        if (install == null) {
            return false;
        }
        String npmSpec = (String) install.get("npmSpec");
        return npmSpec != null && !npmSpec.trim().isEmpty();
    }

    public static boolean shouldBuildBundledCluster(String cluster, Map<String, String> env,
            Map<String, Object> options) {
        if (hasReleasedBundledInstall(options)) {
            return true;
        }
        return shouldIncludeOptionalBundledClusters(env) || !isOptionalBundledCluster(cluster);
    }
}
