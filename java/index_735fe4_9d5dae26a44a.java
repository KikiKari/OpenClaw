// abstraction-provenance: {"artifact_sha256": "4505983c71f6705baddcb342fffaa1f46d9e98c5ce826e7e51edee8ccc949a73", "source_sha256": "735fe4b2c74b10f265f715cd4e85d574f46a7132d2e592703b5e712888470105", "target_language": "java"}
// index.html — portiert nach java
// Quelle: html, OpenClaw@main:index.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

public class IndexHtmlGenerator {

    public static void main(String[] args) throws IOException {
        if (args.length != 1) {
            System.err.println("Usage: java IndexHtmlGenerator <output-file>");
            System.exit(1);
        }

        String html = buildDocument();
        Files.writeString(Path.of(args[0]), html, StandardCharsets.UTF_8);
    }

    private static String buildDocument() {
        Element html = Element.of("html").attr("lang", "de");

        Element head = Element.of("head");
        head.add(Element.of("meta").attr("charset", "utf-8").asVoid());
        head.add(Element.of("link").attr("rel", "icon").attr("href", "/favicon.ico").asVoid());
        head.add(Element.of("meta")
                .attr("name", "viewport")
                .attr("content", "width=device-width, initial-scale=1")
                .asVoid());
        head.add(Element.of("meta")
                .attr("name", "theme-color")
                .attr("content", "#0b1020")
                .asVoid());
        head.add(Element.of("meta")
                .attr("name", "description")
                .attr("content", "OpenClaw Startseite für Repository, Dokumentation und Frontend-Branch.")
                .asVoid());
        head.add(Element.of("link")
                .attr("rel", "apple-touch-icon")
                .attr("href", "/logo192.png")
                .asVoid());
        head.add(Comment.of(
                "manifest.json provides metadata used when your web app is installed on a\n" +
                "user's mobile device or desktop. See https://developers.google.com/web/fundamentals/web-app-manifest/"));
        head.add(Element.of("link").attr("rel", "manifest").attr("href", "/manifest.json").asVoid());
        head.add(Element.of("title").text("OpenClaw"));
        html.add(head);

        Element body = Element.of("body");
        body.add(Element.of("noscript").text("You need to enable JavaScript to run this app."));
        body.add(Element.of("div").attr("id", "root"));
        body.add(Comment.of(
                "This HTML file is a template.\n" +
                "If you open it directly in the browser, you will see an empty page.\n" +
                "\n" +
                "You can add webfonts, meta tags, or analytics to this file.\n" +
                "The build step will place the bundled scripts into the <body> tag.\n" +
                "\n" +
                "To begin the development, run `npm start` or `yarn start`.\n" +
                "To create a production bundle, use `npm run build` or `yarn build`."));
        html.add(body);

        html.add(Element.of("script")
                .attr("type", "module")
                .attr("src", "/src/index.jsx"));

        StringBuilder sb = new StringBuilder();
        sb.append("<!DOCTYPE html>\n");
        html.render(sb, 0);
        return sb.toString();
    }

    private static String escapeText(String value) {
        return value
                .replace("&", "&amp;")
                .replace("<", "&lt;")
                .replace(">", "&gt;");
    }

    private static String escapeAttr(String value) {
        return escapeText(value).replace("\"", "&quot;");
    }

    private static final class Element {
        private final String tag;
        private final Map<String, String> attributes = new LinkedHashMap<>();
        private final List<Object> children = new ArrayList<>();
        private boolean voidElement;

        private Element(String tag) {
            this.tag = tag;
        }

        static Element of(String tag) {
            return new Element(tag);
        }

        Element attr(String name, String value) {
            attributes.put(name, value);
            return this;
        }

        Element asVoid() {
            this.voidElement = true;
            return this;
        }

        Element text(String value) {
            children.add(new Text(value));
            return this;
        }

        Element add(Object child) {
            children.add(child);
            return this;
        }

        void render(StringBuilder sb, int indent) {
            String pad = "  ".repeat(indent);
            sb.append(pad).append('<').append(tag);

            for (Map.Entry<String, String> entry : attributes.entrySet()) {
                sb.append(' ')
                        .append(entry.getKey())
                        .append("=\"")
                        .append(escapeAttr(entry.getValue()))
                        .append('"');
            }

            if (voidElement) {
                sb.append(" />\n");
                return;
            }

            if (children.isEmpty()) {
                sb.append("></").append(tag).append(">\n");
                return;
            }

            if (children.size() == 1 && children.get(0) instanceof Text) {
                sb.append('>')
                        .append(escapeText(((Text) children.get(0)).value))
                        .append("</")
                        .append(tag)
                        .append(">\n");
                return;
            }

            sb.append(">\n");
            for (Object child : children) {
                if (child instanceof Element) {
                    ((Element) child).render(sb, indent + 1);
                } else if (child instanceof Comment) {
                    ((Comment) child).render(sb, indent + 1);
                } else if (child instanceof Text) {
                    sb.append("  ".repeat(indent + 1))
                            .append(escapeText(((Text) child).value))
                            .append('\n');
                }
            }
            sb.append(pad).append("</").append(tag).append(">\n");
        }
    }

    private static final class Comment {
        private final String text;

        private Comment(String text) {
            this.text = text;
        }

        static Comment of(String text) {
            return new Comment(text);
        }

        void render(StringBuilder sb, int indent) {
            String pad = "  ".repeat(indent);

            if (!text.contains("\n")) {
                sb.append(pad).append("<!-- ").append(text).append(" -->\n");
                return;
            }

            sb.append(pad).append("<!--\n");
            String[] lines = text.split("\n", -1);
            for (String line : lines) {
                if (line.isEmpty()) {
                    sb.append('\n');
                } else {
                    sb.append(pad).append("  ").append(line).append('\n');
                }
            }
            sb.append(pad).append("-->\n");
        }
    }

    private static final class Text {
        private final String value;

        private Text(String value) {
            this.value = value;
        }
    }
}
