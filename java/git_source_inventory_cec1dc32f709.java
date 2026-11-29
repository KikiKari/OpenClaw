// abstraction-provenance: {"artifact_sha256": "f2bff77212cf0f8b4127b83ebcef28418fd8e78b49d940d5362ad675ce96a769", "source_sha256": "42646f32f72b1ca4e041673cd4a65a4b6611379252e110d53df9fb001a5ba6de", "target_language": "java"}
// git_source_inventory.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/git_source_inventory.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.regex.*;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;

public class GitSourceInventory {

    public static class Manager {
        public Path QUELLEN_DIR;
        public String GITHUB_BENUTZER;
        public Map<String, String> QUELLSPRACHEN;
        public List<String> AUSSCHLUSS;
        public int MAX_BYTES;

        private ProcessResult _git(String... args) throws IOException, InterruptedException {
            return _git(null, args);
        }

        private ProcessResult _git(Path verzeichnis, String... args) throws IOException, InterruptedException {
            List<String> command = new ArrayList<>();
            command.add("git");
            Collections.addAll(command, args);

            ProcessBuilder pb = new ProcessBuilder(command);
            if (verzeichnis != null) {
                pb.directory(verzeichnis.toFile());
            }
            pb.redirectErrorStream(true);

            Process process = pb.start();
            ByteArrayOutputStream output = new ByteArrayOutputStream();
            byte[] buffer = new byte[1024];
            int length;
            while ((length = process.getInputStream().read(buffer)) != -1) {
                output.write(buffer, 0, length);
            }

            int exitCode = process.waitFor();
            return new ProcessResult(exitCode, output.toByteArray());
        }

        private String _prioritaet(String path, String language) {
            // Placeholder implementation - replace with actual logic
            return "medium";
        }

        private boolean enthaelt_zugangsdaten(byte[] data) {
            // Placeholder implementation - replace with actual logic
            return false;
        }

        public List<Map<String, Object>> QUELLEN;
    }

    public static class ProcessResult {
        public final int returncode;
        public final byte[] output;

        public ProcessResult(int returncode, byte[] output) {
            this.returncode = returncode;
            this.output = output;
        }
    }

    private static void writePrivate(String path, byte[] data) throws IOException {
        Path filePath = Paths.get(path);
        Set<PosixFilePermission> perms = PosixFilePermissions.fromString("rw-------");
        Files.write(filePath, data, StandardOpenOption.CREATE_NEW, StandardOpenOption.WRITE);
        if (Files.getFileStore(filePath).supportsFileAttributeView(PosixFileAttributeView.class)) {
            Files.setPosixFilePermissions(filePath, perms);
        }
    }

    public static Map<String, Object> snapshot(Manager manager, String runId, int runAttempt, String workflowSha) 
            throws IOException, InterruptedException, ExecutionException {
        
        ExecutorService executor = Executors.newFixedThreadPool(3);
        try {
            List<Future<Map.Entry<String, Map<String, Object>>>> futures = new ArrayList<>();
            
            for (Map<String, Object> source : manager.QUELLEN) {
                futures.add(executor.submit(() -> repositoryIndex(manager, source)));
            }
            
            Map<String, Map<String, Object>> repositories = new HashMap<>();
            for (Future<Map.Entry<String, Map<String, Object>>> future : futures) {
                Map.Entry<String, Map<String, Object>> result = future.get();
                repositories.put(result.getKey(), result.getValue());
            }
            
            Map<String, Object> result = new HashMap<>();
            result.put("version", 1);
            result.put("run_id", runId);
            result.put("run_attempt", runAttempt);
            result.put("workflow_sha", workflowSha);
            result.put("repositories", repositories);
            
            return result;
        } finally {
            executor.shutdown();
        }
    }

