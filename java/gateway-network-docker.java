// abstraction-provenance: {"artifact_sha256": "79f5376305397f9601edda8c75742453bf0575c76b1ec1bbac11894581a145c9", "source_sha256": "b9f9f7d077816c22c00e1b63104179e775df75e2d0c7148a2b5af200ff8a17a6", "target_language": "java"}
// gateway-network-docker.sh — portiert nach java
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/e2e/gateway-network-docker.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.io.IOException;
import java.util.UUID;
import java.util.concurrent.TimeUnit;
import java.util.function.Predicate;

public class GatewayNetworkDocker {

    private static final String IMAGE_NAME = "openclaw-gateway-network-e2e";
    private static final int PORT = 18789;

    public static void main(String[] args) {
        // Generates a unique token and network name similar to shell script's $$
        String token = "e2e-" + System.currentTimeMillis() + "-" + UUID.randomUUID().toString().substring(0, 8);
        String netName = "openclaw-net-e2e-" + UUID.randomUUID().toString().substring(0, 8);
        String gwName = "openclaw-gateway-e2e-" + UUID.randomUUID().toString().substring(0, 8);

        // Cleanup hook (simulated by running cleanup before exit in a real application,
        // but here we rely on the main flow to manage resources or assume external cleanup if needed)
        // For this direct port, we'll manage cleanup explicitly if an error occurs.

        try {
            System.out.println("Building Docker image...");
            runLogged("gateway-network-build", "docker build -t " + IMAGE_NAME + " -f " + "scripts/e2e/Dockerfile" + " " + ".");

            System.out.println("Creating Docker network...");
            executeCommand("docker network create " + netName);

            System.out.println("Starting gateway container...");
            String runCommand = String.format(
                    "docker run -d --name %s --network %s -e \"OPENCLAW_GATEWAY_TOKEN=%s\" -e \"OPENCLAW_SKIP_CHANNELS=1\" -e \"OPENCLAW_SKIP_GMAIL_WATCHER=1\" -e \"OPENCLAW_SKIP_CRON=1\" -e \"OPENCLAW_SKIP_CANVAS_HOST=1\" %s bash -lc \"set -euo pipefail; entry=dist/index.mjs; [ -f \\\"$entry\\\" ] || entry=dist/index.js; node \\\"$entry\\\" config set gateway.controlUi.enabled false >/dev/null; node \\\"$entry\\\" gateway --port %d --bind lan --allow-unconfigured > /tmp/gateway-net-e2e.log 2>&1\"",
                    gwName, netName, token, IMAGE_NAME, PORT);
            executeCommand(runCommand);

            System.out.println("Waiting for gateway to come up...");
            if (!waitForGatewayReady(gwName, PORT, netName)) {
                System.err.println("Gateway failed to start");
                handleGatewayFailure(gwName, PORT);
                cleanup(gwName, netName);
                System.exit(1);
            }

            System.out.println("Running client container (connect + health)...");
            String clientCommand = String.format(
                    "docker run --rm --network %s -e \"GW_URL=ws://%s:%d\" -e \"GW_TOKEN=%s\" %s bash -lc \"node --import tsx - <<'NODE'\\nimport { WebSocket } from \\\"ws\\\";\\nimport { PROTOCOL_VERSION } from \\\"./src/gateway/protocol/index.ts\\\";\\n\\nconst url = process.env.GW_URL;\\nconst token = process.env.GW_TOKEN;\\nif (!url || !token) throw new Error(\\\"missing GW_URL/GW_TOKEN\\\");\\n\\nconst ws = new WebSocket(url);\\nawait new Promise((resolve, reject) => {\\n  const t = setTimeout(() => reject(new Error(\\\"ws open timeout\\\")), 5000);\\n  ws.once(\\\"open\\\", () => {\\n    clearTimeout(t);\\n    resolve();\\n  });\\n});\\n\\nfunction onceFrame(filter, timeoutMs = 5000) {\\n  return new Promise((resolve, reject) => {\\n    const t = setTimeout(() => reject(new Error(\\\"timeout\\\")), timeoutMs);\\n    const handler = (data) => {\\n      const obj = JSON.parse(String(data));\\n      if (!filter(obj)) return;\\n      clearTimeout(t);\\n      ws.off(\\\"message\\\", handler);\\n      resolve(obj);\\n    };\\n    ws.on(\\\"message\\\", handler);\\n  });\\n}\\n\\nws.send(\\n  JSON.stringify({\\n    type: \\\"req\\\",\\n    id: \\\"c1\\\",\\n    method: \\\"connect\\\",\\n    params: {\\n      minProtocol: PROTOCOL_VERSION,\\n      maxProtocol: PROTOCOL_VERSION,\\n      client: {\\n        id: \\\"test\\\",\\n        displayName: \\\"docker-net-e2e\\\",\\n        version: \\\"dev\\\",\\n        platform: process.platform,\\n        mode: \\\"test\\\",\\n	      },\\n	      caps: [],\\n	      auth: { token },\\n	    },\\n	  }),\\n			);\\n		const connectRes = await onceFrame((o) => o?.type === \\\"res\\\" && o?.id === \\\"c1\\\");\\n		if (!connectRes.ok) throw new Error(\\\"connect failed: \\\" + (connectRes.error?.message ?? \\\"unknown\\\"));\\n\\n		ws.close();\\n		console.log(\\\"ok\\\");\\nNODE\"",
                    netName, gwName, PORT, token, IMAGE_NAME);

            executeCommand(clientCommand);

            System.out.println("OK");

        } catch (Exception e) {
            System.err.println("An error occurred: " + e.getMessage());
            cleanup(gwName, netName);
            System.exit(1);
        }
    }

