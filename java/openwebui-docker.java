// abstraction-provenance: {"artifact_sha256": "fa49005c818e9dc1a62bc9f745a1e0d5f73b9f00e1a863bd6e7a7d50147d8d9d", "source_sha256": "279637fdec65d44b47dadcca38750281eeb9b47498494d8f0420116e5c87a124", "target_language": "java"}
// openwebui-docker.sh — portiert nach java
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/e2e/openwebui-docker.sh
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStreamReader;
import java.io.PrintWriter;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.util.HashMap;
import java.util.Map;

public class OpenWebUI {

    public static void main(String[] args) throws IOException, InterruptedException {
        // Konfiguration
        String imageName = "openclaw-openwebui-e2e";
        String openWebuiImage = "ghcr.io/open-webui/open-webui:v0.8.10";
        String model = "openai/gpt-4.1-mini";
        String promptNonce = "OPENWEBUI_DOCKER_E2E_" + System.currentTimeMillis() + "$$";
        String prompt = "Reply with exactly this token and nothing else: " + promptNonce;
        int port = 18789;
        int webuiPort = 8080;
        String token = "openwebui-e2e-" + System.currentTimeMillis() + "$$";
        String adminEmail = "openwebui-e2e@example.com";
        String adminPassword = "OpenWebUI-E2E-Password-" + System.currentTimeMillis() + "$$";
        String netName = "openclaw-openwebui-e2e-$$$";
        String gwName = "openclaw-openwebui-gateway-$$$";
        String owName = "openclaw-openwebui-$$$";

        String openaiApiKeyValue = System.getenv("OPENAI_API_KEY");
        if (openaiApiKeyValue == null || openaiApiKeyValue.isEmpty()) {
            System.out.println("OPENAI_API_KEY is required for the Open WebUI Docker smoke.");
            System.exit(2);
        }

        String openaiBaseUrlValue = System.getenv("OPENAI_BASE_URL");
        if (openaiBaseUrlValue == null || openaiBaseUrlValue.isEmpty()) {
            openaiBaseUrlValue = "https://api.openai.com/v1";
        }

        // Vorbereitung
        Map<String, String> env = new HashMap<>();
        env.put("OPENCLAW_GATEWAY_TOKEN", token);
        env.put("OPENCLAW_OPENWEBUI_MODEL", model);
        env.put("OPENAI_API_KEY", openaiApiKeyValue);
        env.put("OPENAI_BASE_URL", openaiBaseUrlValue);
        env.put("OPENCLAW_CONFIG_BATCH_PATH", "/tmp/openclaw-openwebui-config.XXXXXX.json");

        // Docker-Image erstellen
        ProcessBuilder pb = new ProcessBuilder("docker", "build", "-t", imageName, "-f", "/app/scripts/e2e/Dockerfile", "/app");
        pb.redirectErrorStream(true);
        pb.start();

        // Docker-Image holen
        pb = new ProcessBuilder("docker", "pull", openWebuiImage);
        pb.redirectErrorStream(true);
        pb.start();

        // Netzwerk erstellen
        pb = new ProcessBuilder("docker", "network", "create", netName);
        pb.redirectErrorStream(true);
        pb.start();

        // Gateway starten
        pb = new ProcessBuilder("docker", "run", "-d", "--name", gwName, "--network", netName, "-e", "OPENCLAW_GATEWAY_TOKEN=" + token, "-e", "OPENCLAW_OPENWEBUI_MODEL=" + model, "-e", "OPENAI_API_KEY=" + openaiApiKeyValue, "-e", "OPENAI_BASE_URL=" + openaiBaseUrlValue, imageName);
        pb.redirectErrorStream(true);
        pb.start();

        // Gateway warten
        int gatewayReady = 0;
        for (int i = 1; i <= 60; i++) {
            if (dockerInspect(gwName, "State.Running") != null) {
                gatewayReady = 1;
                break;
            }
            try {
                Thread.sleep(1000);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            }
        }

        if (gatewayReady != 1) {
            System.out.println("Gateway failed to start");
            dockerLogs(gwName);
            System.exit(1);
        }

        // Open WebUI starten
        pb = new ProcessBuilder("docker", "run", "-d", "--name", owName, "--network", netName, "-e", "ENV=prod", "-e", "WEBUI_NAME=OpenClaw E2E", "-e", "WEBUI_SECRET_KEY=openclaw-openwebui-e2e-secret", "-e", "OFFLINE_MODE=True", "-e", "ENABLE_VERSION_UPDATE_CHECK=False", "-e", "ENABLE_PERSISTENT_CONFIG=False", "-e", "ENABLE_OLLAMA_API=False", "-e", "ENABLE_OPENAI_API=True", "-e", "OPENAI_API_BASE_URLS=http://$GW_NAME:$PORT/v1", "-e", "OPENAI_API_KEY=" + token, "-e", "OPENAI_API_KEYS=" + token, "-e", "RAG_EMBEDDING_MODEL_AUTO_UPDATE=False", "-e", "RAG_RERANKING_MODEL_AUTO_UPDATE=False", "-e", "WEBUI_ADMIN_EMAIL=" + adminEmail, "-e", "WEBUI_ADMIN_PASSWORD=" + adminPassword, "-e", "WEBUI_ADMIN_NAME=OpenClaw E2E", "-e", "ENABLE_SIGNUP=False", "-e", "DEFAULT_MODELS=openclaw/default", openWebuiImage);
        pb.redirectErrorStream(true);
        pb.start();

        // Open WebUI warten
        int owReady = 0;
        for (int i = 1; i <= 90; i++) {
            if (dockerInspect(owName, "State.Running") != null) {
                owReady = 1;
                break;
            }
            try {
                Thread.sleep(1000);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            }
        }

        if (owReady != 1) {
            System.out.println("Open WebUI failed to start");
            dockerLogs(owName);
            System.exit(1);
        }

        // Open WebUI -> OpenClaw smoke starten
        pb = new ProcessBuilder("docker", "exec", "-e", "OPENWEBUI_BASE_URL=http://$OW_NAME:$WEBUI_PORT", "-e", "OPENWEBUI_ADMIN_EMAIL=" + adminEmail, "-e", "OPENWEBUI_ADMIN_PASSWORD=" + adminPassword, "-e", "OPENWEBUI_EXPECTED_NONCE=" + promptNonce, "-e", "OPENWEBUI_PROMPT=" + prompt, gwName, "/app/scripts/e2e/openwebui-probe.mjs");
        pb.redirectErrorStream(true);
        pb.start();

        // Open WebUI probe ausführen
        try {
            BufferedReader reader = new BufferedReader(new InputStreamReader(dockerExec(gwName, "/tmp/openwebui-probe.log")));
            StringBuilder builder = new StringBuilder();
            String line;
            while ((line = reader.readLine()) != null) {
                builder.append(line).append("\n");
            }
            reader.close();
            if (builder.toString().isEmpty()) {
                System.out.println("Open WebUI probe failed; gateway log tail:");
                dockerExec(gwName, "tail -n 200 /tmp/openwebui-gateway.log");
                System.out.println("Open WebUI container logs:");
                dockerLogs(owName);
                System.exit(1);
            }
        } catch (IOException | InterruptedException e) {
            System.out.println("Open WebUI probe failed");
            dockerExec(gwName, "tail -n 200 /tmp/openwebui-gateway.log");
            dockerLogs(owName);
            System.exit(1);
        }

        System.out.println("OK");
    }

