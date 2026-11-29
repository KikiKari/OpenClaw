// abstraction-provenance: {"artifact_sha256": "4e017e515b9dff13790daab800177596d65bc5a4d580839c2c279bc40f3cd4cd", "source_sha256": "e51b94641336291974fe14bf4bb7299a75ec7dcce49e1d413282c8043e9f09f1", "target_language": "java"}
// openclaw-audit.sh — portiert nach java
// Quelle: shell, OpenClaw@gateway1:scripts/openclaw-audit.sh
// auch in: OpenClaw@gateway2:scripts/openclaw-audit.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.*;

public class OpenClawAudit {
    private static final String SCRIPT_NAME = "openclaw-audit";
    
    public static void main(String[] args) {
        try {
            // Bestimme das Verzeichnis des Scripts
            Path scriptDir = Paths.get("").toAbsolutePath();
            
            // Erstelle den Dateinamen mit aktuellem Datum
            String dateStamp = LocalDate.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd"));
            String outFile = SCRIPT_NAME + "-" + dateStamp + ".log";
            Path outPath = scriptDir.resolve(outFile);
            
            List<String> ocCmd = Arrays.asList("openclaw", "--no-color");
            
            // Schreibe Header in die Logdatei
            try (PrintWriter writer = new PrintWriter(new FileWriter(outPath.toFile()))) {
                writer.println("================================================================");
                writer.println("OpenClaw audit run");
                writer.println("Started:  " + getCurrentTimestamp());
                writer.println("Host:     " + getHostName());
                writer.println("User:     " + System.getProperty("user.name"));
                writer.println("Version:  " + getVersion());
                writer.println("Output:   " + outPath.toString());
                writer.println("================================================================");
            }
            
            // Führe alle Audit-Befehle aus
            runCmd(outPath, "tasks audit --severity error", concat(ocCmd, Arrays.asList("tasks", "audit", "--severity", "error")));
            runCmd(outPath, "secrets audit", concat(ocCmd, Arrays.asList("secrets", "audit")));
            runCmd(outPath, "security audit", concat(ocCmd, Arrays.asList("security", "audit")));
            runCmd(outPath, "plugins doctor", concat(ocCmd, Arrays.asList("plugins", "doctor")));
            runCmd(outPath, "plugins deps", concat(ocCmd, Arrays.asList("plugins", "deps")));
            runCmd(outPath, "plugins registry", concat(ocCmd, Arrays.asList("plugins", "registry")));
            runCmd(outPath, "skills check", concat(ocCmd, Arrays.asList("skills", "check")));
            runCmd(outPath, "hooks check", concat(ocCmd, Arrays.asList("hooks", "check")));
            runCmd(outPath, "gateway status --deep", concat(ocCmd, Arrays.asList("gateway", "status", "--deep")));
            runCmd(outPath, "channels status --probe", concat(ocCmd, Arrays.asList("channels", "status", "--probe")));
            runCmd(outPath, "memory status --deep", concat(ocCmd, Arrays.asList("memory", "status", "--deep")));
            runCmd(outPath, "sessions --all-agents", concat(ocCmd, Arrays.asList("sessions", "--all-agents")));
            runCmd(outPath, "tasks list", concat(ocCmd, Arrays.asList("tasks", "list")));
            runCmd(outPath, "cron list", concat(ocCmd, Arrays.asList("cron", "list")));
            
            // Schreibe Abschlussmeldung in die Logdatei
            try (PrintWriter writer = new PrintWriter(new FileWriter(outPath.toFile(), true))) {
                writer.println();
                writer.println("================================================================");
                writer.println("Audit complete: " + getCurrentTimestamp());
                writer.println("================================================================");
            }
            
            System.out.println("Audit complete. Output: " + outPath.toString());
            
        } catch (Exception e) {
            System.err.println("Error running audit: " + e.getMessage());
            e.printStackTrace();
        }
    }
    
    private static void runCmd(Path logFile, String title, List<String> command) {
        try (PrintWriter writer = new PrintWriter(new FileWriter(logFile.toFile(), true))) {
            writer.println();
            writer.println("----------------------------------------------------------------");
            writer.println("### " + title);
            writer.print("### $ ");
            for (int i = 0; i < command.size(); i++) {
                if (i > 0) writer.print(" ");
                writer.print(command.get(i));
            }
            writer.println();
            writer.println("### " + getCurrentTimestamp());
            writer.println("----------------------------------------------------------------");
            
            ProcessBuilder pb = new ProcessBuilder(command);
            Process process = pb.start();
            
            // Leite stdout und stderr des Prozesses in die Logdatei
            Thread stdoutThread = new Thread(() -> {
                try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
                    String line;
                    while ((line = reader.readLine()) != null) {
                        writer.println(line);
                    }
                } catch (IOException e) {
                    e.printStackTrace();
                }
            });
            
            Thread stderrThread = new Thread(() -> {
                try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getErrorStream()))) {
                    String line;
                    while ((line = reader.readLine()) != null) {
                        writer.println(line);
                    }
                } catch (IOException e) {
                    e.printStackTrace();
                }
            });
            
            stdoutThread.start();
            stderrThread.start();
            
            int exitCode = process.waitFor();
            stdoutThread.join();
            stderrThread.join();
            
            writer.println("[exit: " + exitCode + "]");
        } catch (Exception e) {
            try (PrintWriter writer = new PrintWriter(new FileWriter(logFile.toFile(), true))) {
                writer.println("Error executing command: " + e.getMessage());
                writer.println("[exit: 1]");
            } catch (IOException ioException) {
                ioException.printStackTrace();
            }
        }
    }
    
    private static String getCurrentTimestamp() {
        return ZonedDateTime.now().format(DateTimeFormatter.ISO_OFFSET_DATE_TIME);
    }
    
    private static String getHostName() {
        try {
            Process process = new ProcessBuilder("hostname").start();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
                return reader.readLine();
            }
        } catch (Exception e) {
            return "unknown";
        }
    }
    
    private static String getVersion() {
        try {
            Process process = new ProcessBuilder("openclaw", "--version").start();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
                return reader.readLine();
            }
        } catch (Exception e) {
            return "unknown";
        }
    }
    
    private static <T> List<T> concat(List<T> list1, List<T> list2) {
        List<T> result = new ArrayList<>(list1);
        result.addAll(list2);
        return result;
    }
}
