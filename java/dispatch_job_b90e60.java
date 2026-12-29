// abstraction-provenance: {"artifact_sha256": "bac00714d98fb56c451aee2b8164ceb775e66d0b6d9fee3bcef8fe16004b88e0", "source_sha256": "b90e6088073aafc8bfc77b52ab627566c84180d458ce85805f058c9c9482dc0a", "target_language": "java"}
// dispatch_job.py — portiert nach java
// Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/dispatch_job.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.math.BigInteger;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.TimeUnit;

public class DispatchJob {
    /** Node-Konfiguration */
    public static final Map<String, Map<String, Object>> NODES = createNodes();

    public static final Map<String, Set<String>> NODE_NAMES = createNodeNames();

    private static Map<String, Map<String, Object>> createNodes() {
        Map<String, Map<String, Object>> nodes = new LinkedHashMap<>();
        nodes.put("node1", config("always_available", true, "capacity", "medium",
                "priority", 3, "description", "Gateway"));
        nodes.put("node2", config("always_available", false, "capacity", "high",
                "priority", 1, "description", "ARM Server"));
        nodes.put("node3", config("always_available", false, "capacity", "medium",
                "priority", 4, "description", "AMD Server"));
        nodes.put("node4", config("always_available", false, "capacity", "low",
                "priority", 5, "device", "Redmi Note 11S"));
        nodes.put("node5", config("always_available", false, "capacity", "high",
                "priority", 2, "device", "openclaw-node5-abstractions (Lenovo)"));
        nodes.put("node6", config("always_available", false, "device", "Lenovo (Docker)"));
        return Collections.unmodifiableMap(nodes);
    }

    private static Map<String, Object> config(Object... values) {
        Map<String, Object> result = new LinkedHashMap<>();
        for (int i = 0; i < values.length; i += 2) {
            result.put((String) values[i], values[i + 1]);
        }
        return Collections.unmodifiableMap(result);
    }

    private static Map<String, Set<String>> createNodeNames() {
        Map<String, Set<String>> names = new LinkedHashMap<>();
        names.put("node2", setOf("openclaw-node2", "arm64-node", "v2202604104722449961",
                "v2202604104722449961.taild25fea.ts.net", "100.82.198.122"));
        names.put("node3", setOf("openclaw-node3", "openclaw-node3.taild25fea.ts.net",
                "100.73.154.125"));
        names.put("node4", setOf("openclaw-node4", "redmi-note-11s",
                "redmi-note-11s.taild25fea.ts.net", "100.94.134.39"));
        names.put("node5", setOf("openclaw-node5-abstractions",
                "7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202"));
        names.put("node6", setOf("openclaw-node6"));
        return Collections.unmodifiableMap(names);
    }

    private static Set<String> setOf(String... values) {
        return Collections.unmodifiableSet(new HashSet<>(Arrays.asList(values)));
    }

    /** Arbeitsvolumen: Dateigröße × Anzahl der Zielsprachen. */
    public static long jobWeightBytes(Path scriptPath, int targetLangsCount) throws IOException {
        return Files.size(scriptPath) * targetLangsCount;
    }

    /** Return mapped OpenClaw connection states; null indicates lookup failure. */
    public static Map<String, Boolean> fetchNodeStatus() {
        Process process;
        try {
            process = new ProcessBuilder("openclaw", "nodes", "status", "--json").start();
        } catch (IOException | SecurityException e) {
            return null;
        }

        StreamCollector stdout = new StreamCollector(process.getInputStream());
        StreamCollector stderr = new StreamCollector(process.getErrorStream());
        stdout.start();
        stderr.start();

        try {
            if (!process.waitFor(10, TimeUnit.SECONDS)) {
                process.destroyForcibly();
                process.waitFor();
                return null;
            }
            stdout.join();
            stderr.join();
            if (process.exitValue() != 0 || stdout.error != null || stderr.error != null) {
                return null;
            }

            Object parsed = new JsonParser(new String(stdout.bytes.toByteArray(), StandardCharsets.UTF_8))
                    .parse();
            if (!(parsed instanceof Map)) {
                return null;
            }

            Object nodeList = ((Map<?, ?>) parsed).get("nodes");
            if (!(nodeList instanceof List)) {
                return null;
            }

            Map<String, Boolean> states = new LinkedHashMap<>();
            for (String node : NODE_NAMES.keySet()) {
                states.put(node, false);
            }

            for (Object item : (List<?>) nodeList) {
                if (!(item instanceof Map)) {
                    continue;
                }
                Map<?, ?> itemMap = (Map<?, ?>) item;
                Set<String> names = new HashSet<>();
                for (String key : Arrays.asList("displayName", "nodeId", "remoteIp")) {
                    Object value = itemMap.containsKey(key) ? itemMap.get(key) : "";
                    names.add(pythonString(value).toLowerCase());
                }

                for (Map.Entry<String, Set<String>> entry : NODE_NAMES.entrySet()) {
                    if (Boolean.TRUE.equals(itemMap.get("connected"))
                            && !Collections.disjoint(names, entry.getValue())) {
                        states.put(entry.getKey(), true);
                    }
                }
            }

            states.put("node1", true);
            return states;
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return null;
        } catch (RuntimeException e) {
            return null;
        }
    }

