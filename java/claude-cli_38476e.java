// abstraction-provenance: {"artifact_sha256": "17e3a58cf3aaa47067bf3dbfd953c50ac0f58b6d962e776403d02db5e48088d2", "source_sha256": "38476e9a299fa7e2f81820028a4b70ddb0e2fc16410a97cd30c4d688dca56843", "target_language": "java"}
// claude-cli.js — portiert nach java
// Quelle: javascript, OpenClaw@gateway2:tools/claude-cli.js
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

public class ClaudeCli {
    private static final String DEFAULT_MODEL = "claude-haiku-4-5";
    private static final String API_URL = "https://api.anthropic.com/v1/messages";

    public static void main(String[] args) {
        String apiKey = System.getenv("ANTHROPIC_API_KEY");
        if (apiKey == null || apiKey.isEmpty()) {
            System.err.println("Error: ANTHROPIC_API_KEY environment variable is required");
            System.exit(1);
        }

        String model = System.getenv("CLAUDE_MODEL");
        if (model == null || model.isEmpty()) {
            model = DEFAULT_MODEL;
        }

        String prompt = "";
        int fileIndex = -1;
        for (int i = 0; i < args.length; i++) {
            if (args[i].equals("--file") || args[i].equals("-f")) {
                fileIndex = i;
                break;
            }
        }

        if (fileIndex >= 0) {
            if (fileIndex + 1 >= args.length) {
                System.err.println("Error: No file specified");
                System.exit(1);
            }
            String filePath = args[fileIndex + 1];
            try {
                prompt = new String(Files.readAllBytes(Paths.get(filePath)), StandardCharsets.UTF_8);
            } catch (IOException e) {
                System.err.println("Error: " + e.getMessage());
                System.exit(1);
            }
        } else if (args.length > 0) {
            prompt = String.join(" ", args);
        } else if (System.console() == null) {
            try {
                ByteArrayOutputStream out = new ByteArrayOutputStream();
                byte[] buffer = new byte[8192];
                int n;
                while ((n = System.in.read(buffer)) != -1) {
                    out.write(buffer, 0, n);
                }
                prompt = out.toString(StandardCharsets.UTF_8);
            } catch (IOException e) {
                System.err.println("Error: " + e.getMessage());
                System.exit(1);
            }
        }

        if (prompt.trim().isEmpty()) {
            System.err.println("Error: No prompt provided");
            System.err.println("Usage: claude-cli \"your question\"");
            System.exit(1);
        }

        try {
            String responseBody = callApi(apiKey, model, prompt);
            Object parsed = Json.parse(responseBody);
            String text = extractText(parsed);
            System.out.println(text);
        } catch (Exception e) {
            System.err.println("Error: " + e.getMessage());
            System.exit(1);
        }
    }

    private static String callApi(String apiKey, String model, String prompt)
            throws IOException, InterruptedException {
        String body = "{\"model\":" + Json.quote(model)
                + ",\"max_tokens\":4096,\"messages\":[{\"role\":\"user\",\"content\":"
                + Json.quote(prompt) + "}]}";

        HttpClient client = HttpClient.newHttpClient();
        HttpRequest request = HttpRequest.newBuilder()
                .uri(URI.create(API_URL))
                .header("x-api-key", apiKey)
                .header("anthropic-version", "2023-06-01")
                .header("content-type", "application/json")
                .POST(HttpRequest.BodyPublishers.ofString(body, StandardCharsets.UTF_8))
                .build();

        HttpResponse<String> response = client.send(
                request, HttpResponse.BodyHandlers.ofString(StandardCharsets.UTF_8));

        if (response.statusCode() < 200 || response.statusCode() >= 300) {
            String message = response.body();
            try {
                Object err = Json.parse(response.body());
                if (err instanceof Map) {
                    Object error = ((Map<?, ?>) err).get("error");
                    if (error instanceof Map) {
                        Object m = ((Map<?, ?>) error).get("message");
                        if (m instanceof String) {
                            message = (String) m;
                        }
                    }
                }
            } catch (Exception ignored) {
            }
            throw new IOException(message);
        }

        return response.body();
    }

    private static String extractText(Object parsed) {
        if (!(parsed instanceof Map)) {
            return "";
        }
        Object content = ((Map<?, ?>) parsed).get("content");
        if (!(content instanceof List)) {
            return "";
        }
        List<String> parts = new ArrayList<>();
        for (Object item : (List<?>) content) {
            if (item instanceof Map) {
                Map<?, ?> map = (Map<?, ?>) item;
                if ("text".equals(map.get("type"))) {
                    Object text = map.get("text");
                    if (text instanceof String) {
                        parts.add((String) text);
                    }
                }
            }
        }
        return String.join("\n", parts);
    }

    static final class Json {
        private final String source;
        private int index;

        private Json(String source) {
            this.source = source;
        }

        static Object parse(String source) {
            Json parser = new Json(source);
            parser.skipWhitespace();
            Object value = parser.parseValue();
            parser.skipWhitespace();
            if (parser.index != source.length()) {
                throw new IllegalArgumentException("Unexpected trailing characters");
            }
            return value;
        }

        private void skipWhitespace() {
            while (index < source.length() && Character.isWhitespace(source.charAt(index))) {
                index++;
            }
        }

