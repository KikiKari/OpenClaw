// abstraction-provenance: {"artifact_sha256": "4e133d5b657333da55bdf5bfe621303c146fd78b2b43e40e4d95f0c75c793f5d", "source_sha256": "dfe62418dcbef9ea8aa7f18ada4f57d0ef73593432b7c7cefd85ee87eee622b4", "target_language": "java"}
// github_publisher.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/github_publisher.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.*;
import java.util.concurrent.TimeUnit;
import java.util.regex.Pattern;
import java.util.stream.Collectors;

public class GithubPublisher {
    private static final Set<String> LANGUAGES = new HashSet<>(Arrays.asList(
            "perl5", "powershell", "perl6", "tcl", "javascript", "ruby", "python", "lua", "shell", 
            "go", "java", "c", "cpp", "php", "fsharp", "css"));

    public static class SyncResult {
        public final String revision;
        public final Map<String, Integer> counts;

        public SyncResult(String revision, Map<String, Integer> counts) {
            this.revision = revision;
            this.counts = counts;
        }
    }

    public static SyncResult synchronizeCheckout(String root) throws Exception {
        return synchronizeCheckout(root, "https://github.com/KikiKari/OpenClaw.git", "gateway1-abstractions");
    }

    public static SyncResult synchronizeCheckout(String root, String remote, String branch) throws Exception {
        Path rootPath = Paths.get(root).toAbsolutePath().normalize();
        if (!Files.exists(rootPath) || !Files.isDirectory(rootPath)) {
            throw new IllegalArgumentException("Root path does not exist or is not a directory");
        }

        Path tempDir = Files.createTempDirectory("abstractions-snapshot-");
        try {
            Path snapshot = tempDir.resolve("repo");
            
            ProcessBuilder cloneProcess = new ProcessBuilder(
                "git", "clone", "--quiet", "--depth=1", "--single-branch",
                "--branch", branch, "--", remote, snapshot.toString());
            Process clone = cloneProcess.start();
            if (!clone.waitFor(300, TimeUnit.SECONDS)) {
                clone.destroyForcibly();
                throw new RuntimeException("Git clone timed out");
            }
            if (clone.exitValue() != 0) {
                throw new RuntimeException("Git clone failed");
            }

            ProcessBuilder revParseProcess = new ProcessBuilder("git", "-C", snapshot.toString(), "rev-parse", "HEAD");
            Process revParse = revParseProcess.start();
            if (!revParse.waitFor(30, TimeUnit.SECONDS)) {
                revParse.destroyForcibly();
                throw new RuntimeException("Git rev-parse timed out");
            }
            
            String revision = new String(revParse.getInputStream().readAllBytes(), StandardCharsets.UTF_8).trim();
            
            Map<String, Integer> counts = new HashMap<>();
            
            for (String language : LANGUAGES.stream().sorted().collect(Collectors.toList())) {
                Path source = snapshot.resolve(language);
                Path target = rootPath.resolve(language);
                
                if (Files.isSymbolicLink(source) || Files.isSymbolicLink(target)) {
                    throw new IllegalArgumentException("Language directory is a symlink");
                }
                
                if (Files.exists(source) && !Files.isDirectory(source)) {
                    throw new IllegalArgumentException("Invalid remote language directory");
                }
                
                Files.createDirectories(target);
                
                Set<String> known = new HashSet<>();
                if (Files.exists(target)) {
                    try (var files = Files.list(target)) {
                        for (Path p : files.collect(Collectors.toList())) {
                            if (Files.isRegularFile(p) && !Files.isSymbolicLink(p)) {
                                known.add(getSha256(Files.readAllBytes(p)));
                            }
                        }
                    }
                }
                
                List<Path> files = new ArrayList<>();
                if (Files.exists(source)) {
                    try (var sourceFiles = Files.list(source)) {
                        files = sourceFiles.collect(Collectors.toList());
                    }
                    for (Path p : files) {
                        if (Files.isSymbolicLink(p) || !Files.isRegularFile(p)) {
                            throw new IllegalArgumentException("Invalid remote abstraction");
                        }
                    }
                }
                
                counts.put(language, files.size());
                
                for (Path item : files) {
                    byte[] data = Files.readAllBytes(item);
                    String digest = getSha256(data);
                    if (known.contains(digest)) {
                        continue;
                    }
                    
                    Path destination = target.resolve(item.getFileName().toString());
                    if (Files.exists(destination) || Files.isSymbolicLink(destination)) {
                        String stem = item.getFileName().toString();
                        int lastDot = stem.lastIndexOf('.');
                        if (lastDot > 0) {
                            stem = stem.substring(0, lastDot);
                        } else {
                            stem = item.getFileName().toString();
                        }
                        String suffix = lastDot > 0 ? item.getFileName().toString().substring(lastDot) : "";
                        destination = target.resolve(stem + "__pool_" + digest + suffix);
                    }
                    
                    try {
                        Files.write(destination, data, StandardOpenOption.CREATE_NEW);
                    } catch (FileAlreadyExistsException e) {
                        if (Files.isSymbolicLink(destination) || 
                            !Files.isRegularFile(destination) || 
                            !Arrays.equals(Files.readAllBytes(destination), data)) {
                            throw new IllegalArgumentException("Local abstraction conflict");
                        }
                    }
                    known.add(digest);
                }
            }
            
            return new SyncResult(revision, counts);
        } finally {
            deleteRecursively(tempDir);
        }
    }

