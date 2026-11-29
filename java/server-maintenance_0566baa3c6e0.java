// abstraction-provenance: {"artifact_sha256": "577b28b57f3d55ccd0543978ef1b25b1e1a60696f59fd851d4fed7b16554d6d4", "source_sha256": "38390e5c16266050829f3193f79ca05d8ec898095dc834f407431d87ecfadeb8", "target_language": "java"}
// server-maintenance.sh — portiert nach java
// Quelle: shell, OpenClaw@gateway1:scripts/server-maintenance.sh
// auch in: OpenClaw@gateway2:scripts/server-maintenance.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.regex.*;

public class ServerMaintenance {
    private static final String LOG_FILE = "/var/log/server-maintenance.log";
    private static final int RAM_TOTAL_MB = 8192; // 8GB in MB
    private static final String RED = "\033[0;31m";
    private static final String GREEN = "\033[0;32m";
    private static final String YELLOW = "\033[1;33m";
    private static final String NC = "\033[0m";
    private static final DateTimeFormatter FORMATTER = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss");
    private static final String DATE = LocalDateTime.now().format(FORMATTER);
    private static final String HOST = getHostname();

    private static String getHostname() {
        try {
            return InetAddress.getLocalHost().getHostName();
        } catch (Exception e) {
            return "unknown";
        }
    }

    private static void log(String message) throws IOException {
        String logEntry = "[" + DATE + "] " + message;
        System.out.println(logEntry);
        Files.write(Paths.get(LOG_FILE), (logEntry + "\n").getBytes(), StandardOpenOption.CREATE, StandardOpenOption.APPEND);
    }

    private static void execAndLog(String... command) throws IOException {
        ProcessBuilder pb = new ProcessBuilder(command);
        pb.redirectErrorStream(true);
        Process process = pb.start();
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
            String line;
            List<String> output = new ArrayList<>();
            while ((line = reader.readLine()) != null) {
                output.add(line);
            }
            process.waitFor();
            for (int i = Math.max(0, output.size() - 5); i < output.size(); i++) {
                log(output.get(i));
            }
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }

    private static int countUpgradablePackages() throws IOException {
        ProcessBuilder pb = new ProcessBuilder("apt", "list", "--upgradable");
        pb.redirectError(new File("/dev/null"));
        Process process = pb.start();
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
            int count = 0;
            String line;
            while ((line = reader.readLine()) != null) {
                if (line.startsWith("Listing...") || line.trim().isEmpty()) continue;
                count++;
            }
            process.waitFor();
            return count;
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return 0;
        }
    }

    private static int getRamUsedMB() throws IOException {
        ProcessBuilder pb = new ProcessBuilder("free", "-m");
        Process process = pb.start();
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
            String line;
            while ((line = reader.readLine()) != null) {
                if (line.startsWith("Mem:")) {
                    String[] parts = line.trim().split("\\s+");
                    return Integer.parseInt(parts[2]);
                }
            }
            process.waitFor();
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
        return 0;
    }

    private static String getDiskUsage() throws IOException {
        ProcessBuilder pb = new ProcessBuilder("df", "-h", "/");
        Process process = pb.start();
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
            String line;
            while ((line = reader.readLine()) != null) {
                if (line.contains("/dev/") || line.contains("mapper")) {
                    String[] parts = line.trim().split("\\s+");
                    return parts[2] + " / " + parts[1] + " (" + parts[4] + " used)";
                }
            }
            process.waitFor();
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
        return "unknown";
    }

    private static int getDiskPercent() throws IOException {
        ProcessBuilder pb = new ProcessBuilder("df", "/");
        Process process = pb.start();
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
            String line;
            while ((line = reader.readLine()) != null) {
                if (line.contains("/dev/") || line.contains("mapper")) {
                    String[] parts = line.trim().split("\\s+");
                    return Integer.parseInt(parts[4].replace("%", ""));
                }
            }
            process.waitFor();
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
        return 0;
    }

    private static boolean isNtpSynchronized() throws IOException {
        ProcessBuilder pb = new ProcessBuilder("timedatectl", "status");
        Process process = pb.start();
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
            String line;
            while ((line = reader.readLine()) != null) {
                if (line.contains("NTP synchronized:") && line.contains("yes")) {
                    return true;
                }
            }
            process.waitFor();
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
        return false;
    }

    private static boolean isServiceActive(String serviceName) throws IOException {
        ProcessBuilder pb = new ProcessBuilder("systemctl", "is-active", "--quiet", serviceName);
        Process process = pb.start();
        try {
            process.waitFor();
            return process.exitValue() == 0;
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return false;
        }
    }

    private static void restartService(String serviceName) throws IOException {
        ProcessBuilder pb = new ProcessBuilder("systemctl", "restart", serviceName);
        Process process = pb.start();
        try {
            process.waitFor();
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }

    private static double getLoadAverage() throws IOException {
        ProcessBuilder pb = new ProcessBuilder("uptime");
        Process process = pb.start();
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
            String line = reader.readLine();
            if (line != null) {
                Matcher m = Pattern.compile("load average:\\s*([\\d.]+)").matcher(line);
                if (m.find()) {
                    return Double.parseDouble(m.group(1));
                }
            }
            process.waitFor();
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
        return 0.0;
    }

    public static void main(String[] args) {
        try {
            log("=== Server Maintenance Check ===");

            // 1. APT Update Check
            log("Checking for updates...");
            execAndLog("apt", "update", "-qq");
            int updates = countUpgradablePackages();
            if (updates > 1) {
                log("⚠️ " + updates + " packages can be upgraded");
            }

            // 2. RAM Check
            log("Checking RAM usage...");
            int ramUsed = getRamUsedMB();
            int ramPercent = (RAM_TOTAL_MB > 0) ? (ramUsed * 100) / RAM_TOTAL_MB : 0;
            log("RAM: " + ramUsed + "MB / " + RAM_TOTAL_MB + "MB (" + ramPercent + "%)");
            if (ramPercent > 90) {
                log("🔴 WARNING: RAM usage > 90%!");
            } else if (ramPercent > 80) {
                log("🟡 WARNING: RAM usage > 80%");
            }

            // 3. Disk Space Check
            log("Checking disk space...");
            String diskUsage = getDiskUsage();
            log("Disk: " + diskUsage);
            int diskPercent = getDiskPercent();
            if (diskPercent > 90) {
                log("🔴 WARNING: Disk > 90%!");
            } else if (diskPercent > 80) {
                log("🟡 WARNING: Disk > 80%");
            }

            // 4. NTP Check
            log("Checking NTP sync...");
            if (isNtpSynchronized()) {
                log("✅ NTP synchronized");
            } else {
                log("⚠️ NTP not synchronized");
            }

            // 5. OpenClaw Gateway Status
            log("Checking OpenClaw Gateway...");
            if (isServiceActive("openclaw-gateway")) {
                log("✅ OpenClaw Gateway running");
            } else {
                log("🔴 OpenClaw Gateway NOT running!");
                restartService("openclaw-gateway");
            }

            // 6. Load Average
            double load = getLoadAverage();
            log("Load Average: " + String.format("%.2f", load));

            log("=== Maintenance Complete ===");
            log("");

        } catch (IOException e) {
            System.err.println("Error during maintenance: " + e.getMessage());
        }
    }
}
