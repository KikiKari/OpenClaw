// abstraction-provenance: {"artifact_sha256": "4a4eda45fb148d1e0bb0121dab2141bb7022d81ace5352571f0e69daf2c2c50f", "source_sha256": "d3300ba4e9de67693d9b48d74a23cb8af1dbdb0cdb126acf48178f9d3b36b39a", "target_language": "java"}
// mobile-reauth.sh — portiert nach java
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/mobile-reauth.sh
// Erzeugt: 2026-12-03 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStreamReader;
import java.io.PrintWriter;
import java.util.Scanner;

public class MobileReauth {

    public static void main(String[] args) {
        String scriptDir = System.getProperty("user.dir");
        String authStatus = runClaudeAuthStatus(scriptDir);
        printAuthStatus(authStatus);

        if (authStatus.equals("OK")) {
            System.out.println("\u001B[32mAuth is valid!\u001B[0m");
            runClaudeAuthStatus(scriptDir, true);
            return;
        }

        if (authStatus.equals("CLAUDE_EXPIRING") || authStatus.equals("OPENCLAW_EXPIRING")) {
            System.out.println("\u001B[33mAuth is expiring soon.\u001B[0m");
            System.out.println();
        } else {
            System.out.println("\u001B[31mAuth needs refresh.\u001B[0m");
            System.out.println();
        }

        System.out.println("\u001B[36mInstructions:\u001B[0m");
        System.out.println();
        System.out.println("1. Open this URL on your phone:");
        System.out.println("   \u001B[36mhttps://console.anthropic.com/settings/api-keys\u001B[0m");
        System.out.println();
        System.out.println("2. Sign in if needed");
        System.out.println("3. Create a new API key or use existing 'Claude Code' key");
        System.out.println("4. Copy the key (starts with sk-ant-...)");
        System.out.println("5. When prompted below, paste the key");
        System.out.println();
        System.out.print("Press Enter when ready to continue...");
        Scanner scanner = new Scanner(System.in);
        scanner.nextLine();

        if (runSetupToken(scriptDir)) {
            System.out.println("\u001B[32mAuthentication successful!\u001B[0m");
            runClaudeAuthStatus(scriptDir, true);
            restartOpenclawService();
        } else {
            System.out.println("\u001B[31mAuthentication failed.\u001B[0m");
            System.out.println("Please try again or check the Claude Code documentation.");
            System.exit(1);
        }
    }

    private static String runClaudeAuthStatus(String scriptDir, boolean full) {
        try {
            Process process = Runtime.getRuntime().exec(scriptDir + "/claude-auth-status.sh", null, null);
            BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()));
            StringBuilder output = new StringBuilder();
            String line;
            while ((line = reader.readLine()) != null) {
                output.append(line).append("\n");
            }
            reader.close();
            process.waitFor();
            return output.toString().trim();
        } catch (IOException | InterruptedException e) {
            return "ERROR";
        }
    }

    private static void printAuthStatus(String authStatus) {
        System.out.println(authStatus);
    }

    private static boolean runSetupToken(String scriptDir) {
        try {
            Process process = Runtime.getRuntime().exec(scriptDir + "/claude setup-token", null, null);
            process.waitFor();
            return process.exitValue() == 0;
        } catch (IOException | InterruptedException e) {
            return false;
        }
    }

    private static void restartOpenclawService() {
        try {
            Process process = Runtime.getRuntime().exec("systemctl --user restart openclaw");
            process.waitFor();
        } catch (IOException | InterruptedException e) {
            // ignore
        }
    }
}
