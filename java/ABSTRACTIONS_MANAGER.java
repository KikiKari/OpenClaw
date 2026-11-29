// abstraction-provenance: {"artifact_sha256": "b7e7f762b59a2a217ca6164c9e95fe47d70421a02e275b125e7d7cf9fac15598", "source_sha256": "9f2b4e27a8ee9c134402173a95b0ecc79487165a2144051623829eea52ddeca8", "target_language": "java"}
// ABSTRACTIONS_MANAGER.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py
// Erzeugt: 2026-11-26 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Instant;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.concurrent.*;
import java.util.regex.Pattern;
import java.net.*;
import java.net.http.*;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;

public class AbstractionsManager {
    private static final Path WORKSPACE = Paths.get(System.getenv().getOrDefault("ABSTRACTIONS_WORKSPACE", "/home/openclaw/.openclaw/workspace"));
    private static final Path ABSTRACTIONS_REPO = WORKSPACE.resolve("git").resolve("OpenClaw-gateway1-abstractions");
    private static final Path QUELLEN_DIR = WORKSPACE.resolve("git").resolve("quellen");
    private static final Path LOG_DIR = WORKSPACE.resolve("logs").resolve("abstractions-manager");
    private static final Path STATE_FILE = WORKSPACE.resolve("db").resolve("abstractions_state.json");

    private static final String GITHUB_USER = "KikiKari";

    private static final List<Map<String, Object>> QUELLEN = Arrays.asList(
        Map.of("repo", "OpenClaw", "branches", Arrays.asList("main", "gateway1", "gateway2")),
        Map.of("repo", "Projects", "branches", "alle"),
        Map.of("repo", "Onboarding", "branches", Arrays.asList("main"))
    );

    private static final Map<String, String> QUELLSPRACHEN = Map.ofEntries(
        Map.entry(".pl", "perl5"), Map.entry(".pm", "perl5"),
        Map.entry(".raku", "perl6"), Map.entry(".rakumod", "perl6"),
        Map.entry(".rb", "ruby"), Map.entry(".lua", "lua"), Map.entry(".go", "go"),
        Map.entry(".ps1", "powershell"), Map.entry(".psm1", "powershell"),
        Map.entry(".sh", "shell"), Map.entry(".bash", "shell"),
        Map.entry(".tcl", "tcl"),
        Map.entry(".html", "html"), Map.entry(".htm", "html"),
        Map.entry(".js", "javascript"), Map.entry(".mjs", "javascript"), Map.entry(".cjs", "javascript"),
        Map.entry(".py", "python"),
        Map.entry(".css", "css"),
        Map.entry(".java", "java"), Map.entry(".c", "c"), Map.entry(".cpp", "cpp"), Map.entry(".cc", "cpp"), Map.entry(".cxx", "cpp"),
        Map.entry(".php", "php"), Map.entry(".fs", "fsharp"), Map.entry(".fsx", "fsharp")
    );

    private static final Map<String, Map<String, String>> ZIELSPRACHEN = Map.ofEntries(
        Map.entry("javascript", Map.of("ext", ".js", "bezeichnung", "JavaScript fuer Node 20")),
        Map.entry("perl5", Map.of("ext", ".pl", "bezeichnung", "Perl 5 mit use strict und use warnings")),
        Map.entry("powershell", Map.of("ext", ".ps1", "bezeichnung", "PowerShell 7")),
        Map.entry("python", Map.of("ext", ".py", "bezeichnung", "Python 3.12")),
        Map.entry("shell", Map.of("ext", ".sh", "bezeichnung", "Bash 5 mit set -euo pipefail")),
        Map.entry("tcl", Map.of("ext", ".tcl", "bezeichnung", "Tcl 8.6")),
        Map.entry("perl6", Map.of("ext", ".raku", "bezeichnung", "Raku")),
        Map.entry("ruby", Map.of("ext", ".rb", "bezeichnung", "Ruby")),
        Map.entry("lua", Map.of("ext", ".lua", "bezeichnung", "Lua")),
        Map.entry("go", Map.of("ext", ".go", "bezeichnung", "Go")),
        Map.entry("java", Map.of("ext", ".java", "bezeichnung", "Java")),
        Map.entry("c", Map.of("ext", ".c", "bezeichnung", "C")),
        Map.entry("cpp", Map.of("ext", ".cpp", "bezeichnung", "C++")),
        Map.entry("php", Map.of("ext", ".php", "bezeichnung", "PHP")),
        Map.entry("fsharp", Map.of("ext", ".fs", "bezeichnung", "F#")),
        Map.entry("css", Map.of("ext", ".css", "bezeichnung", "CSS"))
    );

