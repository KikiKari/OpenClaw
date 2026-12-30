// abstraction-provenance: {"artifact_sha256": "f6024e312ddb870a77320f3b971c3a8d85a96fa29825d4f3ad750faebb14f1e0", "source_sha256": "db924e0690ebb1828086a3647ae073c3959f9a0ddf48814dea75068fb2038ce8", "target_language": "java"}
// components.css — portiert nach java
// Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/components.css
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.List;

public final class ComponentsCssGenerator {
    private interface Node {
    }

    private static final class CommentNode implements Node {
        private final String text;

        private CommentNode(String text) {
            this.text = text;
        }
    }

    private static final class DeclarationNode implements Node {
        private final String property;
        private final String value;

        private DeclarationNode(String property, String value) {
            this.property = property;
            this.value = value;
        }
    }

    private static final class StyleRuleNode implements Node {
        private final String selector;
        private final List<Node> declarations;

        private StyleRuleNode(String selector, List<Node> declarations) {
            this.selector = selector;
            this.declarations = declarations;
        }
    }

    private static final class AtRuleNode implements Node {
        private final String prelude;
        private final List<Node> children;
        private final boolean hasBlock;

        private AtRuleNode(String prelude, List<Node> children, boolean hasBlock) {
            this.prelude = prelude;
            this.children = children;
            this.hasBlock = hasBlock;
        }
    }

    private static final class CssParser {
        private final String source;
        private int position;

        private CssParser(String source) {
            this.source = source;
        }

        private List<Node> parse() {
            return parseRules(false);
        }

        private List<Node> parseRules(boolean stopAtClosingBrace) {
            List<Node> nodes = new ArrayList<>();

            while (position < source.length()) {
                skipWhitespace();

                if (position >= source.length()) {
                    break;
                }

                if (source.charAt(position) == '}') {
                    if (stopAtClosingBrace) {
                        position++;
                    }
                    break;
                }

                if (startsComment()) {
                    nodes.add(readComment());
                    continue;
                }

                ScanResult result = scanUntil(';', '{', '}');
                String prelude = result.text.trim();

                if (result.delimiter == '{') {
                    position++;
                    if (prelude.startsWith("@")) {
                        nodes.add(new AtRuleNode(prelude, parseRules(true), true));
                    } else {
                        nodes.add(new StyleRuleNode(prelude, parseDeclarations()));
                    }
                } else if (result.delimiter == ';') {
                    position++;
                    if (!prelude.isEmpty()) {
                        nodes.add(new AtRuleNode(prelude, new ArrayList<>(), false));
                    }
                } else if (result.delimiter == '}') {
                    if (stopAtClosingBrace) {
                        position++;
                    }
                    if (!prelude.isEmpty()) {
                        nodes.add(new AtRuleNode(prelude, new ArrayList<>(), false));
                    }
                    break;
                } else if (!prelude.isEmpty()) {
                    nodes.add(new AtRuleNode(prelude, new ArrayList<>(), false));
                }
            }

            return nodes;
        }

        private List<Node> parseDeclarations() {
            List<Node> declarations = new ArrayList<>();

            while (position < source.length()) {
                skipWhitespace();

                if (position >= source.length()) {
                    break;
                }

                if (source.charAt(position) == '}') {
                    position++;
                    break;
                }

                if (startsComment()) {
                    declarations.add(readComment());
                    continue;
                }

                ScanResult result = scanUntil(';', '}');
                String text = result.text.trim();

                if (!text.isEmpty()) {
                    int colon = findDeclarationColon(text);
                    if (colon >= 0) {
                        String property = text.substring(0, colon).trim();
                        String value = text.substring(colon + 1).trim();
                        if (!property.isEmpty()) {
                            declarations.add(new DeclarationNode(property, value));
                        }
                    }
                }

                if (result.delimiter == ';') {
                    position++;
                } else if (result.delimiter == '}') {
                    position++;
                    break;
                } else {
                    break;
                }
            }

            return declarations;
        }

        private int findDeclarationColon(String text) {
            char quote = 0;
            int parentheses = 0;
            int brackets = 0;

            for (int i = 0; i < text.length(); i++) {
                char c = text.charAt(i);

                if (quote != 0) {
                    if (c == '\\') {
                        i++;
                    } else if (c == quote) {
                        quote = 0;
                    }
                    continue;
                }

                if (c == '"' || c == '\'') {
                    quote = c;
                } else if (c == '(') {
                    parentheses++;
                } else if (c == ')' && parentheses > 0) {
                    parentheses--;
                } else if (c == '[') {
                    brackets++;
                } else if (c == ']' && brackets > 0) {
                    brackets--;
                } else if (c == ':' && parentheses == 0 && brackets == 0) {
                    return i;
                }
            }

            return -1;
        }

