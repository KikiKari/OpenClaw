// abstraction-provenance: {"artifact_sha256": "7044daa81b48906e598772823b4677b1ee9594bad388688d7f12872368a86eea", "source_sha256": "5712dd46fb92b3dc310552cb9baf6971767b66e882a9cb77625ed4ead9a18a79", "target_language": "c"}
// layout.mobile.css — portiert nach c
// Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/layout.mobile.css
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>

typedef struct {
    const char *name;
    const char *value;
} Decl;

static void comment(FILE *out, const char *text)
{
    fprintf(out, "/* %s */\n", text);
}

static void media_begin(FILE *out, const char *query)
{
    fprintf(out, "@media (%s) {\n", query);
}

static void media_end(FILE *out)
{
    fputs("}\n\n", out);
}

static void rule(FILE *out, const char *selector, const Decl *decls, size_t count)
{
    fprintf(out, "  %s {\n", selector);
    for (size_t i = 0; i < count; ++i)
        fprintf(out, "    %s: %s;\n", decls[i].name, decls[i].value);
    fputs("  }\n\n", out);
}

#define D(name, value) { name, value }
#define RULE(out, selector, ...) \
    rule(out, selector, (const Decl[]){ __VA_ARGS__ }, \
         sizeof((const Decl[]){ __VA_ARGS__ }) / sizeof(Decl))

