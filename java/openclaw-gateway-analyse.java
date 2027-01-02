// abstraction-provenance: {"artifact_sha256": "164b39e638e0713ca307ba4cbaecd8e1d1e0f12947ffa370d757eff6125ad085", "source_sha256": "a4d351e4c3dad9a919cecf089b6b2af2edbda15d418fad836696f0ce9c8250d3", "target_language": "java"}
// openclaw-gateway-analyse.py — portiert nach java
// Quelle: python, Manager: openclaw-gateway-analyse.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.regex.*;
import java.util.*;
import java.util.stream.*;

public class OpenClawGatewayAnalysis {
    public static void main(String[] args) throws Exception {
        Path p = (args.length > 1) ? Paths.get(args[1]) : Paths.get("/home/openclaw/.openclaw/workspace/OPENCLAW-GATEWAY-DIAGNOSE.md");

        if (p.isSymbolicLink() || !Files.isRegularFile(p)) {
            System.exit("Kein regulärer Bericht");
        }

        String s = new String(Files.readAllBytes(p), StandardCharsets.UTF_8);

        List<String> expectedHeaders = new ArrayList<>();
        for (int i = 1; i < 43; i++) {
            expectedHeaders.add(String.format("%02d", i));
        }

        Pattern headerPattern = Pattern.compile("^## (\\d{2}) ", Pattern.MULTILINE);
        Matcher m = headerPattern.matcher(s);
        List<String> foundHeaders = new ArrayList<>();
        while (m.find()) {
            foundHeaders.add(m.group(1));
        }

        if (!foundHeaders.equals(expectedHeaders)) {
            System.exit("Bericht unvollständig oder Format unbekannt");
        }

        Pattern endPattern = Pattern.compile("\\n## Diagnose abgeschlossen\\s+\\*\\*Endzeit:\\*\\* [0-9T:+-]+\\s*$", Pattern.MULTILINE);
        if (!endPattern.matcher(s).find()) {
            System.exit("Bericht unvollständig oder Format unbekannt");
        }

        String[] a = headerPattern.split(s, -1);

        System.out.println("42 Abschnitte");
        System.out.println(s.strip().split("\n")[s.strip().split("\n").length - 1]);

        for (int i : new int[]{3, 42}) {
            for (String l : a[i].split("\n")) {
                if (l.startsWith("top -") || l.startsWith("%Cpu") || l.startsWith("Mem:") || l.startsWith("Swap:") || l.endsWith(" llama-server")) {
                    System.out.println(l.substring(0, Math.min(170, l.length())));
                }
            }
        }

        for (int i : new int[]{17, 18, 19}) {
            Pattern keepAlivePattern = Pattern.compile("OLLAMA_KEEP_ALIVE=([0-9a-z.]+)");
            Matcher km = keepAlivePattern.matcher(a[i]);
            while (km.find()) {
                System.out.println(i + " " + km.group(1));
            }
        }

        Map<String, Integer> counts = new HashMap<>();
        for (String l : a[26].split("\n")) {
            if (!l.contains("[GIN]") || !l.contains("\"/api/chat\"")) {
                continue;
            }
            String[] x = l.split("\\|");
            if (x.length >= 5) {
                String key = x[3] + "," + x[1] + "," + x[2];
                counts.put(key, counts.getOrDefault(key, 0) + 1);
            }
        }

        System.out.println("Ollama /api/chat " + counts.values().stream().mapToInt(Integer::intValue).sum());

        Set<String> uniqueKeys = new LinkedHashSet<>(counts.keySet());
        Map<String, Map<String, Integer>> groupedCounts = new HashMap<>();
        
        for (String key : uniqueKeys) {
            String[] parts = key.split(",");
            String ip = parts[0];
            String status = parts[1];
            String time = parts[2];
            
            groupedCounts.computeIfAbsent(ip + ":" + status, k -> new HashMap<>()).put(time, counts.get(key));
        }

        List<String> sortedKeys = new ArrayList<>(groupedCounts.keySet());
        Collections.sort(sortedKeys);

        for (String key : sortedKeys) {
            String[] parts = key.split(":");
            String ip = parts[0];
            String status = parts[1];
            Map<String, Integer> times = groupedCounts.get(key);
            
            System.out.println(ip + " " + status + " " + times.values().stream().mapToInt(Integer::intValue).sum() + " " + times);
        }

        Pattern invokePattern = Pattern.compile("node.invoke 600\\d{3}ms");
        System.out.println("node.invoke um 600 s " + invokePattern.matcher(a[30]).results().count());

        Pattern oomPattern = Pattern.compile("oom-kill|killed process|out of memory", Pattern.CASE_INSENSITIVE);
        System.out.println("OOM-Treffer " + oomPattern.matcher(a[40]).results().count());
    }
}
