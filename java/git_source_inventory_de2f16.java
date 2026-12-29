// abstraction-provenance: {"artifact_sha256": "a23a95459a2610d3a395ca23741f7fc251d479eef02a64564d6f09edfe95f88a", "source_sha256": "de2f166b90ba8735efe4ea14c90f4513badc96718620a5ad0ba9a1a9fbc4c1bf", "target_language": "java"}
// git_source_inventory.py — portiert nach java
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/git_source_inventory.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardOpenOption;
import java.nio.file.attribute.PosixFilePermissions;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collection;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import java.util.regex.Pattern;

public final class GitSourceInventory {
    private static final long GIT_TIMEOUT_SECONDS = 1800;

    private GitSourceInventory() {
    }

    public interface Manager {
        Path QUELLEN_DIR();

        List<Map<String, Object>> QUELLEN();

        Map<String, String> QUELLSPRACHEN();

        Collection<String> AUSSCHLUSS();

        long MAX_BYTES();

        String GITHUB_BENUTZER();

        GitResult _git(List<String> arguments, Path verzeichnis) throws Exception;

        String _prioritaet(String path, String language);

        boolean enthaelt_zugangsdaten(byte[] data);
    }

    public static final class GitResult {
        public final int returncode;
        public final byte[] stdout;
        public final byte[] stderr;

        public GitResult(int returncode, byte[] stdout, byte[] stderr) {
            this.returncode = returncode;
            this.stdout = stdout;
            this.stderr = stderr;
        }
    }

    public static void write_private(Path path, byte[] data) throws IOException {
        try {
            Files.createFile(path, PosixFilePermissions.asFileAttribute(
                    PosixFilePermissions.fromString("rw-------")));
        } catch (UnsupportedOperationException e) {
            Files.createFile(path);
        }
        Files.write(path, data, StandardOpenOption.WRITE);
    }

    public static Map<String, Object> snapshot(
            Manager manager, Object run_id, Object run_attempt, Object workflow_sha) throws Exception {
        class RepositoryBranch {
            final String branch;
            final String commit;

            RepositoryBranch(String branch, String commit) {
                this.branch = branch;
                this.commit = commit;
            }
        }

        class BranchResult {
            final String branch;
            final Map<String, Object> value;

            BranchResult(String branch, Map<String, Object> value) {
                this.branch = branch;
                this.value = value;
            }
        }

        List<Map<String, Object>> repositoryResults = parallelMap(manager.QUELLEN(), 3, source -> {
            String name = String.valueOf(source.get("repo"));
            Path mirror = manager.QUELLEN_DIR().resolve(name + ".git");

            List<String> refArgs = Arrays.asList(
                    "for-each-ref", "--format=%(refname:strip=2)%00%(objectname)", "refs/heads");
            byte[] refBytes = git(mirror, refArgs, null);
            List<RepositoryBranch> selected = new ArrayList<>();
            for (byte[] line : splitLines(refBytes)) {
                if (line.length == 0) {
                    continue;
                }
                int nul = indexOf(line, (byte) 0, 0);
                if (nul < 0) {
                    throw new IllegalArgumentException("invalid Git ref record");
                }
                String branch = decodeFilesystem(Arrays.copyOfRange(line, 0, nul));
                String commit = new String(Arrays.copyOfRange(line, nul + 1, line.length),
                        StandardCharsets.US_ASCII);
                Object configuredBranches = source.get("branches");
                if ("alle".equals(configuredBranches) || containsBranch(configuredBranches, branch)) {
                    selected.add(new RepositoryBranch(branch, commit));
                }
            }

            List<BranchResult> branchResults = parallelMap(selected, 2, item -> {
                byte[] tree = git(mirror, Arrays.asList(
                        "ls-tree", "-r", "-z", "--full-tree", item.commit), null);
                List<String> paths = new ArrayList<>();
                for (byte[] entry : split(tree, (byte) 0)) {
                    if (entry.length == 0) {
                        continue;
                    }
                    int tab = indexOf(entry, (byte) '\t', 0);
                    if (tab < 0) {
                        throw new IllegalArgumentException("invalid Git tree record");
                    }
                    byte[] metadata = Arrays.copyOfRange(entry, 0, tab);
                    byte[] rawPath = Arrays.copyOfRange(entry, tab + 1, entry.length);
                    String text = decodeFilesystem(rawPath);
                    String[] fields = new String(metadata, StandardCharsets.US_ASCII).split(" ");
                    if (fields.length >= 2 && "blob".equals(fields[1])
                            && !fileName(text).equals("test-skill-contract.py")
                            && manager.QUELLSPRACHEN().containsKey(fileSuffix(text).toLowerCase())) {
                        paths.add(text);
                    }
                }
                Map<String, Object> value = new LinkedHashMap<>();
                value.put("commit", item.commit);
                value.put("paths", paths);
                return new BranchResult(item.branch, value);
            });

            Map<String, Object> branches = new LinkedHashMap<>();
            for (BranchResult result : branchResults) {
                branches.put(result.branch, result.value);
            }
            Object configuredBranches = source.get("branches");
            if (branches.isEmpty()
                    || (!"alle".equals(configuredBranches)
                    && !branches.keySet().equals(branchSet(configuredBranches)))) {
                throw new IllegalArgumentException("incomplete source branches");
            }

            Map<String, Object> result = new LinkedHashMap<>();
            result.put("name", name);
            result.put("branches", branches);
            return result;
        });

        Map<String, Object> repositories = new LinkedHashMap<>();
        for (Map<String, Object> result : repositoryResults) {
            repositories.put((String) result.get("name"), result.get("branches"));
        }

        Map<String, Object> result = new LinkedHashMap<>();
        result.put("version", 1);
        result.put("run_id", run_id);
        result.put("run_attempt", run_attempt);
        result.put("workflow_sha", workflow_sha);
        result.put("repositories", repositories);
        return result;
    }

