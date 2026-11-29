// abstraction-provenance: {"artifact_sha256": "503fa7b403a9012a5bfbbb948ea8fbb9b14ee603fa5702dc7a583be07f3c92f3", "source_sha256": "e3a70dc12204181e113d6bd10329e4a0d699a4c3922e73906b5348e1fc3fd07a", "target_language": "java"}
// check-no-raw-channel-fetch.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-raw-channel-fetch.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.stream.*;
import java.util.function.*;
import java.net.URI;
import java.nio.charset.StandardCharsets;

public class CheckNoRawChannelFetch {

    private static final List<String> sourceRoots = Arrays.asList(
        "src/channels",
        "src/routing",
        "src/line",
        "extensions"
    );

    // Temporary allowlist for legacy callsites. New raw fetch callsites in channel/plugin runtime
    // code should be rejected and migrated to fetchWithSsrFGuard/shared channel helpers.
    private static final Set<String> allowedRawFetchCallsites = new HashSet<>(Arrays.asList(
        bundledPluginCallsite("bluebubbles", "src/test-harness.ts", 128),
        bundledPluginCallsite("bluebubbles", "src/types.ts", 181),
        bundledPluginCallsite("browser", "src/browser/cdp.helpers.ts", 268),
        bundledPluginCallsite("browser", "src/browser/client-fetch.ts", 192),
        bundledPluginCallsite("browser", "src/browser/test-fetch.ts", 24),
        bundledPluginCallsite("browser", "src/browser/test-fetch.ts", 27),
        bundledPluginCallsite("chutes", "models.ts", 535),
        bundledPluginCallsite("chutes", "models.ts", 542),
        bundledPluginCallsite("discord", "src/monitor/gateway-plugin.ts", 322),
        bundledPluginCallsite("discord", "src/monitor/gateway-plugin.ts", 360),
        bundledPluginCallsite("discord", "src/voice-message.ts", 298),
        bundledPluginCallsite("discord", "src/voice-message.ts", 333),
        bundledPluginCallsite("elevenlabs", "speech-provider.ts", 295),
        bundledPluginCallsite("elevenlabs", "tts.ts", 116),
        bundledPluginCallsite("feishu", "src/monitor.webhook.test-helpers.ts", 25),
        bundledPluginCallsite("github-copilot", "login.ts", 48),
        bundledPluginCallsite("github-copilot", "login.ts", 80),
        bundledPluginCallsite("googlechat", "src/auth.ts", 83),
        bundledPluginCallsite("huggingface", "models.ts", 142),
        bundledPluginCallsite("kilocode", "provider-models.ts", 130),
        bundledPluginCallsite("matrix", "src/matrix/sdk/transport.ts", 112),
        bundledPluginCallsite("microsoft-foundry", "onboard.ts", 479),
        bundledPluginCallsite("microsoft", "speech-provider.ts", 132),
        bundledPluginCallsite("minimax", "oauth.ts", 66),
        bundledPluginCallsite("minimax", "oauth.ts", 107),
        bundledPluginCallsite("minimax", "tts.ts", 52),
        bundledPluginCallsite("msteams", "src/graph.ts", 47),
        bundledPluginCallsite("msteams", "src/sdk.ts", 329),
        bundledPluginCallsite("msteams", "src/sdk.ts", 370),
        bundledPluginCallsite("ollama", "src/stream.ts", 649),
        bundledPluginCallsite("openai", "tts.ts", 133),
        bundledPluginCallsite("qa-channel", "src/bus-client.ts", 41),
        bundledPluginCallsite("qa-channel", "src/bus-client.ts", 221),
        bundledPluginCallsite("qa-lab", "src/docker-up.runtime.ts", 274),
        bundledPluginCallsite("qa-lab", "src/gateway-child.ts", 489),
        bundledPluginCallsite("qa-lab", "src/suite.ts", 330),
        bundledPluginCallsite("qa-lab", "src/suite.ts", 341),
        bundledPluginCallsite("qa-lab", "web/src/app.ts", 15),
        bundledPluginCallsite("qa-lab", "web/src/app.ts", 23),
        bundledPluginCallsite("qa-lab", "web/src/app.ts", 31),
        bundledPluginCallsite("qqbot", "src/api.ts", 102),
        bundledPluginCallsite("qqbot", "src/api.ts", 237),
        bundledPluginCallsite("qqbot", "src/stt.ts", 81),
        bundledPluginCallsite("qqbot", "src/tools/channel.ts", 180),
        bundledPluginCallsite("qqbot", "src/utils/audio-convert.ts", 377),
        bundledPluginCallsite("signal", "src/install-signal-cli.ts", 224),
        bundledPluginCallsite("slack", "src/monitor/media.ts", 96),
        bundledPluginCallsite("slack", "src/monitor/media.ts", 115),
        bundledPluginCallsite("slack", "src/monitor/media.ts", 120),
        bundledPluginCallsite("tlon", "src/tlon-api.ts", 185),
        bundledPluginCallsite("tlon", "src/tlon-api.ts", 235),
        bundledPluginCallsite("tlon", "src/tlon-api.ts", 289),
        bundledPluginCallsite("venice", "models.ts", 552),
        bundledPluginCallsite("vercel-ai-gateway", "models.ts", 181),
        bundledPluginCallsite("voice-call", "src/providers/twilio/api.ts", 23)
    ));

    private static String bundledPluginCallsite(String plugin, String file, int line) {
        return plugin + ":" + file + ":" + line;
    }

    public static void main(String[] args) throws Exception {
        runCallsiteGuard();
    }

    private static void runCallsiteGuard() throws Exception {
        List<String> allFiles = new ArrayList<>();
        
        for (String root : sourceRoots) {
            try (Stream<Path> paths = Files.walk(Paths.get(root))) {
                paths.filter(Files::isRegularFile)
                     .filter(path -> path.toString().endsWith(".ts"))
                     .filter(path -> !path.toString().contains("/node_modules/"))
                     .forEach(path -> allFiles.add(path.toString()));
            }
        }

        List<String> violations = new ArrayList<>();
        
        for (String file : allFiles) {
            List<Integer> lines = findRawFetchCallLines(file);
            for (int line : lines) {
                String callsite = file + ":" + line;
                if (!allowedRawFetchCallsites.contains(callsite)) {
                    violations.add(callsite);
                }
            }
        }

        if (!violations.isEmpty()) {
            System.err.println("Found raw fetch() usage in channel/plugin runtime sources outside allowlist:");
            for (String violation : violations) {
                System.err.println(violation);
            }
            System.err.println("Use fetchWithSsrFGuard() or existing channel/plugin SDK wrappers for network calls.");
            System.exit(1);
        }
    }

    private static List<Integer> findRawFetchCallLines(String fileName) throws IOException {
        String content = new String(Files.readAllBytes(Paths.get(fileName)), StandardCharsets.UTF_8);
        List<Integer> lines = new ArrayList<>();
        
        String[] linesArray = content.split("\n");
        for (int i = 0; i < linesArray.length; i++) {
            String line = linesArray[i];
            // Simple pattern matching for fetch calls - this is a simplified version
            // A full implementation would require a proper TypeScript parser
            if (line.contains("fetch(") && 
                !line.contains("fetchWithSsrFGuard(") && 
                !line.trim().startsWith("//") && 
                !line.trim().startsWith("*")) {
                lines.add(i + 1);
            }
        }
        
        return lines;
    }
}