    private static Map.Entry<String, Map<String, Object>> repositoryIndex(Manager manager, Map<String, Object> source) 
            throws IOException, InterruptedException {
        
        String name = (String) source.get("repo");
        Path mirror = manager.QUELLEN_DIR.resolve(name + ".git");

        ProcessResult result = manager._git("-C", mirror.toString(), "for-each-ref", 
                "--format=%(refname:strip=2)%00%(objectname)", "refs/heads");
        
        String[] refs = new String(result.output, "UTF-8").split("\n");
        List<Map.Entry<String, String>> selected = new ArrayList<>();
        
        @SuppressWarnings("unchecked")
        List<String> branchesConfig = (List<String>) source.get("branches");
        boolean allBranches = "alle".equals(branchesConfig);
        
        for (String line : refs) {
            if (!line.isEmpty()) {
                String[] parts = line.split("\0");
                String branch = parts[0];
                String commit = parts[1];
                
                if (allBranches || branchesConfig.contains(branch)) {
                    selected.add(new AbstractMap.SimpleEntry<>(branch, commit));
                }
            }
        }

        ExecutorService executor = Executors.newFixedThreadPool(2);
        try {
            List<Future<Map.Entry<String, Map<String, Object>>>> futures = new ArrayList<>();
            
            for (Map.Entry<String, String> item : selected) {
                futures.add(executor.submit(() -> branchIndex(manager, mirror, item)));
            }
            
            Map<String, Object> branches = new HashMap<>();
            for (Future<Map.Entry<String, Map<String, Object>>> future : futures) {
                Map.Entry<String, Map<String, Object>> resultItem = future.get();
                branches.put(resultItem.getKey(), resultItem.getValue());
            }
            
            @SuppressWarnings("unchecked")
            boolean incomplete = branches.isEmpty() || 
                    (!allBranches && !branches.keySet().containsAll(branchesConfig));
            
            if (incomplete) {
                throw new RuntimeException("incomplete source branches");
            }
            
            return new AbstractMap.SimpleEntry<>(name, branches);
        } finally {
            executor.shutdown();
        }
    }

    private static Map.Entry<String, Map<String, Object>> branchIndex(Manager manager, Path mirror, 
            Map.Entry<String, String> item) throws IOException, InterruptedException {
        
        String branch = item.getKey();
        String commit = item.getValue();
        
        ProcessResult result = manager._git("-C", mirror.toString(), "ls-tree", "-r", "-z", "--full-tree", commit);
        
        String[] entries = new String(result.output, "UTF-8").split("\0");
        List<String> paths = new ArrayList<>();
        
        for (String entry : entries) {
            if (!entry.isEmpty()) {
                String[] parts = entry.split("\t", 2);
                String meta = parts[0];
                String path = parts[1];
                
                String[] metaParts = meta.split(" ");
                if (metaParts.length >= 2 && "blob".equals(metaParts[1])) {
                    String suffix = getFileExtension(path).toLowerCase();
                    if (manager.QUELLSPRACHEN.containsKey(suffix)) {
                        paths.add(path);
                    }
                }
            }
        }
        
        Map<String, Object> value = new HashMap<>();
        value.put("commit", commit);
        value.put("paths", paths);
        
        return new AbstractMap.SimpleEntry<>(branch, value);
    }

    private static String getFileExtension(String filename) {
        int lastDot = filename.lastIndexOf('.');
        if (lastDot > 0 && lastDot < filename.length() - 1) {
            return filename.substring(lastDot);
        }
        return "";
    }

    public static class Result {
        public final Map<String, Object> index;
        public final List<Map<String, Object>> inventory;
        public final String cursor;

        public Result(Map<String, Object> index, List<Map<String, Object>> inventory, String cursor) {
            this.index = index;
            this.inventory = inventory;
            this.cursor = cursor;
        }
    }

