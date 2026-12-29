// abstraction-provenance: {"artifact_sha256": "6b04277dbb583b782c690be63a95b00c57c53fbe6e02f76649bb7b0c72815062", "source_sha256": "5712dd46fb92b3dc310552cb9baf6971767b66e882a9cb77625ed4ead9a18a79", "target_language": "java"}
// layout.mobile.css — portiert nach java
// Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/layout.mobile.css
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

public class LayoutMobileCss {
    private interface Node {
        void write(StringBuilder out, int indent);
    }

    private static final class Comment implements Node {
        private final String text;

        Comment(String text) {
            this.text = text;
        }

        @Override
        public void write(StringBuilder out, int indent) {
            spaces(out, indent);
            out.append("/* ").append(text).append(" */\n");
        }
    }

    private static final class Rule implements Node {
        private final String selector;
        private final Map<String, String> declarations = new LinkedHashMap<>();

        Rule(String selector, String... pairs) {
            this.selector = selector;
            for (int i = 0; i < pairs.length; i += 2) {
                declarations.put(pairs[i], pairs[i + 1]);
            }
        }

        @Override
        public void write(StringBuilder out, int indent) {
            spaces(out, indent);
            out.append(selector).append(" {\n");
            for (Map.Entry<String, String> declaration : declarations.entrySet()) {
                spaces(out, indent + 2);
                out.append(declaration.getKey()).append(": ")
                        .append(declaration.getValue()).append(";\n");
            }
            spaces(out, indent);
            out.append("}\n");
        }
    }

    private static final class Media implements Node {
        private final String query;
        private final List<Node> children = new ArrayList<>();

        Media(String query) {
            this.query = query;
        }

        @Override
        public void write(StringBuilder out, int indent) {
            spaces(out, indent);
            out.append("@media ").append(query).append(" {\n");
            for (Node child : children) {
                child.write(out, indent + 2);
            }
            spaces(out, indent);
            out.append("}\n");
        }
    }

    private static void spaces(StringBuilder out, int count) {
        out.append(" ".repeat(count));
    }

    private static void comment(List<Node> parent, String text) {
        parent.add(new Comment(text));
    }

    private static Media media(List<Node> parent, String query) {
        Media media = new Media(query);
        parent.add(media);
        return media;
    }

    private static void rule(List<Node> parent, String selector, String... declarations) {
        parent.add(new Rule(selector, declarations));
    }

    private static String selectors(String... values) {
        return String.join(",\n", values);
    }

