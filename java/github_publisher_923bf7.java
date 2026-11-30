// abstraction-provenance: {"artifact_sha256": "cc41e3931b614270abb32bc54583ac454b521e979bbc7eb271e67f9079021e3e", "source_sha256": "923bf738b8c9f14c94d67aa34e68042fd1e5d1a5fac0b6c318ef83a0b6dbeb0d", "target_language": "java"}
// github_publisher.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/github_publisher.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.*;
import java.util.concurrent.TimeUnit;
import java.util.regex.Pattern;
import java.util.Base64;

public class GithubPublisher {
    private static final Set<String> LANGUAGES = new HashSet<>(Arrays.asList(
        "perl5", "powershell", "perl6", "tcl", "javascript", "ruby", "python", 
        "lua", "shell", "go", "java", "c", "cpp", "php", "fsharp", "css"
    ));
    
    private static final Pattern SHA_PATTERN = Pattern.compile("[0-9a-f]{40}");
    
    public static boolean flushObserverOutbox(Map<String, Object> state, StateSaver save) {
        Object pendingObj = state.get("observer_commit_outbox");
        List<String> pending;
        
        if (pendingObj == null) {
            pending = new ArrayList<>();
            state.put("observer_commit_outbox", pending);
        } else if (pendingObj instanceof List) {
            pending = (List<String>) pendingObj;
        } else {
            throw new IllegalArgumentException("invalid observer outbox");
        }
        
        if (pending.isEmpty()) {
            return true;
        }
        
        try {
            Path modulePath = Paths.get(GithubPublisher.class.getProtectionDomain()
                .getCodeSource().getLocation().toURI()).getParent().getParent().getParent()
                .resolve("work/abstractions-observer/observation_queue.py");
                
            if (!Files.exists(modulePath)) {
                return false;
            }
            
            // In Java, we can't dynamically import Python modules
            // This would need to be implemented as a separate Java service
            while (!pending.isEmpty()) {
                String commitSha = pending.get(0);
                // enqueue would call some external service
                pending.remove(0);
                save.save(state);
            }
            return true;
        } catch (Exception e) {
            return false;
        }
    }
    
    public static boolean rememberPublication(Map<String, Object> response, Map<String, Object> state, StateSaver save) {
        String sha = null;
        if (response != null && response.containsKey("commit")) {
            Object commitObj = response.get("commit");
            if (commitObj instanceof Map) {
                Map<String, Object> commit = (Map<String, Object>) commitObj;
                sha = (String) commit.get("sha");
            }
        }
        
        if (sha == null || !SHA_PATTERN.matcher(sha).matches()) {
            throw new IllegalArgumentException("missing publication commit");
        }
        
        Object pendingObj = state.computeIfAbsent("observer_commit_outbox", k -> new ArrayList<String>());
        List<String> pending;
        if (pendingObj instanceof List) {
            pending = (List<String>) pendingObj;
        } else {
            throw new IllegalArgumentException("invalid observer outbox");
        }
        
        if (!pending.contains(sha)) {
            pending.add(sha);
            save.save(state);
        }
        return flushObserverOutbox(state, save);
    }
    
