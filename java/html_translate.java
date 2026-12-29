// abstraction-provenance: {"artifact_sha256": "287881c3e4eb07a057c2c7a9835253adbed27666e978c938fdbb6a77f55e42b4", "source_sha256": "04efde297083102c20b5caf33f76d4e5638a8f6b50c3d7c5e9b15e889a91b227", "target_language": "java"}
// html_translate.go — portiert nach java
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/html_translate.go
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.io.StringReader;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.Executor;
import java.util.concurrent.Executors;
import java.util.function.Function;

public class HtmlTranslate {

    static class HtmlReplacement {
        int start;
        int stop;
        String value;

        HtmlReplacement(int start, int stop, String value) {
            this.start = start;
            this.stop = stop;
            this.value = value;
        }
    }

    interface DocsTranslator {
        String translate(String text, String srcLang, String tgtLang);
    }

    static class Context {
        // Placeholder for context; in real use, this might carry cancellation signals, timeouts, etc.
    }

    public static String translateHTMLBlocks(Context ctx, DocsTranslator translator, String body, String srcLang, String tgtLang) {
        byte[] source = body.getBytes(StandardCharsets.UTF_8);
        MarkdownParser.Document doc = MarkdownParser.parse(source);

        List<HtmlReplacement> replacements = new ArrayList<>();

        MarkdownParser.walk(doc, (node, entering) -> {
            if (!entering) {
                return MarkdownParser.WalkStatus.CONTINUE;
            }
            if (node instanceof MarkdownParser.HTMLBlock) {
                MarkdownParser.HTMLBlock block = (MarkdownParser.HTMLBlock) node;
                int[] span = htmlBlockSpan(block, source);
                if (span == null) {
                    return MarkdownParser.WalkStatus.SKIP_CHILDREN;
                }
                int start = span[0];
                int stop = span[1];
                String htmlText = new String(source, start, stop - start, StandardCharsets.UTF_8);
                String translated;
                try {
                    translated = translateHTMLBlock(ctx, translator, htmlText, srcLang, tgtLang);
                } catch (Exception e) {
                    throw new RuntimeException(e);
                }
                replacements.add(new HtmlReplacement(start, stop, translated));
                return MarkdownParser.WalkStatus.SKIP_CHILDREN;
            }
            return MarkdownParser.WalkStatus.CONTINUE;
        });

        if (replacements.isEmpty()) {
            return body;
        }

        return applyHTMLReplacements(body, replacements);
    }

    private static int[] htmlBlockSpan(MarkdownParser.HTMLBlock block, byte[] source) {
        List<MarkdownParser.Line> lines = block.getLines();
        if (lines.isEmpty()) {
            return null;
        }
        int start = lines.get(0).start;
        int lastLineIdx = lines.size() - 1;
        int stop = lines.get(lastLineIdx).stop;
        if (start >= stop) {
            return null;
        }
        return new int[]{start, stop};
    }

    private static String applyHTMLReplacements(String body, List<HtmlReplacement> replacements) {
        if (replacements.isEmpty()) {
            return body;
        }
        replacements.sort(Comparator.comparingInt(r -> r.start));
        StringBuilder out = new StringBuilder();
        int last = 0;
        for (HtmlReplacement rep : replacements) {
            if (rep.start < last) {
                continue;
            }
            out.append(body, last, rep.start);
            out.append(rep.value);
            last = rep.stop;
        }
        out.append(body, last, body.length());
        return out.toString();
    }

    private static String translateHTMLBlock(Context ctx, DocsTranslator translator, String htmlText, String srcLang, String tgtLang) {
        HtmlTokenizer tokenizer = new HtmlTokenizer(new StringReader(htmlText));
        StringBuilder out = new StringBuilder();
        int skipDepth = 0;

        try {
            while (true) {
                HtmlTokenizer.TokenType tt = tokenizer.next();
                if (tt == HtmlTokenizer.TokenType.ERROR) {
                    IOException err = tokenizer.getErr();
                    if (err != null && !(err instanceof java.io.EOFException)) {
                        throw new RuntimeException(err);
                    }
                    break;
                }

                String raw = tokenizer.getRaw();
                HtmlTokenizer.Token tok = tokenizer.getToken();

                switch (tt) {
                    case START_TAG:
                        out.append(raw);
                        if (isSkipTag(tok.data.toLowerCase())) {
                            skipDepth++;
                        }
                        break;
                    case END_TAG:
                        out.append(raw);
                        if (isSkipTag(tok.data.toLowerCase()) && skipDepth > 0) {
                            skipDepth--;
                        }
                        break;
                    case SELF_CLOSING_TAG:
                        out.append(raw);
                        break;
                    case TEXT:
                        if (shouldTranslateHTMLText(skipDepth, raw)) {
                            String translated = translator.translate(raw, srcLang, tgtLang);
                            out.append(translated);
                        } else {
                            out.append(raw);
                        }
                        break;
                    default:
                        out.append(raw);
                        break;
                }
            }
        } catch (IOException e) {
            throw new RuntimeException(e);
        }

        return out.toString();
    }

