// abstraction-provenance: {"artifact_sha256": "a4b2380ff9dd7f0c11b24db00332b8cfdb6be6b86ead35d23f87ab83e32ec680", "source_sha256": "da890cc26fb848b78b6a85373d6cfa4e08f6e7c2002921e1c0247960b8b361d7", "target_language": "java"}
// collect_ist_gateway_b.sh — portiert nach java
// Quelle: shell, OpenClaw@gateway2:scripts/collect_ist_gateway_b.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.concurrent.TimeUnit;

public class CollectIstGatewayB {
    
    private static final String BASE_DIR = System.getProperty("user.home") + "/.openclaw";
    private static final String OUT_DIR = BASE_DIR + "/workspace/vscode";
    
    private static final String NOW_UTC = ZonedDateTime.now(ZoneOffset.UTC)
            .format(DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss'Z'"));
    private static final String NOW_LOCAL = LocalDateTime.now()
            .format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss z"));
    private static final String TS = LocalDateTime.now()
            .format(DateTimeFormatter.ofPattern("yyyyMMdd-HHmmss"));
    
    private static final String IST_FILE = OUT_DIR + "/IST-ZUSTAND_GATEWAY-B_NODE7.md";
    private static final String INV_FILE = OUT_DIR + "/ARTEFAKT-INVENTAR_GATEWAY-B_NODE7.md";
    private static final String CFG_FILE = OUT_DIR + "/OPENCLAW-CONFIG-SNAPSHOT_GATEWAY-B_NODE7.md";
    private static final String ENV_FILE = OUT_DIR + "/ENV-STATUS_GATEWAY-B_NODE7.md";
    private static final String RUN_FILE = OUT_DIR + "/RUN-" + TS + ".md";
    
    private static final String OPENCLAW_JSON = BASE_DIR + "/openclaw.json";
    private static final String ENV_DOT = BASE_DIR + "/.env";
    private static final String ENV_SYSTEMD = BASE_DIR + "/gateway.systemd.env";
    private static final String VSCODE_DIR = BASE_DIR + "/.vscode";
    
    private static String HOSTNAME_FQDN = "";
    private static String HOSTNAME_SHORT = "";
    private static String ARCH = "";
    private static String KERNEL = "";
    private static String OS_PRETTY = "";
    private static String IPV4_ALL = "";
    private static String PUBLIC_IP = "";
    private static String TAILSCALE_IP = "";
    private static String OPENCLAW_VER = "";
    private static String NODE_VER = "";
    
    public static void main(String[] args) {
        try {
            // Create output directory
            Files.createDirectories(Paths.get(OUT_DIR));
            
            // Gather system information
            gatherSystemInfo();
            
            // Generate files
            generateIstFile();
            generateInvFile();
            generateCfgFile();
            generateEnvFile();
            generateRunFile();
            
            System.out.println("OK: IST-Zustand erfasst.");
            System.out.println("Ausgabeordner: " + OUT_DIR);
            System.out.println("Dateien:");
            Files.list(Paths.get(OUT_DIR))
                 .map(path -> "- " + path.getFileName().toString())
                 .forEach(System.out::println);
                 
        } catch (Exception e) {
            System.err.println("Error: " + e.getMessage());
            e.printStackTrace();
        }
    }
    
    private static void gatherSystemInfo() {
        try {
            HOSTNAME_FQDN = executeCommand("hostname -f");
            if (HOSTNAME_FQDN.isEmpty()) {
                HOSTNAME_FQDN = executeCommand("hostname");
            }
        } catch (Exception e) {
            HOSTNAME_FQDN = executeCommand("hostname");
        }
        
        try {
            HOSTNAME_SHORT = executeCommand("hostname");
        } catch (Exception e) {
            HOSTNAME_SHORT = "unknown";
        }
        
        try {
            ARCH = executeCommand("uname -m");
        } catch (Exception e) {
            ARCH = "unknown";
        }
        
        try {
            KERNEL = executeCommand("uname -r");
        } catch (Exception e) {
            KERNEL = "unknown";
        }
        
        try {
            List<String> lines = Files.readAllLines(Paths.get("/etc/os-release"));
            for (String line : lines) {
                if (line.startsWith("PRETTY_NAME=")) {
                    OS_PRETTY = line.substring(12).replace("\"", "");
                    break;
                }
            }
        } catch (Exception e) {
            OS_PRETTY = "";
        }
        
        try {
            IPV4_ALL = executeCommand("hostname -I").trim();
        } catch (Exception e) {
            IPV4_ALL = "";
        }
        
        try {
            PUBLIC_IP = executeCommand("curl -4 -s --max-time 4 ifconfig.me");
        } catch (Exception e) {
            PUBLIC_IP = "";
        }
        if (PUBLIC_IP.isEmpty()) {
            PUBLIC_IP = "(nicht ermittelt)";
        }
        
        try {
            TAILSCALE_IP = executeCommand("tailscale ip -4").split("\\n")[0];
        } catch (Exception e) {
            TAILSCALE_IP = "";
        }
        if (TAILSCALE_IP.isEmpty()) {
            TAILSCALE_IP = "(nicht ermittelt)";
        }
        
        try {
            OPENCLAW_VER = executeCommand("openclaw --version");
        } catch (Exception e) {
            OPENCLAW_VER = "";
        }
        if (OPENCLAW_VER.isEmpty()) {
            OPENCLAW_VER = "(nicht ermittelt)";
        }
        
        try {
            NODE_VER = executeCommand("node -v");
        } catch (Exception e) {
            NODE_VER = "";
        }
        if (NODE_VER.isEmpty()) {
            NODE_VER = "(nicht ermittelt)";
        }
    }
    
    private static String executeCommand(String command) throws Exception {
        ProcessBuilder pb = new ProcessBuilder(command.split(" "));
        pb.redirectError(new File("/dev/null"));
        Process process = pb.start();
        
        StringBuilder output = new StringBuilder();
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
            String line;
            while ((line = reader.readLine()) != null) {
                output.append(line).append("\n");
            }
        }
        
        process.waitFor(5, TimeUnit.SECONDS);
        return output.toString().trim();
    }
    