        private ScanResult scanUntil(char... delimiters) {
            char quote = 0;
            int parentheses = 0;
            int brackets = 0;
            int start = position;

            while (position < source.length()) {
                char c = source.charAt(position);

                if (quote != 0) {
                    if (c == '\\') {
                        position = Math.min(position + 2, source.length());
                    } else {
                        if (c == quote) {
                            quote = 0;
                        }
                        position++;
                    }
                    continue;
                }

                if (c == '"' || c == '\'') {
                    quote = c;
                    position++;
                    continue;
                }

                if (c == '/' && position + 1 < source.length()
                        && source.charAt(position + 1) == '*') {
                    int end = source.indexOf("*/", position + 2);
                    position = end < 0 ? source.length() : end + 2;
                    continue;
                }

                if (c == '(') {
                    parentheses++;
                } else if (c == ')' && parentheses > 0) {
                    parentheses--;
                } else if (c == '[') {
                    brackets++;
                } else if (c == ']' && brackets > 0) {
                    brackets--;
                }

                if (parentheses == 0 && brackets == 0 && isDelimiter(c, delimiters)) {
                    String text = source.substring(start, position);
                    return new ScanResult(text, c);
                }

                position++;
            }

            return new ScanResult(source.substring(start, position), '\0');
        }

        private boolean isDelimiter(char value, char[] delimiters) {
            for (char delimiter : delimiters) {
                if (value == delimiter) {
                    return true;
                }
            }
            return false;
        }

        private boolean startsComment() {
            return position + 1 < source.length()
                    && source.charAt(position) == '/'
                    && source.charAt(position + 1) == '*';
        }

        private CommentNode readComment() {
            int end = source.indexOf("*/", position + 2);
            if (end < 0) {
                String comment = source.substring(position);
                position = source.length();
                return new CommentNode(comment);
            }

            String comment = source.substring(position, end + 2);
            position = end + 2;
            return new CommentNode(comment);
        }

        private void skipWhitespace() {
            while (position < source.length()
                    && Character.isWhitespace(source.charAt(position))) {
                position++;
            }
        }
    }

    private static final class ScanResult {
        private final String text;
        private final char delimiter;

        private ScanResult(String text, char delimiter) {
            this.text = text;
            this.delimiter = delimiter;
        }
    }

    private static void writeNodes(StringBuilder output, List<Node> nodes, int depth) {
        for (Node node : nodes) {
            if (node instanceof CommentNode) {
                appendIndent(output, depth);
                output.append(((CommentNode) node).text).append('\n');
            } else if (node instanceof DeclarationNode) {
                DeclarationNode declaration = (DeclarationNode) node;
                appendIndent(output, depth);
                output.append(declaration.property)
                        .append(": ")
                        .append(declaration.value)
                        .append(";\n");
            } else if (node instanceof StyleRuleNode) {
                StyleRuleNode rule = (StyleRuleNode) node;
                appendIndent(output, depth);
                output.append(rule.selector).append(" {\n");
                writeNodes(output, rule.declarations, depth + 1);
                appendIndent(output, depth);
                output.append("}\n");
            } else if (node instanceof AtRuleNode) {
                AtRuleNode rule = (AtRuleNode) node;
                appendIndent(output, depth);
                output.append(rule.prelude);

                if (rule.hasBlock) {
                    output.append(" {\n");
                    writeNodes(output, rule.children, depth + 1);
                    appendIndent(output, depth);
                    output.append("}\n");
                } else {
                    output.append(";\n");
                }
            }
        }
    }

    private static void appendIndent(StringBuilder output, int depth) {
        for (int i = 0; i < depth; i++) {
            output.append("  ");
        }
    }

    public static void main(String[] args) throws IOException {
        if (args.length != 1) {
            throw new IllegalArgumentException(
                    "Verwendung: java ComponentsCssGenerator <Ausgabedatei>");
        }

        Path input = Paths.get("components.css");
        Path output = Paths.get(args[0]);

        String source = Files.readString(input, StandardCharsets.UTF_8);
        List<Node> document = new CssParser(source).parse();

        StringBuilder generatedCss = new StringBuilder();
        writeNodes(generatedCss, document, 0);
        Files.writeString(output, generatedCss.toString(), StandardCharsets.UTF_8);
    }
}
