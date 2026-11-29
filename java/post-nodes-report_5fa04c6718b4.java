// abstraction-provenance: {"artifact_sha256": "f5634d90df60406185ba4c857f4f090d6077d7e03cf85997d7a27dc9ecc53d78", "source_sha256": "04afaeaf031d1de3a9c71606dba8c1d6ea78b3b575d8ecf94af9256d4dc3886d", "target_language": "java"}
// post-nodes-report.js — portiert nach java
// Quelle: javascript, OpenClaw@gateway1:scripts/post-nodes-report.js
// auch in: OpenClaw@gateway2:scripts/post-nodes-report.js
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;

public class PostNodesReport {

    // Pfade
    private static final String DASHBOARD_PATH = Paths.get("..", "dashboards", "nodes-overview.md").toString();
    private static final String REPORT_LOG = Paths.get("..", "logs", "nodes-report.log").toString();

    // Farbcodes
    private static class C {
        static final String GREEN = "\u001B[32m";
        static final String YELLOW = "\u001B[33m";
        static final String RED = "\u001B[31m";
        static final String RESET = "\u001B[0m";
    }

    public static void main(String[] args) {
        System.out.println(C.YELLOW + "📤 Sende Nodes-Übersicht in 'main'..." + C.RESET);
        postReport();
    }

    private static void postReport() {
        String content;
        try {
            content = Files.readString(Paths.get(DASHBOARD_PATH));
        } catch (IOException err) {
            System.err.println(C.RED + "❌ Fehler beim Lesen der Dashboard-Datei:" + C.RESET + " " + err.getMessage());
            return;
        }

        // Nachricht über OpenClaw message senden
        String escapedContent = content.replace("\n", "\\n").replace("\"", "\\\"");
        String messageCmd = "openclaw message send --target=main --message \"" + escapedContent + "\"";

        try {
            Process process = Runtime.getRuntime().exec(new String[]{"/bin/sh", "-c", messageCmd});
            int exitCode = process.waitFor();
            
            if (exitCode == 0) {
                System.out.println(C.GREEN + "✅ Report erfolgreich im 'main'-Channel gepostet." + C.RESET);
                appendToLog("[" + LocalDateTime.now().format(DateTimeFormatter.ISO_DATE_TIME) + "] Report posted.");
            } else {
                String errorOutput = readInputStream(process.getErrorStream());
                System.err.println(C.RED + "❌ Fehler beim Senden der Nachricht:" + C.RESET + " " + errorOutput);
                appendToLog("[" + LocalDateTime.now().format(DateTimeFormatter.ISO_DATE_TIME) + "] Failed to post: Exit code " + exitCode);
            }
        } catch (Exception err) {
            System.err.println(C.RED + "❌ Fehler beim Senden der Nachricht:" + C.RESET + " " + err.getMessage());
            appendToLog("[" + LocalDateTime.now().format(DateTimeFormatter.ISO_DATE_TIME) + "] Failed to post: " + err.getMessage());
        }
    }

    private static String readInputStream(InputStream inputStream) throws IOException {
        StringBuilder result = new StringBuilder();
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(inputStream))) {
            String line;
            while ((line = reader.readLine()) != null) {
                result.append(line).append("\n");
            }
        }
        return result.toString();
    }

    private static void appendToLog(String message) {
        try {
            Files.write(
                Paths.get(REPORT_LOG),
                (message + "\n").getBytes(),
                StandardOpenOption.CREATE,
                StandardOpenOption.APPEND
            );
        } catch (IOException e) {
            System.err.println("Fehler beim Schreiben ins Logfile: " + e.getMessage());
        }
    }
}