    private static List<Node> createStylesheet() {
        List<Node> css = new ArrayList<>();

        comment(css, "===========================================\n   Mobile Layout\n   ===========================================");
        Media tablet = media(css, "(max-width: 1100px)");

        comment(tablet, "Tablet and smaller: switch the left nav to a slide-over drawer.");
        rule(tablet, selectors(".shell", ".shell--nav-collapsed"),
                "grid-template-columns", "minmax(0, 1fr)",
                "grid-template-rows", "var(--shell-topbar-height) minmax(0, 1fr)",
                "grid-template-areas", "\"topbar\"\n      \"content\"");
        rule(tablet, ".shell--chat-focus",
                "grid-template-rows", "var(--shell-topbar-height) minmax(0, 1fr)");
        rule(tablet, selectors(".shell-nav", ".shell--nav-collapsed .shell-nav"),
                "position", "fixed",
                "top", "0",
                "bottom", "0",
                "left", "0",
                "z-index", "70",
                "width", "min(86vw, 320px)",
                "min-width", "0",
                "border-right", "none",
                "box-shadow", "0 30px 80px color-mix(in srgb, black 40%, transparent)",
                "transform", "translateX(-100%)",
                "opacity", "0",
                "pointer-events", "none",
                "transition", "transform var(--shell-focus-duration) var(--shell-focus-ease),\n      opacity var(--shell-focus-duration) var(--shell-focus-ease)");
        rule(tablet, ".shell--nav-collapsed:not(.shell--nav-drawer-open) .shell-nav",
                "width", "var(--shell-nav-rail-width)",
                "transform", "translateX(0)",
                "opacity", "1",
                "pointer-events", "auto",
                "box-shadow", "none");
        rule(tablet, selectors(".shell--nav-drawer-open .shell-nav",
                        ".shell--nav-collapsed.shell--nav-drawer-open .shell-nav"),
                "transform", "translateX(0)",
                "opacity", "1",
                "pointer-events", "auto");
        rule(tablet, ".shell-nav-backdrop",
                "display", "block",
                "position", "fixed",
                "inset", "0",
                "z-index", "65",
                "border", "0",
                "background", "color-mix(in srgb, black 52%, transparent)",
                "opacity", "0",
                "pointer-events", "none",
                "transition", "opacity var(--shell-focus-duration) var(--shell-focus-ease)");
        rule(tablet, ".shell--nav-drawer-open .shell-nav-backdrop",
                "opacity", "1",
                "pointer-events", "auto");

        comment(tablet, "Show the hamburger toggle at the same breakpoint where the drawer takes over.");
        rule(tablet, ".topbar-nav-toggle",
                "display", "inline-flex",
                "align-items", "center",
                "justify-content", "center",
                "width", "38px",
                "height", "38px",
                "padding", "0",
                "border", "1px solid color-mix(in srgb, var(--border) 84%, transparent)",
                "border-radius", "var(--radius-full)",
                "background", "color-mix(in srgb, var(--bg-elevated) 80%, transparent)",
                "color", "var(--muted)",
                "box-shadow", "inset 0 1px 0 color-mix(in srgb, white 8%, transparent)");
        rule(tablet, selectors(".sidebar", ".sidebar--collapsed"),
                "width", "100%",
                "min-width", "0",
                "flex", "1 1 auto",
                "flex-direction", "column",
                "align-items", "stretch",
                "border-right", "none");
        rule(tablet, selectors(".sidebar-shell", ".sidebar--collapsed .sidebar-shell"),
                "padding", "18px 16px 14px",
                "border-radius", "0");
        rule(tablet, selectors(
                        ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar-shell",
                        ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .sidebar-shell"),
                "padding", "12px 8px 10px");
        rule(tablet, ".sidebar-shell__header",
                "min-height", "0",
                "padding", "0 4px 16px");
        rule(tablet, ".sidebar-shell__header .nav-collapse-toggle",
                "display", "none");
        rule(tablet, ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar-shell__header",
                "justify-content", "center",
                "align-items", "center",
                "gap", "0",
                "padding", "0 2px 16px");
        rule(tablet, selectors(".sidebar-nav", ".sidebar--collapsed .sidebar-nav"),
                "flex", "1 1 auto",
                "display", "block",
                "padding", "0",
                "overflow-x", "hidden",
                "overflow-y", "auto",
                "scrollbar-width", "none");
        rule(tablet, selectors(".sidebar-nav::-webkit-scrollbar",
                        ".sidebar--collapsed .sidebar-nav::-webkit-scrollbar"),
                "display", "none");
        rule(tablet, selectors(".nav-section", ".sidebar--collapsed .nav-section"),
                "display", "grid",
                "margin-bottom", "16px");
        rule(tablet, selectors(".sidebar-nav .nav-section__label",
                        ".sidebar--collapsed .nav-section__label"),
                "display", "flex");
        rule(tablet, selectors(".nav-item", ".sidebar--collapsed .nav-item"),
                "margin", "0",
                "min-height", "40px",
                "padding", "0 12px",
                "font-size", "13px",
                "border-radius", "var(--radius-md)",
                "white-space", "nowrap",
                "flex", "0 0 auto",
                "width", "auto");
        rule(tablet, ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item",
                "justify-content", "center",
                "width", "44px",
                "min-height", "44px",
                "padding", "0",
                "margin", "0 auto",
                "border-radius", "var(--radius-lg)");
        rule(tablet, selectors(".sidebar--collapsed .nav-item--active::before",
                        ".sidebar--collapsed .nav-item.active::before"),
                "content", "none");
        rule(tablet, selectors(".sidebar--collapsed .nav-item__text",
                        ".sidebar--collapsed .nav-item__external-icon"),
                "display", "inline-flex");
        rule(tablet, selectors(
                        ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item__text",
                        ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item__external-icon"),
                "display", "none");
        rule(tablet, selectors(
                        ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item--active::before",
                        ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item.active::before"),
                "content", "\"\"",
                "position", "absolute",
                "left", "8px",
                "top", "10px",
                "bottom", "10px",
                "width", "3px",
                "border-radius", "var(--radius-full)",
                "background", "color-mix(in srgb, var(--accent) 86%, transparent)",
                "box-shadow", "0 0 14px color-mix(in srgb, var(--accent) 34%, transparent)");
        rule(tablet, ".sidebar--collapsed .sidebar-shell__footer",
                "padding", "12px 8px 0");
        rule(tablet, ".sidebar--collapsed .sidebar-version",
                "width", "auto",
                "min-height", "40px",
                "padding", "0 12px");
        rule(tablet, ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .sidebar-shell__footer",
                "padding", "8px 0 2px");
        rule(tablet, ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .sidebar-version",
                "width", "44px",
                "min-height", "44px",
                "padding", "0",
                "justify-content", "center");
        rule(tablet, ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar-mode-switch",
                "display", "none");

        Media mobile = media(css, "(max-width: 768px)");
        comment(mobile, "Mobile-specific styles");
        rule(mobile, ".shell",
                "--shell-pad", "8px",
                "--shell-gap", "8px");
        comment(mobile, "Topbar");
        rule(mobile, ".topbar",
                "padding", "10px 12px",
                "min-height", "auto");
        rule(mobile, ".topnav-shell",
                "flex-wrap", "wrap",
                "gap", "10px");
        rule(mobile, ".topnav-shell__actions",
                "min-width", "0",
                "flex", "1 1 auto",
                "justify-content", "space-between",
                "gap", "10px",
                "align-items", "stretch");
        rule(mobile, ".topnav-shell__content",
                "display", "none",
                "width", "100%");
        rule(mobile, ".topbar-nav-toggle",
                "display", "inline-flex",
                "align-items", "center",
                "justify-content", "center",
                "flex-shrink", "0",
                "width", "38px",
                "height", "38px",
                "padding", "0",
                "border", "1px solid color-mix(in srgb, var(--border) 84%, transparent)",
                "border-radius", "var(--radius-full)",
                "background", "color-mix(in srgb, var(--bg-elevated) 80%, transparent)",
                "color", "var(--muted)",
                "box-shadow", "inset 0 1px 0 color-mix(in srgb, white 8%, transparent)");
        rule(mobile, ".topbar-status",
                "gap", "6px",
                "width", "auto",
                "flex-wrap", "nowrap");
        rule(mobile, ".topbar-search",
                "min-width", "0",
                "flex", "1");
        rule(mobile, ".topbar-theme-mode",
                "display", "none");
        rule(mobile, ".sidebar-mode-switch",
                "display", "block");
        rule(mobile, ".sidebar-mode-switch .topbar-theme-mode",
                "display", "inline-flex",
                "width", "100%",
                "justify-content", "center");
        rule(mobile, ".topbar-status .pill",
                "padding", "4px 8px",
                "font-size", "11px",
                "gap", "4px");
        rule(mobile, ".topbar-status .pill .mono",
                "display", "none");
        rule(mobile, ".topbar-status .pill span:nth-child(2)",
                "display", "none");
        rule(mobile, selectors(".shell-nav", ".shell--nav-collapsed .shell-nav"),
                "width", "min(92vw, 320px)");
        rule(mobile, ".shell--nav-collapsed:not(.shell--nav-drawer-open) .shell-nav",
                "width", "78px");
        rule(mobile, selectors(".sidebar-shell", ".sidebar--collapsed .sidebar-shell"),
                "padding", "16px 14px 12px");
        rule(mobile, selectors(".nav-item", ".sidebar--collapsed .nav-item"),
                "font-size", "12px");

        comment(mobile, "Content");
        rule(mobile, ".content-header",
                "display", "none");
        comment(mobile, "Hide the entire content-header on mobile chat — controls are in mobile gear menu");
        rule(mobile, ".content--chat .content-header",
                "display", "none");
        rule(mobile, ".content--chat",
                "gap", "2px");
        comment(mobile, "Show the mobile gear toggle (lives in topbar now)");
        rule(mobile, ".chat-mobile-controls-wrapper",
                "display", "flex",
                "position", "relative");
        rule(mobile, ".chat-mobile-controls-wrapper .chat-controls-mobile-toggle",
                "display", "flex");
        comment(mobile, "The dropdown panel — anchored below the gear in topbar");
        rule(mobile, ".chat-mobile-controls-wrapper .chat-controls-dropdown",
                "display", "none",
                "position", "absolute",
                "top", "100%",
                "right", "0",
                "z-index", "100",
                "background", "var(--card, #161b22)",
                "border", "1px solid var(--border, #30363d)",
                "border-radius", "var(--radius-md)",
                "padding", "8px",
                "box-shadow", "0 8px 24px rgba(0, 0, 0, 0.4)",
                "flex-direction", "column",
                "gap", "4px",
                "min-width", "220px");
        rule(mobile, ".chat-mobile-controls-wrapper .chat-controls-dropdown.open",
                "display", "flex");
        rule(mobile, ".chat-mobile-controls-wrapper .chat-controls-dropdown .chat-controls",
                "display", "flex",
                "flex-direction", "column",
                "gap", "4px",
                "width", "100%");
        rule(mobile, ".chat-mobile-controls-wrapper .chat-controls-dropdown .chat-controls__session",
                "min-width", "unset",
                "max-width", "unset",
                "width", "100%");
        rule(mobile, ".chat-mobile-controls-wrapper .chat-controls-dropdown .chat-controls__session select",
                "width", "100%",
                "font-size", "14px",
                "padding", "10px 12px");
        rule(mobile, ".chat-mobile-controls-wrapper .chat-controls-dropdown .chat-controls__thinking",
                "display", "flex",
                "flex-direction", "row",
                "gap", "6px",
                "padding", "4px 0",
                "justify-content", "center");
        rule(mobile, ".chat-mobile-controls-wrapper .chat-controls-dropdown .btn--icon",
                "min-width", "44px",
                "height", "44px");
        rule(mobile, ".content",
                "padding", "4px 4px 16px",
                "gap", "12px");

        comment(mobile, "Cards");
        rule(mobile, ".card",
                "padding", "12px",
                "border-radius", "var(--radius-md)");
        rule(mobile, ".card-title",
                "font-size", "13px");

        comment(mobile, "Stats");
        rule(mobile, ".stat-grid",
                "gap", "8px",
                "grid-template-columns", "repeat(2, 1fr)");
        rule(mobile, ".stat",
                "padding", "10px",
                "border-radius", "var(--radius-md)");
        rule(mobile, ".stat-label",
                "font-size", "11px");
        rule(mobile, ".stat-value",
                "font-size", "18px");

        comment(mobile, "Notes");
        rule(mobile, ".note-grid",
                "grid-template-columns", "1fr",
                "gap", "8px");

        comment(mobile, "Forms");
        rule(mobile, ".form-grid",
                "grid-template-columns", "1fr",
                "gap", "10px");
        rule(mobile, selectors(".field input", ".field textarea", ".field select"),
                "padding", "8px 10px",
                "border-radius", "var(--radius-md)",
                "font-size", "14px");

        comment(mobile, "Buttons");
        rule(mobile, ".btn",
                "padding", "8px 12px",
                "font-size", "12px");

        comment(mobile, "Pills");
        rule(mobile, ".pill",
                "padding", "4px 10px",
                "font-size", "12px");

        comment(mobile, "Chat");
        rule(mobile, ".chat-header",
                "flex-direction", "column",
                "align-items", "stretch",
                "gap", "8px");
        rule(mobile, ".chat-header__left",
                "flex-direction", "column",
                "align-items", "stretch");
        rule(mobile, ".chat-header__right",
                "justify-content", "space-between");
        rule(mobile, ".chat-session",
                "min-width", "unset",
                "width", "100%");
        rule(mobile, ".chat-thread",
                "margin-top", "0",
                "padding", "0 8px 12px");
        rule(mobile, ".chat-msg",
                "max-width", "90%");
        rule(mobile, ".chat-bubble",
                "padding", "8px 12px",
                "border-radius", "var(--radius-md)");
        rule(mobile, ".chat-compose",
                "gap", "8px");
        rule(mobile, ".chat-compose__field textarea",
                "min-height", "60px",
                "padding", "8px 10px",
                "border-radius", "var(--radius-md)",
                "font-size", "14px");
        rule(mobile, ".agent-chat__input",
                "margin", "0 8px 10px");
        rule(mobile, ".agent-chat__toolbar",
                "padding", "4px 8px");
        rule(mobile, selectors(".agent-chat__input-btn",
                        ".agent-chat__toolbar .btn--ghost"),
                "width", "28px",
                "height", "28px");
        rule(mobile, selectors(".agent-chat__input-btn svg",
                        ".agent-chat__toolbar .btn--ghost svg"),
                "width", "14px",
                "height", "14px");

        comment(mobile, "Log stream");
        rule(mobile, ".log-stream",
                "border-radius", "var(--radius-md)",
                "max-height", "380px");
        rule(mobile, ".log-row",
                "grid-template-columns", "1fr",
                "gap", "4px",
                "padding", "8px");
        rule(mobile, ".log-time",
                "font-size", "10px");
        rule(mobile, ".log-level",
                "font-size", "9px");
        rule(mobile, ".log-subsystem",
                "font-size", "11px");
        rule(mobile, ".log-message",
                "font-size", "12px");

        comment(mobile, "Lists");
        rule(mobile, ".list-item",
                "padding", "10px",
                "border-radius", "var(--radius-md)");
        rule(mobile, ".list-title",
                "font-size", "13px");
        rule(mobile, ".list-sub",
                "font-size", "11px");

        comment(mobile, "Code blocks");
        rule(mobile, ".code-block",
                "padding", "8px",
                "border-radius", "var(--radius-md)",
                "font-size", "11px");
        rule(mobile, ".theme-orb__trigger",
                "width", "26px",
                "height", "26px",
                "font-size", "13px");

        Media smallMobile = media(css, "(max-width: 400px)");
        comment(smallMobile, "Small mobile");
        rule(smallMobile, ".shell",
                "--shell-pad", "4px");
        rule(smallMobile, ".topbar",
                "padding", "8px 10px");
        rule(smallMobile, ".brand-title",
                "font-size", "13px");
        rule(smallMobile, ".nav-item",
                "padding", "6px 8px",
                "font-size", "11px");
        rule(smallMobile, ".content",
                "padding", "4px 4px 12px",
                "gap", "10px");
        rule(smallMobile, ".card",
                "padding", "10px");
        rule(smallMobile, ".stat",
                "padding", "8px");
        rule(smallMobile, ".stat-value",
                "font-size", "16px");
        rule(smallMobile, ".chat-bubble",
                "padding", "8px 10px");
        rule(smallMobile, ".chat-compose__field textarea",
                "min-height", "52px",
                "padding", "8px 10px",
                "font-size", "13px");
        rule(smallMobile, ".btn",
                "padding", "6px 10px",
                "font-size", "11px");
        rule(smallMobile, ".topbar-status .pill",
                "padding", "3px 6px",
                "font-size", "10px");
        rule(smallMobile, ".theme-orb__trigger",
                "width", "24px",
                "height", "24px",
                "font-size", "12px");

        comment(css, "===========================================\n   Sessions table – responsive column hiding\n   ===========================================");
        comment(css, "nth-child is 1-based and includes the checkbox column (col 1).");

        comment(css, "≤1400px: hide Verbose (col 9) and Reasoning (col 10)");
        Media media1400 = media(css, "(max-width: 1400px)");
        rule(media1400, selectors(".data-table th:nth-child(9)",
                        ".data-table td:nth-child(9)",
                        ".data-table th:nth-child(10)",
                        ".data-table td:nth-child(10)"),
                "display", "none");

        comment(css, "≤1100px: also hide Fast (col 8) and Kind (col 4)");
        Media media1100 = media(css, "(max-width: 1100px)");
        rule(media1100, selectors(".data-table th:nth-child(4)",
                        ".data-table td:nth-child(4)",
                        ".data-table th:nth-child(8)",
                        ".data-table td:nth-child(8)"),
                "display", "none");
        rule(media1100, selectors(".data-table th", ".data-table td"),
                "padding", "8px 10px");

        comment(css, "≤900px: also hide Thinking (col 7) and Label (col 3)");
        Media media900 = media(css, "(max-width: 900px)");
        rule(media900, selectors(".data-table th:nth-child(3)",
                        ".data-table td:nth-child(3)",
                        ".data-table th:nth-child(7)",
                        ".data-table td:nth-child(7)"),
                "display", "none");

        comment(css, "≤768px: also hide Tokens (col 6); tighten padding; stack pagination");
        Media media768 = media(css, "(max-width: 768px)");
        rule(media768, selectors(".data-table th:nth-child(6)",
                        ".data-table td:nth-child(6)"),
                "display", "none");
        rule(media768, selectors(".data-table th", ".data-table td"),
                "padding", "8px 6px",
                "font-size", "12px");
        rule(media768, ".data-table-pagination",
                "flex-direction", "column",
                "align-items", "stretch",
                "gap", "8px",
                "padding", "10px 8px");
        rule(media768, ".data-table-pagination__info",
                "text-align", "center");
        rule(media768, ".data-table-pagination__controls",
                "justify-content", "center");
        rule(media768, ".data-table-search input",
                "font-size", "14px",
                "padding", "8px 10px");
        rule(media768, ".data-table-wrapper",
                "border-radius", "var(--radius-sm)");
        rule(media768, ".session-key-cell",
                "max-width", "200px");
        rule(media768, selectors(".session-key-cell .session-link",
                        ".session-key-cell .session-key-display-name"),
                "overflow", "hidden",
                "text-overflow", "ellipsis",
                "white-space", "nowrap",
                "overflow-wrap", "normal",
                "word-break", "normal");
        rule(media768, ".filters",
                "flex-wrap", "wrap",
                "gap", "8px");

        comment(css, "≤500px: tighten further, truncate key column");
        Media media500 = media(css, "(max-width: 500px)");
        rule(media500, selectors(".data-table th", ".data-table td"),
                "padding", "6px 4px",
                "font-size", "11px");
        rule(media500, ".session-key-cell",
                "max-width", "140px");

        return css;
    }

    public static void main(String[] args) throws IOException {
        if (args.length != 1) {
            throw new IllegalArgumentException("Usage: java LayoutMobileCss <output-file>");
        }

        StringBuilder output = new StringBuilder();
        for (Node node : createStylesheet()) {
            node.write(output, 0);
        }
        Files.writeString(Path.of(args[0]), output.toString(), StandardCharsets.UTF_8);
    }
}