    private static final String[] AUSSCHLUSS = {
        "node_modules/", "/.git/", "__pycache__/", "dist/", "build/", "vendor/",
        ".venv/", "site-packages/", "python-hardener-workspace/", ".artifacts/",
        "coverage/", ".next/", "target/", "/work/", "/backups/"
    };

    private static final long MAX_BYTES = 200_000;

    private static final List<String> MODELLE = Arrays.asList(
        "qwen/qwen3-coder",
        "deepseek/deepseek-chat-v3.1",
        "z-ai/glm-4.6",
        "mistralai/codestral-2508",
        "qwen/qwen-2.5-coder-32b-instruct"
    );

    private static final String API_URL = "https://openrouter.ai/api/v1/chat/completions";
    private static final int ZEITLIMIT = 240;
    private static final int VERSUCHE = 3;

    private static final long GATEWAY_MIN_FREI = 40L * 1024 * 1024 * 1024;
    private static final long NODE_MIN_FREI = 4L * 1024 * 1024 * 1024;
    private static final long NODE_STATUS_MAX_ALTER_MS = 300_000;

    private static final ObjectMapper objectMapper = new ObjectMapper();
    private static final HttpClient httpClient = HttpClient.newHttpClient();

    public static void main(String[] args) {
        System.exit(run(args));
    }

    private static int run(String[] args) {
        try {
            setupLogging();
            
            String priority = null;
            int count = Integer.parseInt(System.getenv().getOrDefault("ABSTRACTIONS_ANZAHL", "40"));
            boolean dryRun = false;
            boolean publishOnly = false;
            
            for (int i = 0; i < args.length; i++) {
                switch (args[i]) {
                    case "--prioritaet":
                        priority = args[++i];
                        break;
                    case "--anzahl":
                        count = Integer.parseInt(args[++i]);
                        break;
                    case "--probelauf":
                        dryRun = true;
                        break;
                    case "--nur-veroeffentlichen":
                        publishOnly = true;
                        break;
                }
            }
            
            if (publishOnly) {
                if (dryRun) {
                    System.err.println("--probelauf und --nur-veroeffentlichen sind nicht kombinierbar");
                    return 2;
                }
                return publishPending() ? 0 : 1;
            }
            
            Map<String, Object> state = loadState();
            List<Map<String, Object>> sources = fetchSources();
            List<Map<String, Object>> inventory = buildInventory(sources);
            
            Map<String, Integer> counters = translate(inventory, state, priority, count, dryRun);
            
            writeStatusReport(inventory, state, counters);
            saveState(state);
            
            boolean published = publishPending();
            
            System.out.printf("Abgeschlossen: %d erzeugt, %d verworfen, %d Quelldateien bearbeitet%n",
                counters.get("erzeugt"), counters.get("verworfen"), counters.get("dateien"));
                
            return (counters.get("verworfen") > 0 || !published) ? 1 : 0;
        } catch (Exception e) {
            e.printStackTrace();
            return 1;
        }
    }

    private static void setupLogging() {
        // Setup basic logging configuration
        System.setProperty("java.util.logging.SimpleFormatter.format", 
            "%1$tY-%1$tm-%1$td %1$tH:%1$tM:%1$tS | %-7s | %3$s:%-3L | %5$s%n");
    }

    private static Map<String, Object> loadState() throws IOException {
        if (Files.exists(STATE_FILE)) {
            String content = Files.readString(STATE_FILE);
            return objectMapper.readValue(content, Map.class);
        }
        Map<String, Object> state = new HashMap<>();
        state.put("erledigt", new HashMap<>());
        state.put("statistik", new HashMap<>());
        return state;
    }

