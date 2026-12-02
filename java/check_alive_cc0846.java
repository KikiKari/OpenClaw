// abstraction-provenance: {"artifact_sha256": "81788abe1865fa7262331ae4186a5cc2ffe8a53aaf23c29b028cf3459bcb4f52", "source_sha256": "cc0846b5b7cd039e07cf8556c16bf6203d0b3f74068f6f2da7f81cc273bbf377", "target_language": "java"}
// check_alive.py — portiert nach java
// Quelle: python, OpenClaw@gateway2:tiktok-monitor/check_alive.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.net.HttpURLConnection;
import java.net.URL;
import java.time.Instant;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;
import java.util.regex.Pattern;

/**
 * check_alive.java — One-shot TikTok room liveness check.
 *
 * Standalone tool. Java port of the Python check_alive.py script.
 * Takes a numeric room_id, calls webcast/room/check_alive, prints the
 * result as a flat JSON object to stdout.
 *
 * Self-contained: no import of tt_live.py, no shared helpers.
 *
 * Usage:
 *   java check_alive <room_id>
 *
 * Exit codes:
 *   0  room is alive
 *   1  room is NOT alive (offline / ended)
 *   2  error: usage, validation, HTTP fetch, or parse failure
 *
 * stdout: one JSON object with these fields:
 *   room_id     (string, as passed in)
 *   alive       (bool)
 *   checked_at  (UTC ISO 8601, second precision)
 */
public class check_alive {

    // ---------------------------------------------------------------------------
    // Constants — match tt_live.py's values, intentionally duplicated to keep
    // this tool standalone. If tt_live.py's constants change, mirror them here.
    // ---------------------------------------------------------------------------

    private static final int REQUEST_TIMEOUT_SEC = 15;
    private static final String TT_AID = "1988";  // TikTok webcast app id

    private static final String USER_AGENT = 
        "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 " +
        "(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36";

    // ---------------------------------------------------------------------------
    // Helpers
    // ---------------------------------------------------------------------------

    /**
     * UTC ISO 8601 with trailing Z, second precision.
     */
    public static String now_iso() {
        return Instant.now().atOffset(ZoneOffset.UTC).format(DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss'Z'"));
    }

    /**
     * GET a URL via HttpURLConnection. Returns HttpResponse object.
     * Returns status 0 and empty body on URL/network/timeout errors.
     */
    public static class HttpResponse {
        public final int status;
        public final String body;

        public HttpResponse(int status, String body) {
            this.status = status;
            this.body = body;
        }
    }

    public static HttpResponse http_get(String urlString) {
        try {
            URL url = new URL(urlString);
            HttpURLConnection conn = (HttpURLConnection) url.openConnection();
            conn.setRequestMethod("GET");
            conn.setConnectTimeout(REQUEST_TIMEOUT_SEC * 1000);
            conn.setReadTimeout(REQUEST_TIMEOUT_SEC * 1000);
            conn.setRequestProperty("User-Agent", USER_AGENT);
            conn.setRequestProperty("Accept", "text/html,application/json,*/*");
            conn.setRequestProperty("Accept-Language", "en-US,en;q=0.9");
            conn.setRequestProperty("Referer", "https://www.tiktok.com/");

            int status = conn.getResponseCode();
            InputStream inputStream = (status >= 200 && status < 300) ? 
                conn.getInputStream() : conn.getErrorStream();

            if (inputStream == null) {
                return new HttpResponse(status, "");
            }

            StringBuilder responseBody = new StringBuilder();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(inputStream))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    responseBody.append(line);
                }
            }

