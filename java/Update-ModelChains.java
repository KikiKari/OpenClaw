// abstraction-provenance: {"artifact_sha256": "07e8bb4576fa9349cdb049bfe03eba1d3c949e74480a510435467adf7db39156", "source_sha256": "78c6b303733834ed5779c14a6e4cfb695efe1c572bc07ebb58f9b654f9916e12", "target_language": "java"}
// Update-ModelChains.ps1 — portiert nach java
// Quelle: powershell, OpenClaw@gateway1:abstraction-manager/container/Update-ModelChains.ps1
// Erzeugt: 2026-12-09 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.net.HttpURLConnection;
import java.net.InetAddress;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.*;
import java.util.concurrent.*;
import java.util.stream.Collectors;

public class UpdateModelChains {

    private static final String REVISION = "b75cb5653e29c7af7532473274d024e3f095a616";
    private static final String EXPECTED_SHA256 = "ee4e993a507eab9251d0daa7855adbaaf24e62a9636abf4dc78b1ccb4cca33ea";
    private static final String DIRECTORY = System.getProperty("user.home") + File.separator +
            "AppData" + File.separator + "Local" + File.separator + "AbstractionManager" + File.separator + "model-chains";
    private static final List<String> TARGETS = Arrays.asList("openclaw-node", "abstractions-manager");

    public static void main(String[] args) throws Exception {
        // Ensure directory exists
        Files.createDirectories(Paths.get(DIRECTORY));

        // Download updater script
        String updaterPath = Paths.get(DIRECTORY, "update-model-chains.py").toString();
        downloadFile("https://raw.githubusercontent.com/KikiKari/OpenClaw/" + REVISION +
                "/abstraction-manager/container/update-model-chains.py", updaterPath);

        // Verify checksum
        String actualHash = computeFileHash(updaterPath, "SHA-256");
        if (!actualHash.equalsIgnoreCase(EXPECTED_SHA256)) {
            throw new RuntimeException("Updater checksum mismatch. Expected: " + EXPECTED_SHA256 + ", Got: " + actualHash);
        }

        // Collect container info and validate Python presence
        Map<String, ContainerInfo> containers = new LinkedHashMap<>();
        for (String name : TARGETS) {
            ContainerInfo info = inspectContainer(name);
            if (!info.running) {
                throw new RuntimeException(name + " is not running. Start the existing container and rerun.");
            }

            String pythonPath = execInContainer(name, "sh", "-c", "command -v python3 || command -v python");
            if (pythonPath == null || pythonPath.trim().isEmpty()) {
                throw new RuntimeException("No Python in " + name + "; nothing has been changed.");
            }

            String python = pythonPath.trim().split("\\s+")[0];
            containers.put(name, new ContainerInfo(info, python));
        }

        // Copy updater to containers and validate
        for (String name : TARGETS) {
            ContainerInfo info = containers.get(name);
            String remotePath = "/tmp/update-model-chains.py";
            copyToContainer(name, updaterPath, remotePath);

            String output = execInContainer(name, info.python, remotePath);
            System.out.println(output);
        }

        // Apply updates
        for (String name : TARGETS) {
            ContainerInfo info = containers.get(name);
            String remotePath = "/tmp/update-model-chains.py";

            // Apply update
            String output = execInContainer(name, info.python, remotePath, "--apply");
            System.out.println(output);

            // Copy report back
            String reportPath = Paths.get(DIRECTORY, name + "-models.json").toString();
            copyFromContainer(name, "/tmp/abstraction-model-update.json", reportPath);

            // Parse report
            String reportContent = new String(Files.readAllBytes(Paths.get(reportPath)), StandardCharsets.UTF_8);
            List<ModelFile> modelFiles = parseReport(reportContent);

            // Prepare build directory
            String buildDir = Paths.get(DIRECTORY, name + "-image").toString();
            Files.createDirectories(Paths.get(buildDir));

            List<String> dockerfileLines = new ArrayList<>();
            dockerfileLines.add("FROM " + info.image);

            int index = 0;
            for (ModelFile file : modelFiles) {
                if (file.backup != null && !file.backup.isEmpty()) {
                    String backupPath = Paths.get(DIRECTORY, name + "-backup-" + index + ".py").toString();
                    copyFromContainer(name, file.backup, backupPath);
                }

                boolean mounted = isPathMounted(info.mounts, file.path);
                if (!mounted) {
                    String localName = "model-" + index + ".py";
                    String localPath = Paths.get(buildDir, localName).toString();
                    copyFromContainer(name, file.path, localPath);

                    String copyPaths = "[\"" + localName + "\", \"" + file.path + "\"]";
                    dockerfileLines.add("COPY --chown=" + file.uid + ":" + file.gid +
                            " --chmod=" + file.mode + " " + copyPaths);
                }
                index++;
            }

            if (dockerfileLines.size() > 1) {
                String imageTag = "local/" + name + ":model-chains-" + EXPECTED_SHA256.substring(0, 12);
                String dockerfilePath = Paths.get(buildDir, "Dockerfile").toString();
                Files.write(Paths.get(dockerfilePath), dockerfileLines, StandardCharsets.UTF_8);

                String buildOutput = runDocker("build", "--pull=false", "--tag", imageTag, buildDir);
                System.out.println(buildOutput);
                System.out.println("Image for future recreation: " + imageTag);
                System.out.println("Use this image in the existing Compose/start configuration; current volume contents and container files are already updated.");
            }

            // Recheck before restart
            String idleOutput = execInContainer(name, info.python, remotePath, "--idle");
            int exitCode = getLastExitCode();
            if (exitCode == 0) {
                String restartOutput = runDocker("restart", "--timeout", "30", name);
                System.out.println(restartOutput);
            } else if (exitCode == 3) {
                System.out.println(name + " has active work; it will load the updated Python modules on its next worker/manager process. No restart performed.");
            } else {
                throw new RuntimeException("Could not recheck " + name + " before restart. Exit code: " + exitCode);
            }

            // Final validation
            String finalOutput = execInContainer(name, info.python, remotePath);
            System.out.println(finalOutput);
        }

        // Smoke tests
        for (String name : TARGETS) {
            ContainerInfo info = containers.get(name);
            String smokeOutput = execInContainer(name, info.python, "/tmp/update-model-chains.py", "--smoke");
            System.out.println(smokeOutput);
        }

        System.out.println("Reports: " + DIRECTORY);
        System.out.println("No model weights were removed. The Windows Companion app was not modified.");
    }

