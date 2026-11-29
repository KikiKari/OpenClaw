// abstraction-provenance: {"artifact_sha256": "5f2eb2a735aa0f2acd1af79c56d7ab2c1e1160d7388da2fce2b5d487627d5605", "source_sha256": "3e3cdceba2daa893e260551c8c5f09937f94be1153307185c7fc7c24c0896750", "target_language": "java"}
// quick_validate.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/skill-creator/scripts/quick_validate.py
// auch in: OpenClaw@gateway2:skills/skill-creator/scripts/quick_validate.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.regex.*;

public class QuickValidate {
    private static final int MAX_SKILL_NAME_LENGTH = 64;
    private static final Set<String> ALLOWED_PROPERTIES = Set.of("name", "description", "license", "allowed-tools", "metadata");

    public static void main(String[] args) {
        if (args.length != 1) {
            System.out.println("Usage: java QuickValidate <skill_directory>");
            System.exit(1);
        }

        Object[] result = validateSkill(args[0]);
        boolean valid = (boolean) result[0];
        String message = (String) result[1];
        System.out.println(message);
        System.exit(valid ? 0 : 1);
    }

    public static Object[] validateSkill(String skillPathStr) {
        Path skillPath = Paths.get(skillPathStr);
        Path skillMd = skillPath.resolve("SKILL.md");

        if (!Files.exists(skillMd)) {
            return new Object[]{false, "SKILL.md not found"};
        }

        String content;
        try {
            content = Files.readString(skillMd, java.nio.charset.StandardCharsets.UTF_8);
        } catch (IOException e) {
            return new Object[]{false, "Could not read SKILL.md: " + e.getMessage()};
        }

        String frontmatterText = extractFrontmatter(content);
        if (frontmatterText == null) {
            return new Object[]{false, "Invalid frontmatter format"};
        }

        Map<String, String> frontmatter = parseSimpleFrontmatter(frontmatterText);
        if (frontmatter == null) {
            return new Object[]{false, "Invalid YAML in frontmatter: unsupported syntax without PyYAML installed"};
        }

        Set<String> unexpectedKeys = new HashSet<>(frontmatter.keySet());
        unexpectedKeys.removeAll(ALLOWED_PROPERTIES);
        if (!unexpectedKeys.isEmpty()) {
            List<String> allowedList = new ArrayList<>(ALLOWED_PROPERTIES);
            Collections.sort(allowedList);
            List<String> unexpectedList = new ArrayList<>(unexpectedKeys);
            Collections.sort(unexpectedList);
            String allowed = String.join(", ", allowedList);
            String unexpected = String.join(", ", unexpectedList);
            return new Object[]{false, "Unexpected key(s) in SKILL.md frontmatter: " + unexpected + ". Allowed properties are: " + allowed};
        }

        if (!frontmatter.containsKey("name")) {
            return new Object[]{false, "Missing 'name' in frontmatter"};
        }
        if (!frontmatter.containsKey("description")) {
            return new Object[]{false, "Missing 'description' in frontmatter"};
        }

        String name = frontmatter.get("name");
        if (name == null) name = "";
        if (!(name instanceof String)) {
            return new Object[]{false, "Name must be a string, got " + name.getClass().getSimpleName()};
        }
        name = name.trim();
        if (!name.isEmpty()) {
            if (!Pattern.matches("^[a-z0-9-]+$", name)) {
                return new Object[]{false, "Name '" + name + "' should be hyphen-case (lowercase letters, digits, and hyphens only)"};
            }
            if (name.startsWith("-") || name.endsWith("-") || name.contains("--")) {
                return new Object[]{false, "Name '" + name + "' cannot start/end with hyphen or contain consecutive hyphens"};
            }
            if (name.length() > MAX_SKILL_NAME_LENGTH) {
                return new Object[]{false, "Name is too long (" + name.length() + " characters). Maximum is " + MAX_SKILL_NAME_LENGTH + " characters."};
            }
        }

        String description = frontmatter.get("description");
        if (description == null) description = "";
        if (!(description instanceof String)) {
            return new Object[]{false, "Description must be a string, got " + description.getClass().getSimpleName()};
        }
        description = description.trim();
        if (!description.isEmpty()) {
            if (description.contains("<") || description.contains(">")) {
                return new Object[]{false, "Description cannot contain angle brackets (< or >)"};
            }
            if (description.length() > 1024) {
                return new Object[]{false, "Description is too long (" + description.length() + " characters). Maximum is 1024 characters."};
            }
        }

        return new Object[]{true, "Skill is valid!"};
    }

    private static String extractFrontmatter(String content) {
        String[] lines = content.split("\r?\n");
        if (lines.length == 0 || !lines[0].trim().equals("---")) {
            return null;
        }
        StringBuilder frontmatter = new StringBuilder();
        for (int i = 1; i < lines.length; i++) {
            if (lines[i].trim().equals("---")) {
                return frontmatter.toString();
            }
            frontmatter.append(lines[i]).append("\n");
        }
        return null;
    }

    private static Map<String, String> parseSimpleFrontmatter(String frontmatterText) {
        Map<String, String> parsed = new LinkedHashMap<>();
        String currentKey = null;
        String[] rawLines = frontmatterText.split("\r?\n");

        for (String rawLine : rawLines) {
            String stripped = rawLine.trim();
            if (stripped.isEmpty() || stripped.startsWith("#")) {
                continue;
            }

            boolean isIndented = rawLine.length() > 0 && Character.isWhitespace(rawLine.charAt(0));
            if (isIndented) {
                if (currentKey == null) {
                    return null;
                }
                String currentValue = parsed.get(currentKey);
                parsed.put(currentKey, currentValue + "\n" + stripped);
                continue;
            }

            int colonIndex = stripped.indexOf(':');
            if (colonIndex == -1) {
                return null;
            }
            String key = stripped.substring(0, colonIndex).trim();
            String value = stripped.substring(colonIndex + 1).trim();
            if (key.isEmpty()) {
                return null;
            }
            if ((value.startsWith("\"") && value.endsWith("\"")) || (value.startsWith("'") && value.endsWith("'"))) {
                value = value.substring(1, value.length() - 1);
            }
            parsed.put(key, value);
            currentKey = key;
        }
        return parsed;
    }
}
