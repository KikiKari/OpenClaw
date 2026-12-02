// abstraction-provenance: {"artifact_sha256": "66ad68a260098cf53ebeeb864857aabd1347b32b899fc7afedbe0e4d24195063", "source_sha256": "ec25e54f5742292c5e08814a4c0a4fcad165fd0f2eee4607e9d5fe063f54f92f", "target_language": "java"}
// LogAnalyzer.fs — portiert nach java
// Quelle: fsharp, OpenClaw@main:examples/LogAnalyzer.fs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.util.*;
import java.util.regex.*;
import java.io.*;

public class LogAnalyzer {
    // OpenClaw log analyzer (Java) — parses gateway access logs from stdin
    private static final Pattern pattern = Pattern.compile("^(\\S+)\\s+(INFO|WARN|ERROR)\\s+(\\S+)\\s+(.+)$");

    public static void main(String[] args) {
        Map<String, Integer> counts = new HashMap<>();
        counts.put("INFO", 0);
        counts.put("WARN", 0);
        counts.put("ERROR", 0);

        Scanner scanner = new Scanner(System.in);
        while (scanner.hasNextLine()) {
            String line = scanner.nextLine();
            Matcher m = pattern.matcher(line);
            if (m.matches()) {
                String level = m.group(2);
                counts.put(level, counts.get(level) + 1);
                if (level.equals("ERROR")) {
                    System.out.printf("⚠ %s [%s] %s%n", m.group(1), m.group(3), m.group(4));
                }
            }
        }
        scanner.close();

        System.out.println("\n--- Summary ---");
        for (String level : Arrays.asList("ERROR", "INFO", "WARN")) {
            System.out.printf("%s: %d%n", level, counts.get(level));
        }
    }
}