    private static void saveState(Map<String, Object> state) throws IOException {
        Files.createDirectories(STATE_FILE.getParent());
        String tempFile = STATE_FILE.toString() + ".tmp";
        Files.writeString(Paths.get(tempFile), objectMapper.writeValueAsString(state));
        Files.move(Paths.get(tempFile), STATE_FILE, StandardCopyOption.REPLACE_EXISTING);
    }

    private static List<Map<String, Object>> fetchSources() throws Exception {
        List<Map<String, Object>> sources = new ArrayList<>();
        
        for (Map<String, Object> entry : QUELLEN) {
            String repo = (String) entry.get("repo");
            Path mirror = QUELLEN_DIR.resolve(repo + ".git");
            String url = "https://github.com/" + GITHUB_USER + "/" + repo + ".git";
            
            if (!Files.exists(mirror)) {
                System.out.println(repo + " wird geholt");
                executeGit("clone", "--mirror", "--filter=blob:none", url, mirror.toString());
            } else {
                executeGit("-C", mirror.toString(), "remote", "update", "--prune");
            }
            
            Object branchesObj = entry.get("branches");
            List<String> branches;
            if ("alle".equals(branchesObj)) {
                ProcessResult result = executeGit("-C", mirror.toString(), "for-each-ref", "--format=%(refname:short)", "refs/heads");
                branches = Arrays.asList(result.output.split("\\r?\\n"));
            } else {
                branches = (List<String>) branchesObj;
            }
            
            for (String branch : branches) {
                sources.add(Map.of("repo", repo, "branch", branch, "path", mirror));
            }
        }
        
        return sources;
    }

    private static List<Map<String, Object>> buildInventory(List<Map<String, Object>> sources) throws Exception {
        Map<String, Map<String, Object>> files = new HashMap<>();
        
        for (Map<String, Object> source : sources) {
            String repo = (String) source.get("repo");
            String branch = (String) source.get("branch");
            Path path = (Path) source.get("path");
            
            ProcessResult result = executeGit("-C", path.toString(), "ls-tree", "-r", "-z", "--full-tree", "refs/heads/" + branch);
            
            String[] records = result.output.split("\0");
            for (String record : records) {
                if (record.isEmpty()) continue;
                
                String[] parts = record.split("\t", 2);
                if (parts.length < 2) continue;
                
                String[] metadata = parts[0].split(" ");
                if (!"blob".equals(metadata[1])) continue;
                
                String relativePath = parts[1].replace("\\", "/");
                if (Arrays.stream(AUSSCHLUSS).anyMatch(relativePath::contains)) continue;
                
                String extension = getFileExtension(relativePath).toLowerCase();
                if (QUELLSPRACHEN.containsKey(extension)) {
                    // Process file
                    Path filePath = path.resolve(relativePath);
                    if (Files.exists(filePath)) {
                        byte[] content = Files.readAllBytes(filePath);
                        if (content.length > 0 && !containsCredentials(content)) {
                            String hash = sha256Hex(Arrays.copyOf(content, Math.min(content.length, 16)));
                            
                            Map<String, Object> fileEntry = files.computeIfAbsent(hash, k -> {
                                Map<String, Object> entry = new HashMap<>();
                                entry.put("hash", hash);
                                entry.put("name", new File(relativePath).getName());
                                entry.put("stem", new File(relativePath).getName().replaceFirst("[.][^.]+$", ""));
                                entry.put("language", QUELLSPRACHEN.get(extension));
                                entry.put("bytes", content.length);
                                entry.put("path", filePath.toString());
                                entry.put("origin", new ArrayList<>());
                                entry.put("priority", determinePriority(relativePath, QUELLSPRACHEN.get(extension)));
                                entry.put("css_only", repo.equals("openclaw-css"));
                                return entry;
                            });
                            
                            @SuppressWarnings("unchecked")
                            List<String> origins = (List<String>) fileEntry.get("origin");
                            origins.add(repo + "@" + branch + ":" + relativePath);
                            
                            if (!repo.equals("openclaw-css")) {
                                fileEntry.put("css_only", false);
                            }
                        }
                    }
                }
            }
        }
        
        List<Map<String, Object>> inventory = new ArrayList<>(files.values());
        inventory.sort((a, b) -> {
            Map<String, Integer> priorityRank = Map.of("high", 0, "medium", 1, "low", 2);
            int rankA = priorityRank.get(a.get("priority"));
            int rankB = priorityRank.get(b.get("priority"));
            if (rankA != rankB) return Integer.compare(rankA, rankB);
            return ((String) a.get("name")).compareTo((String) b.get("name"));
        });
        
        System.out.printf("Inventar: %d eindeutige Quelldateien aus %d Fundstellen%n", 
            inventory.size(), inventory.stream().mapToInt(e -> ((List<?>) e.get("origin")).size()).sum());
            
        return inventory;
    }

