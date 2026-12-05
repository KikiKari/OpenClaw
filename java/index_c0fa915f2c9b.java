// abstraction-provenance: {"artifact_sha256": "3de9edb927ca3f2a5ec14a958420b52694470815f3b7662c910cab58506e3154", "source_sha256": "daf22c296c801d3d533083361cc59fbdc22e5bfe528aa4bad1973b54cc5448a4", "target_language": "java"}
// index.css — portiert nach java
// Quelle: css, OpenClaw@main:src/index.css
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

public class CssGenerator {

    public static void main(String[] args) {
        if (args.length < 1) {
            System.err.println("Usage: java CssGenerator <output-file>");
            System.exit(1);
        }
        Path outputPath = Paths.get(args[0]);
        String css = buildStylesheet().render();
        try {
            Files.writeString(outputPath, css, StandardCharsets.UTF_8);
        } catch (IOException e) {
            System.err.println("Error writing file: " + e.getMessage());
            System.exit(1);
        }
    }

    private static Stylesheet buildStylesheet() {
        Stylesheet sheet = new Stylesheet();

        // body rule
        Rule body = new Rule("body");
        body.addDeclaration(new Declaration("margin", new Value(Arrays.asList("0"))));
        body.addDeclaration(new Declaration("font-family", new Value(
            Arrays.asList(
                "-apple-system",
                "BlinkMacSystemFont",
                "'Segoe UI'",
                "'Roboto'",
                "'Oxygen'",
                "'Ubuntu'",
                "'Cantarell'",
                "'Fira Sans'",
                "'Droid Sans'",
                "'Helvetica Neue'",
                "sans-serif"
            ),
            new HashSet<>(Arrays.asList(4, 9))
        )));
        body.addDeclaration(new Declaration("-webkit-font-smoothing", new Value(Arrays.asList("antialiased"))));
        body.addDeclaration(new Declaration("-moz-osx-font-smoothing", new Value(Arrays.asList("grayscale"))));
        sheet.addRule(body);

        // code rule
        Rule code = new Rule("code");
        code.addDeclaration(new Declaration("font-family", new Value(
            Arrays.asList(
                "source-code-pro",
                "Menlo",
                "Monaco",
                "Consolas",
                "'Courier New'",
                "monospace"
            ),
            new HashSet<>(Arrays.asList(4))
        )));
        sheet.addRule(code);

        return sheet;
    }

    static class Stylesheet {
        private final List<Rule> rules = new ArrayList<>();

        void addRule(Rule rule) {
            rules.add(rule);
        }

        String render() {
            StringBuilder sb = new StringBuilder();
            for (int i = 0; i < rules.size(); i++) {
                if (i > 0) {
                    sb.append("\n");
                }
                sb.append(rules.get(i).render());
                sb.append("\n");
            }
            return sb.toString();
        }
    }

    static class Rule {
        private final String selector;
        private final List<Declaration> declarations = new ArrayList<>();

        Rule(String selector) {
            this.selector = selector;
        }

        void addDeclaration(Declaration declaration) {
            declarations.add(declaration);
        }

        String render() {
            StringBuilder sb = new StringBuilder();
            sb.append(selector).append(" {\n");
            for (Declaration decl : declarations) {
                sb.append("  ").append(decl.render()).append("\n");
            }
            sb.append("}");
            return sb.toString();
        }
    }

    static class Declaration {
        private final String property;
        private final Value value;

        Declaration(String property, Value value) {
            this.property = property;
            this.value = value;
        }

        String render() {
            return property + ": " + value.render() + ";";
        }
    }

    static class Value {
        private final List<String> items;
        private final Set<Integer> lineBreaks;

        Value(List<String> items) {
            this(items, new HashSet<>());
        }

        Value(List<String> items, Set<Integer> lineBreaks) {
            this.items = items;
            this.lineBreaks = lineBreaks;
        }

        String render() {
            StringBuilder sb = new StringBuilder();
            for (int i = 0; i < items.size(); i++) {
                sb.append(items.get(i));
                if (i < items.size() - 1) {
                    if (lineBreaks.contains(i)) {
                        sb.append(",\n    ");
                    } else {
                        sb.append(", ");
                    }
                }
            }
            return sb.toString();
        }
    }
}