    private static boolean shouldTranslateHTMLText(int skipDepth, String text) {
        if (text.trim().isEmpty()) {
            return false;
        }
        return skipDepth == 0;
    }

    private static boolean isSkipTag(String tag) {
        switch (tag) {
            case "code":
            case "pre":
            case "script":
            case "style":
                return true;
            default:
                return false;
        }
    }

    // --- Markdown Parser (Minimal implementation for HTMLBlock support) ---

    static class MarkdownParser {
        static class Document {
            List<Node> children = new ArrayList<>();
        }

        static class Node {
        }

        static class HTMLBlock extends Node {
            List<Line> lines = new ArrayList<>();
        }

        static class Line {
            int start;
            int stop;
        }

        enum WalkStatus {
            CONTINUE, SKIP_CHILDREN, STOP
        }

        interface Walker {
            WalkStatus visit(Node node, boolean entering);
        }

        static void walk(Node node, Walker walker) {
            walkInternal(node, walker, true);
        }

        private static void walkInternal(Node node, Walker walker, boolean entering) {
            WalkStatus status = walker.visit(node, entering);
            if (status == WalkStatus.STOP) {
                return;
            }
            if (status == WalkStatus.SKIP_CHILDREN || !entering) {
                return;
            }
            if (node instanceof Document) {
                for (Node child : ((Document) node).children) {
                    walkInternal(child, walker, true);
                }
            } else if (node instanceof HTMLBlock) {
                // HTMLBlock has no children in goldmark AST
            }
        }

        static Document parse(byte[] source) {
            // Minimal parser: finds HTML blocks by detecting lines starting with '<' and ending with '>'
            // This is a simplified version for the purpose of porting.
            Document doc = new Document();
            String text = new String(source, StandardCharsets.UTF_8);
            String[] lines = text.split("\n", -1);
            int pos = 0;
            for (String line : lines) {
                String trimmed = line.trim();
                if (trimmed.startsWith("<") && trimmed.endsWith(">")) {
                    HTMLBlock block = new HTMLBlock();
                    int start = pos;
                    int stop = pos + line.length();
                    Line lineObj = new Line();
                    lineObj.start = start;
                    lineObj.stop = stop;
                    block.lines.add(lineObj);
                    doc.children.add(block);
                }
                pos += line.length() + 1; // +1 for newline
            }
            return doc;
        }
    }

    // --- HTML Tokenizer (Simplified version of golang.org/x/net/html) ---

    static class HtmlTokenizer {
        enum TokenType {
            START_TAG, END_TAG, SELF_CLOSING_TAG, TEXT, COMMENT, DOCTYPE, ERROR
        }

        static class Token {
            String data;
            boolean selfClosing;
        }

        private final java.io.Reader reader;
        private int pos = 0;
        private StringBuilder buffer = new StringBuilder();
        private TokenType currentType = null;
        private Token currentToken = new Token();
        private IOException error = null;

        HtmlTokenizer(java.io.Reader reader) {
            this.reader = reader;
        }

        TokenType next() throws IOException {
            int c = reader.read();
            if (c == -1) {
                currentType = TokenType.ERROR;
                error = new java.io.EOFException();
                return currentType;
            }

            buffer.setLength(0);
            buffer.append((char) c);

            if (c == '<') {
                // Read tag
                StringBuilder tagBuilder = new StringBuilder();
                tagBuilder.append('<');
                while (true) {
                    c = reader.read();
                    if (c == -1) {
                        currentType = TokenType.ERROR;
                        error = new java.io.EOFException();
                        return currentType;
                    }
                    tagBuilder.append((char) c);
                    if (c == '>') {
                        break;
                    }
                    if (c == '\n' || c == '\r' || c == '\t' || c == ' ') {
                        // Check for self-closing tag like <br/>
                        // For simplicity, we'll just read until '>'
                    }
                }
                String tagText = tagBuilder.toString();
                currentType = parseTag(tagText);
                currentToken.data = extractTagName(tagText);
                currentToken.selfClosing = tagText.endsWith("/>");
                return currentType;
            } else if (c == '&') {
                // Skip entities for simplicity; just read until ';'
                while (c != ';' && c != -1) {
                    c = reader.read();
                    if (c != -1) {
                        buffer.append((char) c);
                    }
                }
                currentType = TokenType.TEXT;
                currentToken.data = buffer.toString();
                return currentType;
            } else {
                // Text token
                while (c != '<' && c != '&' && c != -1) {
                    buffer.append((char) c);
                    c = reader.read();
                }
                if (c != -1) {
                    buffer.setLength(buffer.length() - 1); // Remove last char (the '<' or '&')
                    reader.unread((char) c);
                }
                currentType = TokenType.TEXT;
                currentToken.data = buffer.toString();
                return currentType;
            }
        }

        private TokenType parseTag(String tagText) {
            if (tagText.startsWith("</")) {
                return TokenType.END_TAG;
            } else if (tagText.endsWith("/>")) {
                return TokenType.SELF_CLOSING_TAG;
            } else {
                return TokenType.START_TAG;
            }
        }

