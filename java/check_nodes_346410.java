// abstraction-provenance: {"artifact_sha256": "3457f016ca73c09baac0395cb0438afb180dd6c3cf5667401ac25db9f3755af1", "source_sha256": "346410da3c81dbcb8b9af0c9eb9c7f689cacedfa73123affe743e6334789d4ed", "target_language": "java"}
// check_nodes.py — portiert nach java
// Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/check_nodes.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.TimeUnit;

public class CheckNodes {
    private static final Map<String, Map<String, Object>> NODES = new LinkedHashMap<>();
    private static final Map<String, Set<String>> NODE_NAMES = new LinkedHashMap<>();

    static {
        NODES.put("node1", config("always_available", true, "capacity", "medium", "priority", 3, "description", "Gateway"));
        NODES.put("node2", config("always_available", false, "capacity", "high", "priority", 1, "description", "ARM Server"));
        NODES.put("node3", config("always_available", false, "capacity", "medium", "priority", 4, "description", "AMD Server"));
        NODES.put("node4", config("always_available", false, "capacity", "low", "priority", 5, "device", "Redmi Note 11S"));
        NODES.put("node5", config("always_available", false, "capacity", "high", "priority", 2, "device", "openclaw-node5-abstractions (Lenovo)"));
        NODES.put("node6", config("always_available", false, "device", "Lenovo (Docker)"));

        NODE_NAMES.put("node2", Set.of("openclaw-node2", "arm64-node", "v2202604104722449961",
                "v2202604104722449961.taild25fea.ts.net", "100.82.198.122"));
        NODE_NAMES.put("node3", Set.of("openclaw-node3", "openclaw-node3.taild25fea.ts.net", "100.73.154.125"));
        NODE_NAMES.put("node4", Set.of("openclaw-node4", "redmi-note-11s", "redmi-note-11s.taild25fea.ts.net", "100.94.134.39"));
        NODE_NAMES.put("node5", Set.of("openclaw-node5-abstractions",
                "7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202"));
        NODE_NAMES.put("node6", Set.of("openclaw-node6"));
    }

    private static Map<String, Object> config(Object... pairs) {
        Map<String, Object> result = new LinkedHashMap<>();
        for (int i = 0; i < pairs.length; i += 2) {
            result.put((String) pairs[i], pairs[i + 1]);
        }
        return result;
    }

    private static String pythonString(Object value) {
        if (value == null) {
            return "None";
        }
        if (Boolean.TRUE.equals(value)) {
            return "True";
        }
        if (Boolean.FALSE.equals(value)) {
            return "False";
        }
        return String.valueOf(value);
    }

    private static Map<String, Boolean> fetchNodeStatus() {
        try {
            Process process = new ProcessBuilder("openclaw", "nodes", "status", "--json").start();
            CompletableFuture<byte[]> stdout = readAsync(process.getInputStream());
            CompletableFuture<byte[]> stderr = readAsync(process.getErrorStream());

            if (!process.waitFor(10, TimeUnit.SECONDS)) {
                process.destroyForcibly();
                return null;
            }

            byte[] output = stdout.join();
            stderr.join();
            if (process.exitValue() != 0) {
                return null;
            }

            Object parsed = new JsonParser(new String(output, StandardCharsets.UTF_8)).parse();
            if (!(parsed instanceof Map<?, ?> payload) || !(payload.get("nodes") instanceof List<?> nodes)) {
                return null;
            }

            Map<String, Boolean> states = new LinkedHashMap<>();
            for (String node : NODE_NAMES.keySet()) {
                states.put(node, false);
            }

            for (Object entry : nodes) {
                if (!(entry instanceof Map<?, ?> item)) {
                    continue;
                }

                Set<String> names = Set.of(
                        pythonString(item.getOrDefault("displayName", "")).toLowerCase(),
                        pythonString(item.getOrDefault("nodeId", "")).toLowerCase(),
                        pythonString(item.getOrDefault("remoteIp", "")).toLowerCase()
                );

                for (Map.Entry<String, Set<String>> node : NODE_NAMES.entrySet()) {
                    boolean matches = names.stream().anyMatch(node.getValue()::contains);
                    if (matches && Boolean.TRUE.equals(item.get("connected"))) {
                        states.put(node.getKey(), true);
                    }
                }
            }

            states.put("node1", true);
            return states;
        } catch (Exception e) {
            return null;
        }
    }