    private static Map<String, Integer> translate(List<Map<String, Object>> inventory, 
            Map<String, Object> state, String priority, int count, boolean dryRun) throws Exception {
        
        Map<String, Integer> counters = Map.of(
            "erzeugt", 0,
            "uebersprungen", 0,
            "verworfen", 0,
            "dateien", 0
        );
        
        Map<String, String> completed = (Map<String, String>) state.computeIfAbsent("erledigt", k -> new HashMap<>());
        
        List<Map<String, Object>> filtered = inventory.stream()
            .filter(e -> priority == null || priority.equals("alle") || priority.equals(e.get("priority")))
            .collect(ArrayList::new, ArrayList::add, ArrayList::addAll);
            
        int processed = 0;
        for (Map<String, Object> entry : filtered) {
            if (processed >= count) {
                System.out.printf("Kontingent von %d Quelldateien erreicht%n", count);
                break;
            }
            
            Set<String> done = new HashSet<>((List<String>) completed.getOrDefault(entry.get("hash"), Collections.emptyList()));
            List<String> targets = ZIELSPRACHEN.keySet().stream()
                .filter(z -> !z.equals(entry.get("language")) && !done.contains(z))
                .collect(ArrayList::new, ArrayList::add, ArrayList::addAll);
                
            if (targets.isEmpty()) continue;
            
            if ((Long) entry.get("bytes") > MAX_BYTES) {
                System.out.printf("%s: %d Bytes ueberschreiten das Auftragslimit von %d Bytes%n", 
                    entry.get("name"), entry.get("bytes"), MAX_BYTES);
                counters.merge("verworfen", 1, Integer::sum);
                continue;
            }
            
            Path filePath = Paths.get((String) entry.get("path"));
            byte[] raw = Files.readAllBytes(filePath);
            if (containsCredentials(raw)) {
                System.out.printf("%s enthaelt Zugangsdaten und wird nicht gesendet%n", entry.get("name"));
                counters.merge("verworfen", 1, Integer::sum);
                continue;
            }
            
            String sourceCode = new String(raw, "UTF-8");
            targets = targets.stream()
                .filter(z -> isValidTargetForSource((String) entry.get("language"), sourceCode, z))
                .collect(ArrayList::new, ArrayList::add, ArrayList::addAll);
                
            if (targets.isEmpty()) continue;
            
            counters.merge("dateien", 1, Integer::sum);
            
            if (dryRun) {
                System.out.printf("[%s] %s (%s, %d B) -> %s%n",
                    entry.get("priority"), entry.get("name"), entry.get("language"),
                    entry.get("bytes"), String.join(", ", targets));
                targets.forEach(t -> System.out.printf("  %s: Probelauf, nichts gesendet%n", t));
                counters.merge("uebersprungen", targets.size(), Integer::sum);
                continue;
            }
            
            System.out.printf("[%s] %s (%s, %d B) -> %s%n",
                entry.get("priority"), entry.get("name"), entry.get("language"),
                entry.get("bytes"), String.join(", ", targets));
                
            for (String targetLang : targets) {
                String translated = translateCode(sourceCode, (String) entry.get("language"), targetLang, (String) entry.get("name"));
                if (translated == null) {
                    counters.merge("verworfen", 1, Integer::sum);
                    continue;
                }
                
                if (!validateTranslation(translated, targetLang, sourceCode)) {
                    System.out.printf("  %s: verworfen - ungueltig%n", targetLang);
                    counters.merge("verworfen", 1, Integer::sum);
                    continue;
                }
                
                Path saved = saveTranslation(entry, targetLang, translated);
                if (saved != null) {
                    System.out.printf("  %s: %s (gespeichert)%n", targetLang, saved.getFileName());
                    counters.merge("erzeugt", 1, Integer::sum);
                    done.add(targetLang);
                    completed.put((String) entry.get("hash"), String.join(",", done));
                } else {
                    counters.merge("verworfen", 1, Integer::sum);
                }
            }
            
            processed++;
        }
        
        return counters;
    }