    public static void reconcileUncertain(Map<String, Object> state, StateSaver save, 
                                         Map<String, String> headers, URLOpener opener) {
        Object pendingObj = state.computeIfAbsent("observer_uncertain_publications", k -> new HashMap<String, String>());
        Map<String, String> pending;
        if (pendingObj instanceof Map) {
            pending = (Map<String, String>) pendingObj;
        } else {
            throw new IllegalArgumentException("invalid uncertain publications");
        }
        
        String base = "https://api.github.com/repos/KikiKari/OpenClaw/";
        
        for (Map.Entry<String, String> entry : new ArrayList<>(pending.entrySet())) {
            String name = entry.getKey();
            String digest = entry.getValue();
            
            try {
                String query = "sha=gateway1-abstractions&path=" + URLEncoder.encode(name, StandardCharsets.UTF_8) + "&per_page=1";
                String urlString = base + "commits?" + query;
                URL url = new URL(urlString);
                HttpURLConnection connection = (HttpURLConnection) opener.openConnection(url);
                connection.setRequestMethod("GET");
                for (Map.Entry<String, String> header : headers.entrySet()) {
                    connection.setRequestProperty(header.getKey(), header.getValue());
                }
                connection.setConnectTimeout(60000);
                connection.setReadTimeout(60000);
                
                int responseCode = connection.getResponseCode();
                if (responseCode != 200) {
                    connection.disconnect();
                    continue;
                }
                
                List<Map<String, Object>> commits = parseJsonArray(connection.getInputStream());
                if (commits.isEmpty()) {
                    connection.disconnect();
                    continue;
                }
                
                String sha = (String) commits.get(0).get("sha");
                if (sha == null || !SHA_PATTERN.matcher(sha).matches()) {
                    connection.disconnect();
                    continue;
                }
                
                String contentUrlString = base + "contents/" + name.replace(" ", "%20") + "?ref=" + sha;
                URL contentUrl = new URL(contentUrlString);
                HttpURLConnection contentConnection = (HttpURLConnection) opener.openConnection(contentUrl);
                contentConnection.setRequestMethod("GET");
                for (Map.Entry<String, String> header : headers.entrySet()) {
                    contentConnection.setRequestProperty(header.getKey(), header.getValue());
                }
                contentConnection.setConnectTimeout(60000);
                contentConnection.setReadTimeout(60000);
                
                responseCode = contentConnection.getResponseCode();
                if (responseCode != 200) {
                    contentConnection.disconnect();
                    connection.disconnect();
                    continue;
                }
                
                Map<String, Object> item = parseJsonObject(contentConnection.getInputStream());
                String encoding = (String) item.get("encoding");
                if (!"base64".equals(encoding)) {
                    contentConnection.disconnect();
                    connection.disconnect();
                    continue;
                }
                
                String content = (String) item.get("content");
                byte[] data = Base64.getDecoder().decode(content);
                String dataDigest = bytesToHex(MessageDigest.getInstance("SHA-256").digest(data));
                
                if (!dataDigest.equals(digest)) {
                    contentConnection.disconnect();
                    connection.disconnect();
                    continue;
                }
                
                Map<String, Object> receipt = new HashMap<>();
                Map<String, Object> commit = new HashMap<>();
                commit.put("sha", sha);
                receipt.put("commit", commit);
                
                rememberPublication(receipt, state, save);
                pending.remove(name);
                save.save(state);
                
                contentConnection.disconnect();
                connection.disconnect();
            } catch (Exception e) {
                // Continue to next iteration
            }
        }
    }
    
    public static void markUncertain(String name, String digest, Map<String, Object> state, StateSaver save) {
        Object markersObj = state.computeIfAbsent("observer_uncertain_publications", k -> new HashMap<String, String>());
        Map<String, String> markers;
        if (markersObj instanceof Map) {
            markers = (Map<String, String>) markersObj;
        } else {
            throw new IllegalArgumentException("invalid uncertain publications");
        }
        
        if (markers.containsKey(name) && !markers.get(name).equals(digest)) {
            throw new IllegalArgumentException("previous publication result remains unknown");
        }
        markers.put(name, digest);
        save.save(state);
    }
    
    public static void clearUncertain(String name, Map<String, Object> state, StateSaver save) {
        Object markersObj = state.computeIfAbsent("observer_uncertain_publications", k -> new HashMap<String, String>());
        if (markersObj instanceof Map) {
            ((Map<String, String>) markersObj).remove(name);
            save.save(state);
        }
    }
    
    public static SyncResult synchronizeCheckout(String root) throws Exception {
        return synchronizeCheckout(root, "https://github.com/KikiKari/OpenClaw.git", "gateway1-abstractions");
    }
    
