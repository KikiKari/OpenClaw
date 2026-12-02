// abstraction-provenance: {"artifact_sha256": "0958634445edf4c96e8c2b0f2cbd525168af65829e79012ff7b493c17f841d4c", "source_sha256": "b57d840ae8f4e93873b629fba6fcf02bb0383bc628d421377cbb58e477d44a7e", "target_language": "java"}
// build.mjs — portiert nach java
// Quelle: javascript, OpenClaw@gateway1:.web/build.mjs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;

public class Build {

    public static void main(String[] args) throws IOException {
        String readme = Files.readString(Paths.get("README.md"));
        
        String html = "<!doctype html>\n" +
            "<html lang=\"de\">\n" +
            "<head>\n" +
            "  <meta charset=\"utf-8\">\n" +
            "  <meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">\n" +
            "  <title>OpenClaw · Gateway 1</title>\n" +
            "  <style>\n" +
            "    body{font:16px/1.6 system-ui,sans-serif;background:#0b1422;color:#e9eef7;margin:0}\n" +
            "    main{max-width:1000px;margin:auto;padding:2rem}\n" +
            "    nav{display:flex;gap:1rem;flex-wrap:wrap}\n" +
            "    a{color:#8ee6da}\n" +
            "    pre{white-space:pre-wrap;overflow-wrap:anywhere;font:inherit;background:#142238;border:1px solid #304158;border-radius:8px;padding:1.5rem}\n" +
            "  </style>\n" +
            "</head>\n" +
            "<body><main>\n" +
            "  <h1>OpenClaw · Gateway 1</h1>\n" +
            "  <nav aria-label=\"Branches\">\n" +
            "    <a href=\"https://github.com/KikiKari/OpenClaw/tree/main\">main</a>\n" +
            "    <a href=\"https://github.com/KikiKari/OpenClaw/tree/gateway1\">gateway1</a>\n" +
            "    <a href=\"https://github.com/KikiKari/OpenClaw/tree/gateway1-abstractions\">gateway1-abstractions</a>\n" +
            "  </nav>\n" +
            "  <h2>README</h2><pre>" + escape(readme) + "</pre>\n" +
            "</main></body></html>";
            
        Path distDir = Paths.get("dist");
        if (!Files.exists(distDir)) {
            Files.createDirectories(distDir);
        }
        Files.write(Paths.get("dist", "index.html"), html.getBytes());
    }

    private static String escape(String text) {
        return text.replace("&", "&amp;")
                   .replace("<", "&lt;")
                   .replace(">", "&gt;")
                   .replace("\"", "&quot;")
                   .replace("'", "&#39;");
    }
}