    private static void writeFile(String filename, String content) throws IOException {
        Files.write(Paths.get(filename), content.getBytes(), StandardOpenOption.CREATE, 
                   StandardOpenOption.TRUNCATE_EXISTING);
    }
    
    private static boolean fileExists(String path) {
        return Files.exists(Paths.get(path));
    }
    
    private static boolean dirExists(String path) {
        return Files.isDirectory(Paths.get(path));
    }
    
    private static String listDirectory(String path) {
        try {
            StringBuilder result = new StringBuilder();
            Files.list(Paths.get(path))
                 .map(p -> p.getFileName().toString())
                 .sorted()
                 .forEach(name -> result.append(name).append("\n"));
            return result.toString();
        } catch (Exception e) {
            return "";
        }
    }
    
    private static String listDirectoryDetailed(String path) {
        try {
            ProcessBuilder pb = new ProcessBuilder("ls", "-la", path);
            pb.redirectError(new File("/dev/null"));
            Process process = pb.start();
            
            StringBuilder output = new StringBuilder();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    output.append(line).append("\n");
                }
            }
            
            process.waitFor(5, TimeUnit.SECONDS);
            return output.toString();
        } catch (Exception e) {
            return "(nicht vorhanden)";
        }
    }
    
    private static String readFile(String path) {
        try {
            return new String(Files.readAllBytes(Paths.get(path)));
        } catch (Exception e) {
            return "";
        }
    }
    
    private static String findFiles(String pattern) {
        try {
            StringBuilder result = new StringBuilder();
            Files.newDirectoryStream(Paths.get(BASE_DIR), pattern)
                 .forEach(path -> result.append(path.getFileName().toString()).append("\n"));
            return result.toString().isEmpty() ? "(keine gefunden)" : result.toString();
        } catch (Exception e) {
            return "(keine gefunden)";
        }
    }
    
    private static void generateIstFile() throws IOException {
        StringBuilder content = new StringBuilder();
        content.append("# IST-Zustand: Gateway B / Node 7\n\n");
        content.append("Stand (lokal): ").append(NOW_LOCAL).append("  \n");
        content.append("Stand (UTC): ").append(NOW_UTC).append("\n\n");
        content.append("## 1) Identität & System\n\n");
        content.append("- Gateway: **B**\n");
        content.append("- Node: **7**\n");
        content.append("- Hostname (short): `").append(HOSTNAME_SHORT).append("`\n");
        content.append("- Hostname (FQDN): `").append(HOSTNAME_FQDN).append("`\n");
        content.append("- Architektur: `").append(ARCH).append("`\n");
        content.append("- Kernel: `").append(KERNEL).append("`\n");
        content.append("- OS: `").append(OS_PRETTY).append("`\n");
        content.append("- IPv4 (lokal): `").append(IPV4_ALL).append("`\n");
        content.append("- Public IPv4: `").append(PUBLIC_IP).append("`\n");
        content.append("- Tailscale IPv4: `").append(TAILSCALE_IP).append("`\n");
        content.append("- OpenClaw Version: `").append(OPENCLAW_VER).append("`\n");
        content.append("- Node.js Version: `").append(NODE_VER).append("`\n\n");
        content.append("## 2) Arbeitsverzeichnisse\n\n");
        content.append("- Basis: `").append(BASE_DIR).append("`\n");
        content.append("- Funktionell VSCode: `").append(VSCODE_DIR).append("`\n");
        content.append("- Workspace Doku: `").append(OUT_DIR).append("`\n\n");
        content.append("## 3) Kernartefakte (Existenz)\n\n");
        content.append("- `").append(OPENCLAW_JSON).append("`:");
        content.append(fileExists(OPENCLAW_JSON) ? " vorhanden\n" : " fehlt\n");
        content.append("- `").append(ENV_DOT).append("`:");
        content.append(fileExists(ENV_DOT) ? " vorhanden\n" : " fehlt\n");
        content.append("- `").append(ENV_SYSTEMD).append("`:");
        content.append(fileExists(ENV_SYSTEMD) ? " vorhanden\n" : " fehlt\n");
        content.append("- `").append(BASE_DIR).append("/plugins/installs.json`:");
        content.append(fileExists(BASE_DIR + "/plugins/installs.json") ? " vorhanden\n" : " fehlt\n");
        content.append("- `").append(BASE_DIR).append("/plugin-skills`:");
        content.append(dirExists(BASE_DIR + "/plugin-skills") ? " vorhanden\n" : " fehlt\n\n");
        content.append("## 4) Hinweis\n\n");
        content.append("Diese Datei wird bei jedem Lauf neu geschrieben.\n");
        content.append("Zusätzlich wird ein Laufprotokoll als `RUN-*.md` erzeugt.\n");
        
        writeFile(IST_FILE, content.toString());
    }
    
    private static void generateInvFile() throws IOException {
        StringBuilder content = new StringBuilder();
        content.append("# Artefakt-Inventar: Gateway B / Node 7\n\n");
        content.append("Stand: ").append(NOW_LOCAL).append("\n\n");
        content.append("## Top-Level in ~/.openclaw\n\n");
        content.append("```text\n");
        content.append(listDirectory(BASE_DIR));
        content.append("```\n\n");
        content.append("## ~/.openclaw/.vscode\n\n");
        content.append("```text\n");
        if (dirExists(VSCODE_DIR)) {
            content.append(listDirectoryDetailed(VSCODE_DIR));
        } else {
            content.append("(nicht vorhanden)\n");
        }
        content.append("```\n\n");
        content.append("## plugin-skills/\n\n");
        content.append("```text\n");
        if (dirExists(BASE_DIR + "/plugin-skills")) {
            content.append(listDirectory(BASE_DIR + "/plugin-skills"));
        } else {
            content.append("(nicht vorhanden)\n");
        }
        content.append("```\n\n");
        content.append("## openclaw.json Backups\n\n");
        content.append("```text\n");
        content.append(findFiles("openclaw.json.bak*"));
        content.append("```\n");
        
        writeFile(INV_FILE, content.toString());
    }
    
    private static void generateCfgFile() throws IOException {
        StringBuilder content = new StringBuilder();
        content.append("# OpenClaw Config Snapshot: Gateway B / Node 7\n\n");
        content.append("Stand: ").append(NOW_LOCAL).append("\n\n");
        content.append("## Schlüsselpositionen (grep)\n\n");
        content.append("```text\n");
        if (fileExists(OPENCLAW_JSON)) {
            try {
                ProcessBuilder pb = new ProcessBuilder("grep", "-nE", 
                        "\"gateway\"|\\\"session\\\"|\\\"dmScope\\\"|\\\"auth\\\"|\\\"secrets\\\"|\\\"tools\\\"|\\\"plugins\\\"|\\\"profile\\\"|\\\"alsoAllow\\\"|\\\"denyCommands\\\"", 
                        OPENCLAW_JSON);
                pb.redirectError(new File("/dev/null"));
                Process process = pb.start();
                
                try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
                    String line;
                    while ((line = reader.readLine()) != null) {
                        content.append(line).append("\n");
                    }
                }
                
                process.waitFor(5, TimeUnit.SECONDS);
            } catch (Exception e) {
                // Ignore errors
            }
        } else {
            content.append("openclaw.json fehlt\n");
        }
        content.append("```\n\n");
        content.append("## Ausschnitt gateway/session/auth (ungefiltert, betriebsnah)\n\n");
        content.append("```json\n");
        if (fileExists(OPENCLAW_JSON)) {
            try {
                List<String> lines = Files.readAllLines(Paths.get(OPENCLAW_JSON));
                int start = Math.max(0, 580 - 1);
                int end = Math.min(lines.size(), 780);
                for (int i = start; i < end; i++) {
                    content.append(lines.get(i)).append("\n");
                }
            } catch (Exception e) {
                content.append("{ \"error\": \"Failed to read file\" }\n");
            }
        } else {
            content.append("{ \"error\": \"openclaw.json fehlt\" }\n");
        }
        content.append("```\n");
        
        writeFile(CFG_FILE, content.toString());
    }
    
    private static void generateEnvFile() throws IOException {
        StringBuilder content = new StringBuilder();
        content.append("# ENV-Status: Gateway B / Node 7\n\n");
        content.append("Stand: ").append(NOW_LOCAL).append("\n\n");
        content.append("## Dateien\n\n");
        content.append("```text\n");
        try {
            ProcessBuilder pb = new ProcessBuilder("ls", "-la", ENV_DOT, ENV_SYSTEMD);
            pb.redirectError(new File("/dev/null"));
            Process process = pb.start();
            
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    content.append(line).append("\n");
                }
            }
            
            process.waitFor(5, TimeUnit.SECONDS);
        } catch (Exception e) {
            // Ignore errors
        }
        content.append("```\n\n");
        content.append("## .env (vollständig, ungefiltert)\n\n");
        content.append("```dotenv\n");
        if (fileExists(ENV_DOT)) {
            content.append(readFile(ENV_DOT)).append("\n");
        } else {
            content.append("# .env fehlt\n");
        }
        content.append("```\n\n");
        content.append("## gateway.systemd.env (vollständig, ungefiltert)\n\n");
        content.append("```dotenv\n");
        if (fileExists(ENV_SYSTEMD)) {
            content.append(readFile(ENV_SYSTEMD)).append("\n");
        } else {
            content.append("# gateway.systemd.env fehlt\n");
        }
        content.append("```\n");
        
        writeFile(ENV_FILE, content.toString());
    }
    
    private static void generateRunFile() throws IOException {
        StringBuilder content = new StringBuilder();
        content.append("# Laufprotokoll Gateway B / Node 7\n\n");
        content.append("- Zeit (lokal): ").append(NOW_LOCAL).append("\n");
        content.append("- Zeit (UTC): ").append(NOW_UTC).append("\n");
        content.append("- Script: ").append(new File("").getAbsolutePath()).append("\n\n");
        content.append("## Erzeugte Dateien\n\n");
        content.append("- ").append(new File(IST_FILE).getName()).append("\n");
        content.append("- ").append(new File(INV_FILE).getName()).append("\n");
        content.append("- ").append(new File(CFG_FILE).getName()).append("\n");
        content.append("- ").append(new File(ENV_FILE).getName()).append("\n");
        
        writeFile(RUN_FILE, content.toString());
    }
}
