// abstraction-provenance: {"artifact_sha256": "44da4a8b2b5664e9a823480f2aa886c944f1d69b5eeb00abb799cd205e705a58", "source_sha256": "eb329c9ad90fe7f2c211dd5d35aed9557a4387c1092c4569ebb4e3f4db2d3557", "target_language": "java"}
// setup-secret-write.sh — portiert nach java
// Quelle: shell, workspace@local:scripts/setup-secret-write.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.List;

public class SetupSecretWrite {
    private static final String SECRETS_DIR = "/secret-store";
    private static final String YAML_PATH =
            "/home/openclaw/.openclaw/workspace/memory/model-pools.yaml";
    private static final String ENV_PATH = "/home/openclaw/.config/openclaw/env";

    private static final String YAML_CONTENT =
            "pools:\n" +
            "  - name: pool_default\n" +
            "    id: default\n" +
            "    model: openrouter/moonshotai/kimi-k3\n" +
            "    weight: 0.8\n" +
            "    secretsPath: /secret-store/default-model.json\n" +
            "\n" +
            "  - name: pool_proxy\n" +
            "    id: proxy\n" +
            "    model: openrouter/auto\n" +
            "    weight: 0.2\n" +
            "    secretsPath: /secret-store/proxy-model.json\n" +
            "\n" +
            "routing:\n" +
            "  - name: latency_and_error_based\n" +
            "    criteria:\n" +
            "      - latency_ms: \"< 200\"\n" +
            "      - error_rate_pct: \"< 1\"\n" +
            "    route_to: pool_default\n" +
            "  - name: fallback_if_issues\n" +
            "    criteria:\n" +
            "      - latency_ms: \">= 200\"\n" +
            "      - error_rate_pct: \">= 1\"\n" +
            "    route_to: pool_proxy\n" +
            "\n" +
            "fallbacks:\n" +
            "  - model: openrouter/moonshotai/kimi-k3\n" +
            "  - model: openai/gpt-5.6-luna\n" +
            "\n" +
            "logging:\n" +
            "  events:\n" +
            "    request_decisions: true\n" +
            "    memory_store_path: /memory/logs/model-routing.log\n" +
            "  retention_days: 14\n" +
            "\n" +
            "security:\n" +
            "  secrets_encryption: true\n" +
            "  access_control:\n" +
            "    - role: model-operator\n" +
            "      allow: [read, write]\n" +
            "    - role: monitor\n" +
            "      allow: [read]\n";

    public static void main(String[] args) throws Exception {
        String[] keys = loadApiKeys();

        runCommand(List.of("sudo", "mkdir", "-p", SECRETS_DIR));
        runCommand(List.of("sudo", "chmod", "750", SECRETS_DIR));
        runCommand(List.of("sudo", "chown", "openclaw:openclaw", SECRETS_DIR));

        writeWithSudoTee(
                SECRETS_DIR + "/default-model.json",
                "{ \"provider\": \"openrouter\", \"token\": \"" + keys[0] + "\" }\n");
        writeWithSudoTee(
                SECRETS_DIR + "/proxy-model.json",
                "{ \"provider\": \"openai\", \"token\": \"" + keys[1] + "\" }\n");

        runCommand(List.of(
                "sudo", "chmod", "600",
                SECRETS_DIR + "/default-model.json",
                SECRETS_DIR + "/proxy-model.json"));

        Files.write(
                Path.of(YAML_PATH),
                YAML_CONTENT.getBytes(StandardCharsets.UTF_8));

        System.out.println("=== ERLEDIGT ===");
        System.out.println("Secrets:");
        runCommand(List.of("sudo", "ls", "-la", SECRETS_DIR + "/"));
        System.out.println();
        System.out.println("YAML: " + YAML_PATH);
        runCommand(List.of("ls", "-la", YAML_PATH));
    }