    private static String pythonString(Object value) {
        if (value == null) {
            return "None";
        }
        if (value instanceof Map) {
            return ((Map<?, ?>) value).toString();
        }
        if (value instanceof List) {
            return ((List<?>) value).toString();
        }
        return String.valueOf(value);
    }

    private static final class StreamCollector extends Thread {
        private final InputStream input;
        private final ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        private IOException error;

        private StreamCollector(InputStream input) {
            this.input = input;
            setDaemon(true);
        }

        @Override
        public void run() {
            byte[] buffer = new byte[8192];
            try {
                int count;
                while ((count = input.read(buffer)) != -1) {
                    bytes.write(buffer, 0, count);
                }
            } catch (IOException e) {
                error = e;
            }
        }
    }

    /** Dispatches jobs to appropriate nodes based on weight. */
    public static class JobDispatcher {
        /** Bewertet Job-Gewicht. */
        public String getJobWeight(Path scriptPath, int targetLangsCount) throws IOException {
            if (!Files.exists(scriptPath)) {
                return "medium";
            }

            long totalWork = jobWeightBytes(scriptPath, targetLangsCount);
            if (totalWork > 50000) {
                return "heavy";
            } else if (totalWork > 10000) {
                return "medium";
            }
            return "light";
        }

        public String getJobWeight(Path scriptPath) throws IOException {
            return getJobWeight(scriptPath, 1);
        }

        /** Wählt besten Node basierend auf Job-Gewicht. */
        public String selectNode(String jobWeight) {
            List<String> preferred;
            if ("heavy".equals(jobWeight)) {
                preferred = Arrays.asList("node1", "node2", "node5", "node6");
            } else if ("medium".equals(jobWeight)) {
                preferred = Arrays.asList("node1", "node2", "node3", "node6");
            } else if ("light".equals(jobWeight)) {
                preferred = Arrays.asList("node2", "node1", "node3", "node4");
            } else {
                throw new IllegalArgumentException("Unknown job weight: " + jobWeight);
            }

            Map<String, Boolean> states = fetchNodeStatus();
            for (String nodeId : preferred) {
                if (states != null && Boolean.TRUE.equals(states.get(nodeId))) {
                    return nodeId;
                }
            }
            return null;
        }

        /** Use the live connection state rather than static availability. */
        public boolean checkNodeAvailable(String nodeId) {
            Map<String, Boolean> states = fetchNodeStatus();
            return states != null && Boolean.TRUE.equals(states.get(nodeId));
        }

        public String executeTranslation(Map<String, Object> job, Transport transport) throws Exception {
            return DispatchJob.executeTranslation(job, transport);
        }

        /** Check Node4 (Redmi). */
        public boolean checkMobileOnline() {
            return checkNodeAvailable("node4");
        }