static void generate(FILE *out)
{
    comment(out, " ===========================================");
    comment(out, "   Mobile Layout");
    comment(out, "   ===========================================");
    fputc('\n', out);

    comment(out, "Tablet and smaller: switch the left nav to a slide-over drawer.");
    media_begin(out, "max-width: 1100px");

    RULE(out, ".shell,\n  .shell--nav-collapsed",
        D("grid-template-columns", "minmax(0, 1fr)"),
        D("grid-template-rows", "var(--shell-topbar-height) minmax(0, 1fr)"),
        D("grid-template-areas", "\"topbar\" \"content\""));

    RULE(out, ".shell--chat-focus",
        D("grid-template-rows", "var(--shell-topbar-height) minmax(0, 1fr)"));

    RULE(out, ".shell-nav,\n  .shell--nav-collapsed .shell-nav",
        D("position", "fixed"),
        D("top", "0"),
        D("bottom", "0"),
        D("left", "0"),
        D("z-index", "70"),
        D("width", "min(86vw, 320px)"),
        D("min-width", "0"),
        D("border-right", "none"),
        D("box-shadow", "0 30px 80px color-mix(in srgb, black 40%, transparent)"),
        D("transform", "translateX(-100%)"),
        D("opacity", "0"),
        D("pointer-events", "none"),
        D("transition", "transform var(--shell-focus-duration) var(--shell-focus-ease), opacity var(--shell-focus-duration) var(--shell-focus-ease)"));

    RULE(out, ".shell--nav-collapsed:not(.shell--nav-drawer-open) .shell-nav",
        D("width", "var(--shell-nav-rail-width)"),
        D("transform", "translateX(0)"),
        D("opacity", "1"),
        D("pointer-events", "auto"),
        D("box-shadow", "none"));

    RULE(out, ".shell--nav-drawer-open .shell-nav,\n  .shell--nav-collapsed.shell--nav-drawer-open .shell-nav",
        D("transform", "translateX(0)"),
        D("opacity", "1"),
        D("pointer-events", "auto"));

    RULE(out, ".shell-nav-backdrop",
        D("display", "block"),
        D("position", "fixed"),
        D("inset", "0"),
        D("z-index", "65"),
        D("border", "0"),
        D("background", "color-mix(in srgb, black 52%, transparent)"),
        D("opacity", "0"),
        D("pointer-events", "none"),
        D("transition", "opacity var(--shell-focus-duration) var(--shell-focus-ease)"));

    RULE(out, ".shell--nav-drawer-open .shell-nav-backdrop",
        D("opacity", "1"),
        D("pointer-events", "auto"));

    comment(out, "Show the hamburger toggle at the same breakpoint where the drawer takes over.");
    RULE(out, ".topbar-nav-toggle",
        D("display", "inline-flex"),
        D("align-items", "center"),
        D("justify-content", "center"),
        D("width", "38px"),
        D("height", "38px"),
        D("padding", "0"),
        D("border", "1px solid color-mix(in srgb, var(--border) 84%, transparent)"),
        D("border-radius", "var(--radius-full)"),
        D("background", "color-mix(in srgb, var(--bg-elevated) 80%, transparent)"),
        D("color", "var(--muted)"),
        D("box-shadow", "inset 0 1px 0 color-mix(in srgb, white 8%, transparent)"));

    RULE(out, ".sidebar,\n  .sidebar--collapsed",
        D("width", "100%"),
        D("min-width", "0"),
        D("flex", "1 1 auto"),
        D("flex-direction", "column"),
        D("align-items", "stretch"),
        D("border-right", "none"));

    RULE(out, ".sidebar-shell,\n  .sidebar--collapsed .sidebar-shell",
        D("padding", "18px 16px 14px"),
        D("border-radius", "0"));

    RULE(out, ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar-shell,\n  .shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .sidebar-shell",
        D("padding", "12px 8px 10px"));

    RULE(out, ".sidebar-shell__header",
        D("min-height", "0"),
        D("padding", "0 4px 16px"));

    RULE(out, ".sidebar-shell__header .nav-collapse-toggle",
        D("display", "none"));

    RULE(out, ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar-shell__header",
        D("justify-content", "center"),
        D("align-items", "center"),
        D("gap", "0"),
        D("padding", "0 2px 16px"));

    RULE(out, ".sidebar-nav,\n  .sidebar--collapsed .sidebar-nav",
        D("flex", "1 1 auto"),
        D("display", "block"),
        D("padding", "0"),
        D("overflow-x", "hidden"),
        D("overflow-y", "auto"),
        D("scrollbar-width", "none"));

    RULE(out, ".sidebar-nav::-webkit-scrollbar,\n  .sidebar--collapsed .sidebar-nav::-webkit-scrollbar",
        D("display", "none"));

    RULE(out, ".nav-section,\n  .sidebar--collapsed .nav-section",
        D("display", "grid"),
        D("margin-bottom", "16px"));

    RULE(out, ".sidebar-nav .nav-section__label,\n  .sidebar--collapsed .nav-section__label",
        D("display", "flex"));

    RULE(out, ".nav-item,\n  .sidebar--collapsed .nav-item",
        D("margin", "0"),
        D("min-height", "40px"),
        D("padding", "0 12px"),
        D("font-size", "13px"),
        D("border-radius", "var(--radius-md)"),
        D("white-space", "nowrap"),
        D("flex", "0 0 auto"),
        D("width", "auto"));

    RULE(out, ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item",
        D("justify-content", "center"),
        D("width", "44px"),
        D("min-height", "44px"),
        D("padding", "0"),
        D("margin", "0 auto"),
        D("border-radius", "var(--radius-lg)"));

    RULE(out, ".sidebar--collapsed .nav-item--active::before,\n  .sidebar--collapsed .nav-item.active::before",
        D("content", "none"));

    RULE(out, ".sidebar--collapsed .nav-item__text,\n  .sidebar--collapsed .nav-item__external-icon",
        D("display", "inline-flex"));

    RULE(out, ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item__text,\n  .shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item__external-icon",
        D("display", "none"));

    RULE(out, ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item--active::before,\n  .shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item.active::before",
        D("content", "\"\""),
        D("position", "absolute"),
        D("left", "8px"),
        D("top", "10px"),
        D("bottom", "10px"),
        D("width", "3px"),
        D("border-radius", "var(--radius-full)"),
        D("background", "color-mix(in srgb, var(--accent) 86%, transparent)"),
        D("box-shadow", "0 0 14px color-mix(in srgb, var(--accent) 34%, transparent)"));

    RULE(out, ".sidebar--collapsed .sidebar-shell__footer",
        D("padding", "12px 8px 0"));

    RULE(out, ".sidebar--collapsed .sidebar-version",
        D("width", "auto"),
        D("min-height", "40px"),
        D("padding", "0 12px"));

    RULE(out, ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .sidebar-shell__footer",
        D("padding", "8px 0 2px"));

    RULE(out, ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .sidebar-version",
        D("width", "44px"),
        D("min-height", "44px"),
        D("padding", "0"),
        D("justify-content", "center"));

    RULE(out, ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar-mode-switch",
        D("display", "none"));

    media_end(out);

    comment(out, "Mobile-specific styles");
    media_begin(out, "max-width: 768px");

    RULE(out, ".shell",
        D("--shell-pad", "8px"),
        D("--shell-gap", "8px"));

    comment(out, "Topbar");
    RULE(out, ".topbar",
        D("padding", "10px 12px"),
        D("min-height", "auto"));

    RULE(out, ".topnav-shell",
        D("flex-wrap", "wrap"),
        D("gap", "10px"));

    RULE(out, ".topnav-shell__actions",
        D("min-width", "0"),
        D("flex", "1 1 auto"),
        D("justify-content", "space-between"),
        D("gap", "10px"),
        D("align-items", "stretch"));

    RULE(out, ".topnav-shell__content",
        D("display", "none"),
        D("width", "100%"));

    RULE(out, ".topbar-nav-toggle",
        D("display", "inline-flex"),
        D("align-items", "center"),
        D("justify-content", "center"),
        D("flex-shrink", "0"),
        D("width", "38px"),
        D("height", "38px"),
        D("padding", "0"),
        D("border", "1px solid color-mix(in srgb, var(--border) 84%, transparent)"),
        D("border-radius", "var(--radius-full)"),
        D("background", "color-mix(in srgb, var(--bg-elevated) 80%, transparent)"),
        D("color", "var(--muted)"),
        D("box-shadow", "inset 0 1px 0 color-mix(in srgb, white 8%, transparent)"));

    RULE(out, ".topbar-status",
        D("gap", "6px"),
        D("width", "auto"),
        D("flex-wrap", "nowrap"));

    RULE(out, ".topbar-search",
        D("min-width", "0"),
        D("flex", "1"));

    RULE(out, ".topbar-theme-mode",
        D("display", "none"));

    RULE(out, ".sidebar-mode-switch",
        D("display", "block"));

    RULE(out, ".sidebar-mode-switch .topbar-theme-mode",
        D("display", "inline-flex"),
        D("width", "100%"),
        D("justify-content", "center"));

    RULE(out, ".topbar-status .pill",
        D("padding", "4px 8px"),
        D("font-size", "11px"),
        D("gap", "4px"));

    RULE(out, ".topbar-status .pill .mono",
        D("display", "none"));

    RULE(out, ".topbar-status .pill span:nth-child(2)",
        D("display", "none"));

    RULE(out, ".shell-nav,\n  .shell--nav-collapsed .shell-nav",
        D("width", "min(92vw, 320px)"));

    RULE(out, ".shell--nav-collapsed:not(.shell--nav-drawer-open) .shell-nav",
        D("width", "78px"));

    RULE(out, ".sidebar-shell,\n  .sidebar--collapsed .sidebar-shell",
        D("padding", "16px 14px 12px"));

    RULE(out, ".nav-item,\n  .sidebar--collapsed .nav-item",
        D("font-size", "12px"));

    comment(out, "Content");
    RULE(out, ".content-header",
        D("display", "none"));

    comment(out, "Hide the entire content-header on mobile chat — controls are in mobile gear menu");
    RULE(out, ".content--chat .content-header",
        D("display", "none"));

    RULE(out, ".content--chat",
        D("gap", "2px"));

    comment(out, "Show the mobile gear toggle (lives in topbar now)");
    RULE(out, ".chat-mobile-controls-wrapper",
        D("display", "flex"),
        D("position", "relative"));

    RULE(out, ".chat-mobile-controls-wrapper .chat-controls-mobile-toggle",
        D("display", "flex"));

    comment(out, "The dropdown panel — anchored below the gear in topbar");
    RULE(out, ".chat-mobile-controls-wrapper .chat-controls-dropdown",
        D("display", "none"),
        D("position", "absolute"),
        D("top", "100%"),
        D("right", "0"),
        D("z-index", "100"),
        D("background", "var(--card, #161b22)"),
        D("border", "1px solid var(--border, #30363d)"),
        D("border-radius", "var(--radius-md)"),
        D("padding", "8px"),
        D("box-shadow", "0 8px 24px rgba(0, 0, 0, 0.4)"),
        D("flex-direction", "column"),
        D("gap", "4px"),
        D("min-width", "220px"));

    RULE(out, ".chat-mobile-controls-wrapper .chat-controls-dropdown.open",
        D("display", "flex"));

    RULE(out, ".chat-mobile-controls-wrapper .chat-controls-dropdown .chat-controls",
        D("display", "flex"),
        D("flex-direction", "column"),
        D("gap", "4px"),
        D("width", "100%"));

    RULE(out, ".chat-mobile-controls-wrapper .chat-controls-dropdown .chat-controls__session",
        D("min-width", "unset"),
        D("max-width", "unset"),
        D("width", "100%"));

    RULE(out, ".chat-mobile-controls-wrapper .chat-controls-dropdown .chat-controls__session select",
        D("width", "100%"),
        D("font-size", "14px"),
        D("padding", "10px 12px"));

    RULE(out, ".chat-mobile-controls-wrapper .chat-controls-dropdown .chat-controls__thinking",
        D("display", "flex"),
        D("flex-direction", "row"),
        D("gap", "6px"),
        D("padding", "4px 0"),
        D("justify-content", "center"));

    RULE(out, ".chat-mobile-controls-wrapper .chat-controls-dropdown .btn--icon",
        D("min-width", "44px"),
        D("height", "44px"));

    RULE(out, ".content",
        D("padding", "4px 4px 16px"),
        D("gap", "12px"));

    comment(out, "Cards");
    RULE(out, ".card",
        D("padding", "12px"),
        D("border-radius", "var(--radius-md)"));

    RULE(out, ".card-title",
        D("font-size", "13px"));

    comment(out, "Stats");
    RULE(out, ".stat-grid",
        D("gap", "8px"),
        D("grid-template-columns", "repeat(2, 1fr)"));

    RULE(out, ".stat",
        D("padding", "10px"),
        D("border-radius", "var(--radius-md)"));

    RULE(out, ".stat-label",
        D("font-size", "11px"));

    RULE(out, ".stat-value",
        D("font-size", "18px"));

    comment(out, "Notes");
    RULE(out, ".note-grid",
        D("grid-template-columns", "1fr"),
        D("gap", "8px"));

    comment(out, "Forms");
    RULE(out, ".form-grid",
        D("grid-template-columns", "1fr"),
        D("gap", "10px"));

    RULE(out, ".field input,\n  .field textarea,\n  .field select",
        D("padding", "8px 10px"),
        D("border-radius", "var(--radius-md)"),
        D("font-size", "14px"));

    comment(out, "Buttons");
    RULE(out, ".btn",
        D("padding", "8px 12px"),
        D("font-size", "12px"));

    comment(out, "Pills");
    RULE(out, ".pill",
        D("padding", "4px 10px"),
        D("font-size", "12px"));

    comment(out, "Chat");
    RULE(out, ".chat-header",
        D("flex-direction", "column"),
        D("align-items", "stretch"),
        D("gap", "8px"));

    RULE(out, ".chat-header__left",
        D("flex-direction", "column"),
        D("align-items", "stretch"));

    RULE(out, ".chat-header__right",
        D("justify-content", "space-between"));

    RULE(out, ".chat-session",
        D("min-width", "unset"),
        D("width", "100%"));

    RULE(out, ".chat-thread",
        D("margin-top", "0"),
        D("padding", "0 8px 12px"));

    RULE(out, ".chat-msg",
        D("max-width", "90%"));

    RULE(out, ".chat-bubble",
        D("padding", "8px 12px"),
        D("border-radius", "var(--radius-md)"));

    RULE(out, ".chat-compose",
        D("gap", "8px"));

    RULE(out, ".chat-compose__field textarea",
        D("min-height", "60px"),
        D("padding", "8px 10px"),
        D("border-radius", "var(--radius-md)"),
        D("font-size", "14px"));

    RULE(out, ".agent-chat__input",
        D("margin", "0 8px 10px"));

    RULE(out, ".agent-chat__toolbar",
        D("padding", "4px 8px"));

    RULE(out, ".agent-chat__input-btn,\n  .agent-chat__toolbar .btn--ghost",
        D("width", "28px"),
        D("height", "28px"));

    RULE(out, ".agent-chat__input-btn svg,\n  .agent-chat__toolbar .btn--ghost svg",
        D("width", "14px"),
        D("height", "14px"));

    comment(out, "Log stream");
    RULE(out, ".log-stream",
        D("border-radius", "var(--radius-md)"),
        D("max-height", "380px"));

    RULE(out, ".log-row",
        D("grid-template-columns", "1fr"),
        D("gap", "4px"),
        D("padding", "8px"));

    RULE(out, ".log-time",
        D("font-size", "10px"));

    RULE(out, ".log-level",
        D("font-size", "9px"));

    RULE(out, ".log-subsystem",
        D("font-size", "11px"));

    RULE(out, ".log-message",
        D("font-size", "12px"));

    comment(out, "Lists");
    RULE(out, ".list-item",
        D("padding", "10px"),
        D("border-radius", "var(--radius-md)"));

    RULE(out, ".list-title",
        D("font-size", "13px"));

    RULE(out, ".list-sub",
        D("font-size", "11px"));

    comment(out, "Code blocks");
    RULE(out, ".code-block",
        D("padding", "8px"),
        D("border-radius", "var(--radius-md)"),
        D("font-size", "11px"));

    RULE(out, ".theme-orb__trigger",
        D("width", "26px"),
        D("height", "26px"),
        D("font-size", "13px"));

    media_end(out);

    comment(out, "Small mobile");
    media_begin(out, "max-width: 400px");

    RULE(out, ".shell",
        D("--shell-pad", "4px"));

    RULE(out, ".topbar",
        D("padding", "8px 10px"));

    RULE(out, ".brand-title",
        D("font-size", "13px"));

    RULE(out, ".nav-item",
        D("padding", "6px 8px"),
        D("font-size", "11px"));

    RULE(out, ".content",
        D("padding", "4px 4px 12px"),
        D("gap", "10px"));

    RULE(out, ".card",
        D("padding", "10px"));

    RULE(out, ".stat",
        D("padding", "8px"));

    RULE(out, ".stat-value",
        D("font-size", "16px"));

    RULE(out, ".chat-bubble",
        D("padding", "8px 10px"));

    RULE(out, ".chat-compose__field textarea",
        D("min-height", "52px"),
        D("padding", "8px 10px"),
        D("font-size", "13px"));

    RULE(out, ".btn",
        D("padding", "6px 10px"),
        D("font-size", "11px"));

    RULE(out, ".topbar-status .pill",
        D("padding", "3px 6px"),
        D("font-size", "10px"));

    RULE(out, ".theme-orb__trigger",
        D("width", "24px"),
        D("height", "24px"),
        D("font-size", "12px"));

    media_end(out);

    comment(out, " ===========================================");
    comment(out, "   Sessions table – responsive column hiding");
    comment(out, "   ===========================================");
    fputc('\n', out);

    comment(out, "nth-child is 1-based and includes the checkbox column (col 1).");
    fputc('\n', out);

    comment(out, "≤1400px: hide Verbose (col 9) and Reasoning (col 10)");
    media_begin(out, "max-width: 1400px");

    RULE(out, ".data-table th:nth-child(9),\n  .data-table td:nth-child(9),\n  .data-table th:nth-child(10),\n  .data-table td:nth-child(10)",
        D("display", "none"));

    media_end(out);

    comment(out, "≤1100px: also hide Fast (col 8) and Kind (col 4)");
    media_begin(out, "max-width: 1100px");

    RULE(out, ".data-table th:nth-child(4),\n  .data-table td:nth-child(4),\n  .data-table th:nth-child(8),\n  .data-table td:nth-child(8)",
        D("display", "none"));

    RULE(out, ".data-table th,\n  .data-table td",
        D("padding", "8px 10px"));

    media_end(out);

    comment(out, "≤900px: also hide Thinking (col 7) and Label (col 3)");
    media_begin(out, "max-width: 900px");

    RULE(out, ".data-table th:nth-child(3),\n  .data-table td:nth-child(3),\n  .data-table th:nth-child(7),\n  .data-table td:nth-child(7)",
        D("display", "none"));

    media_end(out);

    comment(out, "≤768px: also hide Tokens (col 6); tighten padding; stack pagination");
    media_begin(out, "max-width: 768px");

    RULE(out, ".data-table th:nth-child(6),\n  .data-table td:nth-child(6)",
        D("display", "none"));

    RULE(out, ".data-table th,\n  .data-table td",
        D("padding", "8px 6px"),
        D("font-size", "12px"));

    RULE(out, ".data-table-pagination",
        D("flex-direction", "column"),
        D("align-items", "stretch"),
        D("gap", "8px"),
        D("padding", "10px 8px"));

    RULE(out, ".data-table-pagination__info",
        D("text-align", "center"));

    RULE(out, ".data-table-pagination__controls",
        D("justify-content", "center"));

    RULE(out, ".data-table-search input",
        D("font-size", "14px"),
        D("padding", "8px 10px"));

    RULE(out, ".data-table-wrapper",
        D("border-radius", "var(--radius-sm)"));

    RULE(out, ".session-key-cell",
        D("max-width", "200px"));

    RULE(out, ".session-key-cell .session-link,\n  .session-key-cell .session-key-display-name",
        D("overflow", "hidden"),
        D("text-overflow", "ellipsis"),
        D("white-space", "nowrap"),
        D("overflow-wrap", "normal"),
        D("word-break", "normal"));

    RULE(out, ".filters",
        D("flex-wrap", "wrap"),
        D("gap", "8px"));

    media_end(out);

    comment(out, "≤500px: tighten further, truncate key column");
    media_begin(out, "max-width: 500px");

    RULE(out, ".data-table th,\n  .data-table td",
        D("padding", "6px 4px"),
        D("font-size", "11px"));

    RULE(out, ".session-key-cell",
        D("max-width", "140px"));

    media_end(out);
}

int main(int argc, char **argv)
{
    if (argc != 2) {
        fprintf(stderr, "Usage: %s output-file\n", argv[0]);
        return EXIT_FAILURE;
    }

    FILE *out = fopen(argv[1], "w");
    if (out == NULL) {
        perror(argv[1]);
        return EXIT_FAILURE;
    }

    generate(out);

    if (fclose(out) != 0) {
        perror(argv[1]);
        return EXIT_FAILURE;
    }

    return EXIT_SUCCESS;
}