    public static void updateStatusCounts(Path path, String revision, Map<String, Integer> counts) throws IOException {
        String text = Files.readString(path, StandardCharsets.UTF_8);
        
        List<String> rows = new ArrayList<>();
        rows.add("## Bestand");
        rows.add("");
        rows.add("GitHub-Stand: `" + revision + "`");
        rows.add("");
        rows.add("| Zielsprache | Dateien |");
        rows.add("|---|---:|");
        
        for (String language : LANGUAGES.stream().sorted().collect(Collectors.toList())) {
            rows.add("| " + language + " | " + counts.getOrDefault(language, 0) + " |");
        }
        
        int total = counts.values().stream().mapToInt(Integer::intValue).sum();
        rows.add("| **gesamt** | **" + total + "** |");
        rows.add("");
        rows.add("");
        
        String replacement = String.join("\n", rows);
        text = text.replaceFirst("(?s)## Bestand\\n.*?(?=## Quellen\\n)", replacement);
        
        Files.writeString(path, text, StandardCharsets.UTF_8);
    }

    public static void queueArtifact(Map<String, Object> state, String root, String pathStr) throws Exception {
        Path rootPath = Paths.get(root).toAbsolutePath().normalize();
        Path path = Paths.get(pathStr).toAbsolutePath().normalize();
        
        if (Files.isSymbolicLink(path)) {
            throw new IllegalArgumentException("Artifact must not be a symlink");
        }
        
        Path relative = rootPath.relativize(path);
        String relativeStr = relative.toString().replace('\\', '/');
        
        if (!relativeStr.equals("STATUS.md")) {
            if (relative.getNameCount() == 0 || !LANGUAGES.contains(relative.getName(0).toString())) {
                throw new IllegalArgumentException("Artifact is outside a language directory");
            }
        }
        
        @SuppressWarnings("unchecked")
        Map<String, String> pending = (Map<String, String>) state.computeIfAbsent("ausstehende_veroeffentlichungen", k -> new HashMap<>());
        byte[] data = Files.readAllBytes(path);
        pending.put(relativeStr, getSha256(data));
    }

    public static boolean publishPending(String root, Map<String, Object> state, Runnable save, String token) throws Exception {
        return publishPending(root, state, save, token, null);
    }