    public static Result prepareGitSources(Manager manager, String directory, Map<String, Object> state,
            String priority, int count, String runId, int runAttempt, String workflowSha) 
            throws IOException, InterruptedException, ExecutionException, NoSuchAlgorithmException {
        
        manager.QUELLEN_DIR.toFile().mkdirs();

        ExecutorService executor = Executors.newFixedThreadPool(3);
        try {
            List<Future<Void>> futures = new ArrayList<>();
            
            for (Map<String, Object> source : manager.QUELLEN) {
                futures.add(executor.submit(() -> {
                    update(manager, source);
                    return null;
                }));
            }
            
            for (Future<Void> future : futures) {
                future.get();
            }
        } finally {
            executor.shutdown();
        }

        Map<String, Object> index = snapshot(manager, runId, runAttempt, workflowSha);
        List<Map<String, Object>> sources = new ArrayList<>();

        executor = Executors.newFixedThreadPool(6);
        try {
            List<Future<List<Map<String, Object>>>> futures = new ArrayList<>();
            
            @SuppressWarnings("unchecked")
            Map<String, Map<String, Object>> repositories = (Map<String, Map<String, Object>>) index.get("repositories");
            
            for (Map.Entry<String, Map<String, Object>> repoEntry : repositories.entrySet()) {
                String repo = repoEntry.getKey();
                @SuppressWarnings("unchecked")
                Map<String, Object> branchesData = repoEntry.getValue();
                
                for (Map.Entry<String, Object> branchEntry : branchesData.entrySet()) {
                    String branch = branchEntry.getKey();
                    @SuppressWarnings("unchecked")
                    Map<String, Object> data = (Map<String, Object>) branchEntry.getValue();
                    String commit = (String) data.get("commit");
                    
                    futures.add(executor.submit(() -> listBranch(manager, repo, branch, commit)));
                }
            }
            
            for (Future<List<Map<String, Object>>> future : futures) {
                sources.addAll(future.get());
            }
        } finally {
            executor.shutdown();
        }

        Map<String, Map<String, Object>> grouped = new HashMap<>();
        for (Map<String, Object> source : sources) {
            String oid = (String) source.get("oid");
            Map<String, Object> item = grouped.get(oid);
            
            if (item == null) {
                item = new HashMap<>();
                item.put("blob", oid);
                item.put("repo", source.get("repo"));
                item.put("commit", source.get("commit"));
                item.put("path", source.get("path"));
                item.put("sprache", source.get("language"));
                item.put("herkunft", new ArrayList<String>());
                item.put("prioritaet", manager._prioritaet((String) source.get("path"), (String) source.get("language")));
                grouped.put(oid, item);
            }
            
            @SuppressWarnings("unchecked")
            List<String> herkunft = (List<String>) item.get("herkunft");
            herkunft.add((String) source.get("origin"));
        }

        Map<String, Integer> rank = new HashMap<>();
        rank.put("high", 0);
        rank.put("medium", 1);
        rank.put("low", 2);

        List<Map<String, Object>> candidates = new ArrayList<>();
        for (Map<String, Object> item : grouped.values()) {
            if ("alle".equals(priority) || priority.equals(item.get("prioritaet"))) {
                candidates.add(item);
            }
        }

        candidates.sort((a, b) -> {
            int rankA = rank.get(a.get("prioritaet"));
            int rankB = rank.get(b.get("prioritaet"));
            if (rankA != rankB) {
                return Integer.compare(rankA, rankB);
            }
            return ((String) a.get("path")).compareTo((String) b.get("path"));
        });

        @SuppressWarnings("unchecked")
        Map<String, Object> auswahlBlobCursor = (Map<String, Object>) 
                ((Map<String, Object>) state.getOrDefault("auswahl_blob_cursor", new HashMap<>())).getOrDefault(priority, new HashMap<>());
        
        String cursor = (String) auswahlBlobCursor.get("cursor");
        if (cursor != null && !cursor.isEmpty()) {
            int pos = -1;
            for (int i = 0; i < candidates.size(); i++) {
                if (cursor.equals(candidates.get(i).get("blob"))) {
                    pos = i;
                    break;
                }
            }
            if (pos >= 0) {
                List<Map<String, Object>> temp = new ArrayList<>(candidates);
                candidates.clear();
                candidates.addAll(temp.subList(pos + 1, temp.size()));
                candidates.addAll(temp.subList(0, pos + 1));
            }
        }

        List<Map<String, Object>> selected = candidates.subList(0, Math.min(candidates.size(), count));
        Map<String, List<Map<String, Object>>> byRepo = new HashMap<>();
        
        for (Map<String, Object> item : selected) {
            String repo = (String) item.get("repo");
            byRepo.computeIfAbsent(repo, k -> new ArrayList<>()).add(item);
        }

        Map<String, byte[]> loaded = new HashMap<>();
        executor = Executors.newFixedThreadPool(3);
        try {
            List<Future<Map<String, byte[]>>> futures = new ArrayList<>();
            
            for (Map.Entry<String, List<Map<String, Object>>> pair : byRepo.entrySet()) {
                futures.add(executor.submit(() -> readBlobs(manager, pair)));
            }
            
            for (Future<Map<String, byte[]>> future : futures) {
                loaded.putAll(future.get());
            }
        } finally {
            executor.shutdown();
        }

        Path sourceDir = Paths.get(directory, "sources");
        sourceDir.toFile().mkdirs();
        
        Set<PosixFilePermission> perms = PosixFilePermissions.fromString("rwx------");
        if (Files.getFileStore(sourceDir).supportsFileAttributeView(PosixFileAttributeView.class)) {
            Files.setPosixFilePermissions(sourceDir, perms);
        }

        List<Map<String, Object>> inventory = new ArrayList<>();
        String lastBlob = null;
        
        for (Map<String, Object> item : selected) {
            String blob = (String) item.get("blob");
            byte[] raw = loaded.get(blob);
            
            if (raw != null && raw.length > 0 && !manager.enthaelt_zugangsdaten(raw)) {
                MessageDigest digest = MessageDigest.getInstance("SHA-256");
                String hexDigest = bytesToHex(digest.digest(raw));
                
                Path target = sourceDir.resolve(hexDigest);
                if (!Files.exists(target)) {
                    writePrivate(target.toString(), raw);
                }
                
                String pathStr = (String) item.get("path");
                Path sourcePath = Paths.get(pathStr);
                
                Map<String, Object> invItem = new HashMap<>();
                invItem.put("hash", hexDigest.substring(0, 16));
                invItem.put("name", sourcePath.getFileName().toString());
                invItem.put("stamm", sourcePath.getFileName().toString().replaceAll("\\.[^.]*$", ""));
                invItem.put("sprache", item.get("sprache"));
                invItem.put("bytes", raw.length);
                invItem.put("pfad", target.toString());
                invItem.put("herkunft", item.get("herkunft"));
                invItem.put("prioritaet", item.get("prioritaet"));
                invItem.put("css_only", false);
                invItem.put("source_blob", item.get("blob"));
                invItem.put("source_repo", item.get("repo"));
                invItem.put("source_commit", item.get("commit"));
                invItem.put("source_path", item.get("path"));
                invItem.put("source_sha256", hexDigest);
                
                inventory.add(invItem);
                lastBlob = blob;
            }
        }
        
        return new Result(index, inventory, lastBlob);
    }

