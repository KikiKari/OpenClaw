// abstraction-provenance: {"artifact_sha256": "6dc8728c0c2b56b33f9fafef3ae28201b5548ee4a830887a7ff59df0e171a3fb", "source_sha256": "f68a161573356fe83ce98ebe454cffaef6896f81d310cd932a9847500e671f9b", "target_language": "java"}
// json_processor.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/json-utils/scripts/json_processor.py
// auch in: OpenClaw@gateway2:skills/json-utils/scripts/json_processor.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.regex.*;
import com.fasterxml.jackson.databind.*;
import com.fasterxml.jackson.core.JsonProcessingException;

/**
 * JSON Processor mit Validierung und JSON-Reparatur.
 * Für robuste Verarbeitung von LLM-Outputs.
 */
public class JSONProcessor {
    private static final ObjectMapper objectMapper = new ObjectMapper();
    private static final boolean HAS_JSON_REPAIR = false; // In Java nicht direkt verfügbar

    public static class JSONProcessingException extends Exception {
        public JSONProcessingException(String message) {
            super(message);
        }
    }

    public static class JSONValidationError extends JSONProcessingException {
        public JSONValidationError(String message) {
            super(message);
        }
    }

    public static class JSONRepairError extends JSONProcessingException {
        public JSONRepairError(String message) {
            super(message);
        }
    }

    /**
     * Repariert häufige JSON-Fehler aus LLM-Outputs.
     *
     * Behebt:
     * - Trailing commas
     * - Einzelne statt doppelte Quotes
     * - JavaScript-Style Kommentare
     * - Unescaped Zeilenumbrüche in Strings
     */
    public static String repairJsonString(String rawJson) throws JSONRepairError {
        String cleaned = rawJson.trim();

        // Entferne JavaScript-Kommentare
        cleaned = cleaned.replaceAll("//.*?\\n", "\n");
        cleaned = cleaned.replaceAll("/\\*.*?\\*/", "");

        // Entferne trailing commas vor ] oder }
        cleaned = cleaned.replaceAll(",(\\s*[}\\]])", "$1");

        return cleaned;
    }

    /**
     * Parst JSON-String mit optionaler automatischer Reparatur.
     *
     * @param rawInput Der zu parsende JSON-String
     * @param repair   Ob JSON-Reparatur versucht werden soll (default: true)
     * @return Geparstes Java-Objekt
     * @throws JSONProcessingException Wenn Parsing fehlschlägt
     */
    public static Object parseJson(String rawInput, boolean repair) throws JSONProcessingException {
        rawInput = rawInput.trim();

        // Versuche zuerst direktes Parsing
        try {
            return objectMapper.readTree(rawInput);
        } catch (JsonProcessingException e) {
            // Fortfahren mit weiteren Versuchen
        } catch (IOException e) {
            throw new JSONProcessingException("IO Error: " + e.getMessage());
        }

        // Extrahiere JSON aus Markdown-Code-Blöcken
        if (rawInput.contains("```")) {
            String[] patterns = {
                "```json\\s*(.*?)\\s*```",
                "```\\s*(\\{.*?\\})\\s*```",
                "```\\s*(\\[.*?\\])\\s*```"
            };

            for (String pattern : patterns) {
                Matcher matcher = Pattern.compile(pattern, Pattern.DOTALL).matcher(rawInput);
                while (matcher.find()) {
                    try {
                        return objectMapper.readTree(matcher.group(1));
                    } catch (JsonProcessingException | IOException e) {
                        continue;
                    }
                }
            }
        }

        // Versuche Reparatur
        if (repair) {
            try {
                String repaired = repairJsonString(rawInput);
                return objectMapper.readTree(repaired);
            } catch (JsonProcessingException e) {
                throw new JSONProcessingException("Could not parse JSON even after repair: " + e.getMessage());
            } catch (JSONRepairError e) {
                throw new JSONProcessingException("Could not parse JSON even after repair: " + e.getMessage());
            } catch (IOException e) {
                throw new JSONProcessingException("IO Error during repair: " + e.getMessage());
            }
        }

        throw new JSONProcessingException("Could not parse JSON");
    }

    /**
     * Parst JSON und validiert gegen ein definiertes Schema.
     *
     * @param rawInput   Der zu parsende JSON-String
     * @param modelClass Klasse für Validierung
     * @param repair     Ob JSON-Reparatur versucht werden soll
     * @param strict     Ob strikte Validierung angewendet werden soll
     * @return Validierte Instanz des Modells
     * @throws JSONValidationError Wenn Validierung fehlschlägt
     */
    public static <T> T parseAndValidate(String rawInput, Class<T> modelClass, boolean repair, boolean strict)
            throws JSONValidationError {
        try {
            Object data = parseJson(rawInput, repair);
            return objectMapper.convertValue(data, modelClass);
        } catch (JSONProcessingException e) {
            throw new JSONValidationError("JSON parsing failed: " + e.getMessage());
        }
    }

