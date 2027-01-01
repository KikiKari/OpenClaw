// abstraction-provenance: {"artifact_sha256": "8af1ac9eacfb6c304121c2cbd4208887bc4b8185cc25306775ed36c7a874d6ed", "source_sha256": "5a61490f9c6c3ae52acdce976cbcad0d09396f906ddb85d7ae357ab98e762893", "target_language": "java"}
// termux-sync-widget.sh — portiert nach java
// Quelle: shell, Manager: termux-sync-widget.sh
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStreamReader;
import java.util.concurrent.TimeUnit;

public class TermuxSyncWidget {

    public static void main(String[] args) {
        String server = System.getenv("OPENCLAW_SERVER");
        if (server == null || server.isEmpty()) {
            server = "l36";
        }

        try {
            System.out.println("Syncing OpenClaw auth..."); // termux-toast "Syncing OpenClaw auth..."

            ProcessBuilder pb = new ProcessBuilder("ssh", server, "/home/admin/openclaw/scripts/sync-claude-code-auth.sh");
            pb.redirectErrorStream(true);
            Process process = pb.start();

            StringBuilder resultOutput = new StringBuilder();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    resultOutput.append(line).append("\n");
                }
            }

            int exitCode = process.waitFor(10, TimeUnit.MINUTES); // SSH commands usually finish quickly

            if (exitCode == 0) {
                String expiry = extractExpiry(resultOutput.toString());
                
                System.out.println("OpenClaw synced! Expires:" + expiry); // termux-toast "OpenClaw synced! Expires:${EXPIRY}"
                
                // Optional: restart openclaw service
                try {
                    ProcessBuilder restartPb = new ProcessBuilder("ssh", server, "systemctl --user restart openclaw");
                    restartPb.redirectErrorStream(true);
                    Process restartProcess = restartPb.start();
                    restartProcess.waitFor(5, TimeUnit.SECONDS); // Ignore errors silently as per 2>/dev/null
                } catch (Exception e) {
                    // Silently ignore restart failure
                }
            } else {
                System.out.println("Sync failed: " + resultOutput.toString()); // termux-toast "Sync failed: ${RESULT}"
            }

        } catch (IOException | InterruptedException e) {
            e.printStackTrace();
        }
    }

    private static String extractExpiry(String output) {
        if (output == null || output.isEmpty()) {
            return "";
        }
        
        // Find the line containing "Token expires:"
        for (String line : output.split("\\n")) {
            if (line.contains("Token expires:")) {
                // Extract everything after "Token expires:"
                int startIndex = line.indexOf("Token expires:") + "Token expires:".length();
                String value = line.substring(startIndex).trim();
                return value;
            }
        }
        return "";
    }
}