        public Map<String, Object> dispatch(Path jobScript, List<String> targetLangs,
                                            String sourceText, String sourceLanguage)
                throws IOException {
            if (targetLangs == null) {
                targetLangs = new ArrayList<>(Collections.singletonList("perl5"));
            }

            String weight = getJobWeight(jobScript, targetLangs.size());
            String selectedNode = selectNode(weight);
            List<Map<String, Object>> translationJobs = new ArrayList<>();

            for (String language : targetLangs) {
                Map<String, Object> job = new LinkedHashMap<>();
                job.put("job_id", UUID.randomUUID().toString());
                job.put("source", jobScript.toString());
                job.put("target_language", language);
                job.put("selected_node", selectedNode);
                if (sourceText != null) {
                    job.put("source_text", sourceText);
                }
                if (sourceLanguage != null) {
                    job.put("source_language", sourceLanguage);
                }
                translationJobs.add(job);
            }

            Map<String, Object> result = new LinkedHashMap<>();
            result.put("job", jobScript.toString());
            result.put("weight", weight);
            result.put("selected_node", selectedNode);
            result.put("target_langs", targetLangs);
            result.put("translation_jobs", translationJobs);
            result.put("status", selectedNode != null ? "selected" : "unavailable");
            return result;
        }

        public Map<String, Object> dispatch(Path jobScript, List<String> targetLangs)
                throws IOException {
            return dispatch(jobScript, targetLangs, null, null);
        }

        public Map<String, Object> dispatch(Path jobScript) throws IOException {
            return dispatch(jobScript, null, null, null);
        }
    }

    @FunctionalInterface
    public interface Transport {
        Map<String, Object> send(Map<String, Object> job) throws Exception;
    }

    /** Execute via a supplied transport and verify its result belongs to the job. */
    public static String executeTranslation(Map<String, Object> job, Transport transport)
            throws Exception {
        if (job.get("selected_node") == null || transport == null) {
            throw new IllegalStateException("no verified node or authorized translation transport");
        }

        Map<String, Object> response = transport.send(job);
        if (response == null) {
            throw new IllegalArgumentException("invalid transport response");
        }

        for (String key : Arrays.asList("job_id", "selected_node", "target_language")) {
            if (!Objects.equals(response.get(key), job.get(key))) {
                throw new IllegalArgumentException("transport response does not match job");
            }
        }

        Object codeValue = response.get("code");
        if (!"ok".equals(response.get("status"))
                || !(codeValue instanceof String)
                || ((String) codeValue).trim().isEmpty()) {
            throw new IllegalArgumentException("translation did not complete with code");
        }
        return (String) codeValue;
    }

    /** Erstellt eine Node-Auswahl und je (Skript, Sprache) einen Auftrag. */
    public static Map<String, Object> dispatchAbstractionJob(Path jobScript,
                                                              List<String> targetLangs)
            throws IOException {
        return new JobDispatcher().dispatch(jobScript, targetLangs);
    }

    /**
     * Only count live, device-bound attempts, never historic completions.
     */
    public static int gatewayPassLimit(String node, Map<String, ?> available,
                                       Object current, Object busy) {
        if (!NODES.containsKey(node) || available == null
                || !Boolean.TRUE.equals(available.get(node))) {
            return 0;
        }

        Object nodeIdsValue = available.get("node_ids");
        if (!(nodeIdsValue instanceof Map)) {
            return 0;
        }
        Object device = ((Map<?, ?>) nodeIdsValue).get(node);
        if (device == null || !Objects.equals(device, current)) {
            return 0;
        }

        long busyCount;
        if (busy instanceof Integer || busy instanceof Long || busy instanceof Short
                || busy instanceof Byte || busy instanceof BigInteger) {
            try {
                busyCount = ((Number) busy).longValue();
            } catch (ArithmeticException e) {
                return 0;
            }
        } else if (busy instanceof Boolean) {
            busyCount = (Boolean) busy ? 1 : 0;
        } else {
            return 0;
        }

        if (busyCount < 0) {
            return 0;
        }
        return (int) Math.max(0, 4 - busyCount);
    }

    public static void main(String[] args) {
        System.exit(run(args));
    }

