// abstraction-provenance: {"artifact_sha256": "9fef7a18065b430d26d3066cc0f77f0995ac6f26a6bbed18389cf7441a30db69", "source_sha256": "969958657b3b071c8b5067af0ac0287ac68f3fbc6c5832a0339555e3a87d3357", "target_language": "java"}
// glossary.go — portiert nach java
// Quelle: go, Manager: glossary.go
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

public class GlossaryEntry {
    private final String source;
    private final String target;

    public GlossaryEntry(String source, String target) {
        this.source = source;
        this.target = target;
    }

    public String getSource() {
        return source;
    }

    public String getTarget() {
        return target;
    }
}

public class Glossary {
    public static List<GlossaryEntry> loadGlossary(String path) throws IOException {
        byte[] data;
        try {
            data = Files.readAllBytes(Path.of(path));
        } catch (NoSuchFileException e) {
            return null;
        } catch (IOException e) {
            throw e;
        }

        try {
            JSONArray entries = new JSONArray(new String(data, StandardCharsets.UTF_8));
            List<GlossaryEntry> result = new ArrayList<>();
            for (int i = 0; i < entries.length(); i++) {
                JSONObject entry = entries.getJSONObject(i);
                result.add(new GlossaryEntry(
                    entry.getString("source"),
                    entry.getString("target")
                ));
            }
            return result;
        } catch (JSONException e) {
            throw new IllegalArgumentException("glossary parse failed: " + e.getMessage(), e);
        }
    }
}