    private static String[] loadApiKeys() throws IOException, InterruptedException {
        String command =
                "set -euo pipefail; " +
                "source " + ENV_PATH + "; " +
                "printf '\\036OPENCLAW_ENV_VALUES\\0%s\\0%s\\0' " +
                "\"$OPENROUTER_API_KEY\" \"$OPENAI_API_KEY\"";

        ProcessBuilder builder = new ProcessBuilder("/bin/bash", "-c", command);
        builder.redirectError(ProcessBuilder.Redirect.INHERIT);
        Process process = builder.start();

        try (var stdin = process.getOutputStream()) {
            // Das Shell-Kommando liest keine Standardeingabe.
        }

        byte[] output = process.getInputStream().readAllBytes();
        int exitCode = process.waitFor();

        byte[] marker = new byte[] {
                0x1e, 'O', 'P', 'E', 'N', 'C', 'L', 'A', 'W',
                '_', 'E', 'N', 'V', '_', 'V', 'A', 'L', 'U', 'E', 'S'
        };
        int markerIndex = indexOf(output, marker);

        if (markerIndex < 0) {
            System.out.write(output);
            System.out.flush();
            if (exitCode != 0) {
                throw new IOException("Fehler beim Laden der Umgebungsvariablen (Exit-Code " + exitCode + ")");
            }
            throw new IOException("Umgebungsvariablen konnten nicht gelesen werden");
        }

        System.out.write(output, 0, markerIndex);
        System.out.flush();

        if (exitCode != 0) {
            throw new IOException("Fehler beim Laden der Umgebungsvariablen (Exit-Code " + exitCode + ")");
        }

        int position = markerIndex + marker.length;
        if (position >= output.length || output[position++] != 0) {
            throw new IOException("Unerwartete Ausgabe beim Laden der Umgebungsvariablen");
        }

        String openRouterKey = readNullTerminated(output, position);
        position += openRouterKey.getBytes(StandardCharsets.UTF_8).length + 1;
        String openAiKey = readNullTerminated(output, position);

        return new String[] { openRouterKey, openAiKey };
    }

    private static String readNullTerminated(byte[] bytes, int start) throws IOException {
        int end = start;
        while (end < bytes.length && bytes[end] != 0) {
            end++;
        }
        if (end == bytes.length) {
            throw new IOException("Unerwartete Ausgabe beim Laden der Umgebungsvariablen");
        }
        return new String(bytes, start, end - start, StandardCharsets.UTF_8);
    }

    private static int indexOf(byte[] data, byte[] target) {
        outer:
        for (int i = 0; i <= data.length - target.length; i++) {
            for (int j = 0; j < target.length; j++) {
                if (data[i + j] != target[j]) {
                    continue outer;
                }
            }
            return i;
        }
        return -1;
    }

    private static void writeWithSudoTee(String path, String content)
            throws IOException, InterruptedException {
        ProcessBuilder builder = new ProcessBuilder("sudo", "tee", path);
        builder.redirectOutput(ProcessBuilder.Redirect.DISCARD);
        builder.redirectError(ProcessBuilder.Redirect.INHERIT);
        Process process = builder.start();
        try (var stdin = process.getOutputStream()) {
            stdin.write(content.getBytes(StandardCharsets.UTF_8));
        }
        checkExitCode(process, "sudo tee " + path);
    }

    private static void runCommand(List<String> command) throws IOException, InterruptedException {
        ProcessBuilder builder = new ProcessBuilder(command);
        builder.redirectOutput(ProcessBuilder.Redirect.INHERIT);
        builder.redirectError(ProcessBuilder.Redirect.INHERIT);
        Process process = builder.start();
        process.getOutputStream().close();
        checkExitCode(process, String.join(" ", command));
    }

    private static void checkExitCode(Process process, String command)
            throws IOException, InterruptedException {
        int exitCode = process.waitFor();
        if (exitCode != 0) {
            throw new IOException(command + " ist mit Exit-Code " + exitCode + " fehlgeschlagen");
        }
    }
}