    private static int run(String[] args) {
        String jobArgument = null;
        String langsArgument = "perl5";
        String weightArgument = null;
        boolean execute = false;

        for (int i = 0; i < args.length; i++) {
            String arg = args[i];
            if ("--job".equals(arg) || "-j".equals(arg)) {
                if (++i >= args.length) {
                    return usageError("--job: expected one argument");
                }
                jobArgument = args[i];
            } else if ("--langs".equals(arg) || "-l".equals(arg)) {
                if (++i >= args.length) {
                    return usageError("--langs: expected one argument");
                }
                langsArgument = args[i];
            } else if ("--weight".equals(arg) || "-w".equals(arg)) {
                if (++i >= args.length) {
                    return usageError("--weight: expected one argument");
                }
                weightArgument = args[i];
                if (!Arrays.asList("light", "medium", "heavy").contains(weightArgument)) {
                    return usageError("argument --weight: invalid choice: " + weightArgument);
                }
            } else if ("--execute".equals(arg) || "-x".equals(arg)) {
                execute = true;
            } else if ("--help".equals(arg) || "-h".equals(arg)) {
                printUsage();
                return 0;
            } else {
                return usageError("unrecognized arguments: " + arg);
            }
        }

        if (jobArgument == null) {
            return usageError("the following arguments are required: --job/-j");
        }

        Path jobPath = Paths.get(jobArgument);
        if (!Files.exists(jobPath)) {
            System.out.println("❌ Job not found: " + jobPath);
            return 1;
        }

        JobDispatcher dispatcher = new JobDispatcher();
        List<String> targetLangs = Arrays.asList(langsArgument.split(",", -1));
        String weight;
        String selectedNode;
        try {
            weight = weightArgument != null
                    ? weightArgument
                    : dispatcher.getJobWeight(jobPath, targetLangs.size());
            selectedNode = dispatcher.selectNode(weight);
        } catch (IOException e) {
            System.err.println(e.getMessage());
            return 1;
        }

        long size;
        try {
            size = Files.size(jobPath);
        } catch (IOException e) {
            System.err.println(e.getMessage());
            return 1;
        }

        System.out.println("📦 Job Dispatch Information");
        System.out.println("=".repeat(50));
        System.out.println("Job: " + jobPath);
        System.out.println("Size: " + size + " bytes");
        System.out.println("Target langs: " + String.join(", ", targetLangs));
        System.out.println("Job weight: " + weight);
        System.out.println("Selected node: " + (selectedNode == null ? "None" : selectedNode));
        System.out.println("=".repeat(50));

        if (execute) {
            System.err.println("\nTranslation dispatch on "
                    + (selectedNode == null ? "None" : selectedNode)
                    + " is not implemented.");
            return 1;
        }

        System.out.println("\n💡 To execute: DispatchJob --job " + jobArgument + " --execute");
        return 0;
    }

    private static int usageError(String message) {
        System.err.println(message);
        printUsage();
        return 2;
    }

    private static void printUsage() {
        System.err.println("usage: DispatchJob --job JOB [--langs LANGS] "
                + "[--weight {light,medium,heavy}] [--execute]");
        System.err.println("Dispatch job to optimal node");
    }

    private static final class JsonParser {
        private final String text;
        private int position;

        private JsonParser(String text) {
            this.text = text;
        }

        private Object parse() {
            skipWhitespace();
            Object value = parseValue();
            skipWhitespace();
            if (position != text.length()) {
                throw new IllegalArgumentException("Unexpected trailing JSON data");
            }
            return value;
        }

