// abstraction-provenance: {"artifact_sha256": "2fc16c21240547f6e6d50fdfa3e10587d5f8bc17847ea0f4acb659174101af45", "source_sha256": "08fdd65a33a6ec90261b4ce48be82ca8338400da1b321dfc70a57bedabfa45aa", "target_language": "java"}
// App.css — portiert nach java
// Quelle: css, OpenClaw@main:src/App.css
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

public class AppCssGenerator {
    public static void main(String[] args) {
        if (args.length != 1) {
            System.err.println("Usage: java AppCssGenerator <output-file>");
            System.exit(1);
        }

        Path output = Paths.get(args[0]);
        String css = buildCss();

        try {
            Files.write(output, css.getBytes(StandardCharsets.UTF_8));
        } catch (IOException e) {
            System.err.println("Failed to write " + output + ": " + e.getMessage());
            System.exit(1);
        }
    }

    static String buildCss() {
        CssDocument doc = new CssDocument();

        doc.addRule(new Rule(selectors(":root"),
                decl("color-scheme", "dark"),
                decl("font-family", "Inter, ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, \"Segoe UI\", sans-serif"),
                decl("background", "#0b1020"),
                decl("color", "#eef2ff")
        ));

        doc.addRule(new Rule(selectors("*"),
                decl("box-sizing", "border-box")
        ));

        doc.addRule(new Rule(selectors("body"),
                decl("margin", "0"),
                decl("min-width", "320px"),
                decl("min-height", "100vh"),
                decl("background", "radial-gradient(circle at 20% 20%, rgba(56, 189, 248, 0.22), transparent 30rem),\n"
                        + "radial-gradient(circle at 80% 10%, rgba(168, 85, 247, 0.2), transparent 28rem),\n"
                        + "linear-gradient(135deg, #050816 0%, #111827 55%, #172033 100%)")
        ));

        doc.addRule(new Rule(selectors(".page-shell"),
                decl("min-height", "100vh"),
                decl("display", "grid"),
                decl("place-items", "center"),
                decl("padding", "2rem")
        ));

        doc.addRule(new Rule(selectors(".hero-card"),
                decl("width", "min(100%, 56rem)"),
                decl("padding", "clamp(2rem, 6vw, 4.5rem)"),
                decl("border", "1px solid rgba(148, 163, 184, 0.28)"),
                decl("border-radius", "2rem"),
                decl("background", "rgba(15, 23, 42, 0.72)"),
                decl("box-shadow", "0 2rem 6rem rgba(0, 0, 0, 0.35)"),
                decl("backdrop-filter", "blur(18px)")
        ));

        doc.addRule(new Rule(selectors(".eyebrow"),
                decl("margin", "0 0 1rem"),
                decl("color", "#67e8f9"),
                decl("font-size", "0.8rem"),
                decl("font-weight", "700"),
                decl("letter-spacing", "0.18em"),
                decl("text-transform", "uppercase")
        ));

        doc.addRule(new Rule(selectors("h1"),
                decl("margin", "0"),
                decl("max-width", "12ch"),
                decl("font-size", "clamp(2.75rem, 8vw, 6rem)"),
                decl("line-height", "0.95"),
                decl("letter-spacing", "-0.06em")
        ));

        doc.addRule(new Rule(selectors(".lead"),
                decl("margin", "1.5rem 0 0"),
                decl("max-width", "42rem"),
                decl("color", "#cbd5e1"),
                decl("font-size", "clamp(1.05rem, 2vw, 1.35rem)"),
                decl("line-height", "1.65")
        ));

        doc.addRule(new Rule(selectors(".link-grid"),
                decl("display", "grid"),
                decl("gap", "0.85rem"),
                decl("margin-top", "2rem")
        ));

        doc.addRule(new Rule(selectors(".link-grid a"),
                decl("display", "flex"),
                decl("align-items", "center"),
                decl("justify-content", "space-between"),
                decl("gap", "1rem"),
                decl("padding", "1rem 1.15rem"),
                decl("border", "1px solid rgba(148, 163, 184, 0.25)"),
                decl("border-radius", "1rem"),
                decl("color", "#f8fafc"),
                decl("text-decoration", "none"),
                decl("background", "rgba(255, 255, 255, 0.06)")
        ));

        doc.addRule(new Rule(selectors(".link-grid a:hover", ".link-grid a:focus-visible"),
                decl("border-color", "rgba(103, 232, 249, 0.75)"),
                decl("outline", "none"),
                decl("background", "rgba(103, 232, 249, 0.12)")
        ));

        return doc.render();
    }

    static List<String> selectors(String... selectors) {
        return Arrays.asList(selectors);
    }

    static Declaration decl(String property, String value) {
        return new Declaration(property, value);
    }

    static final class CssDocument {
        private final List<Rule> rules = new ArrayList<>();

        void addRule(Rule rule) {
            rules.add(rule);
        }

        String render() {
            StringBuilder sb = new StringBuilder();
            for (int i = 0; i < rules.size(); i++) {
                if (i > 0) {
                    sb.append('\n');
                }
                rules.get(i).render(sb);
            }
            return sb.toString();
        }
    }

    static final class Rule {
        private final List<String> selectors;
        private final List<Declaration> declarations;

        Rule(List<String> selectors, Declaration... declarations) {
            this.selectors = selectors;
            this.declarations = Arrays.asList(declarations);
        }

        void render(StringBuilder sb) {
            for (int i = 0; i < selectors.size(); i++) {
                if (i > 0) {
                    sb.append(",\n");
                }
                sb.append(selectors.get(i));
            }
            sb.append(" {\n");

            for (Declaration declaration : declarations) {
                declaration.render(sb);
            }

            sb.append("}\n");
        }
    }

    static final class Declaration {
        private final String property;
        private final String value;

        Declaration(String property, String value) {
            this.property = property;
            this.value = value;
        }

        void render(StringBuilder sb) {
            sb.append("  ").append(property).append(':');

            if (value.indexOf('\n') >= 0) {
                sb.append('\n');
                String[] lines = value.split("\n", -1);
                for (int i = 0; i < lines.length; i++) {
                    sb.append("    ").append(lines[i]);
                    if (i < lines.length - 1) {
                        sb.append('\n');
                    }
                }
                sb.append(";\n");
            } else {
                sb.append(' ').append(value).append(";\n");
            }
        }
    }
}