    public static final class PreparationResult {
        public final Map<String, Object> index;
        public final List<Map<String, Object>> inventory;
        public final String cursor;

        public PreparationResult(Map<String, Object> index, List<Map<String, Object>> inventory, String cursor) {
            this.index = index;
            this.inventory = inventory;
            this.cursor = cursor;
        }
    }

    public static PreparationResult prepare_git_sources(
            Manager manager,
            Path directory,
            Map<String, Object> state,
            String priority,
            int count,
            Object run_id,
            Object run_attempt,
            Object workflow_sha) throws Exception {
        Files.createDirectories(manager.QUELLEN_DIR());

        parallelMap(manager.QUELLEN(), 3, source -> {
            String repo = String.valueOf(source.get("repo"));
            Path mirror = manager.QUELLEN_DIR().resolve(repo + ".git");
            GitResult result;
            if (Files.exists(mirror)) {
                result = manager._git(Arrays.asList("remote", "update", "--prune"), mirror);
            } else {
                String url = "https://github.com/" + manager.GITHUB_BENUTZER() + "/" + repo + ".git";
                result = manager._git(Arrays.asList(
                        "clone", "--mirror", "--filter=blob:none", url, mirror.toString()), null);
            }
            if (result.returncode != 0) {
                throw new RuntimeException(repo + ": Quellspiegel nicht verfuegbar");
            }
            return Boolean.TRUE;
        });

        Map<String, Object> index = snapshot(manager, run_id, run_attempt, workflow_sha);
        List<SourceRecord> sources = new ArrayList<>();

        @SuppressWarnings("unchecked")
        Map<String, Object> repositories = (Map<String, Object>) index.get("repositories");
        List<BranchRef> branches = new ArrayList<>();
        for (Map.Entry<String, Object> repository : repositories.entrySet()) {
            @SuppressWarnings("unchecked")
            Map<String, Object> details = (Map<String, Object>) repository.getValue();
            for (Map.Entry<String, Object> branch : details.entrySet()) {
                @SuppressWarnings("unchecked")
                Map<String, Object> branchData = (Map<String, Object>) branch.getValue();
                branches.add(new BranchRef(repository.getKey(), branch.getKey(),
                        String.valueOf(branchData.get("commit"))));
            }
        }

        List<List<SourceRecord>> branchSources = parallelMap(branches, 6, branch -> {
            Path mirror = manager.QUELLEN_DIR().resolve(branch.repo + ".git");
            byte[] tree = git(mirror, Arrays.asList(
                    "ls-tree", "-r", "-z", "--full-tree", branch.commit), null);
            List<SourceRecord> records = new ArrayList<>();
            for (byte[] entry : split(tree, (byte) 0)) {
                if (entry.length == 0) {
                    continue;
                }
                int tab = indexOf(entry, (byte) '\t', 0);
                if (tab < 0) {
                    throw new IllegalArgumentException("invalid Git tree record");
                }
                byte[] metadata = Arrays.copyOfRange(entry, 0, tab);
                byte[] rawPath = Arrays.copyOfRange(entry, tab + 1, entry.length);
                String[] fields = new String(metadata, StandardCharsets.US_ASCII).split(" ", 3);
                if (fields.length != 3 || !"blob".equals(fields[1])
                        || !("100644".equals(fields[0]) || "100755".equals(fields[0]))) {
                    continue;
                }

                String path = decodeFilesystem(rawPath).replace("\\\\", "/");
                String language = manager.QUELLSPRACHEN().get(fileSuffix(path).toLowerCase());
                boolean excluded = false;
                for (String pattern : manager.AUSSCHLUSS()) {
                    if (("/" + path).contains(pattern)) {
                        excluded = true;
                        break;
                    }
                }
                if (fileName(path).equals("test-skill-contract.py") || language == null || excluded) {
                    continue;
                }

                String oid = fields[2];
                if (!Pattern.matches("[0-9a-f]{40}", oid)) {
                    throw new IllegalArgumentException("invalid Git blob identity");
                }
                records.add(new SourceRecord(branch.repo, branch.branch, branch.commit,
                        path, language, oid));
            }
            return records;
        });
        for (List<SourceRecord> records : branchSources) {
            sources.addAll(records);
        }

        Map<String, Map<String, Object>> grouped = new LinkedHashMap<>();
        for (SourceRecord source : sources) {
            String origin = source.repo + "@" + source.branch + ":" + source.path;
            Map<String, Object> item = grouped.get(source.oid);
            if (item == null) {
                item = new LinkedHashMap<>();
                item.put("blob", source.oid);
                item.put("repo", source.repo);
                item.put("commit", source.commit);
                item.put("path", source.path);
                item.put("sprache", source.language);
                item.put("herkunft", new ArrayList<String>());
                item.put("prioritaet", manager._prioritaet(source.path, source.language));
                grouped.put(source.oid, item);
            }
            @SuppressWarnings("unchecked")
            List<String> origins = (List<String>) item.get("herkunft");
            origins.add(origin);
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
        candidates.sort(Comparator
                .comparingInt((Map<String, Object> item) ->
                        rank.getOrDefault(String.valueOf(item.get("prioritaet")), Integer.MAX_VALUE))
                .thenComparing(item -> fileName(String.valueOf(item.get("path")))));

        Object cursorObject = null;
        Object cursorMapObject = state.get("auswahl_blob_cursor");
        if (cursorMapObject instanceof Map<?, ?>) {
            cursorObject = ((Map<?, ?>) cursorMapObject).get(priority);
        }
        if (cursorObject != null && !String.valueOf(cursorObject).isEmpty()) {
            String cursor = String.valueOf(cursorObject);
            int position = -1;
            for (int i = 0; i < candidates.size(); i++) {
                if (cursor.equals(candidates.get(i).get("blob"))) {
                    position = i;
                    break;
                }
            }
            if (position >= 0) {
                List<Map<String, Object>> rotated = new ArrayList<>();
                rotated.addAll(candidates.subList(position + 1, candidates.size()));
                rotated.addAll(candidates.subList(0, position + 1));
                candidates = rotated;
            }
        }

        List<Map<String, Object>> selected = new ArrayList<>(
                candidates.subList(0, Math.min(Math.max(count, 0), candidates.size())));
        Map<String, List<Map<String, Object>>> byRepo = new LinkedHashMap<>();
        for (Map<String, Object> item : selected) {
            String repo = String.valueOf(item.get("repo"));
            byRepo.computeIfAbsent(repo, key -> new ArrayList<>()).add(item);
        }

        List<Map.Entry<String, List<Map<String, Object>>>> repoItems =
                new ArrayList<>(byRepo.entrySet());
        List<List<LoadedBlob>> loadedByRepo = parallelMap(repoItems, 3, pair -> {
            String repo = pair.getKey();
            List<Map<String, Object>> items = pair.getValue();
            Path mirror = manager.QUELLEN_DIR().resolve(repo + ".git");

            ByteArrayOutputStream requested = new ByteArrayOutputStream();
            for (Map<String, Object> item : items) {
                requested.writeBytes((String.valueOf(item.get("blob")) + "\n")
                        .getBytes(StandardCharsets.US_ASCII));
            }
            byte[] checkOutput = git(mirror, Arrays.asList(
                    "cat-file", "--batch-check=%(objectname) %(objecttype) %(objectsize)"),
                    requested.toByteArray());
            List<byte[]> checks = splitLines(checkOutput);
            if (checks.size() != items.size()) {
                throw new IllegalArgumentException("incomplete Git blob metadata");
            }

            List<EligibleBlob> eligible = new ArrayList<>();
            for (int i = 0; i < items.size(); i++) {
                Map<String, Object> item = items.get(i);
                String[] fields = ascii(checks.get(i)).trim().split("\\s+");
                if (fields.length != 3 || !fields[0].equals(item.get("blob"))
                        || !"blob".equals(fields[1])) {
                    throw new IllegalArgumentException("invalid Git blob metadata");
                }
                long size = Long.parseLong(fields[2]);
                if (size <= manager.MAX_BYTES()) {
                    eligible.add(new EligibleBlob(item, size));
                }
            }
            if (eligible.isEmpty()) {
                return Collections.<LoadedBlob>emptyList();
            }

            ByteArrayOutputStream wanted = new ByteArrayOutputStream();
            for (EligibleBlob blob : eligible) {
                wanted.writeBytes((String.valueOf(blob.item.get("blob")) + "\n")
                        .getBytes(StandardCharsets.US_ASCII));
            }
            byte[] output = git(mirror, Arrays.asList("cat-file", "--batch"), wanted.toByteArray());
            List<LoadedBlob> result = new ArrayList<>();
            int offset = 0;
            for (EligibleBlob blob : eligible) {
                int newline = indexOf(output, (byte) '\n', offset);
                if (newline < 0) {
                    throw new IllegalArgumentException("incomplete Git blob response");
                }
                String[] header = ascii(Arrays.copyOfRange(output, offset, newline))
                        .trim().split("\\s+");
                if (header.length != 3
                        || !header[0].equals(blob.item.get("blob"))
                        || !"blob".equals(header[1])
                        || Long.parseLong(header[2]) != blob.size) {
                    throw new IllegalArgumentException("invalid Git blob response");
                }
                offset = newline + 1;
                if (blob.size > Integer.MAX_VALUE || output.length - offset < blob.size) {
                    throw new IllegalArgumentException("incomplete Git blob response");
                }
                int size = (int) blob.size;
                byte[] raw = Arrays.copyOfRange(output, offset, offset + size);
                offset += size;
                if (offset >= output.length || output[offset] != '\n') {
                    throw new IllegalArgumentException("incomplete Git blob response");
                }
                offset++;
                result.add(new LoadedBlob(blob.item, raw));
            }
            return result;
        });

        Map<String, byte[]> loaded = new HashMap<>();
        for (List<LoadedBlob> blobs : loadedByRepo) {
            for (LoadedBlob blob : blobs) {
                loaded.put(String.valueOf(blob.item.get("blob")), blob.data);
            }
        }

        Path sourceDir = directory.resolve("sources");
        createPrivateDirectory(sourceDir);
        List<Map<String, Object>> inventory = new ArrayList<>();
        for (Map<String, Object> item : selected) {
            byte[] raw = loaded.get(String.valueOf(item.get("blob")));
            if (raw == null || !hasNonWhitespace(raw) || manager.enthaelt_zugangsdaten(raw)) {
                continue;
            }

            String digest = sha256(raw);
            Path target = sourceDir.resolve(digest);
            if (!Files.exists(target)) {
                write_private(target, raw);
            }

            String path = String.valueOf(item.get("path"));
            Map<String, Object> entry = new LinkedHashMap<>();
            entry.put("hash", digest.substring(0, 16));
            entry.put("name", fileName(path));
            entry.put("stamm", fileStem(path));
            entry.put("sprache", item.get("sprache"));
            entry.put("bytes", raw.length);
            entry.put("pfad", target.toString());
            entry.put("herkunft", item.get("herkunft"));
            entry.put("prioritaet", item.get("prioritaet"));
            entry.put("css_only", false);
            entry.put("source_blob", item.get("blob"));
            entry.put("source_repo", item.get("repo"));
            entry.put("source_commit", item.get("commit"));
            entry.put("source_path", item.get("path"));
            entry.put("source_sha256", digest);
            inventory.add(entry);
        }

        String lastBlob = selected.isEmpty()
                ? null : String.valueOf(selected.get(selected.size() - 1).get("blob"));
        return new PreparationResult(index, inventory, lastBlob);
    }

    private static byte[] git(Path mirror, List<String> arguments, byte[] input) throws Exception {
        List<String> command = new ArrayList<>();
        command.add("git");
        command.add("-C");
        command.add(mirror.toString());
        command.addAll(arguments);

        Process process = new ProcessBuilder(command).start();
        ExecutorService readers = Executors.newFixedThreadPool(2);
        Future<byte[]> stdoutFuture = readers.submit(() -> readAll(process.getInputStream()));
        Future<byte[]> stderrFuture = readers.submit(() -> readAll(process.getErrorStream()));
        try {
            if (input != null) {
                process.getOutputStream().write(input);
            }
            process.getOutputStream().close();
            if (!process.waitFor(GIT_TIMEOUT_SECONDS, TimeUnit.SECONDS)) {
                process.destroyForcibly();
                throw new IOException("git command timed out");
            }
            byte[] stdout = getFuture(stdoutFuture);
            byte[] stderr = getFuture(stderrFuture);
            if (process.exitValue() != 0) {
                throw new IOException("git command failed: " + ascii(stderr));
            }
            return stdout;
        } finally {
            readers.shutdownNow();
            process.getOutputStream().close();
        }
    }

    private static byte[] readAll(InputStream input) throws IOException {
        try (InputStream stream = input; ByteArrayOutputStream output = new ByteArrayOutputStream()) {
            byte[] buffer = new byte[8192];
            int read;
            while ((read = stream.read(buffer)) >= 0) {
                output.write(buffer, 0, read);
            }
            return output.toByteArray();
        }
    }

    private static <T> T getFuture(Future<T> future) throws Exception {
        try {
            return future.get();
        } catch (ExecutionException e) {
            Throwable cause = e.getCause();
            if (cause instanceof Exception) {
                throw (Exception) cause;
            }
            throw new RuntimeException(cause);
        }
    }

    private interface CheckedFunction<T, R> {
        R apply(T value) throws Exception;
    }

    private static <T, R> List<R> parallelMap(
            List<T> items, int workers, CheckedFunction<T, R> function) throws Exception {
        if (items.isEmpty()) {
            return new ArrayList<>();
        }
        ExecutorService pool = Executors.newFixedThreadPool(workers);
        try {
            List<Future<R>> futures = new ArrayList<>();
            for (T item : items) {
                futures.add(pool.submit(() -> function.apply(item)));
            }
            List<R> results = new ArrayList<>(futures.size());
            for (Future<R> future : futures) {
                results.add(getFuture(future));
            }
            return results;
        } finally {
            pool.shutdownNow();
        }
    }

    private static boolean containsBranch(Object configured, String branch) {
        if (configured instanceof Collection<?>) {
            return ((Collection<?>) configured).contains(branch);
        }
        return false;
    }

    private static Set<String> branchSet(Object configured) {
        if (!(configured instanceof Collection<?>)) {
            return Collections.emptySet();
        }
        java.util.HashSet<String> result = new java.util.HashSet<>();
        for (Object item : (Collection<?>) configured) {
            result.add(String.valueOf(item));
        }
        return result;
    }

    private static List<byte[]> split(byte[] data, byte delimiter) {
        List<byte[]> result = new ArrayList<>();
        int start = 0;
        for (int i = 0; i < data.length; i++) {
            if (data[i] == delimiter) {
                result.add(Arrays.copyOfRange(data, start, i));
                start = i + 1;
            }
        }
        result.add(Arrays.copyOfRange(data, start, data.length));
        return result;
    }

    private static List<byte[]> splitLines(byte[] data) {
        List<byte[]> result = new ArrayList<>();
        int start = 0;
        for (int i = 0; i < data.length; i++) {
            if (data[i] == '\n') {
                int end = i;
                if (end > start && data[end - 1] == '\r') {
                    end--;
                }
                result.add(Arrays.copyOfRange(data, start, end));
                start = i + 1;
            }
        }
        if (start < data.length) {
            int end = data.length;
            if (end > start && data[end - 1] == '\r') {
                end--;
            }
            result.add(Arrays.copyOfRange(data, start, end));
        }
        return result;
    }

    private static int indexOf(byte[] data, byte target, int start) {
        for (int i = start; i < data.length; i++) {
            if (data[i] == target) {
                return i;
            }
        }
        return -1;
    }

    private static String decodeFilesystem(byte[] bytes) {
        return new String(bytes, StandardCharsets.UTF_8);
    }

    private static String ascii(byte[] bytes) {
        return new String(bytes, StandardCharsets.US_ASCII);
    }

    private static String fileName(String path) {
        int slash = path.lastIndexOf('/');
        return slash >= 0 ? path.substring(slash + 1) : path;
    }

    private static String fileSuffix(String path) {
        String name = fileName(path);
        int dot = name.lastIndexOf('.');
        return dot < 0 ? "" : name.substring(dot);
    }

    private static String fileStem(String path) {
        String name = fileName(path);
        int dot = name.lastIndexOf('.');
        return dot <= 0 ? name : name.substring(0, dot);
    }

    private static boolean hasNonWhitespace(byte[] data) {
        for (byte value : data) {
            if (!Character.isWhitespace((char) (value & 0xff))) {
                return true;
            }
        }
        return false;
    }

    private static String sha256(byte[] data) throws Exception {
        byte[] digest = MessageDigest.getInstance("SHA-256").digest(data);
        StringBuilder result = new StringBuilder(64);
        for (byte value : digest) {
            result.append(String.format("%02x", value & 0xff));
        }
        return result.toString();
    }

    private static void createPrivateDirectory(Path directory) throws IOException {
        if (Files.exists(directory)) {
            return;
        }
        try {
            Files.createDirectory(directory, PosixFilePermissions.asFileAttribute(
                    PosixFilePermissions.fromString("rwx------")));
        } catch (UnsupportedOperationException e) {
            Files.createDirectories(directory);
        }
    }

    private static final class BranchRef {
        final String repo;
        final String branch;
        final String commit;

        BranchRef(String repo, String branch, String commit) {
            this.repo = repo;
            this.branch = branch;
            this.commit = commit;
        }
    }

    private static final class SourceRecord {
        final String repo;
        final String branch;
        final String commit;
        final String path;
        final String language;
        final String oid;

        SourceRecord(String repo, String branch, String commit, String path, String language, String oid) {
            this.repo = repo;
            this.branch = branch;
            this.commit = commit;
            this.path = path;
            this.language = language;
            this.oid = oid;
        }
    }

    private static final class EligibleBlob {
        final Map<String, Object> item;
        final long size;

        EligibleBlob(Map<String, Object> item, long size) {
            this.item = item;
            this.size = size;
        }
    }

    private static final class LoadedBlob {
        final Map<String, Object> item;
        final byte[] data;

        LoadedBlob(Map<String, Object> item, byte[] data) {
            this.item = item;
            this.data = data;
        }
    }
}