    public static boolean publishPending(String root, Map<String, Object> state, Runnable save, String token, 
                                       java.util.function.Function<String, SyncResult> sync) throws Exception {
        @SuppressWarnings("unchecked")
        Map<String, String> pending = (Map<String, String>) state.getOrDefault("ausstehende_veroeffentlichungen", new HashMap<>());
        
        if (!(pending instanceof Map)) {
            throw new IllegalArgumentException("Invalid publication queue");
        }
        
        if (pending.isEmpty() && sync == null) {
            return true;
        }
        
        if (token == null || token.trim().isEmpty()) {
            return false;
        }
        
        Path rootPath = Paths.get(root).toAbsolutePath().normalize();
        Map<String, String> headers = new HashMap<>();
        headers.put("Authorization", "Bearer " + token.trim());
        headers.put("Accept", "application/vnd.github+json");
        headers.put("X-GitHub-Api-Version", "2022-11-28");
        headers.put("User-Agent", "abstractions-manager");
        
        boolean success = true;
        List<Map.Entry<String, String>> entries = new ArrayList<>(pending.entrySet());
        entries.sort((a, b) -> Boolean.compare(a.getKey().equals("STATUS.md"), b.getKey().equals("STATUS.md")));
        
        boolean synced = false;
        
        for (Map.Entry<String, String> entry : entries) {
            String name = entry.getKey();
            String expected = entry.getValue();
            
            try {
                Path path = rootPath.resolve(name);
                if (Files.isSymbolicLink(path) || !rootPath.relativize(path.toAbsolutePath().normalize()).toString().replace('\\', '/').equals(name)) {
                    throw new IllegalArgumentException("Invalid queued path");
                }
                
                byte[] data = Files.readAllBytes(path);
                if (!getSha256(data).equals(expected)) {
                    throw new IllegalArgumentException("Queued artifact changed");
                }
                
                if (name.equals("STATUS.md") && sync != null) {
                    if (!success) {
                        throw new IllegalArgumentException("Artifact publication incomplete");
                    }
                    SyncResult result = sync.apply(root);
                    String revision = result.revision;
                    Map<String, Integer> counts = result.counts;
                    synced = true;
                    updateStatusCounts(path, revision, counts);
                    data = Files.readAllBytes(path);
                    expected = getSha256(data);
                    pending.put(name, expected);
                    save.run();
                }
                
                String endpoint = "https://api.github.com/repos/KikiKari/OpenClaw/contents/" + name.replace(" ", "%20");
                Map<String, Object> existing = fetchContent(endpoint + "?ref=gateway1-abstractions", headers);
                
                if (name.equals("STATUS.md") && existing != null && !same(existing, data)) {
                    Object shaObj = existing.get("sha");
                    if (!(shaObj instanceof String) || ((String) shaObj).isEmpty()) {
                        throw new IllegalArgumentException("Missing remote status version");
                    }
                    String sha = (String) shaObj;
                    
                    Map<String, Object> bodyData = new HashMap<>();
                    bodyData.put("message", "Update abstraction status");
                    bodyData.put("branch", "gateway1-abstractions");
                    bodyData.put("content", Base64.getEncoder().encodeToString(data));
                    bodyData.put("sha", sha);
                    
                    String jsonBody = toJson(bodyData);
                    makeRequest(endpoint, "PUT", jsonBody, headers);
                } else if (existing != null && !same(existing, data)) {
                    Path candidate = Paths.get(name);
                    String alternateName = (candidate.getParent() == null ? "" : candidate.getParent().toString() + "/") +
                                         (candidate.getFileName().toString().contains(".") ? 
                                          candidate.getFileName().toString().substring(0, candidate.getFileName().toString().lastIndexOf('.')) : 
                                          candidate.getFileName().toString()) + 
                                         "_" + expected.substring(0, 12) + 
                                         (candidate.getFileName().toString().contains(".") ? 
                                          candidate.getFileName().toString().substring(candidate.getFileName().toString().lastIndexOf('.')) : "");
                    
                    String alternateEndpoint = "https://api.github.com/repos/KikiKari/OpenClaw/contents/" + alternateName.replace(" ", "%20");
                    Map<String, Object> alternateExisting = fetchContent(alternateEndpoint + "?ref=gateway1-abstractions", headers);
                    
                    if (alternateExisting != null && !same(alternateExisting, data)) {
                        throw new IllegalArgumentException("Remote artifact conflict");
                    }
                }
                
                if (existing == null) {
                    Map<String, Object> bodyData = new HashMap<>();
                    bodyData.put("message", "Publish script abstraction");
                    bodyData.put("branch", "gateway1-abstractions");
                    bodyData.put("content", Base64.getEncoder().encodeToString(data));
                    
                    String jsonBody = toJson(bodyData);
                    makeRequest(endpoint, "PUT", jsonBody, headers);
                }
                
                pending.remove(name);
                save.run();
            } catch (Exception e) {
                success = false;
            }
        }
        
        if (sync != null && !synced) {
            try {
                sync.apply(root);
            } catch (Exception e) {
                success = false;
            }
        }
        
        return success;
    }