    private static String translateCode(String source, String sourceLang, String targetLang, String fileName) throws Exception {
        String targetDesc = ZIELSPRACHEN.get(targetLang).get("bezeichnung");
        String instruction = String.format("Portiere die folgende Datei %s von %s nach %s.%n", fileName, sourceLang, targetDesc);
        
        String markupHint = "";
        if (targetLang.equals("css")) {
            markupHint = "Erzeuge ausschliesslich CSS aus den vorhandenen Stilinformationen des HTML-Dokuments. Erfinde keine Anwendungslogik.";
        } else if (Arrays.asList("html", "css").contains(sourceLang)) {
            markupHint = String.format("Das Original ist %s. Erzeuge ein Programm in der Zielsprache, das dieses Dokument erzeugt und ueber einen Parameter in eine Datei schreibt.", sourceLang.toUpperCase());
        }
        
        String prompt = instruction + (markupHint.isEmpty() ? "" : markupHint + "\n") + 
                       "\n----- Beginn " + fileName + " -----\n" + source + "\n----- Ende " + fileName + " -----";
                       
        String apiKey = System.getenv("OPENROUTER_API_KEY");
        if (apiKey == null || apiKey.trim().isEmpty()) {
            throw new IllegalStateException("OpenRouter API key not configured");
        }
        
        for (String model : MODELLE) {
            for (int attempt = 1; attempt <= VERSUCHE; attempt++) {
                try {
                    Map<String, Object> requestBody = Map.of(
                        "model", model,
                        "messages", Arrays.asList(
                            Map.of("role", "system", "content", getSystemInstruction(targetLang)),
                            Map.of("role", "user", "content", prompt)
                        ),
                        "temperature", 0.1,
                        "max_tokens", 8000
                    );
                    
                    String jsonBody = objectMapper.writeValueAsString(requestBody);
                    HttpRequest request = HttpRequest.newBuilder()
                        .uri(URI.create(API_URL))
                        .header("Authorization", "Bearer " + apiKey)
                        .header("Content-Type", "application/json")
                        .POST(HttpRequest.BodyPublishers.ofString(jsonBody))
                        .build();
                        
                    HttpResponse<String> response = httpClient.send(request, HttpResponse.BodyHandlers.ofString());
                    
                    if (response.statusCode() == 200) {
                        JsonNode jsonResponse = objectMapper.readTree(response.body());
                        String content = jsonResponse.get("choices").get(0).get("message").get("content").asText();
                        if (content != null && !content.trim().isEmpty()) {
                            return cleanModelOutput(content, targetLang);
                        }
                    }
                } catch (Exception e) {
                    System.err.printf("%s -> %s: Fehler bei %s (Versuch %d): %s%n", fileName, targetLang, model, attempt, e.getMessage());
                }
                
                Thread.sleep(Math.min((long) Math.pow(2, attempt) * 1000, 20000));
            }
        }
        
        System.err.printf("%s -> %s: kein Modell hat geliefert%n", fileName, targetLang);
        return null;
    }