        private Object parseValue() {
            if (index >= source.length()) {
                throw new IllegalArgumentException("Unexpected end of JSON");
            }
            char c = source.charAt(index);
            switch (c) {
                case '{':
                    return parseObject();
                case '[':
                    return parseArray();
                case '"':
                    return parseString();
                case 't':
                    expect("true");
                    return Boolean.TRUE;
                case 'f':
                    expect("false");
                    return Boolean.FALSE;
                case 'n':
                    expect("null");
                    return null;
                default:
                    return parseNumber();
            }
        }

        private Map<String, Object> parseObject() {
            Map<String, Object> map = new LinkedHashMap<>();
            index++;
            skipWhitespace();
            if (index < source.length() && source.charAt(index) == '}') {
                index++;
                return map;
            }
            while (true) {
                skipWhitespace();
                if (index >= source.length() || source.charAt(index) != '"') {
                    throw new IllegalArgumentException("Expected string key");
                }
                String key = parseString();
                skipWhitespace();
                if (index >= source.length() || source.charAt(index) != ':') {
                    throw new IllegalArgumentException("Expected ':'");
                }
                index++;
                skipWhitespace();
                Object value = parseValue();
                map.put(key, value);
                skipWhitespace();
                if (index >= source.length()) {
                    throw new IllegalArgumentException("Unexpected end of object");
                }
                char c = source.charAt(index++);
                if (c == '}') {
                    return map;
                }
                if (c != ',') {
                    throw new IllegalArgumentException("Expected ',' or '}'");
                }
            }
        }

        private List<Object> parseArray() {
            List<Object> list = new ArrayList<>();
            index++;
            skipWhitespace();
            if (index < source.length() && source.charAt(index) == ']') {
                index++;
                return list;
            }
            while (true) {
                skipWhitespace();
                list.add(parseValue());
                skipWhitespace();
                if (index >= source.length()) {
                    throw new IllegalArgumentException("Unexpected end of array");
                }
                char c = source.charAt(index++);
                if (c == ']') {
                    return list;
                }
                if (c != ',') {
                    throw new IllegalArgumentException("Expected ',' or ']'");
                }
            }
        }

        private String parseString() {
            StringBuilder sb = new StringBuilder();
            index++;
            while (index < source.length()) {
                char c = source.charAt(index++);
                if (c == '"') {
                    return sb.toString();
                }
                if (c == '\\') {
                    if (index >= source.length()) {
                        throw new IllegalArgumentException("Unterminated escape");
                    }
                    char e = source.charAt(index++);
                    switch (e) {
                        case '"':
                            sb.append('"');
                            break;
                        case '\\':
                            sb.append('\\');
                            break;
                        case '/':
                            sb.append('/');
                            break;
                        case 'b':
                            sb.append('\b');
                            break;
                        case 'f':
                            sb.append('\f');
                            break;
                        case 'n':
                            sb.append('\n');
                            break;
                        case 'r':
                            sb.append('\r');
                            break;
                        case 't':
                            sb.append('\t');
                            break;
                        case 'u':
                            if (index + 4 > source.length()) {
                                throw new IllegalArgumentException("Invalid unicode escape");
                            }
                            int codePoint = Integer.parseInt(source.substring(index, index + 4), 16);
                            sb.append((char) codePoint);
                            index += 4;
                            break;
                        default:
                            throw new IllegalArgumentException("Invalid escape: \\" + e);
                    }
                } else {
                    sb.append(c);
                }
            }
            throw new IllegalArgumentException("Unterminated string");
        }

        private Object parseNumber() {
            int start = index;
            if (index < source.length()
                    && (source.charAt(index) == '-' || source.charAt(index) == '+')) {
                index++;
            }
            while (index < source.length()) {
                char c = source.charAt(index);
                if (Character.isDigit(c) || c == '.' || c == 'e' || c == 'E' || c == '+' || c == '-') {
                    index++;
                } else {
                    break;
                }
            }
            String number = source.substring(start, index);
            if (number.isEmpty()) {
                throw new IllegalArgumentException("Invalid number");
            }
            if (number.contains(".") || number.contains("e") || number.contains("E")) {
                return Double.parseDouble(number);
            }
            try {
                return Long.parseLong(number);
            } catch (NumberFormatException e) {
                return Double.parseDouble(number);
            }
        }

        private void expect(String word) {
            if (!source.startsWith(word, index)) {
                throw new IllegalArgumentException("Expected " + word);
            }
            index += word.length();
        }

        static String quote(String value) {
            StringBuilder sb = new StringBuilder("\"");
            for (int i = 0; i < value.length(); i++) {
                char c = value.charAt(i);
                switch (c) {
                    case '"':
                        sb.append("\\\"");
                        break;
                    case '\\':
                        sb.append("\\\\");
                        break;
                    case '\b':
                        sb.append("\\b");
                        break;
                    case '\f':
                        sb.append("\\f");
                        break;
                    case '\n':
                        sb.append("\\n");
                        break;
                    case '\r':
                        sb.append("\\r");
                        break;
                    case '\t':
                        sb.append("\\t");
                        break;
                    default:
                        if (c < 0x20) {
                            sb.append(String.format("\\u%04x", (int) c));
                        } else {
                            sb.append(c);
                        }
                }
            }
            sb.append('"');
            return sb.toString();
        }
    }
}