    private static Map<String, Object> fetchContent(String url, Map<String, String> headers) throws Exception {
        HttpURLConnection connection = (HttpURLConnection) new URL(url).openConnection();
        for (Map.Entry<String, String> header : headers.entrySet()) {
            connection.setRequestProperty(header.getKey(), header.getValue());
        }
        connection.setRequestMethod("GET");
        connection.setConnectTimeout(60000);
        connection.setReadTimeout(60000);
        
        int responseCode = connection.getResponseCode();
        if (responseCode == 404) {
            connection.disconnect();
            return null;
        }
        
        if (responseCode != 200) {
            throw new RuntimeException("HTTP " + responseCode);
        }
        
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(connection.getInputStream()))) {
            StringBuilder response = new StringBuilder();
            String line;
            while ((line = reader.readLine()) != null) {
                response.append(line);
            }
            return fromJson(response.toString());
        } finally {
            connection.disconnect();
        }
    }

    private static void makeRequest(String url, String method, String body, Map<String, String> headers) throws Exception {
        HttpURLConnection connection = (HttpURLConnection) new URL(url).openConnection();
        for (Map.Entry<String, String> header : headers.entrySet()) {
            connection.setRequestProperty(header.getKey(), header.getValue());
        }
        connection.setRequestMethod(method);
        connection.setDoOutput(true);
        connection.setConnectTimeout(60000);
        connection.setReadTimeout(60000);
        
        if (body != null) {
            try (OutputStream os = connection.getOutputStream()) {
                os.write(body.getBytes(StandardCharsets.UTF_8));
            }
        }
        
        int responseCode = connection.getResponseCode();
        if (responseCode != 200 && responseCode != 201) {
            throw new RuntimeException("HTTP " + responseCode);
        }
        
        connection.getInputStream().close();
        connection.disconnect();
    }

    private static boolean same(Map<String, Object> existing, byte[] data) {
        if (existing == null || !(existing instanceof Map)) {
            return false;
        }
        
        Object encoding = existing.get("encoding");
        Object content = existing.get("content");
        
        if (!"base64".equals(encoding) || !(content instanceof String)) {
            return false;
        }
        
        try {
            byte[] decoded = Base64.getDecoder().decode((String) content);
            return Arrays.equals(decoded, data);
        } catch (Exception e) {
            return false;
        }
    }

    private static String getSha256(byte[] data) throws NoSuchAlgorithmException {
        MessageDigest digest = MessageDigest.getInstance("SHA-256");
        byte[] hash = digest.digest(data);
        StringBuilder hexString = new StringBuilder();
        for (byte b : hash) {
            String hex = Integer.toHexString(0xff & b);
            if (hex.length() == 1) {
                hexString.append('0');
            }
            hexString.append(hex);
        }
        return hexString.toString();
    }

    private static void deleteRecursively(Path path) throws IOException {
        if (Files.exists(path)) {
            if (Files.isDirectory(path)) {
                try (var files = Files.list(path)) {
                    for (Path child : files.collect(Collectors.toList())) {
                        deleteRecursively(child);
                    }
                }
            }
            Files.delete(path);
        }
    }

    private static String toJson(Map<String, Object> map) {
        StringBuilder sb = new StringBuilder("{");
        boolean first = true;
        for (Map.Entry<String, Object> entry : map.entrySet()) {
            if (!first) sb.append(",");
            sb.append("\"").append(entry.getKey()).append("\":");
            if (entry.getValue() instanceof String) {
                sb.append("\"").append(entry.getValue()).append("\"");
            } else {
                sb.append(entry.getValue().toString());
            }
            first = false;
        }
        sb.append("}");
        return sb.toString();
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> fromJson(String json) {
        // Simple JSON parser for basic objects - only handles flat maps with string values
        Map<String, Object> result = new HashMap<>();
        json = json.trim();
        if (json.startsWith("{") && json.endsWith("}")) {
            json = json.substring(1, json.length() - 1);
            String[] pairs = json.split(",");
            for (String pair : pairs) {
                String[] keyValue = pair.split(":");
                if (keyValue.length == 2) {
                    String key = keyValue[0].trim().replaceAll("^\"|\"$", "");
                    String value = keyValue[1].trim().replaceAll("^\"|\"$", "");
                    result.put(key, value);
                }
            }
        }
        return result;
    }
}