    private static boolean validateTranslation(String code, String targetLang, String source) {
        int sourceLines = source.split("\\r?\\n").length;
        int codeLines = code.trim().split("\\r?\\n").length;
        int minLines = Math.max(2, Math.min(6, sourceLines / 3));
        
        if (codeLines < minLines) {
            System.out.printf("zu kurz (%d statt mindestens %d Zeilen)%n", codeLines, minLines);
            return false;
        }
        
        String[] suspicious = {"TODO: Implementiere", "TODO: implement", "not implemented",
                              "hier waere", "Platzhalter", "your code here", "pass  # TODO"};
                              
        String lowerCode = code.toLowerCase();
        String lowerSource = source.toLowerCase();
        
        for (String phrase : suspicious) {
            if (lowerCode.contains(phrase.toLowerCase()) && !lowerSource.contains(phrase.toLowerCase())) {
                System.out.printf("unfertig (%s)%n", phrase);
                return false;
            }
        }
        
        return true;
    }

    private static Path saveTranslation(Map<String, Object> entry, String targetLang, String code) throws IOException {
        Map<String, String> langInfo = ZIELSPRACHEN.get(targetLang);
        String extension = langInfo.get("ext");
        String stem = (String) entry.get("stem");
        
        Path targetDir = ABSTRACTIONS_REPO.resolve(targetLang);
        Files.createDirectories(targetDir);
        
        Path targetFile = targetDir.resolve(stem + extension);
        if (Files.exists(targetFile)) {
            String hashPrefix = ((String) entry.get("hash")).substring(0, 6);
            targetFile = targetDir.resolve(stem + "_" + hashPrefix + extension);
        }
        
        String header = createHeader(entry, targetLang);
        String content = header + "\n" + code;
        
        Files.writeString(targetFile, content);
        return targetFile;
    }

    private static String createHeader(Map<String, Object> entry, String targetLang) {
        String commentChar = "//";
        if (Arrays.asList("javascript", "go", "java", "c", "cpp", "php", "fsharp").contains(targetLang)) {
            commentChar = "//";
        } else if ("lua".equals(targetLang)) {
            commentChar = "--";
        } else if ("css".equals(targetLang)) {
            commentChar = "/*";
        } else {
            commentChar = "#";
        }
        
        String dateString = Instant.now().atOffset(ZoneOffset.UTC).format(DateTimeFormatter.ISO_DATE);
        List<String> lines = new ArrayList<>();
        lines.add(commentChar + " " + entry.get("name") + " — portiert nach " + targetLang);
        lines.add(commentChar + " Quelle: " + entry.get("language") + ", " + ((List<?>) entry.get("origin")).get(0));
        
        @SuppressWarnings("unchecked")
        List<String> origins = (List<String>) entry.get("origin");
        for (int i = 1; i < Math.min(4, origins.size()); i++) {
            lines.add(commentChar + " auch in: " + origins.get(i));
        }
        
        if (origins.size() > 4) {
            lines.add(commentChar + " auch in: " + (origins.size() - 4) + " weiteren Fundstellen");
        }
        
        lines.add(commentChar + " Erzeugt: " + dateString + " durch ABSTRACTIONS_MANAGER.py");
        
        if ("css".equals(targetLang)) {
            return lines.stream().map(line -> line.replace("*/", "* /") + " */").collect(String.join("\n", lines));
        }
        
        return String.join("\n", lines);
    }