            return new HttpResponse(status, responseBody.toString());
        } catch (IOException e) {
            return new HttpResponse(0, "");
        }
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
    public static Boolean check_alive(String roomId) {
        String url = "https://webcast.tiktok.com/webcast/room/check_alive/?aid=" + TT_AID + "&room_ids=" + roomId;
        HttpResponse response = http_get(url);

        if (response.status != 200 || response.body.isEmpty()) {
            return null;
        }

        try {
            // Simple JSON parsing without external libraries
            String json = response.body.trim();
            
            // Extract "data" array content
            int dataIndex = json.indexOf("\"data\"");
            if (dataIndex == -1) return null;
            
            int arrayStart = json.indexOf('[', dataIndex);
            if (arrayStart == -1) return null;
            
            int arrayEnd = findMatchingBracket(json, arrayStart);
            if (arrayEnd == -1) return null;
            
            String dataArrayContent = json.substring(arrayStart + 1, arrayEnd).trim();
            if (dataArrayContent.isEmpty()) return null;
            
            // Find first object in data array
            int objStart = dataArrayContent.indexOf('{');
            if (objStart == -1) return null;
            
            int objEnd = findMatchingBrace(dataArrayContent, objStart);
            if (objEnd == -1) return null;
            
            String firstObj = dataArrayContent.substring(objStart, objEnd + 1);
            
            // Check for "alive" field
            boolean hasAliveField = firstObj.contains("\"alive\"");
            if (!hasAliveField) return null;
            
            // Extract value after "alive":
            int aliveIndex = firstObj.indexOf("\"alive\"");
            int colonIndex = firstObj.indexOf(':', aliveIndex);
            if (colonIndex == -1) return null;
            
            // Skip whitespace after colon
            int valueStart = colonIndex + 1;
            while (valueStart < firstObj.length() && Character.isWhitespace(firstObj.charAt(valueStart))) {
                valueStart++;
            }
            
            if (valueStart >= firstObj.length()) return null;
            
            char firstChar = firstObj.charAt(valueStart);
            if (firstChar == 't' || firstChar == 'T') { // true
                return true;
            } else if (firstChar == 'f' || firstChar == 'F') { // false
                return false;
            } else if (Character.isDigit(firstChar) && firstChar != '0') {
                return true;
            } else if (firstChar == '0' || firstChar == 'f' || firstChar == 'F') {
                return false;
            }
            
            return null;
        } catch (Exception e) {
            return null;
        }
    }

    // Helper to find matching closing bracket ']'
    private static int findMatchingBracket(String str, int start) {
        int count = 1;
        for (int i = start + 1; i < str.length(); i++) {
            if (str.charAt(i) == '[') {
                count++;
            } else if (str.charAt(i) == ']') {
                count--;
                if (count == 0) {
                    return i;
                }
            }
        }
        return -1;
    }

    // Helper to find matching closing brace '}'
    private static int findMatchingBrace(String str, int start) {
        int count = 1;
        for (int i = start + 1; i < str.length(); i++) {
            if (str.charAt(i) == '{') {
                count++;
            } else if (str.charAt(i) == '}') {
                count--;
                if (count == 0) {
                    return i;
                }
            }
        }
        return -1;
    }

    // ---------------------------------------------------------------------------
    // main
    // ---------------------------------------------------------------------------

    public static void main(String[] args) {
        System.exit(run(args));
    }

    public static int run(String[] args) {
        if (args.length != 1) {
            System.err.println("usage: java check_alive <room_id>");
            return 2;
        }

        String roomId = args[0].trim();
        if (roomId.isEmpty() || !Pattern.matches("\\d+", roomId)) {
            System.err.printf("error: invalid room_id (must be numeric): %s%n", args[0]);
            return 2;
        }

        Boolean alive = check_alive(roomId);
        if (alive == null) {
            System.err.printf("error: failed to check room_id %s (HTTP, parse, or empty response)%n", roomId);
            return 2;
        }

        String output = String.format("{\n  \"room_id\": \"%s\",\n  \"alive\": %b,\n  \"checked_at\": \"%s\"\n}",
                                      roomId, alive, now_iso());
        System.out.println(output);
        return alive ? 0 : 1;
    }
}
