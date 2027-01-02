// abstraction-provenance: {"artifact_sha256": "78ad0c525e8f443ed64201aaa8268feaa44495bac1c0e456c075f8528a1f8c4c", "source_sha256": "d38a1b483644fdcb8d1b3d4826eb7c89f54ac769bf87debab3ab554e0544844f", "target_language": "java"}
// heapsnapshot-delta.mjs — portiert nach java
// Quelle: javascript, Manager: heapsnapshot-delta.mjs
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.stream.*;

public class heapsnapshot_delta {

    public static void printUsage() {
        System.err.println(
            "Usage: java heapsnapshot_delta <before.heapsnapshot> <after.heapsnapshot> [--top N] [--min-kb N]");
        System.err.println(
            "   or: java heapsnapshot_delta --lane-dir <dir> [--pid PID] [--top N] [--min-kb N]");
    }

    public static void fail(String message) {
        System.err.println(message);
        System.exit(1);
    }

    public static class Options {
        int top = 30;
        int minKb = 64;
        String laneDir = null;
        Integer pid = null;
        List<String> files = new ArrayList<>();
    }

    public static Options parseArgs(String[] argv) {
        Options options = new Options();

        for (int index = 0; index < argv.length; index += 1) {
            String arg = argv[index];
            if (arg.equals("--top")) {
                if (index + 1 >= argv.length) fail("--top requires a value");
                options.top = Integer.parseInt(argv[index + 1]);
                index += 1;
                continue;
            }
            if (arg.equals("--min-kb")) {
                if (index + 1 >= argv.length) fail("--min-kb requires a value");
                options.minKb = Integer.parseInt(argv[index + 1]);
                index += 1;
                continue;
            }
            if (arg.equals("--lane-dir")) {
                if (index + 1 >= argv.length) fail("--lane-dir requires a value");
                options.laneDir = argv[index + 1];
                index += 1;
                continue;
            }
            if (arg.equals("--pid")) {
                if (index + 1 >= argv.length) fail("--pid requires a value");
                options.pid = Integer.parseInt(argv[index + 1]);
                index += 1;
                continue;
            }
            options.files.add(arg);
        }

        if (options.top <= 0) fail("--top must be a positive integer");
        if (options.minKb < 0) fail("--min-kb must be a non-negative integer");
        if (options.pid != null && options.pid <= 0) fail("--pid must be a positive integer");

        return options;
    }

    public static class JsonStreamScanner {
        private final BufferedReader reader;
        private StringBuilder buffer = new StringBuilder();
        private int offset = 0;
        private boolean done = false;

        public JsonStreamScanner(String filePath) throws IOException {
            this.reader = Files.newBufferedReader(Paths.get(filePath));
        }

        private void compactBuffer() {
            if (offset > 65536) {
                buffer = new StringBuilder(buffer.substring(offset));
                offset = 0;
            }
        }

        private void ensureAvailable(int count) throws IOException {
            while (!done && buffer.length() - offset < count) {
                int ch = reader.read();
                if (ch == -1) {
                    done = true;
                    break;
                }
                buffer.append((char) ch);
            }
        }

        private Character peek() throws IOException {
            ensureAvailable(1);
            if (offset >= buffer.length()) return null;
            return buffer.charAt(offset);
        }

        private Character next() throws IOException {
            ensureAvailable(1);
            if (offset >= buffer.length()) return null;
            char ch = buffer.charAt(offset);
            offset += 1;
            compactBuffer();
            return ch;
        }

        private void skipWhitespace() throws IOException {
            while (true) {
                Character ch = peek();
                if (ch == null || !Character.isWhitespace(ch)) return;
                next();
            }
        }

        private void expectChar(char expected) throws IOException {
            Character ch = next();
            if (ch == null || ch != expected) {
                fail("Expected '" + expected + "' but found '" + (ch == null ? "<eof>" : ch) + "'");
            }
        }

        private void find(String sequence) throws IOException {
            int matched = 0;
            while (true) {
                Character ch = next();
                if (ch == null) {
                    fail("Could not find '" + sequence + "'");
                }
                if (ch == sequence.charAt(matched)) {
                    matched += 1;
                    if (matched == sequence.length()) return;
                    continue;
                }
                matched = ch == sequence.charAt(0) ? 1 : 0;
                if (matched == sequence.length()) return;
            }
        }

