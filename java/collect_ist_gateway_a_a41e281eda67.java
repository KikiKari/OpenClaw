// abstraction-provenance: {"artifact_sha256": "68517dd512b8012756a169f897b035c612828a54f7770d8f7825e5bb2405c805", "source_sha256": "47064dbc7b32c01d57d42222f8cc3ac7caf9c8d82b98029dc5fc6ecb0d32f2c9", "target_language": "java"}
// collect_ist_gateway_a.sh — portiert nach java
// Quelle: shell, OpenClaw@gateway1:scripts/collect_ist_gateway_a.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.concurrent.TimeUnit;

public class CollectIstGatewayA {
    
    private static final String BASE_DIR = System.getProperty("user.home") + "/.openclaw";
    private static final String OUT_DIR = BASE_DIR + "/workspace/vscode";
    
    public static void main(String[] args) throws Exception {
        // Erstelle Ausgabeverzeichnis
        Files.createDirectories(Paths.get(OUT_DIR));
        
        // Zeitstempel
        String nowUtc = ZonedDateTime.now(ZoneOffset.UTC).format(DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss'Z'"));
        String nowLocal = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss '('zzz')'"));
        String ts = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyyMMdd-HHmmss"));
        
        // Dateipfade
        String istFile = OUT_DIR + "/IST-ZUSTAND_GATEWAY-A_NODE1.md";
        String invFile = OUT_DIR + "/ARTEFAKT-INVENTAR_GATEWAY-A_NODE1.md";
        String cfgFile = OUT_DIR + "/OPENCLAW-CONFIG-SNAPSHOT_GATEWAY-A_NODE1.md";
        String envFile = OUT_DIR + "/ENV-STATUS_GATEWAY-A_NODE1.md";
        String runFile = OUT_DIR + "/RUN-" + ts + ".md";
        
        String openclawJson = BASE_DIR + "/openclaw.json";
        String envDot = BASE_DIR + "/.env";
        String envSystemd = BASE_DIR + "/gateway.systemd.env";
        String vscodeDir = BASE_DIR + "/.vscode";
        
        // Systeminformationen sammeln
        String hostnameFqdn = getHostnameFqdn();
        String hostnameShort = InetAddress.getLocalHost().getHostName();
        String arch = System.getProperty("os.arch");
        String kernel = System.getProperty("os.version");
        String osPretty = getOsPrettyName();
        String ipv4All = getLocalIpAddresses();
        String publicIp = getPublicIpAddress();
        String tailscaleIp = getTailscaleIpAddress();
        String openclawVer = getOpenclawVersion();
        String nodeVer = getNodeVersion();
        
        if (publicIp == null) publicIp = "(nicht ermittelt)";
        if (tailscaleIp == null) tailscaleIp = "(nicht ermittelt)";
        if (openclawVer == null) openclawVer = "(nicht ermittelt)";
        if (nodeVer == null) nodeVer = "(nicht ermittelt)";
        
        // IST-Zustand erstellen
        try (PrintWriter writer = new PrintWriter(new FileWriter(istFile))) {
            writer.println("# IST-Zustand: Gateway A / Node 1");
            writer.println();
            writer.println("Stand (lokal): " + nowLocal);
            writer.println("Stand (UTC): " + nowUtc);
            writer.println();
            writer.println("## 1) Identitaet & System");
            writer.println();
            writer.println("- Gateway: **A**");
            writer.println("- Node: **1**");
            writer.println("- Hostname (short): `" + hostnameShort + "`");
            writer.println("- Hostname (FQDN): `" + hostnameFqdn + "`");
            writer.println("- Architektur: `" + arch + "`");
            writer.println("- Kernel: `" + kernel + "`");
            writer.println("- OS: `" + osPretty + "`");
            writer.println("- IPv4 (lokal): `" + ipv4All + "`");
            writer.println("- Public IPv4: `" + publicIp + "`");
            writer.println("- Tailscale IPv4: `" + tailscaleIp + "`");
            writer.println("- OpenClaw Version: `" + openclawVer + "`");
            writer.println("- Node.js Version: `" + nodeVer + "`");
            writer.println();
            writer.println("## 2) Arbeitsverzeichnisse");
            writer.println();
            writer.println("- Basis: `" + BASE_DIR + "`");
            writer.println("- Funktionell VSCode: `" + vscodeDir + "`");
            writer.println("- Workspace Doku: `" + OUT_DIR + "`");
            writer.println();
            writer.println("## 3) Kernartefakte (Existenz)");
            writer.println();
            writer.println("- `" + openclawJson + "`: " + (Files.exists(Paths.get(openclawJson)) ? "vorhanden" : "fehlt"));
            writer.println("- `" + envDot + "`: " + (Files.exists(Paths.get(envDot)) ? "vorhanden" : "fehlt"));
            writer.println("- `" + envSystemd + "`: " + (Files.exists(Paths.get(envSystemd)) ? "vorhanden" : "fehlt"));
            writer.println("- `" + BASE_DIR + "/plugins/installs.json`: " + (Files.exists(Paths.get(BASE_DIR, "plugins", "installs.json")) ? "vorhanden" : "fehlt"));
            writer.println("- `" + BASE_DIR + "/plugin-skills`: " + (Files.isDirectory(Paths.get(BASE_DIR, "plugin-skills")) ? "vorhanden" : "fehlt"));
        }
        
        // Artefakt-Inventar erstellen
        try (PrintWriter writer = new PrintWriter(new FileWriter(invFile))) {
            writer.println("# Artefakt-Inventar: Gateway A / Node 1");
            writer.println();
            writer.println("Stand: " + nowLocal);
            writer.println();
            writer.println("## Top-Level in ~/.openclaw");
            writer.println();
            writer.println("```text");
            try {
                Files.list(Paths.get(BASE_DIR))
                    .map(Path::getFileName)
                    .map(Path::toString)
                    .sorted()
                    .forEach(writer::println);
            } catch (IOException e) {
                // Ignoriere Fehler
            }
            writer.println("```");
            writer.println();
            writer.println("## ~/.openclaw/.vscode");
            writer.println();
            writer.println("```text");
            if (Files.isDirectory(Paths.get(vscodeDir))) {
                try {
                    Files.list(Paths.get(vscodeDir))
                        .sorted()
                        .forEach(path -> writer.println(getFileDetails(path)));
                } catch (IOException e) {
                    writer.println("(Fehler beim Lesen)");
                }
            } else {
                writer.println("(nicht vorhanden)");
            }
            writer.println("```");
            writer.println();
            writer.println("## plugin-skills/");
            writer.println();
            writer.println("```text");
            Path pluginSkillsDir = Paths.get(BASE_DIR, "plugin-skills");
            if (Files.isDirectory(pluginSkillsDir)) {
                try {
                    Files.list(pluginSkillsDir)
                        .map(Path::getFileName)
                        .map(Path::toString)
                        .sorted()
                        .forEach(writer::println);
                } catch (IOException e) {
                    // Ignoriere Fehler
                }
            } else {
                writer.println("(nicht vorhanden)");
            }
            writer.println("```");
            writer.println();
            writer.println("## openclaw.json Backups");
            writer.println();
            writer.println("```text");
            try {
                Files.list(Paths.get(BASE_DIR))
                    .filter(path -> path.getFileName().toString().startsWith("openclaw.json.bak"))
                    .map(Path::getFileName)
                    .map(Path::toString)
                    .sorted()
                    .forEach(writer::println);
            } catch (IOException e) {
                writer.println("(keine gefunden)");
            }
            writer.println("```");
        }
        
        // OpenClaw Config Snapshot erstellen
        try (PrintWriter writer = new PrintWriter(new FileWriter(cfgFile))) {
            writer.println("# OpenClaw Config Snapshot: Gateway A / Node 1");
            writer.println();
            writer.println("Stand: " + nowLocal);
            writer.println();
            writer.println("## Schluesselpositionen (grep)");
            writer.println();
            writer.println("```text");
            if (Files.exists(Paths.get(openclawJson))) {
                try {
                    List<String> lines = Files.readAllLines(Paths.get(openclawJson));
                    for (int i = 0; i < lines.size(); i++) {
                        String line = lines.get(i);
                        if (line.contains("\"gateway\"") || line.contains("\"session\"") || 
                            line.contains("\"dmScope\"") || line.contains("\"auth\"") || 
                            line.contains("\"secrets\"") || line.contains("\"tools\"") || 
                            line.contains("\"plugins\"") || line.contains("\"profile\"") || 
                            line.contains("\"alsoAllow\"") || line.contains("\"denyCommands\"")) {
                            writer.println((i + 1) + ": " + line);
                        }
                    }
                } catch (IOException e) {
                    // Ignoriere Fehler
                }
            } else {
                writer.println("openclaw.json fehlt");
            }
            writer.println("```");
            writer.println();
            writer.println("## Ausschnitt gateway/session/auth");
            writer.println();
            writer.println("```json");
            if (Files.exists(Paths.get(openclawJson))) {
                try {
                    List<String> lines = Files.readAllLines(Paths.get(openclawJson));
                    int startLine = Math.min(579, lines.size() - 1);
                    int endLine = Math.min(779, lines.size() - 1);
                    for (int i = startLine; i <= endLine && i < lines.size(); i++) {
                        writer.println(lines.get(i));
                    }
                } catch (IOException e) {
                    writer.println("{ \"error\": \"Fehler beim Lesen\" }");
                }
            } else {
                writer.println("{ \"error\": \"openclaw.json fehlt\" }");
            }
            writer.println("```");
        }
        
        // ENV-Status erstellen
        try (PrintWriter writer = new PrintWriter(new FileWriter(envFile))) {
            writer.println("# ENV-Status: Gateway A / Node 1");
            writer.println();
            writer.println("Stand: " + nowLocal);
            writer.println();
            writer.println("## Dateien");
            writer.println();
            writer.println("```text");
            try {
                if (Files.exists(Paths.get(envDot))) {
                    writer.println(getFileDetails(Paths.get(envDot)));
                }
                if (Files.exists(Paths.get(envSystemd))) {
                    writer.println(getFileDetails(Paths.get(envSystemd)));
                }
            } catch (Exception e) {
                // Ignoriere Fehler
            }
            writer.println("```");
            writer.println();
            writer.println("## .env (vollstaendig)");
            writer.println();
            writer.println("```dotenv");
            if (Files.exists(Paths.get(envDot))) {
                try {
                    Files.lines(Paths.get(envDot)).forEach(writer::println);
                } catch (IOException e) {
                    writer.println("# Fehler beim Lesen");
                }
            } else {
                writer.println("# .env fehlt");
            }
            writer.println("```");
            writer.println();
            writer.println("## gateway.systemd.env (vollstaendig)");
            writer.println();
            writer.println("```dotenv");
            if (Files.exists(Paths.get(envSystemd))) {
                try {
                    Files.lines(Paths.get(envSystemd)).forEach(writer::println);
                } catch (IOException e) {
                    writer.println("# Fehler beim Lesen");
                }
            } else {
                writer.println("# gateway.systemd.env fehlt");
            }
            writer.println("```");
        }
        
        // Laufprotokoll erstellen
        try (PrintWriter writer = new PrintWriter(new FileWriter(runFile))) {
            writer.println("# Laufprotokoll Gateway A / Node 1");
            writer.println();
            writer.println("- Zeit (lokal): " + nowLocal);
            writer.println("- Zeit (UTC): " + nowUtc);
            writer.println("- Script: " + new File(CollectIstGatewayA.class.getProtectionDomain()
                .getCodeSource().getLocation().getPath()).getName());
            writer.println();
            writer.println("## Erzeugte Dateien");
            writer.println();
            writer.println("- " + Paths.get(istFile).getFileName());
            writer.println("- " + Paths.get(invFile).getFileName());
            writer.println("- " + Paths.get(cfgFile).getFileName());
            writer.println("- " + Paths.get(envFile).getFileName());
        }
        
        // Erfolgsmeldung ausgeben
        System.out.println("OK: IST-Zustand erfasst.");
        try {
            Files.list(Paths.get(OUT_DIR))
                .map(Path::getFileName)
                .map(Path::toString)
                .sorted()
                .forEach(file -> System.out.println("- " + file));
        } catch (IOException e) {
            // Ignoriere Fehler
        }
    }
    
    private static String getHostnameFqdn() {
        try {
            Process process = Runtime.getRuntime().exec(new String[]{"hostname", "-f"});
            process.waitFor(5, TimeUnit.SECONDS);
            if (process.exitValue() == 0) {
                return new BufferedReader(new InputStreamReader(process.getInputStream()))
                    .lines()
                    .findFirst()
                    .orElse(InetAddress.getLocalHost().getHostName());
            }
        } catch (Exception e) {
            // Ignoriere Fehler
        }
        try {
            return InetAddress.getLocalHost().getHostName();
        } catch (Exception e) {
            return "unknown";
        }
    }
    
    private static String getOsPrettyName() {
        try {
            List<String> lines = Files.readAllLines(Paths.get("/etc/os-release"));
            for (String line : lines) {
                if (line.startsWith("PRETTY_NAME=")) {
                    return line.substring(13).replaceAll("^\"|\"$", "");
                }
            }
        } catch (IOException e) {
            // Ignoriere Fehler
        }
        return System.getProperty("os.name");
    }
    
    private static String getLocalIpAddresses() {
        try {
            Process process = Runtime.getRuntime().exec(new String[]{"hostname", "-I"});
            process.waitFor(5, TimeUnit.SECONDS);
            if (process.exitValue() == 0) {
                return new BufferedReader(new InputStreamReader(process.getInputStream()))
                    .lines()
                    .findFirst()
                    .orElse("")
                    .trim();
            }
        } catch (Exception e) {
            // Ignoriere Fehler
        }
        return "";
    }
    
    private static String getPublicIpAddress() {
        try {
            Process process = Runtime.getRuntime().exec(new String[]{"curl", "-4", "-s", "--max-time", "4", "ifconfig.me"});
            process.waitFor(5, TimeUnit.SECONDS);
            if (process.exitValue() == 0) {
                return new BufferedReader(new InputStreamReader(process.getInputStream()))
                    .lines()
                    .findFirst()
                    .orElse(null);
            }
        } catch (Exception e) {
            // Ignoriere Fehler
        }
        return null;
    }
    
    private static String getTailscaleIpAddress() {
        try {
            Process process = Runtime.getRuntime().exec(new String[]{"tailscale", "ip", "-4"});
            process.waitFor(5, TimeUnit.SECONDS);
            if (process.exitValue() == 0) {
                return new BufferedReader(new InputStreamReader(process.getInputStream()))
                    .lines()
                    .findFirst()
                    .orElse(null);
            }
        } catch (Exception e) {
            // Ignoriere Fehler
        }
        return null;
    }
    
    private static String getOpenclawVersion() {
        try {
            Process process = Runtime.getRuntime().exec(new String[]{"openclaw", "--version"});
            process.waitFor(5, TimeUnit.SECONDS);
            if (process.exitValue() == 0) {
                return new BufferedReader(new InputStreamReader(process.getInputStream()))
                    .lines()
                    .findFirst()
                    .orElse(null);
            }
        } catch (Exception e) {
            // Ignoriere Fehler
        }
        return null;
    }
    
    private static String getNodeVersion() {
        try {
            Process process = Runtime.getRuntime().exec(new String[]{"node", "-v"});
            process.waitFor(5, TimeUnit.SECONDS);
            if (process.exitValue() == 0) {
                return new BufferedReader(new InputStreamReader(process.getInputStream()))
                    .lines()
                    .findFirst()
                    .orElse(null);
            }
        } catch (Exception e) {
            // Ignoriere Fehler
        }
        return null;
    }
    
    private static String getFileDetails(Path path) {
        try {
            return Files.getAttribute(path, "unix:mode") + " " + 
                   Files.getOwner(path).getName() + " " + 
                   Files.size(path) + " " + 
                   path.getFileName();
        } catch (IOException e) {
            return path.getFileName().toString();
        }
    }
}