    /**
     * Executes a shell command and streams output to System.out/System.err.
     * @param command The command to execute.
     */
    private static void executeCommand(String command) throws IOException, InterruptedException {
        System.out.println("Executing: " + command);
        Process process = Runtime.getRuntime().exec(new String[]{"/bin/sh", "-c", command});

        // Stream stdout
        new Thread(() -> {
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    System.out.println(line);
                }
            } catch (IOException e) {
                e.printStackTrace();
            }
        }).start();

        // Stream stderr
        new Thread(() -> {
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getErrorStream()))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    System.err.println(line);
                }
            } catch (IOException e) {
                e.printStackTrace();
            }
        }).start();

        int exitCode = process.waitFor();
        if (exitCode != 0) {
            throw new IOException("Command failed with exit code: " + exitCode);
        }
    }

    /**
     * Simulates the run_logged function by executing the command and logging it.
     */
    private static void runLogged(String context, String command) throws IOException, InterruptedException {
        System.out.println("--- [LOGGED] " + context + " ---");
        executeCommand(command);
        System.out.println("--- [END LOGGED] " + context + " ---");
    }

    /**
     * Waits for the gateway container to be running and listening on the specified port.
     * @return true if ready, false otherwise.
     */
    private static boolean waitForGatewayReady(String gwName, int port, String netName) throws IOException, InterruptedException {
        for (int i = 0; i < 40; i++) {
            // Check if container is running
            String isRunningCommand = String.format("docker inspect -f '{{.State.Running}}' %s 2>/dev/null || echo false", gwName);
            String isRunning = executeCommand(isRunningCommand).trim();

            if (!"true".equalsIgnoreCase(isRunning)) {
                // Container is not running, break early
                return false;
            }

            // Check for connection using netcat/nc equivalent logic (simulated via exec)
            // The shell script uses a complex exec command to test connectivity.
            // We replicate the logic: try to connect to 127.0.0.1:PORT inside the container.
            String connectionTestCommand = String.format(
                    "docker exec %s bash -lc \"node --input-type=module -e 'import net from \\\"node:net\\\"; const socket = net.createConnection({ host: \\\"127.0.0.1\\\", port: %d }); const timeout = setTimeout(() => { socket.destroy(); process.exit(1); }, 400); socket.on(\\\"connect\\\", () => { clearTimeout(timeout); socket.end(); process.exit(0); }); socket.on(\\\"error\\\", () => { clearTimeout(timeout); process.exit(1); });'\"",
                    gwName, port);

            try {
                Process p = Runtime.getRuntime().exec(new String[]{"/bin/sh", "-c", connectionTestCommand});
                int exitCode = p.waitFor();
                if (exitCode == 0) {
                    return true; // Connection successful
                }
            } catch (IOException | InterruptedException e) {
                // Ignore transient errors during connection test
            }

            // Check log file for "listening on ws://"
            String logCheckCommand = String.format("docker exec %s bash -lc \"grep -q \\\"listening on ws://\\\" /tmp/gateway-net-e2e.log 2>/dev/null\"", gwName);
            try {
                Process p = Runtime.getRuntime().exec(new String[]{"/bin/sh", "-c", logCheckCommand});
                int exitCode = p.waitFor();
                if (exitCode == 0) {
                    return true; // Log message found
                }
            } catch (IOException | InterruptedException e) {
                // Ignore transient errors during log check
            }

            try {
                Thread.sleep(500);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                return false;
            }
        }
        return false;
    }

    /**
     * Handles the failure case by inspecting logs.
     */
    private static void handleGatewayFailure(String gwName, int port) throws IOException, InterruptedException {
        System.out.println("Attempting to retrieve logs for failed gateway...");
        // Try tailing the log file first
        String logTailCommand = String.format("docker exec %s bash -lc \"tail -n 80 /tmp/gateway-net-e2e.log\"", gwName);
        try {
            executeCommand(logTailCommand);
        } catch (Exception e) {
            // Fallback to docker logs
            System.out.println("Falling back to docker logs...");
            String dockerLogsCommand = String.format("docker logs %s 2>&1 | tail -n 120", gwName);
            executeCommand(dockerLogsCommand);
        }
    }

    /**
     * Cleans up the running container and network.
     */
    private static void cleanup(String gwName, String netName) {
        System.out.println("Running cleanup...");
        try {
            // docker rm -f "$GW_NAME" >/dev/null 2>&1 || true
            executeCommand("docker rm -f " + gwName + " >/dev/null 2>&1");
            // docker network rm "$NET_NAME" >/dev/null 2>&1 || true
            executeCommand("docker network rm " + netName + " >/dev/null 2>&1");
        } catch (Exception e) {
            System.err.println("Cleanup failed: " + e.getMessage());
        }
    }
}