    private static void downloadFile(String urlString, String outputPath) throws IOException {
        URL url = new URL(urlString);
        HttpURLConnection conn = (HttpURLConnection) url.openConnection();
        conn.setRequestMethod("GET");
        conn.setConnectTimeout(30000);
        conn.setReadTimeout(30000);
        conn.connect();

        try (InputStream in = conn.getInputStream();
             OutputStream out = new FileOutputStream(outputPath)) {
            byte[] buffer = new byte[8192];
            int len;
            while ((len = in.read(buffer)) != -1) {
                out.write(buffer, 0, len);
            }
        }

        int responseCode = conn.getResponseCode();
        if (responseCode != HttpURLConnection.HTTP_OK) {
            throw new IOException("HTTP error: " + responseCode + " for URL " + urlString);
        }
    }

    private static String computeFileHash(String filePath, String algorithm) throws Exception {
        MessageDigest digest = MessageDigest.getInstance(algorithm);
        try (InputStream is = Files.newInputStream(Paths.get(filePath))) {
            byte[] buffer = new byte[8192];
            int len;
            while ((len = is.read(buffer)) != -1) {
                digest.update(buffer, 0, len);
            }
        }
        byte[] hashBytes = digest.digest();
        StringBuilder hex = new StringBuilder();
        for (byte b : hashBytes) {
            String hexStr = Integer.toHexString(0xff & b);
            if (hexStr.length() == 1) hex.append('0');
            hex.append(hexStr);
        }
        return hex.toString().toLowerCase(Locale.ROOT);
    }

    private static ContainerInfo inspectContainer(String name) throws Exception {
        String json = runDocker("inspect", name);
        if (json == null || json.trim().isEmpty()) {
            throw new RuntimeException("Container '" + name + "' not found.");
        }

        // Parse JSON manually (simple approach for known structure)
        try {
            List<Map<String, Object>> parsed = parseContainerInspect(json);
            Map<String, Object> info = parsed.get(0);
            Map<String, Object> state = (Map<String, Object>) info.get("State");
            boolean running = Boolean.TRUE.equals(state.get("Running"));

            String image = (String) info.get("Image");
            List<Map<String, Object>> mounts = (List<Map<String, Object>>) info.get("Mounts");
            List<Mount> mountList = mounts != null ? mounts.stream().map(m -> {
                Mount mt = new Mount();
                mt.destination = (String) m.get("Destination");
                return mt;
            }).collect(Collectors.toList()) : new ArrayList<>();

            ContainerInfo ci = new ContainerInfo();
            ci.running = running;
            ci.image = image;
            ci.mounts = mountList;
            return ci;
        } catch (Exception e) {
            throw new RuntimeException("Failed to parse docker inspect output for " + name, e);
        }
    }