    // Docker-Inspect
    public static String dockerInspect(String containerName, String state) throws IOException {
        ProcessBuilder pb = new ProcessBuilder("docker", "inspect", containerName, "-f", "{\"" + state + "\":true}");
        pb.redirectErrorStream(true);
        pb.start();
        BufferedReader reader = new BufferedReader(new InputStreamReader(pb.getInputStream()));
        StringBuilder builder = new StringBuilder();
        String line;
        while ((line = reader.readLine()) != null) {
            builder.append(line).append("\n");
        }
        reader.close();
        return builder.toString();
    }

    // Docker-Exec
    public static String dockerExec(String containerName, String command) throws IOException {
        ProcessBuilder pb = new ProcessBuilder("docker", "exec", containerName, command);
        pb.redirectErrorStream(true);
        pb.start();
        BufferedReader reader = new BufferedReader(new InputStreamReader(pb.getInputStream()));
        StringBuilder builder = new StringBuilder();
        String line;
        while ((line = reader.readLine()) != null) {
            builder.append(line).append("\n");
        }
        reader.close();
        return builder.toString();
    }

    // Docker-Logs
    public static String dockerLogs(String containerName) throws IOException {
        ProcessBuilder pb = new ProcessBuilder("docker", "logs", containerName);
        pb.redirectErrorStream(true);
        pb.start();
        BufferedReader reader = new BufferedReader(new InputStreamReader(pb.getInputStream()));
        StringBuilder builder = new StringBuilder();
        String line;
        while ((line = reader.readLine()) != null) {
            builder.append(line).append("\n");
        }
        reader.close();
        return builder.toString();
    }
}