    private static List<Map<String, Object>> listBranch(Manager manager, String repo, String branch, String commit) 
            throws IOException, InterruptedException {
        
        Path mirror = manager.QUELLEN_DIR.resolve(repo + ".git");
        ProcessResult result = manager._git("-C", mirror.toString(), "ls-tree", "-r", "-z", "--full-tree", commit);
        
        String[] items = new String(result.output, "UTF-8").split("\0");
        List<Map<String, Object>> records = new ArrayList<>();
        
        Pattern excludePattern = Pattern.compile("/(" + String.join("|", manager.AUSSCHLUSS) + ")");
        
        for (String item : items) {
            if (item.isEmpty()) continue;
            
            String[] parts = item.split("\t", 2);
            String metadata = parts[0];
            String rawPath = parts[1];
            
            String[] metaParts = metadata.split(" ", 3);
            String mode = metaParts[0];
            String kind = metaParts[1];
            String oid = metaParts[2];
            
            if (!"blob".equals(kind) || (!"100644".equals(mode) && !"100755".equals(mode))) {
                continue;
            }
            
            String path = rawPath.replace("\\\\", "/");
            String language = manager.QUELLSPRACHEN.get(getFileExtension(path).toLowerCase());
            
            if (language == null || excludePattern.matcher("/" + path).find()) {
                continue;
            }
            
            if (!oid.matches("[0-9a-f]{40}")) {
                throw new RuntimeException("invalid Git blob identity");
            }
            
            Map<String, Object> record = new HashMap<>();
            record.put("repo", repo);
            record.put("branch", branch);
            record.put("commit", commit);
            record.put("path", path);
            record.put("language", language);
            record.put("oid", oid);
            record.put("origin", repo + "@" + branch + ":" + path);
            
            records.add(record);
        }
        
        return records;
    }