    private static List<Map<String, Object>> parseContainerInspect(String json) throws Exception {
        // Use Jackson or Gson if available; fallback to manual parsing
        // Since we cannot rely on external libs, implement minimal JSON parser
        return new JsonParser().parseArray(json);
    }

    private static boolean isPathMounted(List<Mount> mounts, String path) {
        if (mounts == null || mounts.isEmpty()) return false;
        for (Mount m : mounts) {
            String dest = m.destination;
            if (dest == null) continue;
            String normalizedDest = dest.endsWith("/") ? dest : dest + "/";
            String normalizedPath = path.endsWith("/") ? path : path + "/";
            if (path.equals(dest) || normalizedPath.startsWith(normalizedDest)) {
                return true;
            }
        }
        return false;
    }

    private static List<ModelFile> parseReport(String json) throws Exception {
        return new JsonParser().parseModelFiles(json);
    }

    private static String execInContainer(String container, String... args) throws Exception {
        List<String> cmd = new ArrayList<>();
        cmd.add("docker");
        cmd.add("exec");
        cmd.add("--user");
        cmd.add("0");
        cmd.add(container);
        cmd.addAll(Arrays.asList(args));
        return runCommand(cmd);
    }

    private static void copyToContainer(String container, String src, String dst) throws Exception {
        runDocker("cp", src, container + ":" + dst);
    }

    private static void copyFromContainer(String container, String src, String dst) throws Exception {
        runDocker("cp", container + ":" + src, dst);
    }

    private static String runDocker(String... args) throws Exception {
        List<String> cmd = new ArrayList<>();
        cmd.add("docker");
        cmd.addAll(Arrays.asList(args));
        return runCommand(cmd);
    }

    private static int lastExitCode = 0;

