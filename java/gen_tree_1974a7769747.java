// abstraction-provenance: {"artifact_sha256": "b7ca51c8cd140ad1d56bef3a5a3127ba06e288067682bd4a15191f122122ea03", "source_sha256": "0a55a33f11db266892b50c887fd8d01783f387e3072c8c5b9ed86ca6788a8c52", "target_language": "java"}
// gen_tree.py — portiert nach java
// Quelle: python, OpenClaw@gateway2:scripts/gen_tree.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;

public class GenTree {
    private static final String ROOT = "/workspace";
    private static final String OUT = "/workspace/important/openclaw-tree.txt";
    private static final int MAX_DEPTH = 6;

    public static void main(String[] args) {
        List<String> body = collect(ROOT, "", 1);
        String header = 
            "# OpenClaw Workspace Tree\n" +
            "# Generiert: " + LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME) + "\n" +
            "# Befehl: tree -a -L 6 " + ROOT + " (emuliert via GenTree.java)\n" +
            "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";
        String content = header + ".\n" + String.join("\n", body) + "\n";

        try (PrintWriter writer = new PrintWriter(new OutputStreamWriter(
                Files.newOutputStream(Paths.get(OUT)), "UTF-8"))) {
            writer.print(content);
        } catch (IOException e) {
            System.err.println("Fehler beim Schreiben der Datei: " + e.getMessage());
        }

        System.out.println("written " + OUT + ": " + (body.size() + 1) + " lines, " + content.getBytes().length + " bytes");
    }

    private static List<String> collect(String path, String prefix, int depth) {
        List<String> lines = new ArrayList<>();
        File dir = new File(path);
        
        if (!dir.exists() || !dir.isDirectory()) {
            return lines;
        }
        
        File[] entriesArray = dir.listFiles();
        if (entriesArray == null) {
            return lines;
        }
        
        Arrays.sort(entriesArray, Comparator.comparing(File::getName));
        List<File> entries = Arrays.asList(entriesArray);
        int total = entries.size();
        
        for (int i = 0; i < total; i++) {
            File file = entries.get(i);
            boolean isLast = (i == total - 1);
            String connector = isLast ? "\u2514\u2500\u2500 " : "\u251c\u2500\u2500 ";
            lines.add(prefix + connector + file.getName());
            
            if (depth < MAX_DEPTH && file.isDirectory() && !Files.isSymbolicLink(file.toPath())) {
                String nextPrefix = prefix + (isLast ? "    " : "\u2502   ");
                lines.addAll(collect(file.getPath(), nextPrefix, depth + 1));
            }
        }
        return lines;
    }
}
