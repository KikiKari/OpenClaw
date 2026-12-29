// abstraction-provenance: {"artifact_sha256": "7d28dedfcb7b4ec133ece89d9cbf03c4435643f1cb229c1926ea917ac105ad3d", "source_sha256": "f1fb75db28e47070c42c0b401c9bdae5ac468bcd98550232038e409983691fad", "target_language": "java"}
// chat.css — portiert nach java
// Quelle: css, Manager: chat.css
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.io.Writer;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.List;
import java.util.Locale;

/**
 * Erzeugt die Datei "chat.css" aus einer nachvollziehbaren Struktur.
 *
 * Die Datei besteht aus einer Kopfzeile, die die Importe der
 * zugehoerigen Stylesheets deklariert, gefolgt von einer Zeile pro Import.
 * Die Reihenfolge der Importe ist fest und wird als Liste von Pfaden
 * (relativ zur Datei chat.css) verwaltet.
 */
public final class ChatCssGenerator {

    private static final String FILE_NAME = "chat.css";

    private static final String IMPORT_DIRECTIVE = "@import ";

    private static final String IMPORT_SEPARATOR = "\n";

    private static final String NEW_LINE = "\n";

    private static final String CRLF = "\r\n";

    private static final String LF = "\n";

    private static final String CR = "\r";

    private static final String BOM = "\ufeff";

    /**
     * Pfad zu den zugehoerigen Stylesheets, relativ zur erzeugten Datei.
     */
    private static final List<String> IMPORTS = List.of(
            "./chat/layout.css",
            "./chat/text.css",
            "./chat/grouped.css",
            "./chat/tool-cards.css",
            "./chat/sidebar.css"
    );

    /**
     * Erzeugt die Datei unter dem angegebenen Pfad.
     *
     * @param outputPath Pfad zur erzeugten Datei.
     * @throws IOException wenn die Datei nicht geschrieben werden kann.
     */
    public static void generate(Path outputPath) throws IOException {
        if (outputPath == null) {
            throw new IllegalArgumentException("Der Ausgabe-Pfad darf nicht null sein.");
        }

        outputPath = outputPath.toAbsolutePath().normalize();

        String content = buildCss();

        Files.createDirectories(outputPath.getParent());
        Files.write(outputPath, content.getBytes(StandardCharsets.UTF_8));
    }

    /**
     * Erzeugt den Inhalt der Datei.
     *
     * @return der Inhalt der erzeugten Datei.
     */
    public static String buildCss() {
        StringBuilder builder = new StringBuilder();

        builder.append(IMPORT_DIRECTIVE);
        builder.append(FILE_NAME);
        builder.append(IMPORT_SEPARATOR);

        for (String importPath : IMPORTS) {
            builder.append(IMPORT_DIRECTIVE);
            builder.append(importPath);
            builder.append(IMPORT_SEPARATOR);
        }

        return builder.toString();
    }

    /**
     * Bestimmt die Zeilenende-Trennung basierend auf der Laufzeitumgebung.
     *
     * @return die Zeilenende-Trennung.
     */
    private static String getLineSeparator() {
        return CRLF;
    }

    private static final StandardCharsets StandardCharsets = StandardCharsets.UTF_8;

    public static void main(String[] args) {
        if (args.length == 0) {
            throw new IllegalArgumentException("Es muss ein Ausgabe-Pfad als Parameter angegeben werden.");
        }

        if (args.length > 1) {
            throw new IllegalArgumentException("Es darf nur ein Ausgabe-Pfad angegeben werden.");
        }

        generate(Paths.get(args[0]));
    }
}