    private static CompletableFuture<byte[]> readAsync(InputStream input) {
        return CompletableFuture.supplyAsync(() -> {
            try (InputStream stream = input; ByteArrayOutputStream output = new ByteArrayOutputStream()) {
                stream.transferTo(output);
                return output.toByteArray();
            } catch (IOException e) {
                throw new RuntimeException(e);
            }
        });
    }

    private static Map<String, Object> checkNodeStatus(String nodeId, Map<String, Boolean> states) {
        if (states == null) {
            states = fetchNodeStatus();
        }

        Map<String, Object> result = new LinkedHashMap<>();
        result.put("id", nodeId);

        if (states == null) {
            result.put("online", false);
            result.put("available", false);
            result.put("response", "Status unbekannt");
        } else {
            boolean online = Boolean.TRUE.equals(states.get(nodeId));
            result.put("online", online);
            result.put("available", online);
            result.put("response", online ? "Verbunden" : "Nicht verbunden");
        }

        return result;
    }

    private static void printTable(List<Map<String, Object>> nodesStatus) {
        System.out.println();
        System.out.println("=".repeat(90));
        System.out.printf("%-8s %-12s %-12s %-10s %-10s %s%n",
                "Node", "Status", "Verfügbar", "Kapazität", "Priorität", "Gerät/Beschreibung");
        System.out.println("=".repeat(90));

        for (Map<String, Object> status : nodesStatus) {
            String nodeId = (String) status.get("id");
            Map<String, Object> config = NODES.get(nodeId);

            String statusIcon = Boolean.TRUE.equals(status.get("online")) ? "🟢 Online" : "🔴 Offline";
            String availableIcon = Boolean.TRUE.equals(status.get("available")) ? "✅ Ja" : "❌ Nein";
            String capacity = String.valueOf(config.getOrDefault("capacity", "unknown"));
            String priority = String.valueOf(config.getOrDefault("priority", "-"));
            String device = String.valueOf(config.getOrDefault("device", config.getOrDefault("description", "")));

            System.out.printf("%-8s %-12s %-12s %-10s %-10s %s%n",
                    nodeId, statusIcon, availableIcon, capacity, priority, device);
        }

        System.out.println("=".repeat(90));
        System.out.println();
        System.out.println("Geprüft am: " + LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss")));
    }

    private static void printJson(List<Map<String, Object>> nodesStatus) {
        Map<String, Object> output = new LinkedHashMap<>();
        output.put("timestamp", LocalDateTime.now().toString());

        Map<String, Object> nodes = new LinkedHashMap<>();
        for (Map<String, Object> status : nodesStatus) {
            String nodeId = (String) status.get("id");
            Map<String, Object> node = new LinkedHashMap<>();
            node.put("status", status);
            node.put("config", NODES.get(nodeId));
            nodes.put(nodeId, node);
        }
        output.put("nodes", nodes);

        System.out.println(JsonWriter.pretty(output));
    }

    private static void printUsage() {
        System.out.println("usage: CheckNodes [-h] [--format {table,json}] [--save SAVE]");
        System.out.println();
        System.out.println("Check all node statuses");
        System.out.println();
        System.out.println("options:");
        System.out.println("  -h, --help            show this help message and exit");
        System.out.println("  --format {table,json}, -f {table,json}");
        System.out.println("                        Output format");
        System.out.println("  --save SAVE, -s SAVE  Save to file");
    }

    private static void argumentError(String message) {
        System.err.println("CheckNodes: error: " + message);
        System.err.println("usage: CheckNodes [-h] [--format {table,json}] [--save SAVE]");
        System.exit(2);
    }

    public static void main(String[] args) {
        String format = "table";
        String savePath = null;

        for (int i = 0; i < args.length; i++) {
            String arg = args[i];

            if (arg.equals("-h") || arg.equals("--help")) {
                printUsage();
                return;
            } else if (arg.equals("-f") || arg.equals("--format")) {
                if (++i >= args.length) {
                    argumentError("argument --format/-f: expected one argument");
                }
                format = args[i];
                if (!format.equals("table") && !format.equals("json")) {
                    argumentError("argument --format/-f: invalid choice: '" + format + "' (choose from 'table', 'json')");
                }
            } else if (arg.startsWith("--format=")) {
                format = arg.substring("--format=".length());
                if (!format.equals("table") && !format.equals("json")) {
                    argumentError("argument --format: invalid choice: '" + format + "' (choose from 'table', 'json')");
                }
            } else if (arg.equals("-s") || arg.equals("--save")) {
                if (++i >= args.length) {
                    argumentError("argument --save/-s: expected one argument");
                }
                savePath = args[i];
            } else if (arg.startsWith("--save=")) {
                savePath = arg.substring("--save=".length());
            } else {
                argumentError("unrecognized arguments: " + arg);
            }
        }

        System.out.println("🔍 Prüfe Node-Status...");

        List<Map<String, Object>> nodesStatus = new ArrayList<>();
        for (String nodeId : new TreeMap<>(NODES).keySet()) {
            System.out.print("  → " + nodeId + "...");
            System.out.print(" ");
            System.out.flush();

            Map<String, Object> status = checkNodeStatus(nodeId, null);
            nodesStatus.add(status);
            System.out.println(Boolean.TRUE.equals(status.get("online")) ? "✓" : "✗");
        }

        if (format.equals("table")) {
            printTable(nodesStatus);
        } else {
            printJson(nodesStatus);
        }

        if (savePath != null) {
            Map<String, Object> output = new LinkedHashMap<>();
            output.put("timestamp", LocalDateTime.now().toString());

            Map<String, Object> nodes = new LinkedHashMap<>();
            for (Map<String, Object> status : nodesStatus) {
                nodes.put((String) status.get("id"), status);
            }
            output.put("nodes", nodes);

            try {
                java.nio.file.Files.writeString(
                        java.nio.file.Path.of(savePath),
                        JsonWriter.pretty(output) + System.lineSeparator(),
                        StandardCharsets.UTF_8
                );
                System.out.println();
                System.out.println("💾 Gespeichert: " + savePath);
            } catch (IOException e) {
                System.err.println("Error: " + e.getMessage());
                System.exit(1);
            }
        }

        long onlineCount = nodesStatus.stream()
                .filter(status -> Boolean.TRUE.equals(status.get("online")))
                .count();
        System.out.println();
        System.out.println("📊 Zusammenfassung: " + onlineCount + "/" + nodesStatus.size() + " Nodes online");
    }

    private static final class JsonParser {
        private final String text;
        private int position;

        JsonParser(String text) {
            this.text = text;
        }

        Object parse() {
            Object value = parseValue();
            skipWhitespace();
            if (position != text.length()) {
                throw new IllegalArgumentException("Unexpected trailing data");
            }
            return value;
        }

        private Object parseValue() {
            skipWhitespace();
            if (position >= text.length()) {
                throw new IllegalArgumentException("Unexpected end of JSON");
            }

            char c = text.charAt(position);
            if (c == '{') {
                return parseObject();
            }
            if (c == '[') {
                return parseArray();
            }
            if (c == '"') {
                return parseString();
            }
            if (c == 't' && consume("true")) {
                return true;
            }
            if (c == 'f' && consume("false")) {
                return false;
            }
            if (c == 'n' && consume("null")) {
                return null;
            }
            if (c == '-' || Character.isDigit(c)) {
                return parseNumber();
            }
            throw new IllegalArgumentException("Invalid JSON value at position " + position);
        }

        private Map<String, Object> parseObject() {
            position++;
            Map<String, Object> result = new LinkedHashMap<>();
            skipWhitespace();
            if (take('}')) {
                return result;
            }

            while (true) {
                skipWhitespace();
                if (position >= text.length() || text.charAt(position) != '"') {
                    throw new IllegalArgumentException("Expected object key");
                }
                String key = parseString();
                skipWhitespace();
                expect(':');
                result.put(key, parseValue());
                skipWhitespace();
                if (take('}')) {
                    return result;
                }
                expect(',');
            }
        }

        private List<Object> parseArray() {
            position++;
            List<Object> result = new ArrayList<>();
            skipWhitespace();
            if (take(']')) {
                return result;
            }

            while (true) {
                result.add(parseValue());
                skipWhitespace();
                if (take(']')) {
                    return result;
                }
                expect(',');
            }
        }

        private String parseString() {
            expect('"');
            StringBuilder result = new StringBuilder();
            while (position < text.length()) {
                char c = text.charAt(position++);
                if (c == '"') {
                    return result.toString();
                }
                if (c == '\\') {
                    if (position >= text.length()) {
                        throw new IllegalArgumentException("Invalid string escape");
                    }
                    char escape = text.charAt(position++);
                    switch (escape) {
                        case '"', '\\', '/' -> result.append(escape);
                        case 'b' -> result.append('\b');
                        case 'f' -> result.append('\f');
                        case 'n' -> result.append('\n');
                        case 'r' -> result.append('\r');
                        case 't' -> result.append('\t');
                        case 'u' -> {
                            if (position + 4 > text.length()) {
                                throw new IllegalArgumentException("Invalid Unicode escape");
                            }
                            result.append((char) Integer.parseInt(text.substring(position, position + 4), 16));
                            position += 4;
                        }
                        default -> throw new IllegalArgumentException("Invalid string escape");
                    }
                } else {
                    if (c < 0x20) {
                        throw new IllegalArgumentException("Unescaped control character");
                    }
                    result.append(c);
                }
            }
            throw new IllegalArgumentException("Unterminated string");
        }

        private Number parseNumber() {
            int start = position;
            if (take('-') && position >= text.length()) {
                throw new IllegalArgumentException("Invalid number");
            }
            if (take('0')) {
                // A leading zero is already a complete integer part.
            } else {
                consumeDigits();
            }

            boolean decimal = false;
            if (take('.')) {
                decimal = true;
                consumeDigits();
            }
            if (position < text.length() && (text.charAt(position) == 'e' || text.charAt(position) == 'E')) {
                decimal = true;
                position++;
                if (position < text.length() && (text.charAt(position) == '+' || text.charAt(position) == '-')) {
                    position++;
                }
                consumeDigits();
            }

            String number = text.substring(start, position);
            if (number.isEmpty() || number.equals("-")) {
                throw new IllegalArgumentException("Invalid number");
            }
            try {
                return decimal ? Double.parseDouble(number) : Long.parseLong(number);
            } catch (NumberFormatException e) {
                throw new IllegalArgumentException("Invalid number", e);
            }
        }

        private void consumeDigits() {
            int start = position;
            while (position < text.length() && Character.isDigit(text.charAt(position))) {
                position++;
            }
            if (position == start) {
                throw new IllegalArgumentException("Expected digit");
            }
        }

        private boolean consume(String value) {
            if (text.startsWith(value, position)) {
                position += value.length();
                return true;
            }
            return false;
        }

        private boolean take(char expected) {
            if (position < text.length() && text.charAt(position) == expected) {
                position++;
                return true;
            }
            return false;
        }

        private void expect(char expected) {
            if (!take(expected)) {
                throw new IllegalArgumentException("Expected '" + expected + "'");
            }
        }

        private void skipWhitespace() {
            while (position < text.length() && Character.isWhitespace(text.charAt(position))) {
                position++;
            }
        }
    }

    private static final class JsonWriter {
        static String pretty(Object value) {
            StringBuilder output = new StringBuilder();
            append(value, output, 0);
            return output.toString();
        }

        private static void append(Object value, StringBuilder output, int depth) {
            if (value == null) {
                output.append("null");
            } else if (value instanceof String string) {
                appendString(string, output);
            } else if (value instanceof Boolean || value instanceof Number) {
                output.append(value);
            } else if (value instanceof Map<?, ?> map) {
                output.append('{');
                if (!map.isEmpty()) {
                    boolean first = true;
                    for (Map.Entry<?, ?> entry : map.entrySet()) {
                        if (!first) {
                            output.append(',');
                        }
                        output.append('\n');
                        indent(output, depth + 1);
                        appendString(String.valueOf(entry.getKey()), output);
                        output.append(": ");
                        append(entry.getValue(), output, depth + 1);
                        first = false;
                    }
                    output.append('\n');
                    indent(output, depth);
                }
                output.append('}');
            } else if (value instanceof Iterable<?> iterable) {
                output.append('[');
                boolean first = true;
                for (Object item : iterable) {
                    if (!first) {
                        output.append(',');
                    }
                    output.append('\n');
                    indent(output, depth + 1);
                    append(item, output, depth + 1);
                    first = false;
                }
                if (!first) {
                    output.append('\n');
                    indent(output, depth);
                }
                output.append(']');
            } else {
                appendString(String.valueOf(value), output);
            }
        }

        private static void appendString(String value, StringBuilder output) {
            output.append('"');
            for (int i = 0; i < value.length(); i++) {
                char c = value.charAt(i);
                switch (c) {
                    case '"' -> output.append("\\\"");
                    case '\\' -> output.append("\\\\");
                    case '\b' -> output.append("\\b");
                    case '\f' -> output.append("\\f");
                    case '\n' -> output.append("\\n");
                    case '\r' -> output.append("\\r");
                    case '\t' -> output.append("\\t");
                    default -> {
                        if (c < 0x20 || c > 0x7e) {
                            output.append(String.format("\\u%04x", (int) c));
                        } else {
                            output.append(c);
                        }
                    }
                }
            }
            output.append('"');
        }

        private static void indent(StringBuilder output, int depth) {
            output.append("  ".repeat(depth));
        }
    }
}