        private String readBalancedObject() throws IOException {
            Character start = next();
            if (start == null || start != '{') {
                fail("Expected '{' but found '" + (start == null ? "<eof>" : start) + "'");
            }
            StringBuilder text = new StringBuilder("{");
            int depth = 1;
            boolean inString = false;
            boolean escaped = false;

            while (depth > 0) {
                Character ch = next();
                if (ch == null) {
                    fail("Unexpected EOF while reading JSON object");
                }
                text.append(ch);
                if (inString) {
                    if (escaped) {
                        escaped = false;
                    } else if (ch == '\\') {
                        escaped = true;
                    } else if (ch == '"') {
                        inString = false;
                    }
                    continue;
                }
                if (ch == '"') {
                    inString = true;
                } else if (ch == '{') {
                    depth += 1;
                } else if (ch == '}') {
                    depth -= 1;
                }
            }
            return text.toString();
        }

        private void parseNumberArray(Consumer<int[]> consumer) throws IOException {
            skipWhitespace();
            expectChar('[');
            skipWhitespace();
            if (peek() != null && peek() == ']') {
                next();
                consumer.accept(new int[0]);
                return;
            }

            StringBuilder token = new StringBuilder();
            List<Integer> values = new ArrayList<>();
            int index = 0;

            while (true) {
                Character ch = next();
                if (ch == null) {
                    fail("Unexpected EOF while reading number array");
                }
                if (ch == ']') {
                    if (token.length() > 0) {
                        values.add(Integer.parseInt(token.toString()));
                        token.setLength(0);
                    }
                    break;
                }
                if (ch == ',') {
                    if (token.length() == 0) fail("Unexpected empty number token");
                    values.add(Integer.parseInt(token.toString()));
                    token.setLength(0);
                    continue;
                }
                if (Character.isWhitespace(ch)) {
                    continue;
                }
                token.append(ch);
            }

            consumer.accept(values.stream().mapToInt(Integer::intValue).toArray());
        }

        private String readJsonString() throws IOException {
            expectChar('"');
            StringBuilder value = new StringBuilder();

            while (true) {
                Character ch = next();
                if (ch == null) {
                    fail("Unexpected EOF while reading JSON string");
                }
                if (ch == '"') {
                    return value.toString();
                }
                if (ch != '\\') {
                    value.append(ch);
                    continue;
                }
                Character escaped = next();
                if (escaped == null) {
                    fail("Unexpected EOF while reading JSON string escape");
                }
                if (escaped == 'u') {
                    StringBuilder hex = new StringBuilder();
                    for (int i = 0; i < 4; i += 1) {
                        Character hexChar = next();
                        if (hexChar == null) {
                            fail("Unexpected EOF while reading JSON unicode escape");
                        }
                        hex.append(hexChar);
                    }
                    value.append((char) Integer.parseInt(hex.toString(), 16));
                    continue;
                }
                switch (escaped) {
                    case 'b': value.append('\b'); break;
                    case 'f': value.append('\f'); break;
                    case 'n': value.append('\n'); break;
                    case 'r': value.append('\r'); break;
                    case 't': value.append('\t'); break;
                    default: value.append(escaped); break;
                }
            }
        }

        private void parseStringArray(Consumer<String[]> consumer) throws IOException {
            skipWhitespace();
            expectChar('[');
            skipWhitespace();
            if (peek() != null && peek() == ']') {
                next();
                consumer.accept(new String[0]);
                return;
            }

            List<String> values = new ArrayList<>();

            while (true) {
                String value = readJsonString();
                values.add(value);
                skipWhitespace();
                Character separator = next();
                if (separator == ']') {
                    break;
                }
                if (separator != ',') {
                    fail("Expected ',' or ']' but found '" + (separator == null ? "<eof>" : separator) + "'");
                }
                skipWhitespace();
            }

            consumer.accept(values.toArray(new String[0]));
        }
    }

    public static class HeapSnapshotInfo {
        String filePath;
        int pid;
        String stamp;
        int sequence;