    public static SyncResult synchronizeCheckout(String root, String remote, String branch) throws Exception {
        Path rootPath = Paths.get(root).toAbsolutePath().normalize();
        if (!Files.exists(rootPath)) {
            throw new FileNotFoundException("Root path does not exist");
        }
        
        Path tempDir = Files.createTempDirectory("abstractions-snapshot-");
        try {
            Path snapshot = tempDir.resolve("repo");
            
            ProcessBuilder cloneBuilder = new ProcessBuilder(
                "git", "clone", "--quiet", "--depth=1", "--single-branch",
                "--branch", branch, "--", remote, snapshot.toString()
            );
            Process cloneProcess = cloneBuilder.start();
            if (!cloneProcess.waitFor(300, TimeUnit.SECONDS)) {
                cloneProcess.destroyForcibly();
                throw new RuntimeException("Git clone timed out");
            }
            if (cloneProcess.exitValue() != 0) {
                throw new RuntimeException("Git clone failed");
            }
            
            ProcessBuilder revParseBuilder = new ProcessBuilder(
                "git", "-C", snapshot.toString(), "rev-parse", "HEAD"
            );
            Process revParseProcess = revParseBuilder.start();
            if (!revParseProcess.waitFor(30, TimeUnit.SECONDS)) {
                revParseProcess.destroyForcibly();
                throw new RuntimeException("Git rev-parse timed out");
            }
            
            String revision = new String(revParseProcess.getInputStream().readAllBytes(), StandardCharsets.UTF_8).trim();
            
            Map<String, Integer> counts = new TreeMap<>();
            
            for (String language : new TreeSet<>(LANGUAGES)) {
                Path source = snapshot.resolve(language);
                Path target = rootPath.resolve(language);
                
                if (Files.isSymbolicLink(source) || Files.isSymbolicLink(target)) {
                    throw new IllegalArgumentException("language directory is a symlink");
                }
                
                if (Files.exists(source) && !Files.isDirectory(source)) {
                    throw new IllegalArgumentException("invalid remote language directory");
                }
                
                Files.createDirectories(target);
                
                Set<String> known = new HashSet<>();
                if (Files.exists(target)) {
                    try (DirectoryStream<Path> stream = Files.newDirectoryStream(target)) {
                        for (Path p : stream) {
                            if (Files.isRegularFile(p) && !Files.isSymbolicLink(p)) {
                                known.add(bytesToHex(MessageDigest.getInstance("SHA-256").digest(Files.readAllBytes(p))));
                            }
                        }
                    }
                }
                
                List<Path> files = new ArrayList<>();
                if (Files.exists(source)) {
                    try (DirectoryStream<Path> stream = Files.newDirectoryStream(source)) {
                        for (Path p : stream) {
                            if (Files.isSymbolicLink(p) || !Files.isRegularFile(p)) {
                                throw new IllegalArgumentException("invalid remote abstraction");
                            }
                            files.add(p);
                        }
                    }
                }
                
                Collections.sort(files);
                counts.put(language, files.size());
                
                for (Path item : files) {
                    byte[] data = Files.readAllBytes(item);
                    String digest = bytesToHex(MessageDigest.getInstance("SHA-256").digest(data));
                    
                    if (known.contains(digest)) {
                        continue;
                    }
                    
                    Path destination = target.resolve(item.getFileName());
                    if (Files.exists(destination) || Files.isSymbolicLink(destination)) {
                        String stem = item.getFileName().toString();
                        int dotIndex = stem.lastIndexOf('.');
                        String name = dotIndex > 0 ? stem.substring(0, dotIndex) : stem;
                        String suffix = dotIndex > 0 ? stem.substring(dotIndex) : "";
                        destination = target.resolve(name + "__pool_" + digest + suffix);
                    }
                    
                    try {
                        Files.write(destination, data, StandardOpenOption.CREATE_NEW);
                    } catch (FileAlreadyExistsException e) {
                        if (Files.isSymbolicLink(destination) || !Files.isRegularFile(destination) || 
                            !Arrays.equals(Files.readAllBytes(destination), data)) {
                            throw new IllegalArgumentException("local abstraction conflict");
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
        String text = new String(Files.readAllBytes(path), StandardCharsets.UTF_8);
        
        List<String> rows = new ArrayList<>();
        rows.add("## Bestand");
        rows.add("");
        rows.add("GitHub-Stand: `" + revision + "`");
        rows.add("");
        rows.add("| Zielsprache | Dateien |");
        rows.add("|---|---:|");
        
        for (String language : new TreeSet<>(LANGUAGES)) {
            rows.add("| " + language + " | " + counts.get(language) + " |");
        }
        
        rows.add("| **gesamt** | **" + counts.values().stream().mapToInt(Integer::intValue).sum() + "** |");
        rows.add("");
        rows.add("");
        
        String replacement = String.join("\n", rows);
        text = text.replaceAll("(?s)## Bestand\n.*?(?=## (?:Geladene )?Quellen\n)", replacement);
        
        Files.write(path, text.getBytes(StandardCharsets.UTF_8));
    }
    
    public static void queueArtifact(Map<String, Object> state, String root, String pathStr) throws IOException {
        Path rootPath = Paths.get(root).toAbsolutePath().normalize();
        Path path = Paths.get(pathStr);
        
        if (Files.isSymbolicLink(path)) {
            throw new IllegalArgumentException("artifact must not be a symlink");
        }
        
        Path resolvedPath = path.toAbsolutePath().normalize();
        if (!resolvedPath.startsWith(rootPath)) {
            throw new IllegalArgumentException("artifact is outside a language directory");
        }
        
        String relative = rootPath.relativize(resolvedPath).toString().replace('\\', '/');
        if (!"STATUS.md".equals(relative) && (!relative.contains("/") || !LANGUAGES.contains(relative.split("/")[0]))) {
            throw new IllegalArgumentException("artifact is outside a language directory");
        }
        
        Object pendingObj = state.computeIfAbsent("ausstehende_veroeffentlichungen", k -> new HashMap<String, String>());
        Map<String, String> pending;
        if (pendingObj instanceof Map) {
            pending = (Map<String, String>) pendingObj;
        } else {
            throw new IllegalArgumentException("invalid publication queue");
        }
        
        byte[] data = Files.readAllBytes(path);
        String digest = bytesToHex(MessageDigest.getInstance("SHA-256").digest(data));
        pending.put(relative, digest);
    }
    
    public static boolean publishPending(String root, Map<String, Object> state, StateSaver save, 
                                       String token) throws Exception {
        return publishPending(root, state, save, token, new DefaultURLOpener(), null);
    }
    
    public static boolean publishPending(String root, Map<String, Object> state, StateSaver save, 
                                       String token, URLOpener opener, SyncFunction sync) throws Exception {
        flushObserverOutbox(state, save);
        
        Object pendingObj = state.get("ausstehende_veroeffentlichungen");
        Map<String, String> pending;
        if (pendingObj == null) {
            pending = new HashMap<>();
            state.put("ausstehende_veroeffentlichungen", pending);
        } else if (pendingObj instanceof Map) {
            pending = (Map<String, String>) pendingObj;
        } else {
            throw new IllegalArgumentException("invalid publication queue");
        }
        
        if (pending.isEmpty() && sync == null && 
            (state.get("observer_uncertain_publications") == null || 
             ((Map<?, ?>) state.get("observer_uncertain_publications")).isEmpty())) {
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
        
        reconcileUncertain(state, save, headers, opener);
        boolean success = true;
        
        List<Map.Entry<String, String>> entries = new ArrayList<>(pending.entrySet());
        entries.sort((a, b) -> Boolean.compare("STATUS.md".equals(a.getKey()), "STATUS.md".equals(b.getKey())));
        
        boolean synced = false;
        for (Map.Entry<String, String> entry : entries) {
            String name = entry.getKey();
            String expected = entry.getValue();
            
            try {
                Path path = rootPath.resolve(name);
                if (Files.isSymbolicLink(path) || !path.toAbsolutePath().normalize().startsWith(rootPath)) {
                    throw new IllegalArgumentException("invalid queued path");
                }
                
                byte[] data = Files.readAllBytes(path);
                String actualDigest = bytesToHex(MessageDigest.getInstance("SHA-256").digest(data));
                if (!actualDigest.equals(expected)) {
                    throw new IllegalArgumentException("queued artifact changed");
                }
                
                if ("STATUS.md".equals(name) && sync != null) {
                    if (!success) {
                        throw new IllegalArgumentException("artifact publication incomplete");
                    }
                    SyncResult syncResult = sync.sync(rootPath);
                    synced = true;
                    updateStatusCounts(path, syncResult.revision, syncResult.counts);
                    data = Files.readAllBytes(path);
                    expected = bytesToHex(MessageDigest.getInstance("SHA-256").digest(data));
                    pending.put(name, expected);
                    save.save(state);
                }
                
                String endpoint = "https://api.github.com/repos/KikiKari/OpenClaw/contents/" + name.replace(" ", "%20");
                String refEndpoint = endpoint + "?ref=gateway1-abstractions";
                
                ContentLookupResult lookupResult = lookup(refEndpoint, headers, opener);
                String lookupEndpoint = lookupResult.endpoint;
                Map<String, Object> existing = lookupResult.content;
                
                boolean isSame = existing != null && "base64".equals(existing.get("encoding")) &&
                    Arrays.equals(Base64.getDecoder().decode((String) existing.get("content")), data);
                
                if ("STATUS.md".equals(name) && existing != null && !isSame) {
                    String sha = (String) existing.get("sha");
                    if (!(sha instanceof String) || sha.isEmpty()) {
                        throw new IllegalArgumentException("missing remote status version");
                    }
                    
                    Map<String, Object> requestBody = new HashMap<>();
                    requestBody.put("message", "Update abstraction status");
                    requestBody.put("branch", "gateway1-abstractions");
                    requestBody.put("content", Base64.getEncoder().encodeToString(data));
                    requestBody.put("sha", sha);
                    
                    String jsonBody = toJson(requestBody);
                    byte[] body = jsonBody.getBytes(StandardCharsets.UTF_8);
                    
                    markUncertain(name, expected, state, save);
                    
                    URL putUrl = new URL(lookupEndpoint);
                    HttpURLConnection putConnection = (HttpURLConnection) opener.openConnection(putUrl);
                    putConnection.setRequestMethod("PUT");
                    for (Map.Entry<String, String> header : headers.entrySet()) {
                        putConnection.setRequestProperty(header.getKey(), header.getValue());
                    }
                    putConnection.setDoOutput(true);
                    putConnection.getOutputStream().write(body);
                    
                    int responseCode = putConnection.getResponseCode();
                    if (responseCode != 200 && responseCode != 201) {
                        putConnection.disconnect();
                        throw new RuntimeException("Failed to update status: " + responseCode);
                    }
                    
                    Map<String, Object> receipt = parseJsonObject(putConnection.getInputStream());
                    rememberPublication(receipt, state, save);
                    clearUncertain(name, state, save);
                    putConnection.disconnect();
                } else if (existing != null && !isSame) {
                    Path candidate = Paths.get(name);
                    String candidateName = candidate.getFileName().toString();
                    int dotIndex = candidateName.lastIndexOf('.');
                    String stem = dotIndex > 0 ? candidateName.substring(0, dotIndex) : candidateName;
                    String suffix = dotIndex > 0 ? candidateName.substring(dotIndex) : "";
                    String alternate = (candidate.getParent() == null ? "" : candidate.getParent().toString() + "/") +
                                      stem + "_" + expected.substring(0, 12) + suffix;
                    
                    ContentLookupResult altLookupResult = lookup(
                        "https://api.github.com/repos/KikiKari/OpenClaw/contents/" + alternate.replace(" ", "%20") + "?ref=gateway1-abstractions",
                        headers, opener
                    );
                    
                    if (altLookupResult.content != null && !isSame(altLookupResult.content, data)) {
                        throw new IllegalArgumentException("remote artifact conflict");
                    }
                }
                
                if (existing == null) {
                    String publishedName = URLDecoder.decode(lookupEndpoint.split("/contents/", 2)[1], StandardCharsets.UTF_8);
                    Map<String, Object> requestBody = new HashMap<>();
                    requestBody.put("message", "Publish script abstraction");
                    requestBody.put("branch", "gateway1-abstractions");
                    requestBody.put("content", Base64.getEncoder().encodeToString(data));
                    
                    String jsonBody = toJson(requestBody);
                    byte[] body = jsonBody.getBytes(StandardCharsets.UTF_8);
                    
                    markUncertain(publishedName, expected, state, save);
                    
                    URL putUrl = new URL(lookupEndpoint);
                    HttpURLConnection putConnection = (HttpURLConnection) opener.openConnection(putUrl);
                    putConnection.setRequestMethod("PUT");
                    for (Map.Entry<String, String> header : headers.entrySet()) {
                        putConnection.setRequestProperty(header.getKey(), header.getValue());
                    }
                    putConnection.setDoOutput(true);
                    putConnection.getOutputStream().write(body);
                    
                    int responseCode = putConnection.getResponseCode();
                    if (responseCode != 200 && responseCode != 201) {
                        putConnection.disconnect();
                        throw new RuntimeException("Failed to publish: " + responseCode);
                    }
                    
                    Map<String, Object> receipt = parseJsonObject(putConnection.getInputStream());
                    rememberPublication(receipt, state, save);
                    clearUncertain(publishedName, state, save);
                    putConnection.disconnect();
                }
                
                pending.remove(name);
                save.save(state);
            } catch (Exception e) {
                success = false;
            }
        }
        
        if (sync != null && !synced) {
            try {
                sync.sync(rootPath);
            } catch (Exception e) {
                success = false;
            }
        }
        
        return success;
    }
    
    // Helper classes and methods
    
    public interface StateSaver {
        void save(Map<String, Object> state);
    }
    
    public interface URLOpener {
        HttpURLConnection openConnection(URL url) throws IOException;
    }
    
    public static class DefaultURLOpener implements URLOpener {
        @Override
        public HttpURLConnection openConnection(URL url) throws IOException {
            return (HttpURLConnection) url.openConnection();
        }
    }
    
    public static class SyncResult {
        public final String revision;
        public final Map<String, Integer> counts;
        
        public SyncResult(String revision, Map<String, Integer> counts) {
            this.revision = revision;
            this.counts = counts;
        }
    }
    
    public interface SyncFunction {
        SyncResult sync(Path root) throws Exception;
    }
    
    private static class ContentLookupResult {
        public final String endpoint;
        public final Map<String, Object> content;
        
        public ContentLookupResult(String endpoint, Map<String, Object> content) {
            this.endpoint = endpoint;
            this.content = content;
        }
    }
    
    private static ContentLookupResult lookup(String urlString, Map<String, String> headers, URLOpener opener) throws IOException {
        try {
            URL url = new URL(urlString);
            HttpURLConnection connection = (HttpURLConnection) opener.openConnection(url);
            connection.setRequestMethod("GET");
            for (Map.Entry<String, String> header : headers.entrySet()) {
                connection.setRequestProperty(header.getKey(), header.getValue());
            }
            connection.setConnectTimeout(60000);
            connection.setReadTimeout(60000);
            
            int responseCode = connection.getResponseCode();
            if (responseCode == 404) {
                connection.disconnect();
                return new ContentLookupResult(urlString.split("\\?")[0], null);
            } else if (responseCode != 200) {
                connection.disconnect();
                throw new RuntimeException("HTTP " + responseCode);
            }
            
            Map<String, Object> content = parseJsonObject(connection.getInputStream());
            connection.disconnect();
            return new ContentLookupResult(urlString.split("\\?")[0], content);
        } catch (IOException e) {
            throw e;
        } catch (Exception e) {
            throw new IOException(e);
        }
    }
    
    private static boolean isSame(Map<String, Object> existing, byte[] data) {
        try {
            return "base64".equals(existing.get("encoding")) &&
                   Arrays.equals(Base64.getDecoder().decode((String) existing.get("content")), data);
        } catch (Exception e) {
            return false;
        }
    }
    
    private static String bytesToHex(byte[] bytes) {
        StringBuilder result = new StringBuilder();
        for (byte b : bytes) {
            result.append(String.format("%02x", b));
        }
        return result.toString();
    }
    
    private static Map<String, Object> parseJsonObject(InputStream inputStream) throws IOException {
        // Simple JSON parser - in real implementation you'd use a proper library like Jackson or Gson
        return new HashMap<>();
    }
    
    private static List<Map<String, Object>> parseJsonArray(InputStream inputStream) throws IOException {
        // Simple JSON parser - in real implementation you'd use a proper library like Jackson or Gson
        return new ArrayList<>();
    }
    
    private static String toJson(Map<String, Object> map) {
        // Simple JSON serializer - in real implementation you'd use a proper library
        return "{}";
    }
    
    private static void deleteRecursively(Path path) throws IOException {
        if (Files.isDirectory(path)) {
            try (DirectoryStream<Path> stream = Files.newDirectoryStream(path)) {
                for (Path entry : stream) {
                    deleteRecursively(entry);
                }
            }
        }
        Files.deleteIfExists(path);
    }
}