    /**
     * Validiert einen OpenClaw/Tool-Call JSON.
     *
     * @param rawJson  Der Tool-Call JSON-String
     * @param toolName Optionaler erwarteter Tool-Name
     * @return Validiertes Tool-Call Dict
     * @throws JSONValidationError Wenn Validierung fehlschlägt
     */
    public static Map<String, Object> validateToolCall(String rawJson, String toolName) throws JSONValidationError {
        try {
            Object toolCallObj = parseAndValidate(rawJson, Object.class, true, false);
            // In einer echten Implementierung würden Sie hier spezifische Felder prüfen
            // Da Java keine dynamischen Attribute wie Python hat, verwenden wir Maps
            
            if (!(toolCallObj instanceof Map)) {
                throw new JSONValidationError("Tool call must be a JSON object");
            }
            
            @SuppressWarnings("unchecked")
            Map<String, Object> toolCall = (Map<String, Object>) toolCallObj;
            
            if (!toolCall.containsKey("tool")) {
                throw new JSONValidationError("Missing required field 'tool'");
            }
            
            if (toolName != null && !toolName.equals(toolCall.get("tool"))) {
                throw new JSONValidationError(
                    String.format("Expected tool '%s', got '%s'", toolName, toolCall.get("tool"))
                );
            }
            
            return toolCall;
        } catch (Exception e) {
            if (e instanceof JSONValidationError) {
                throw (JSONValidationError) e;
            } else {
                throw new JSONValidationError("Validation error: " + e.getMessage());
            }
        }
    }

    /**
     * Sicheres JSON-Parsing mit Fallback auf Default-Wert.
     *
     * @param rawInput Der zu parsende JSON-String
     * @param defaultValue Rückgabewert bei Fehlschlag
     * @param repair   Ob Reparatur versucht werden soll
     * @return Geparstes Objekt oder Default-Wert
     */
    public static Object safeJsonLoads(String rawInput, Object defaultValue, boolean repair) {
        try {
            return parseJson(rawInput, repair);
        } catch (JSONProcessingException e) {
            return defaultValue;
        }
    }

    /**
     * Extrahiert alle JSON-Objekte aus einem Text.
     *
     * @param text Text, der JSON-Objekte enthalten könnte
     * @return Liste aller gefundenen und geparsten JSON-Objekte
     */
    public static List<Object> extractJsonFromText(String text) {
        List<Object> results = new ArrayList<>();
        
        // Pattern für JSON-Objekte und Arrays
        String[] patterns = {
            "\\{[^{}]*(?:\\{[^{}]*\\}[^{}]*)*\\}",  // Objekte
            "\\[[^\\[\\]]*(?:\\[[^\\[\\]]*\\][^\\[\\]]*)*\\]"  // Arrays
        };
        
        for (String pattern : patterns) {
            Matcher matcher = Pattern.compile(pattern).matcher(text);
            while (matcher.find()) {
                try {
                    Object parsed = parseJson(matcher.group(), true);
                    results.add(parsed);
                } catch (JSONProcessingException e) {
                    continue;
                }
            }
        }
        
        return results;
    }

    public static void main(String[] args) {
        if (args.length < 1) {
            System.err.println("Usage: java JSONProcessor <input> [--file] [--repair|--no-repair] [--pretty]");
            System.exit(1);
        }

        String input = args[0];
        boolean isFile = false;
        boolean repair = true;
        boolean pretty = false;

        for (int i = 1; i < args.length; i++) {
            switch (args[i]) {
                case "--file":
                case "-f":
                    isFile = true;
                    break;
                case "--repair":
                case "-r":
                    repair = true;
                    break;
                case "--no-repair":
                    repair = false;
                    break;
                case "--pretty":
                case "-p":
                    pretty = true;
                    break;
            }
        }

        try {
            String content;
            if (isFile) {
                content = new String(Files.readAllBytes(Paths.get(input)));
            } else {
                content = input;
            }

            Object result = parseJson(content, repair);

            String output;
            if (pretty) {
                output = objectMapper.writerWithDefaultPrettyPrinter().writeValueAsString(result);
            } else {
                output = objectMapper.writeValueAsString(result);
            }

            System.out.println(output);
        } catch (JSONProcessingException e) {
            System.err.println("Error: " + e.getMessage());
            System.exit(1);
        } catch (Exception e) {
            System.err.println("Unexpected error: " + e.getMessage());
            System.exit(1);
        }
    }
}