        public HeapSnapshotInfo(String filePath, int pid, String stamp, int sequence) {
            this.filePath = filePath;
            this.pid = pid;
            this.stamp = stamp;
            this.sequence = sequence;
        }
    }

    public static HeapSnapshotInfo parseHeapFilename(String filePath) {
        String base = new File(filePath).getName();
        String pattern = "^Heap\\.(?<stamp>\\d{8}\\.\\d{6})\\.(?<pid>\\d+)\\.0\\.(?<seq>\\d+)\\.heapsnapshot$";
        java.util.regex.Pattern regex = java.util.regex.Pattern.compile(pattern);
        java.util.regex.Matcher match = regex.matcher(base);
        if (!match.find()) return null;

        return new HeapSnapshotInfo(
            filePath,
            Integer.parseInt(match.group("pid")),
            match.group("stamp"),
            Integer.parseInt(match.group("seq"))
        );
    }

    public static class SnapshotPair {
        String before;
        String after;
        Integer pid;
        int snapshotCount;
    }

    public static SnapshotPair resolvePair(Options options) {
        if (options.laneDir != null) {
            Path laneDirPath = Paths.get(options.laneDir);
            if (!Files.exists(laneDirPath)) {
                fail("Directory does not exist: " + options.laneDir);
            }

            List<HeapSnapshotInfo> entries = new ArrayList<>();
            try (DirectoryStream<Path> stream = Files.newDirectoryStream(laneDirPath)) {
                for (Path entry : stream) {
                    HeapSnapshotInfo info = parseHeapFilename(entry.toString());
                    if (info != null) {
                        if (options.pid == null || info.pid == options.pid) {
                            entries.add(info);
                        }
                    }
                }
            } catch (IOException e) {
                fail("Error reading directory: " + e.getMessage());
            }

            if (entries.isEmpty()) {
                fail("No matching heap snapshots found in " + options.laneDir);
            }

            entries.sort((left, right) -> {
                if (left.pid != right.pid) return Integer.compare(left.pid, right.pid);
                if (!left.stamp.equals(right.stamp)) return left.stamp.compareTo(right.stamp);
                return Integer.compare(left.sequence, right.sequence);
            });

            Map<Integer, List<HeapSnapshotInfo>> groups = new HashMap<>();
            for (HeapSnapshotInfo entry : entries) {
                groups.computeIfAbsent(entry.pid, k -> new ArrayList<>()).add(entry);
            }

            List<SnapshotCandidate> candidates = new ArrayList<>();
            for (Map.Entry<Integer, List<HeapSnapshotInfo>> groupEntry : groups.entrySet()) {
                List<HeapSnapshotInfo> group = groupEntry.getValue();
                if (group.size() < 2) continue;
                candidates.add(new SnapshotCandidate(
                    group.get(0).pid,
                    group.get(0).filePath,
                    group.get(group.size() - 1).filePath,
                    group.size()
                ));
            }

            if (candidates.isEmpty()) {
                fail("Need at least two snapshots for one PID in " + options.laneDir);
            }

            SnapshotCandidate chosen;
            if (options.pid != null) {
                chosen = candidates.stream()
                    .filter(c -> c.pid == options.pid)
                    .findFirst()
                    .orElse(null);
                if (chosen == null) {
                    fail("No PID with at least two snapshots matched in " + options.laneDir);
                }
            } else {
                chosen = candidates.stream()
                    .sorted((left, right) -> {
                        int cmp = Integer.compare(right.count, left.count);
                        if (cmp != 0) return cmp;
                        return Integer.compare(left.pid, right.pid);
                    })
                    .findFirst()
                    .orElse(null);
                if (chosen == null) {
                    fail("No PID with at least two snapshots matched in " + options.laneDir);
                }
            }

            SnapshotPair pair = new SnapshotPair();
            pair.before = chosen.before;
            pair.after = chosen.after;
            pair.pid = chosen.pid;
            pair.snapshotCount = chosen.count;
            return pair;
        }

        if (options.files.size() != 2) {
            printUsage();
            System.exit(1);
        }

        SnapshotPair pair = new SnapshotPair();
        pair.before = options.files.get(0);
        pair.after = options.files.get(1);
        pair.pid = null;
        pair.snapshotCount = 2;
        return pair;
    }

