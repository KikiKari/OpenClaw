// abstraction-provenance: {"artifact_sha256": "9c8d4448182d6bd5b9f85a03609cecd7ec0f7880e207d9da5740a079daf991a8", "source_sha256": "b2b002bec47846f7cfa5b0d63d41193bca1173b893884b0339d8263cd9abbc6a", "target_language": "java"}
// check_alive.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:tiktok-monitor/check_alive.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Map;

public class CheckAlive {

    // Constants
    private static final int REQUEST_TIMEOUT_SEC = 15;
    private static final String TT_AID = "1988";
    private static final String USER_AGENT = 
        "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 " +
        "(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36";

    /**
     * UTC ISO 8601 with trailing Z, second precision.
     */
    public static String nowIso() {
        return Instant.now().atOffset(ZoneOffset.UTC)
                .format(DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss'Z'"));
    }

    /**
     * GET a URL via HttpURLConnection.
     * Returns [status, bodyBytes]
     * On network/timeout errors, returns [0, new byte[0]]
     */
    public static Object[] httpGet(String urlString) {
        HttpURLConnection connection = null;
        try {
            URL url = new URL(urlString);
            connection = (HttpURLConnection) url.openConnection();
            connection.setRequestMethod("GET");
            connection.setConnectTimeout(REQUEST_TIMEOUT_SEC * 1000);
            connection.setReadTimeout(REQUEST_TIMEOUT_SEC * 1000);
            connection.setRequestProperty("User-Agent", USER_AGENT);
            connection.setRequestProperty("Accept", "text/html,application/json,*/*");
            connection.setRequestProperty("Accept-Language", "en-US,en;q=0.9");
            connection.setRequestProperty("Referer", "https://www.tiktok.com/");

            int status = connection.getResponseCode();
            InputStream stream = (status >= 200 && status < 300) 
                    ? connection.getInputStream() 
                    : connection.getErrorStream();

            if (stream == null) {
                return new Object[]{status, new byte[0]};
            }

            byte[] body = readAllBytes(stream);
            return new Object[]{status, body};

        } catch (Exception e) {
            return new Object[]{0, new byte[0]};
        } finally {
            if (connection != null) {
                connection.disconnect();
            }
        }
    }

    private static byte[] readAllBytes(InputStream stream) throws IOException {
        StringBuilder sb = new StringBuilder();
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(stream, StandardCharsets.UTF_8))) {
            String line;
            while ((line = reader.readLine()) != null) {
                sb.append(line);
            }
        }
        return sb.toString().getBytes(StandardCharsets.UTF_8);
    }

    /**
     * Call webcast/room/check_alive for a single room_id.
     *
     * Endpoint:
     *   https://webcast.tiktok.com/webcast/room/check_alive/?aid=1988&room_ids=<id>
     *
     * Response shape:
     *   { "data": [ { "alive": bool, "room_id": int } ], "status_code": 0, ... }
     *
     * Returns:
     *   true   if data[0].alive is truthy
     *   false  if data[0] exists and alive is falsy
     *   null   on any failure (non-200, JSON decode error, empty data array)
     */
    public static Boolean checkAlive(String roomId) {
        String url = "https://webcast.tiktok.com/webcast/room/check_alive/?aid=" + TT_AID + "&room_ids=" + roomId;
        Object[] result = httpGet(url);
        int status = (Integer) result[0];
        byte[] bodyBytes = (byte[]) result[1];

        if (status != 200 || bodyBytes.length == 0) {
            return null;
        }

        String body = new String(bodyBytes, StandardCharsets.UTF_8);
        try {
            Map<String, Object> envelope = JsonParser.parse(body);

            @SuppressWarnings("unchecked")
            List<Map<String, Object>> items = (List<Map<String, Object>>) envelope.getOrDefault("data", List.of());

            if (items.isEmpty()) {
                return null;
            }

            Map<String, Object> first = items.get(0);
            if (first == null) {
                return null;
            }

            Object aliveObj = first.get("alive");
            return Boolean.TRUE.equals(aliveObj);

        } catch (Exception e) {
            return null;
        }
    }

    public static void main(String[] args) {
        System.exit(run(args));
    }

    public static int run(String[] args) {
        if (args.length != 2) {
            System.err.println("usage: check_alive.py <room_id>");
            return 2;
        }

        String roomId = args[1].trim();
        if (roomId.isEmpty() || !roomId.matches("\\d+")) {
            System.err.printf("error: invalid room_id (must be numeric): %s%n", args[1]);
            return 2;
        }

        Boolean alive = checkAlive(roomId);
        if (alive == null) {
            System.err.printf("error: failed to check room_id %s (HTTP, parse, or empty response)%n", roomId);
            return 2;
        }

        String jsonOutput = String.format(
            "{%n  \"room_id\": \"%s\",%n  \"alive\": %b,%n  \"checked_at\": \"%s\"%n}",
            roomId, alive, nowIso()
        );
        System.out.println(jsonOutput);

        return alive ? 0 : 1;
    }
}