        private Object parseValue() {
            skipWhitespace();
            if (position >= text.length()) {
                throw new IllegalArgumentException("Unexpected end of JSON input");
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
            if (c == 't') {
                expectLiteral("true");
                return Boolean.TRUE;
            }
            if (c == 'f') {
                expectLiteral("false");
                return Boolean.FALSE;
            }
            if (c == 'n') {
                expectLiteral("null");
                return null;
            }
            if (c == '-' || (c >= '0' && c <= '9')) {
                return parseNumber();
            }
            throw new IllegalArgumentException("Invalid JSON value");
        }

        private Map<String, Object> parseObject() {
            position++;
            skipWhitespace();
            Map<String, Object> object = new LinkedHashMap<>();
            if (consume('}')) {
                return object;
            }

            while (true) {
                skipWhitespace();
                if (position >= text.length() || text.charAt(position) != '"') {
                    throw new IllegalArgumentException("Expected JSON object key");
                }
                String key = parseString();
                skipWhitespace();
                require(':');
                object.put(key, parseValue());
                skipWhitespace();
                if (consume('}')) {
                    return object;
                }
                require(',');
            }
        }

        private List<Object> parseArray() {
            position++;
            skipWhitespace();
            List<Object> array = new ArrayList<>();
            if (consume(']')) {
                return array;
            }

            while (true) {
                array.add(parseValue());
                skipWhitespace();
                if (consume(']')) {
                    return array;
                }
                require(',');
            }
        }

        private String parseString() {
            require('"');
            StringBuilder result = new StringBuilder();
            while (position < text.length()) {
                char c = text.charAt(position++);
                if (c == '"') {
                    return result.toString();
                }
                if (c == '\\') {
                    if (position >= text.length()) {
                        throw new IllegalArgumentException("Invalid JSON escape");
                    }
                    char escaped = text.charAt(position++);
                    switch (escaped) {
                        case '"':
                        case '\\':
                        case '/':
                            result.append(escaped);
                            break;
                        case 'b':
                            result.append('\b');
                            break;
                        case 'f':
                            result.append('\f');
                            break;
                        case 'n':
                            result.append('\n');
                            break;
                        case 'r':
                            result.append('\r');
                            break;
                        case 't':
                            result.append('\t');
                            break;
                        case 'u':
                            if (position + 4 > text.length()) {
                                throw new IllegalArgumentException("Invalid Unicode escape");
                            }
                            try {
                                result.append((char) Integer.parseInt(text.substring(position, position + 4), 16));
                            } catch (NumberFormatException e) {
                                throw new IllegalArgumentException("Invalid Unicode escape", e);
                            }
                            position += 4;
                            break;
                        default:
                            throw new IllegalArgumentException("Invalid JSON escape");
                    }
                } else {
                    if (c < 0x20) {
                        throw new IllegalArgumentException("Unescaped control character in JSON string");
                    }
                    result.append(c);
                }
            }
            throw new IllegalArgumentException("Unterminated JSON string");
        }

        private Number parseNumber() {
            int start = position;
            if (consume('-') && position >= text.length()) {
                throw new IllegalArgumentException("Invalid JSON number");
            }
            if (consume('0')) {
                if (position < text.length() && Character.isDigit(text.charAt(position))) {
                    throw new IllegalArgumentException("Invalid JSON number");
                }
            } else {
                requireDigit();
                while (position < text.length() && Character.isDigit(text.charAt(position))) {
                    position++;
                }
            }

            boolean decimal = false;
            if (consume('.')) {
                decimal = true;
                requireDigit();
                while (position < text.length() && Character.isDigit(text.charAt(position))) {
                    position++;
                }
            }
            if (position < text.length() && (text.charAt(position) == 'e'
                    || text.charAt(position) == 'E')) {
                decimal = true;
                position++;
                if (position < text.length()
                        && (text.charAt(position) == '+' || text.charAt(position) == '-')) {
                    position++;
                }
                requireDigit();
                while (position < text.length() && Character.isDigit(text.charAt(position))) {
                    position++;
                }
            }

            String number = text.substring(start, position);
            try {
                if (decimal) {
                    return Double.parseDouble(number);
                }
                return Long.parseLong(number);
            } catch (NumberFormatException e) {
                try {
                    return new BigInteger(number);
                } catch (NumberFormatException ignored) {
                    throw new IllegalArgumentException("Invalid JSON number", e);
                }
            }
        }

        private void requireDigit() {
            if (position >= text.length() || text.charAt(position) < '0'
                    || text.charAt(position) > '9') {
                throw new IllegalArgumentException("Expected digit in JSON number");
            }
            position++;
        }

        private void expectLiteral(String literal) {
            if (!text.startsWith(literal, position)) {
                throw new IllegalArgumentException("Invalid JSON literal");
            }
            position += literal.length();
        }

        private boolean consume(char expected) {
            if (position < text.length() && text.charAt(position) == expected) {
                position++;
                return true;
            }
            return false;
        }

        private void require(char expected) {
            if (!consume(expected)) {
                throw new IllegalArgumentException("Expected '" + expected + "' in JSON");
            }
        }

        private void skipWhitespace() {
            while (position < text.length()) {
                char c = text.charAt(position);
                if (c == ' ' || c == '\t' || c == '\n' || c == '\r') {
                    position++;
                } else {
                    return;
                }
            }
        }
    }
}