    public static class SnapshotSummary {
        int nodeCount;
        Map<String, NodeSummary> summary = new HashMap<>();
    }

    public static class NodeSummary {
        String type;
        String name;
        long selfSize;
        int count;
    }

    public static class SnapshotCandidate {
        int pid;
        String before;
        String after;
        int count;

        public SnapshotCandidate(int pid, String before, String after, int count) {
            this.pid = pid;
            this.before = before;
            this.after = after;
            this.count = count;
        }
    }

    public static SnapshotSummary parseSnapshotMeta(JsonStreamScanner scanner) throws IOException {
        scanner.find("\"snapshot\":");
        scanner.skipWhitespace();
        String metaObjectText = scanner.readBalancedObject();
        // Use Jackson for JSON parsing
        com.fasterxml.jackson.databind.ObjectMapper mapper = new com.fasterxml.jackson.databind.ObjectMapper();
        java.util.Map<String, Object> parsed = mapper.readValue(metaObjectText, java.util.Map.class);
        return new SnapshotSummary();
    }

    public static SnapshotSummary buildSummary(String filePath) {
        try {
            JsonStreamScanner scanner = new JsonStreamScanner(filePath);

            // Parse meta
            scanner.find("\"snapshot\":");
            scanner.skipWhitespace();
            String metaObjectText = scanner.readBalancedObject();
            com.fasterxml.jackson.databind.ObjectMapper mapper = new com.fasterxml.jackson.databind.ObjectMapper();
            java.util.Map<String, Object> parsed = mapper.readValue(metaObjectText, java.util.Map.class);
            java.util.Map<String, Object> meta = (java.util.Map<String, Object>) parsed.get("meta");
            if (meta == null) {
                fail("Invalid heap snapshot: " + filePath);
            }

            List<String> nodeFields = (List<String>) meta.get("node_fields");
            List<String> nodeTypes = (List<String>) ((List<?>) meta.get("node_types")).get(0);
            int typeIndex = nodeFields.indexOf("type");
            int nameIndex = nodeFields.indexOf("name");
            int selfSizeIndex = nodeFields.indexOf("self_size");
            if (typeIndex == -1 || nameIndex == -1 || selfSizeIndex == -1) {
                fail("Unsupported heap snapshot schema: " + filePath);
            }

            Map<String, NodeSummary> summaryByIndex = new HashMap<>();
            int nodeCount = 0;
            int currentTypeId = 0;
            int currentNameId = 0;
            long currentSelfSize = 0;

            scanner.find("\"nodes\":");
            int[] values = new int[0];
            scanner.parseNumberArray(arr -> values = arr);

            for (int i = 0; i < values.length; i++) {
                int fieldIndex = i % nodeFields.size();
                if (fieldIndex == typeIndex) {
                    currentTypeId = values[i];
                } else if (fieldIndex == nameIndex) {
                    currentNameId = values[i];
                } else if (fieldIndex == selfSizeIndex) {
                    currentSelfSize = values[i];
                }

                if (fieldIndex == nodeFields.size() - 1) {
                    String key = currentTypeId + "\t" + currentNameId;
                    NodeSummary current = summaryByIndex.get(key);
                    if (current == null) {
                        current = new NodeSummary();
                        current.typeId = currentTypeId;
                        current.nameId = currentNameId;
                        current.selfSize = 0;
                        current.count = 0;
                        summaryByIndex.put(key, current);
                    }
                    current.selfSize += currentSelfSize;
                    current.count += 1;
                    nodeCount += 1;
                }
            }

            Set<Integer> requiredNameIds = summaryByIndex.values().stream()
                .filter(s -> s.nameId >= 0)
                .map(s -> s.nameId)
                .collect(Collectors.toSet());

            Map<Integer, String> nameStrings = new HashMap<>();
            scanner.find("\"strings\":");
            String[] strings = new String[0];
            scanner.parseStringArray(arr -> strings = arr);

            for (int i = 0; i < strings.length; i++) {
                if (requiredNameIds.contains(i)) {
                    nameStrings.put(i, strings[i]);
                }
            }

            SnapshotSummary summary = new SnapshotSummary();
            summary.nodeCount = nodeCount;

            for (NodeSummary entry : summaryByIndex.values()) {
                String type = nodeTypes.get(entry.typeId);
                String name = nameStrings.getOrDefault(entry.nameId, "");
                String key = type + "\t" + name;
                NodeSummary ns = new NodeSummary();
                ns.type = type;
                ns.name = name;
                ns.selfSize = entry.selfSize;
                ns.count = entry.count;
                summary.summary.put(key, ns);
            }

            return summary;
        } catch (IOException e) {
            fail("Error reading snapshot: " + e.getMessage());
            return null;
        }
    }