    private static Map<String, byte[]> readBlobs(Manager manager, Map.Entry<String, List<Map<String, Object>>> pair) 
            throws IOException, InterruptedException {
        
        String repo = pair.getKey();
        List<Map<String, Object>> items = pair.getValue();
        Path mirror = manager.QUELLEN_DIR.resolve(repo + ".git");
        
        StringBuilder requestData = new StringBuilder();
        for (Map<String, Object> item : items) {
            requestData.append(item.get("blob")).append("\n");
        }
        
        ProcessResult checksResult = manager._git("-C", mirror.toString(), "cat-file", 
                "--batch-check=%(objectname) %(objecttype) %(objectsize)", 
                requestData.toString().getBytes("UTF-8"));
        
        String[] checks = new String(checksResult.output, "UTF-8").split("\n");
        if (checks.length != items.size()) {
            throw new RuntimeException("incomplete Git blob metadata");
        }
        
        List<Map<String, Object>> eligible = new ArrayList<>();
        List<Integer> sizes = new ArrayList<>();
        
        for (int i = 0; i < items.size(); i++) {
            Map<String, Object> item = items.get(i);
            String[] fields = checks[i].split(" ");
            
            if (fields.length != 3 || !fields[0].equals(item.get("blob")) || !"blob".equals(fields[1])) {
                throw new RuntimeException("invalid Git blob metadata");
            }
            
            int size = Integer.parseInt(fields[2]);
            if (size <= manager.MAX_BYTES) {
                eligible.add(item);
                sizes.add(size);
            }
        }
        
        if (eligible.isEmpty()) {
            return new HashMap<>();
        }
        
        StringBuilder wantedData = new StringBuilder();
        for (Map<String, Object> item : eligible) {
            wantedData.append(item.get("blob")).append("\n");
        }
        
        ProcessResult outputResult = manager._git("-C", mirror.toString(), "cat-file", 
                "--batch", wantedData.toString().getBytes("UTF-8"));
        
        ByteArrayInputStream input = new ByteArrayInputStream(outputResult.output);
        BufferedReader reader = new BufferedReader(new InputStreamReader(input));
        Map<String, byte[]> result = new HashMap<>();
        
        for (int i = 0; i < eligible.size(); i++) {
            Map<String, Object> item = eligible.get(i);
            int size = sizes.get(i);
            
            String headerLine = reader.readLine();
            if (headerLine == null) {
                throw new RuntimeException("invalid Git blob response");
            }
            
            String[] header = headerLine.replaceAll("\n$", "").split(" ");
            if (header.length != 3 || !header[0].equals(item.get("blob")) || !"blob".equals(header[1]) || Integer.parseInt(header[2]) != size) {
                throw new RuntimeException("invalid Git blob response");
            }
            
            byte[] raw = new byte[size];
            int bytesRead = input.read(raw, 0, size);
            if (bytesRead != size || input.read() != '\n') {
                throw new RuntimeException("incomplete Git blob response");
            }
            
            result.put((String) item.get("blob"), raw);
        }
        
        return result;
    }

    private static String bytesToHex(byte[] bytes) {
        StringBuilder sb = new StringBuilder();
        for (byte b : bytes) {
            sb.append(String.format("%02x", b));
        }
        return sb.toString();
    }

    private static void update(Manager manager, Map<String, Object> source) throws IOException, InterruptedException {
        String repo = (String) source.get("repo");
        Path mirror = manager.QUELLEN_DIR.resolve(repo + ".git");
        
        ProcessResult result;
        if (Files.exists(mirror)) {
            result = manager._git("remote", "update", "--prune");
        } else {
            String url = "https://github.com/" + manager.GITHUB_BENUTZER + "/" + repo + ".git";
            result = manager._git("clone", "--mirror", "--filter=blob:none", url, mirror.toString());
        }
        
        if (result.returncode != 0) {
            throw new RuntimeException(repo + ": Quellspiegel nicht verfuegbar");
        }
    }
}