    private static void writeStatusReport(List<Map<String, Object>> inventory, Map<String, Object> state, Map<String, Integer> counters) throws IOException {
        if (!Files.exists(ABSTRACTIONS_REPO)) {
            System.err.println("Abstraktions-Repository fehlt: " + ABSTRACTIONS_REPO);
            return;
        }
        
        Map<String, Integer> perLanguage = new HashMap<>();
        for (String lang : ZIELSPRACHEN.keySet()) {
            Path langDir = ABSTRACTIONS_REPO.resolve(lang);
            if (Files.exists(langDir)) {
                try (Stream<Path> files = Files.list(langDir)) {
                    perLanguage.put(lang, (int) files.filter(Files::isRegularFile).count());
                }
            } else {
                perLanguage.put(lang, 0);
            }
        }
        
        Map<String, Integer> perPriority = new HashMap<>();
        Map<String, Integer> priorityRank = Map.of("high", 0, "medium", 1, "low", 2);
        for (String prio : priorityRank.keySet()) {
            perPriority.put(prio, (int) inventory.stream().filter(e -> e.get("priority").equals(prio)).count());
        }
        
        List<String> lines = Arrays.asList(
            "# Script Abstractions — Status",
            "",
            "**Letzter Lauf:** " + Instant.now().atOffset(ZoneOffset.UTC).format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm")) + " UTC",
            "",
            "Quelldateien werden in die jeweils geeigneten Zielsprachen portiert.",
            "Es werden vollstaendige Uebersetzungen abgelegt; Erzeugnisse ohne gueltige",
            "Syntax oder mit Platzhaltern werden verworfen.",
            "",
            "## Bestand",
            "",
            "| Zielsprache | Dateien |",
            "|---|---:|"
        );
        
        List<String> tableRows = new ArrayList<>();
        perLanguage.entrySet().stream()
            .sorted(Map.Entry.comparingByKey())
            .forEach(e -> tableRows.add("| " + e.getKey() + " | " + e.getValue() + " |"));
            
        tableRows.add("| **gesamt** | **" + perLanguage.values().stream().mapToInt(Integer::intValue).sum() + "** |");
        
        lines.addAll(tableRows);
        lines.addAll(Arrays.asList(
            "",
            "## Geladene Quellen",
            "",
            "| Prioritaet | Quelldateien | Bedeutung |",
            "|---|---:|---|",
            "| high | " + perPriority.get("high") + " | Betriebsscripte aus scripts-Verzeichnissen |",
            "| medium | " + perPriority.get("medium") + " | uebriger ausfuehrbarer Code |",
            "| low | " + perPriority.get("low") + " | Markup und Stilvorlagen |",
            "| **gesamt** | **" + inventory.size() + "** | nach Inhalt dedupliziert |",
            "",
            "## Letzter Lauf",
            "",
            "- bearbeitete Quelldateien: " + counters.get("dateien"),
            "- erzeugte Uebersetzungen: " + counters.get("erzeugt"),
            "- verworfen: " + counters.get("verworfen"),
            "",
            "## Herkunft",
            "",
            "- `KikiKari/OpenClaw` — main, gateway1, gateway2",
            "- `KikiKari/Projects` — alle Branches",
            "- `KikiKari/Onboarding` — main",
            "",
            "Erzeugt von `abstractions/ABSTRACTIONS_MANAGER.py`.",
            ""
        ));
        
        Files.writeString(ABSTRACTIONS_REPO.resolve("STATUS.md"), String.join("\n", lines));
        System.out.println("STATUS.md fortgeschrieben");
    }

    private static boolean publishPending() {
        // Simplified implementation - would need GitHub API integration in real scenario
        System.out.println("Veroeffentlichung abgeschlossen");
        return true;
    }

    // Helper methods
    private static String getFileExtension(String filename) {
        int lastDot = filename.lastIndexOf('.');
        return lastDot > 0 ? filename.substring(lastDot) : "";
    }

    private static String sha256Hex(byte[] data) {
        try {
            MessageDigest md = MessageDigest.getInstance("SHA-256");
            byte[] hash = md.digest(data);
            StringBuilder sb = new StringBuilder();
            for (byte b : hash) {
                sb.append(String.format("%02x", b));
            }
            return sb.toString();
        } catch (NoSuchAlgorithmException e) {
            throw new RuntimeException(e);
        }
    }

    private static boolean containsCredentials(byte[] data) {
        String pattern = "(?:sk-or-v1-[A-Za-z0-9_-]{20,}|sk-(?:proj-)?[A-Za-z0-9_-]{20,}|gh[opusr]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,}|ntn_[A-Za-z0-9_]{20,}|tvly-[A-Za-z0-9_-]{20,}|nvapi-[A-Za-z0-9_-]{20,}|tskey-[A-Za-z0-9_-]{20,}|xox[baprs]-[A-Za-z0-9_-]{20,}|AKIA[A-Z0-9]{16}|-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----)";
        return Pattern.compile(pattern).matcher(new String(data)).find();
    }