    public static class NodeSummary {
        int typeId;
        int nameId;
        long selfSize;
        int count;
    }

    public static String formatBytes(long bytes) {
        if (Math.abs(bytes) >= 1024L * 1024) {
            return String.format("%.2f MiB", bytes / (1024.0 * 1024.0));
        }
        if (Math.abs(bytes) >= 1024) {
            return String.format("%.1f KiB", bytes / 1024.0);
        }
        return bytes + " B";
    }

    public static String formatDelta(long bytes) {
        return (bytes >= 0 ? "+" : "-") + formatBytes(Math.abs(bytes));
    }

    public static String truncate(String text, int maxLength) {
        if (text.length() <= maxLength) return text;
        return text.substring(0, maxLength - 1) + "…";
    }

    public static class DeltaRow {
        String type;
        String name;
        long sizeDelta;
        int countDelta;
        long afterSize;
        int afterCount;
    }

    public static void main(String[] args) {
        Options options = parseArgs(args);
        SnapshotPair pair = resolvePair(options);

        SnapshotSummary before = buildSummary(pair.before);
        SnapshotSummary after = buildSummary(pair.after);
        long minBytes = options.minKb * 1024L;

        List<DeltaRow> rows = new ArrayList<>();
        for (Map.Entry<String, NodeSummary> entry : after.summary.entrySet()) {
            String key = entry.getKey();
            NodeSummary next = entry.getValue();
            NodeSummary previous = before.summary.get(key);
            if (previous == null) {
                previous = new NodeSummary();
                previous.selfSize = 0;
                previous.count = 0;
            }

            long sizeDelta = next.selfSize - previous.selfSize;
            int countDelta = next.count - previous.count;

            if (sizeDelta < minBytes) continue;

            DeltaRow row = new DeltaRow();
            row.type = next.type;
            row.name = next.name;
            row.sizeDelta = sizeDelta;
            row.countDelta = countDelta;
            row.afterSize = next.selfSize;
            row.afterCount = next.count;
            rows.add(row);
        }

        rows.sort((left, right) -> {
            int cmp = Long.compare(right.sizeDelta, left.sizeDelta);
            if (cmp != 0) return cmp;
            return Integer.compare(right.countDelta, left.countDelta);
        });

        System.out.println("before: " + pair.before);
        System.out.println("after:  " + pair.after);
        if (pair.pid != null) {
            System.out.println("pid:    " + pair.pid + " (" + pair.snapshotCount + " snapshots found)");
        }
        long nodeDiff = after.nodeCount - before.nodeCount;
        System.out.println("nodes:   " + before.nodeCount + " -> " + after.nodeCount +
            (nodeDiff >= 0 ? " +" : " ") + nodeDiff);
        System.out.println("filter:  top=" + options.top + " min=" + options.minKb + " KiB");
        System.out.println("");

        if (rows.isEmpty()) {
            System.out.println("No entries exceeded the minimum delta.");
            return;
        }

        for (int i = 0; i < Math.min(options.top, rows.size()); i++) {
            DeltaRow row = rows.get(i);
            String sizeStr = formatDelta(row.sizeDelta).padStart(11);
            String countStr = ("count " + (row.countDelta >= 0 ? "+" : "") + row.countDelta).padStart(10);
            String typeStr = row.type.padEnd(16);
            String nameStr = truncate(row.name.isEmpty() ? "(empty)" : row.name, 96);
            System.out.println(String.join("  ", sizeStr, countStr, typeStr, nameStr));
        }
    }
}