        private String extractTagName(String tagText) {
            String inner = tagText.substring(1, tagText.length() - 1).trim();
            if (inner.startsWith("/")) {
                inner = inner.substring(1).trim();
            }
            int spaceIdx = inner.indexOf(' ');
            if (spaceIdx != -1) {
                inner = inner.substring(0, spaceIdx);
            }
            return inner;
        }

        String getRaw() {
            return buffer.toString();
        }

        Token getToken() {
            return currentToken;
        }

        IOException getErr() {
            return error;
        }
    }

    // Add unread support to Reader
    static class UnreadableReader extends java.io.Reader {
        private final java.io.Reader reader;
        private int unreadChar = -1;

        UnreadableReader(java.io.Reader reader) {
            this.reader = reader;
        }

        @Override
        public int read() throws IOException {
            if (unreadChar != -1) {
                int c = unreadChar;
                unreadChar = -1;
                return c;
            }
            return reader.read();
        }

        public void unread(char c) {
            unreadChar = c;
        }

        @Override
        public void close() throws IOException {
            reader.close();
        }
    }

    // Override HtmlTokenizer to use UnreadableReader
    static class HtmlTokenizerWithUnread {
        enum TokenType {
            START_TAG, END_TAG, SELF_CLOSING_TAG, TEXT, COMMENT, DOCTYPE, ERROR
        }

        static class Token {
            String data;
            boolean selfClosing;
        }

        private final UnreadableReader reader;
        private int pos = 0;
        private StringBuilder buffer = new StringBuilder();
        private TokenType currentType = null;
        private Token currentToken = new Token();
        private IOException error = null;

        HtmlTokenizerWithUnread(String text) {
            this.reader = new UnreadableReader(new java.io.StringReader(text));
        }

        TokenType next() throws IOException {
            int c = reader.read();
            if (c == -1) {
                currentType = TokenType.ERROR;
                error = new java.io.EOFException();
                return currentType;
            }

            buffer.setLength(0);
            buffer.append((char) c);

            if (c == '<') {
                StringBuilder tagBuilder = new StringBuilder();
                tagBuilder.append('<');
                while (true) {
                    c = reader.read();
                    if (c == -1) {
                        currentType = TokenType.ERROR;
                        error = new java.io.EOFException();
                        return currentType;
                    }
                    tagBuilder.append((char) c);
                    if (c == '>') {
                        break;
                    }
                }
                String tagText = tagBuilder.toString();
                currentType = parseTag(tagText);
                currentToken.data = extractTagName(tagText);
                currentToken.selfClosing = tagText.endsWith("/>");
                return currentType;
            } else if (c == '&') {
                while (c != ';' && c != -1) {
                    c = reader.read();
                    if (c != -1) {
                        buffer.append((char) c);
                    }
                }
                currentType = TokenType.TEXT;
                currentToken.data = buffer.toString();
                return currentType;
            } else {
                while (c != '<' && c != '&' && c != -1) {
                    buffer.append((char) c);
                    c = reader.read();
                }
                if (c != -1) {
                    buffer.setLength(buffer.length() - 1);
                    reader.unread((char) c);
                }
                currentType = TokenType.TEXT;
                currentToken.data = buffer.toString();
                return currentType;
            }
        }

        private TokenType parseTag(String tagText) {
            if (tagText.startsWith("</")) {
                return TokenType.END_TAG;
            } else if (tagText.endsWith("/>")) {
                return TokenType.SELF_CLOSING_TAG;
            } else {
                return TokenType.START_TAG;
            }
        }

        private String extractTagName(String tagText) {
            String inner = tagText.substring(1, tagText.length() - 1).trim();
            if (inner.startsWith("/")) {
                inner = inner.substring(1).trim();
            }
            int spaceIdx = inner.indexOf(' ');
            if (spaceIdx != -1) {
                inner = inner.substring(0, spaceIdx);
            }
            return inner;
        }

        String getRaw() {
            return buffer.toString();
        }

        Token getToken() {
            return currentToken;
        }

        IOException getErr() {
            return error;
        }
    }

    // Re-define HtmlTokenizer using the improved version
    static class HtmlTokenizer {
        enum TokenType {
            START_TAG, END_TAG, SELF_CLOSING_TAG, TEXT, COMMENT, DOCTYPE, ERROR
        }

        static class Token {
            String data;
            boolean selfClosing;
        }

        private final HtmlTokenizerWithUnread tokenizer;

        HtmlTokenizer(java.io.Reader reader) {
            this.tokenizer = new HtmlTokenizerWithUnread(((java.io.StringReader) reader).toString());
        }

        TokenType next() throws IOException {
            return tokenizer.next();
        }

        String getRaw() {
            return tokenizer.getRaw();
        }

        Token getToken() {
            return tokenizer.getToken();
        }

        IOException getErr() {
            return tokenizer.getErr();
        }
    }
}