    private static String runCommand(List<String> cmd) throws Exception {
        ProcessBuilder pb = new ProcessBuilder(cmd);
        pb.redirectErrorStream(true);
        Process proc = pb.start();

        StringBuilder output = new StringBuilder();
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(proc.getInputStream()))) {
            String line;
            while ((line = reader.readLine()) != null) {
                output.append(line).append(System.lineSeparator());
            }
        }

        lastExitCode = proc.waitFor();
        return output.toString().trim();
    }

    private static int getLastExitCode() {
        return lastExitCode;
    }

    // --- Helper classes ---

    static class ContainerInfo {
        boolean running;
        String image;
        List<Mount> mounts;
        String python;

        ContainerInfo() {}

        ContainerInfo(ContainerInfo base, String python) {
            this.running = base.running;
            this.image = base.image;
            this.mounts = base.mounts;
            this.python = python;
        }

        ContainerInfo(Map<String, Object> info, String python) {
            Map<String, Object> state = (Map<String, Object>) info.get("State");
            this.running = Boolean.TRUE.equals(state.get("Running"));
            this.image = (String) info.get("Image");
            List<Map<String, Object>> mounts = (List<Map<String, Object>>) info.get("Mounts");
            this.mounts = mounts != null ? mounts.stream().map(m -> {
                Mount mt = new Mount();
                mt.destination = (String) m.get("Destination");
                return mt;
            }).collect(Collectors.toList()) : new ArrayList<>();
            this.python = python;
        }
    }

    static class Mount {
        String destination;
    }

    static class ModelFile {
        String path;
        String backup;
        String uid;
        String gid;
        String mode;
    }

    // --- Minimal JSON parser (no external deps) ---
    static class JsonParser {
        private String json;
        private int pos;

        List<Map<String, Object>> parseArray(String json) throws Exception {
            this.json = json.trim();
            this.pos = 0;
            skipWhitespace();
            if (json.charAt(pos) != '[') throw new Exception("Expected '['");
            pos++;
            List<Map<String, Object>> list = new ArrayList<>();
            skipWhitespace();
            if (json.charAt(pos) == ']') {
                pos++;
                return list;
            }
            while (true) {
                list.add(parseObject());
                skipWhitespace();
                if (json.charAt(pos) == ',') {
                    pos++;
                    skipWhitespace();
                } else if (json.charAt(pos) == ']') {
                    pos++;
                    break;
                } else {
                    throw new Exception("Unexpected char at pos " + pos + ": " + json.charAt(pos));
                }
            }
            return list;
        }

        Map<String, Object> parseObject() throws Exception {
            Map<String, Object> map = new LinkedHashMap<>();
            skipWhitespace();
            if (json.charAt(pos) != '{') throw new Exception("Expected '{'");
            pos++;
            skipWhitespace();
            if (json.charAt(pos) == '}') {
                pos++;
                return map;
            }
            while (true) {
                if (json.charAt(pos) != '"') throw new Exception("Expected string key");
                pos++;
                String key = parseString();
                skipWhitespace();
                if (json.charAt(pos) != ':') throw new Exception("Expected ':'");
                pos++;
                skipWhitespace();
                Object value = parseValue();
                map.put(key, value);
                skipWhitespace();
                if (json.charAt(pos) == ',') {
                    pos++;
                    skipWhitespace();
                } else if (json.charAt(pos) == '}') {
                    pos++;
                    break;
                } else {
                    throw new Exception("Unexpected char at pos " + pos + ": " + json.charAt(pos));
                }
            }
            return map;
        }

        Object parseValue() throws Exception {
            skipWhitespace();
            char c = json.charAt(pos);
            if (c == '"') {
                pos++;
                return parseString();
            } else if (c == '{') {
                return parseObject();
            } else if (c == '[') {
                return parseArray();
            } else if (c == 't') {
                if (json.startsWith("true", pos)) {
                    pos += 4;
                    return true;
                }
                throw new Exception("Unexpected token at pos " + pos);
            } else if (c == 'f') {
                if (json.startsWith("false", pos)) {
                    pos += 5;
                    return false;
                }
                throw new Exception("Unexpected token at pos " + pos);
            } else if (c == 'n') {
                if (json.startsWith("null", pos)) {
                    pos += 4;
                    return null;
                }
                throw new Exception("Unexpected token at pos " + pos);
            } else if (Character.isDigit(c) || c == '-') {
                return parseNumber();
            } else {
                throw new Exception("Unexpected char at pos " + pos + ": " + c);
            }
        }

        String parseString() throws Exception {
            StringBuilder sb = new StringBuilder();
            while (pos < json.length()) {
                char c = json.charAt(pos);
                if (c == '"') {
                    pos++;
                    return sb.toString();
                } else if (c == '\\') {
                    pos++;
                    if (pos >= json.length()) throw new Exception("Unexpected end in escape");
                    char next = json.charAt(pos);
                    switch (next) {
                        case '"': sb.append('"'); break;
                        case '\\': sb.append('\\'); break;
                        case '/': sb.append('/'); break;
                        case 'b': sb.append('\b'); break;
                        case 'f': sb.append('\f'); break;
                        case 'n': sb.append('\n'); break;
                        case 'r': sb.append('\r'); break;
                        case 't': sb.append('\t'); break;
                        case 'u':
                            if (pos + 4 >= json.length()) throw new Exception("Incomplete unicode escape");
                            String hex = json.substring(pos + 1, pos + 5);
                            pos += 4;
                            sb.append((char) Integer.parseInt(hex, 16));
                            break;
                        default:
                            throw new Exception("Invalid escape: \\" + next);
                    }
                } else {
                    sb.append(c);
                }
                pos++;
            }
            throw new Exception("Unterminated string");
        }

        Number parseNumber() throws Exception {
            int start = pos;
            if (json.charAt(pos) == '-') pos++;
            while (pos < json.length() && (Character.isDigit(json.charAt(pos)) || json.charAt(pos) == '.' || json.charAt(pos) == 'e' || json.charAt(pos) == 'E' || json.charAt(pos) == '+' || json.charAt(pos) == '-')) {
                pos++;
            }
            String numStr = json.substring(start, pos);
            try {
                return Long.parseLong(numStr);
            } catch (NumberFormatException e) {
                return Double.parseDouble(numStr);
            }
        }

        void skipWhitespace() {
            while (pos < json.length() && Character.isWhitespace(json.charAt(pos))) {
                pos++;
            }
        }

        List<ModelFile> parseModelFiles(String json) throws Exception {
            List<Map<String, Object>> arr = parseArray(json);
            List<ModelFile> files = new ArrayList<>();
            for (Map<String, Object> obj : arr) {
                ModelFile f = new ModelFile();
                f.path = (String) obj.get("path");
                f.backup = (String) obj.get("backup");
                f.uid = (String) obj.get("uid");
                f.gid = (String) obj.get("gid");
                f.mode = (String) obj.get("mode");
                files.add(f);
            }
            return files;
        }
    }
}
