// abstraction-provenance: {"artifact_sha256": "30ea6b1e5675a96581e13616901f029684f4614b7bd45f0a8c2ffa423bbe4474", "source_sha256": "32acbaa2d9f84dca0c2fd8f987ab23e0153c0e63d20e7ee9c3e279058ab681c6", "target_language": "java"}
// termux-quick-auth.sh — portiert nach java
// Quelle: shell, Manager: termux-quick-auth.sh
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.List;

/**
 * Quick Auth Check - Minimal widget for Termux.
 *
 * One-tap: shows status toast.
 * If expired: directly opens auth URL.
 */
public final class TermuxQuickAuth {

    private static final String DEFAULT_SERVER = "l36";
    private static final String AUTH_URL = "https://console.anthropic.com/settings/api-keys";
    private static final String REAUTH_SCRIPT = "~/openclaw/scripts/mobile-reauth.sh";

    private static final String OK = "OK";
    private static final String EXPIRING_PREFIX = "EXPIRING";
    private static final String EXPIRED_PREFIX = "EXPIRED";
    private static final String MISSING_PREFIX = "MISSING";

    private static final String CONNECTION_ERROR = "Connection error";

    private static final String TOAST_AUTH_OK = "Auth OK";
    private static final String TOAST_EXPIRING = "Auth expiring soon - tap again if needed";
    private static final String TOAST_EXPIRED = "Auth expired - opening console...";
    private static final String TOAST_MISSING = "Auth expired - opening console...";
    private static final String TOAST_CONNECTION_ERROR = CONNECTION_ERROR;

    private static final String TITLE = "OpenClaw Re-Auth";
    private static final String CHANNEL = "openclaw-auth";

    public static void main(String[] args) {
        String server = args.length > 0 ? args[0] : System.getenv("OPENCLAW_SERVER");
        if (server == null || server.isEmpty()) {
            server = DEFAULT_SERVER;
        }

        String status = checkAuth(server);

        switch (status) {
            case OK:
                toast(TOAST_AUTH_OK);
                break;
            case EXPIRING_PREFIX + "*":
                vibrate(100);
                toast(TOAST_EXPIRING);
                break;
            case EXPIRED_PREFIX + "*":
            case MISSING_PREFIX + "*":
                vibrate(200);
                toast(TOAST_EXPIRED);
                openUrl(AUTH_URL);
                sleep(2000);
                notification(TITLE, "After getting key, run: ssh " + server + " '" + REAUTH_SCRIPT + "'", CHANNEL);
                break;
            default:
                toast(TOAST_CONNECTION_ERROR);
                break;
        }
    }

    /**
     * Runs the auth status check against the given server.
     *
     * @param server the OpenClaw server to query
     * @return the status string returned by the remote script, or an error message
     */
    private static String checkAuth(String server) {
        String command = "ssh -o ConnectTimeout=5 '" + server + "' '$HOME/openclaw/scripts/claude-auth-status.sh simple' 2>&1";
        try {
            Process process = Runtime.getRuntime().exec(command);
            try (BufferedReader reader = new BufferedReader(
                    new InputStreamReader(process.getInputStream(), StandardCharsets.UTF_8))) {
                StringBuilder result = new StringBuilder();
                String line;
                while ((line = reader.readLine()) != null) {
                    result.append(line).append('\n');
                }
                return result.toString().trim();
            }
        } catch (Exception e) {
            return "Connection error";
        }
    }

    private static void toast(String message) {
        // termux-toast -s "message"
        System.out.println("termux-toast -s \"" + message + "\"");
    }

    private static void vibrate(int durationMs) {
        // termux-vibrate -d durationMs
        System.out.println("termux-vibrate -d " + durationMs);
    }

    private static void openUrl(String url) {
        // termux-open-url url
        System.out.println("termux-open-url \"" + url + "\"");
    }

    private static void sleep(long millis) {
        try {
            Thread.sleep(millis);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }

    private static void notification(String title, String content, String channelId) {
        // termux-notification -t title -c content --id channelId
        System.out.println("termux-notification -t \"" + title + "\" -c \"" + content + "\" --id \"" + channelId + "\"");
    }

    private static boolean matches(String status, String prefix) {
        return status != null && status.startsWith(prefix);
    }
}