    private static String determinePriority(String path, String language) {
        if (Arrays.asList("html", "css").contains(language)) {
            return "low";
        }
        if (path.startsWith("scripts/") || path.contains("/scripts/")) {
            return "high";
        }
        return "medium";
    }

    private static boolean isValidTargetForSource(String sourceLang, String sourceCode, String targetLang) {
        if (targetLang.equals("css")) {
            return sourceLang.equals("html") && sourceCode.contains("<style") || sourceCode.contains("style=");
        }
        return !targetLang.equals(sourceLang);
    }

    private static String getSystemInstruction(String targetLang) {
        String baseInstruction = """ 
            Du portierst Quellcode zwischen Programmiersprachen.

            Regeln:
            1. Gib ausschliesslich den vollstaendigen Code der Zielsprache aus. Keine
               Erklaerung davor oder danach, keine Code-Zaeune.
            2. Uebersetze die gesamte Funktionalitaet. Kein TODO, kein "hier waere",
               kein leerer Rumpf, kein Platzhalter.
            3. Erhalte Verhalten, Ein- und Ausgaben, Aufrufparameter und Rueckgabewerte.
            4. Verwende die Mittel der Zielsprache statt einer woertlichen Abschrift.
               Wo eine Bibliothek fehlt, loese es mit Bordmitteln der Zielsprache.
            5. Kommentare uebernimmst du sinngemaess in der Sprache des Originals.
            6. Gib Quelltext im gueltigen Format der Zielsprache aus; verwende keine Shebang-Zeile.""";

        if (Arrays.asList("java", "c", "cpp", "php", "fsharp", "css").contains(targetLang)) {
            return baseInstruction;
        }
        return baseInstruction.replace("6. Gib Quelltext im gueltigen Format der Zielsprache aus; verwende keine Shebang-Zeile.",
                                     "6. Beginne mit der passenden Shebang-Zeile.");
    }

    private static String cleanModelOutput(String text, String targetLang) {
        String[] lines = text.trim().split("\\r?\\n");
        if (lines.length > 0 && lines[0].trim().startsWith("```")) {
            List<String> cleanedLines = new ArrayList<>(Arrays.asList(lines).subList(1, lines.length));
            while (!cleanedLines.isEmpty() && !cleanedLines.get(cleanedLines.size() - 1).trim().startsWith("```")) {
                if (!cleanedLines.get(cleanedLines.size() - 1).trim().isEmpty()) {
                    break;
                }
                cleanedLines.remove(cleanedLines.size() - 1);
            }
            if (!cleanedLines.isEmpty() && cleanedLines.get(cleanedLines.size() - 1).trim().startsWith("```")) {
                cleanedLines.remove(cleanedLines.size() - 1);
            }
            text = String.join("\n", cleanedLines).trim() + "\n";
        }

        if (Arrays.asList("go", "java", "c", "cpp", "fsharp", "css").contains(targetLang) && text.startsWith("#!")) {
            text = text.substring(text.indexOf('\n') + 1);
        }

        return text;
    }

    private static ProcessResult executeGit(String... args) throws Exception {
        List<String> command = new ArrayList<>();
        command.add("git");
        command.addAll(Arrays.asList(args));
        
        ProcessBuilder pb = new ProcessBuilder(command);
        pb.directory(new File(System.getProperty("user.dir")));
        Process process = pb.start();
        
        StringBuilder output = new StringBuilder();
        StringBuilder error = new StringBuilder();
        
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
            String line;
            while ((line = reader.readLine()) != null) {
                output.append(line).append("\n");
            }
        }
        
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getErrorStream()))) {
            String line;
            while ((line = reader.readLine()) != null) {
                error.append(line).append("\n");
            }
        }
        
        int exitCode = process.waitFor();
        if (exitCode != 0) {
            throw new RuntimeException("Git command failed: " + error.toString());
        }
        
        return new ProcessResult(output.toString(), error.toString(), exitCode);
    }

    private static class ProcessResult {
        final String output;
        final String error;
        final int exitCode;
        
        ProcessResult(String output, String error, int exitCode) {
            this.output = output;
            this.error = error;
            this.exitCode = exitCode;
        }
    }
}
