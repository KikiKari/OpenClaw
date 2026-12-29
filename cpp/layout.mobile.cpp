// abstraction-provenance: {"artifact_sha256": "347916c041fd80ed5967b74df386f643ef1fbfe8e5030ff6683297f0acac4a25", "source_sha256": "5712dd46fb92b3dc310552cb9baf6971767b66e882a9cb77625ed4ead9a18a79", "target_language": "cpp"}
// layout.mobile.css — portiert nach cpp
// Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/layout.mobile.css
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <fstream>
#include <initializer_list>
#include <iostream>
#include <string>
#include <string_view>
#include <utility>

namespace {
std::ostream* out = nullptr;
int indent = 0;

void writeIndent() {
    for (int i = 0; i < indent; ++i) {
        *out << "  ";
    }
}

void comment(std::string_view text) {
    writeIndent();
    *out << "/* " << text << " */\n";
}

void sectionComment(std::string_view text) {
    writeIndent();
    *out << "/* ===========================================\n"
         << "   " << text << "\n"
         << "   =========================================== */\n";
}

void rule(
    std::initializer_list<std::string_view> selectors,
    std::initializer_list<std::pair<std::string_view, std::string_view>> declarations
) {
    bool first = true;
    for (const auto selector : selectors) {
        writeIndent();
        if (!first) {
            *out << ",\n";
            writeIndent();
        }
        *out << selector;
        first = false;
    }

    *out << " {\n";
    ++indent;
    for (const auto& declaration : declarations) {
        writeIndent();
        *out << declaration.first << ": " << declaration.second << ";\n";
    }
    --indent;
    writeIndent();
    *out << "}\n\n";
}

template <typename Function>
void media(std::string_view query, Function body) {
    writeIndent();
    *out << "@media (" << query << ") {\n";
    ++indent;
    body();
    --indent;
    writeIndent();
    *out << "}\n\n";
}
}

int main(int argc, char* argv[]) {
    if (argc != 2) {
        return 1;
    }

    std::ofstream file(argv[1], std::ios::binary);
    if (!file) {
        return 1;
    }
    out = &file;

    sectionComment("Mobile Layout");

    comment("Tablet and smaller: switch the left nav to a slide-over drawer.");
    media("max-width: 1100px", [] {
        rule({".shell", ".shell--nav-collapsed"}, {
            {"grid-template-columns", "minmax(0, 1fr)"},
            {"grid-template-rows", "var(--shell-topbar-height) minmax(0, 1fr)"},
            {"grid-template-areas", "\"topbar\" \"content\""}
        });

        rule({".shell--chat-focus"}, {
            {"grid-template-rows", "var(--shell-topbar-height) minmax(0, 1fr)"}
        });

        rule({".shell-nav", ".shell--nav-collapsed .shell-nav"}, {
            {"position", "fixed"},
            {"top", "0"},
            {"bottom", "0"},
            {"left", "0"},
            {"z-index", "70"},
            {"width", "min(86vw, 320px)"},
            {"min-width", "0"},
            {"border-right", "none"},
            {"box-shadow", "0 30px 80px color-mix(in srgb, black 40%, transparent)"},
            {"transform", "translateX(-100%)"},
            {"opacity", "0"},
            {"pointer-events", "none"},
            {"transition", "transform var(--shell-focus-duration) var(--shell-focus-ease), opacity var(--shell-focus-duration) var(--shell-focus-ease)"}
        });

        rule({".shell--nav-collapsed:not(.shell--nav-drawer-open) .shell-nav"}, {
            {"width", "var(--shell-nav-rail-width)"},
            {"transform", "translateX(0)"},
            {"opacity", "1"},
            {"pointer-events", "auto"},
            {"box-shadow", "none"}
        });

        rule({".shell--nav-drawer-open .shell-nav", ".shell--nav-collapsed.shell--nav-drawer-open .shell-nav"}, {
            {"transform", "translateX(0)"},
            {"opacity", "1"},
            {"pointer-events", "auto"}
        });

        rule({".shell-nav-backdrop"}, {
            {"display", "block"},
            {"position", "fixed"},
            {"inset", "0"},
            {"z-index", "65"},
            {"border", "0"},
            {"background", "color-mix(in srgb, black 52%, transparent)"},
            {"opacity", "0"},
            {"pointer-events", "none"},
            {"transition", "opacity var(--shell-focus-duration) var(--shell-focus-ease)"}
        });

        rule({".shell--nav-drawer-open .shell-nav-backdrop"}, {
            {"opacity", "1"},
            {"pointer-events", "auto"}
        });

        comment("Show the hamburger toggle at the same breakpoint where the drawer takes over.");
        rule({".topbar-nav-toggle"}, {
            {"display", "inline-flex"},
            {"align-items", "center"},
            {"justify-content", "center"},
            {"width", "38px"},
            {"height", "38px"},
            {"padding", "0"},
            {"border", "1px solid color-mix(in srgb, var(--border) 84%, transparent)"},
            {"border-radius", "var(--radius-full)"},
            {"background", "color-mix(in srgb, var(--bg-elevated) 80%, transparent)"},
            {"color", "var(--muted)"},
            {"box-shadow", "inset 0 1px 0 color-mix(in srgb, white 8%, transparent)"}
        });

        rule({".sidebar", ".sidebar--collapsed"}, {
            {"width", "100%"},
            {"min-width", "0"},
            {"flex", "1 1 auto"},
            {"flex-direction", "column"},
            {"align-items", "stretch"},
            {"border-right", "none"}
        });

        rule({".sidebar-shell", ".sidebar--collapsed .sidebar-shell"}, {
            {"padding", "18px 16px 14px"},
            {"border-radius", "0"}
        });

        rule({
            ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar-shell",
            ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .sidebar-shell"
        }, {
            {"padding", "12px 8px 10px"}
        });

        rule({".sidebar-shell__header"}, {
            {"min-height", "0"},
            {"padding", "0 4px 16px"}
        });

        rule({".sidebar-shell__header .nav-collapse-toggle"}, {
            {"display", "none"}
        });

        rule({".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar-shell__header"}, {
            {"justify-content", "center"},
            {"align-items", "center"},
            {"gap", "0"},
            {"padding", "0 2px 16px"}
        });

        rule({".sidebar-nav", ".sidebar--collapsed .sidebar-nav"}, {
            {"flex", "1 1 auto"},
            {"display", "block"},
            {"padding", "0"},
            {"overflow-x", "hidden"},
            {"overflow-y", "auto"},
            {"scrollbar-width", "none"}
        });

        rule({".sidebar-nav::-webkit-scrollbar", ".sidebar--collapsed .sidebar-nav::-webkit-scrollbar"}, {
            {"display", "none"}
        });

        rule({".nav-section", ".sidebar--collapsed .nav-section"}, {
            {"display", "grid"},
            {"margin-bottom", "16px"}
        });

        rule({".sidebar-nav .nav-section__label", ".sidebar--collapsed .nav-section__label"}, {
            {"display", "flex"}
        });

        rule({".nav-item", ".sidebar--collapsed .nav-item"}, {
            {"margin", "0"},
            {"min-height", "40px"},
            {"padding", "0 12px"},
            {"font-size", "13px"},
            {"border-radius", "var(--radius-md)"},
            {"white-space", "nowrap"},
            {"flex", "0 0 auto"},
            {"width", "auto"}
        });

        rule({".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item"}, {
            {"justify-content", "center"},
            {"width", "44px"},
            {"min-height", "44px"},
            {"padding", "0"},
            {"margin", "0 auto"},
            {"border-radius", "var(--radius-lg)"}
        });

        rule({
            ".sidebar--collapsed .nav-item--active::before",
            ".sidebar--collapsed .nav-item.active::before"
        }, {
            {"content", "none"}
        });

        rule({
            ".sidebar--collapsed .nav-item__text",
            ".sidebar--collapsed .nav-item__external-icon"
        }, {
            {"display", "inline-flex"}
        });

        rule({
            ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item__text",
            ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item__external-icon"
        }, {
            {"display", "none"}
        });

        rule({
            ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item--active::before",
            ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item.active::before"
        }, {
            {"content", "\"\""},
            {"position", "absolute"},
            {"left", "8px"},
            {"top", "10px"},
            {"bottom", "10px"},
            {"width", "3px"},
            {"border-radius", "var(--radius-full)"},
            {"background", "color-mix(in srgb, var(--accent) 86%, transparent)"},
            {"box-shadow", "0 0 14px color-mix(in srgb, var(--accent) 34%, transparent)"}
        });

        rule({".sidebar--collapsed .sidebar-shell__footer"}, {
            {"padding", "12px 8px 0"}
        });

        rule({".sidebar--collapsed .sidebar-version"}, {
            {"width", "auto"},
            {"min-height", "40px"},
            {"padding", "0 12px"}
        });

        rule({".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .sidebar-shell__footer"}, {
            {"padding", "8px 0 2px"}
        });

        rule({".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .sidebar-version"}, {
            {"width", "44px"},
            {"min-height", "44px"},
            {"padding", "0"},
            {"justify-content", "center"}
        });

        rule({".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar-mode-switch"}, {
            {"display", "none"}
        });
    });

    comment("Mobile-specific styles");
    media("max-width: 768px", [] {
        rule({".shell"}, {
            {"--shell-pad", "8px"},
            {"--shell-gap", "8px"}
        });

        comment("Topbar");
        rule({".topbar"}, {
            {"padding", "10px 12px"},
            {"min-height", "auto"}
        });

        rule({".topnav-shell"}, {
            {"flex-wrap", "wrap"},
            {"gap", "10px"}
        });

        rule({".topnav-shell__actions"}, {
            {"min-width", "0"},
            {"flex", "1 1 auto"},
            {"justify-content", "space-between"},
            {"gap", "10px"},
            {"align-items", "stretch"}
        });

        rule({".topnav-shell__content"}, {
            {"display", "none"},
            {"width", "100%"}
        });

        rule({".topbar-nav-toggle"}, {
            {"display", "inline-flex"},
            {"align-items", "center"},
            {"justify-content", "center"},
            {"flex-shrink", "0"},
            {"width", "38px"},
            {"height", "38px"},
            {"padding", "0"},
            {"border", "1px solid color-mix(in srgb, var(--border) 84%, transparent)"},
            {"border-radius", "var(--radius-full)"},
            {"background", "color-mix(in srgb, var(--bg-elevated) 80%, transparent)"},
            {"color", "var(--muted)"},
            {"box-shadow", "inset 0 1px 0 color-mix(in srgb, white 8%, transparent)"}
        });

        rule({".topbar-status"}, {
            {"gap", "6px"},
            {"width", "auto"},
            {"flex-wrap", "nowrap"}
        });

        rule({".topbar-search"}, {
            {"min-width", "0"},
            {"flex", "1"}
        });

        rule({".topbar-theme-mode"}, {
            {"display", "none"}
        });

        rule({".sidebar-mode-switch"}, {
            {"display", "block"}
        });

        rule({".sidebar-mode-switch .topbar-theme-mode"}, {
            {"display", "inline-flex"},
            {"width", "100%"},
            {"justify-content", "center"}
        });

        rule({".topbar-status .pill"}, {
            {"padding", "4px 8px"},
            {"font-size", "11px"},
            {"gap", "4px"}
        });

        rule({".topbar-status .pill .mono"}, {
            {"display", "none"}
        });

        rule({".topbar-status .pill span:nth-child(2)"}, {
            {"display", "none"}
        });

        rule({".shell-nav", ".shell--nav-collapsed .shell-nav"}, {
            {"width", "min(92vw, 320px)"}
        });

        rule({".shell--nav-collapsed:not(.shell--nav-drawer-open) .shell-nav"}, {
            {"width", "78px"}
        });

        rule({".sidebar-shell", ".sidebar--collapsed .sidebar-shell"}, {
            {"padding", "16px 14px 12px"}
        });

        rule({".nav-item", ".sidebar--collapsed .nav-item"}, {
            {"font-size", "12px"}
        });

        comment("Content");
        rule({".content-header"}, {
            {"display", "none"}
        });

        comment("Hide the entire content-header on mobile chat — controls are in mobile gear menu");
        rule({".content--chat .content-header"}, {
            {"display", "none"}
        });

        rule({".content--chat"}, {
            {"gap", "2px"}
        });

        comment("Show the mobile gear toggle (lives in topbar now)");
        rule({".chat-mobile-controls-wrapper"}, {
            {"display", "flex"},
            {"position", "relative"}
        });

        rule({".chat-mobile-controls-wrapper .chat-controls-mobile-toggle"}, {
            {"display", "flex"}
        });

        comment("The dropdown panel — anchored below the gear in topbar");
        rule({".chat-mobile-controls-wrapper .chat-controls-dropdown"}, {
            {"display", "none"},
            {"position", "absolute"},
            {"top", "100%"},
            {"right", "0"},
            {"z-index", "100"},
            {"background", "var(--card, #161b22)"},
            {"border", "1px solid var(--border, #30363d)"},
            {"border-radius", "var(--radius-md)"},
            {"padding", "8px"},
            {"box-shadow", "0 8px 24px rgba(0, 0, 0, 0.4)"},
            {"flex-direction", "column"},
            {"gap", "4px"},
            {"min-width", "220px"}
        });

        rule({".chat-mobile-controls-wrapper .chat-controls-dropdown.open"}, {
            {"display", "flex"}
        });

        rule({".chat-mobile-controls-wrapper .chat-controls-dropdown .chat-controls"}, {
            {"display", "flex"},
            {"flex-direction", "column"},
            {"gap", "4px"},
            {"width", "100%"}
        });

        rule({".chat-mobile-controls-wrapper .chat-controls-dropdown .chat-controls__session"}, {
            {"min-width", "unset"},
            {"max-width", "unset"},
            {"width", "100%"}
        });

        rule({".chat-mobile-controls-wrapper .chat-controls-dropdown .chat-controls__session select"}, {
            {"width", "100%"},
            {"font-size", "14px"},
            {"padding", "10px 12px"}
        });

        rule({".chat-mobile-controls-wrapper .chat-controls-dropdown .chat-controls__thinking"}, {
            {"display", "flex"},
            {"flex-direction", "row"},
            {"gap", "6px"},
            {"padding", "4px 0"},
            {"justify-content", "center"}
        });

        rule({".chat-mobile-controls-wrapper .chat-controls-dropdown .btn--icon"}, {
            {"min-width", "44px"},
            {"height", "44px"}
        });

        rule({".content"}, {
            {"padding", "4px 4px 16px"},
            {"gap", "12px"}
        });

        comment("Cards");
        rule({".card"}, {
            {"padding", "12px"},
            {"border-radius", "var(--radius-md)"}
        });

        rule({".card-title"}, {
            {"font-size", "13px"}
        });

        comment("Stats");
        rule({".stat-grid"}, {
            {"gap", "8px"},
            {"grid-template-columns", "repeat(2, 1fr)"}
        });

        rule({".stat"}, {
            {"padding", "10px"},
            {"border-radius", "var(--radius-md)"}
        });

        rule({".stat-label"}, {
            {"font-size", "11px"}
        });

        rule({".stat-value"}, {
            {"font-size", "18px"}
        });

        comment("Notes");
        rule({".note-grid"}, {
            {"grid-template-columns", "1fr"},
            {"gap", "8px"}
        });

        comment("Forms");
        rule({".form-grid"}, {
            {"grid-template-columns", "1fr"},
            {"gap", "10px"}
        });

        rule({".field input", ".field textarea", ".field select"}, {
            {"padding", "8px 10px"},
            {"border-radius", "var(--radius-md)"},
            {"font-size", "14px"}
        });

        comment("Buttons");
        rule({".btn"}, {
            {"padding", "8px 12px"},
            {"font-size", "12px"}
        });

        comment("Pills");
        rule({".pill"}, {
            {"padding", "4px 10px"},
            {"font-size", "12px"}
        });

        comment("Chat");
        rule({".chat-header"}, {
            {"flex-direction", "column"},
            {"align-items", "stretch"},
            {"gap", "8px"}
        });

        rule({".chat-header__left"}, {
            {"flex-direction", "column"},
            {"align-items", "stretch"}
        });

        rule({".chat-header__right"}, {
            {"justify-content", "space-between"}
        });

        rule({".chat-session"}, {
            {"min-width", "unset"},
            {"width", "100%"}
        });

        rule({".chat-thread"}, {
            {"margin-top", "0"},
            {"padding", "0 8px 12px"}
        });

        rule({".chat-msg"}, {
            {"max-width", "90%"}
        });

        rule({".chat-bubble"}, {
            {"padding", "8px 12px"},
            {"border-radius", "var(--radius-md)"}
        });

        rule({".chat-compose"}, {
            {"gap", "8px"}
        });

        rule({".chat-compose__field textarea"}, {
            {"min-height", "60px"},
            {"padding", "8px 10px"},
            {"border-radius", "var(--radius-md)"},
            {"font-size", "14px"}
        });

        rule({".agent-chat__input"}, {
            {"margin", "0 8px 10px"}
        });

        rule({".agent-chat__toolbar"}, {
            {"padding", "4px 8px"}
        });

        rule({".agent-chat__input-btn", ".agent-chat__toolbar .btn--ghost"}, {
            {"width", "28px"},
            {"height", "28px"}
        });

        rule({".agent-chat__input-btn svg", ".agent-chat__toolbar .btn--ghost svg"}, {
            {"width", "14px"},
            {"height", "14px"}
        });

        comment("Log stream");
        rule({".log-stream"}, {
            {"border-radius", "var(--radius-md)"},
            {"max-height", "380px"}
        });

        rule({".log-row"}, {
            {"grid-template-columns", "1fr"},
            {"gap", "4px"},
            {"padding", "8px"}
        });

        rule({".log-time"}, {
            {"font-size", "10px"}
        });

        rule({".log-level"}, {
            {"font-size", "9px"}
        });

        rule({".log-subsystem"}, {
            {"font-size", "11px"}
        });

        rule({".log-message"}, {
            {"font-size", "12px"}
        });

        comment("Lists");
        rule({".list-item"}, {
            {"padding", "10px"},
            {"border-radius", "var(--radius-md)"}
        });

        rule({".list-title"}, {
            {"font-size", "13px"}
        });

        rule({".list-sub"}, {
            {"font-size", "11px"}
        });

        comment("Code blocks");
        rule({".code-block"}, {
            {"padding", "8px"},
            {"border-radius", "var(--radius-md)"},
            {"font-size", "11px"}
        });

        rule({".theme-orb__trigger"}, {
            {"width", "26px"},
            {"height", "26px"},
            {"font-size", "13px"}
        });
    });

    comment("Small mobile");
    media("max-width: 400px", [] {
        rule({".shell"}, {
            {"--shell-pad", "4px"}
        });

        rule({".topbar"}, {
            {"padding", "8px 10px"}
        });

        rule({".brand-title"}, {
            {"font-size", "13px"}
        });

        rule({".nav-item"}, {
            {"padding", "6px 8px"},
            {"font-size", "11px"}
        });

        rule({".content"}, {
            {"padding", "4px 4px 12px"},
            {"gap", "10px"}
        });

        rule({".card"}, {
            {"padding", "10px"}
        });

        rule({".stat"}, {
            {"padding", "8px"}
        });

        rule({".stat-value"}, {
            {"font-size", "16px"}
        });

        rule({".chat-bubble"}, {
            {"padding", "8px 10px"}
        });

        rule({".chat-compose__field textarea"}, {
            {"min-height", "52px"},
            {"padding", "8px 10px"},
            {"font-size", "13px"}
        });

        rule({".btn"}, {
            {"padding", "6px 10px"},
            {"font-size", "11px"}
        });

        rule({".topbar-status .pill"}, {
            {"padding", "3px 6px"},
            {"font-size", "10px"}
        });

        rule({".theme-orb__trigger"}, {
            {"width", "24px"},
            {"height", "24px"},
            {"font-size", "12px"}
        });
    });

    sectionComment("Sessions table – responsive column hiding");

    comment("nth-child is 1-based and includes the checkbox column (col 1).");

    comment("≤1400px: hide Verbose (col 9) and Reasoning (col 10)");
    media("max-width: 1400px", [] {
        rule({
            ".data-table th:nth-child(9)",
            ".data-table td:nth-child(9)",
            ".data-table th:nth-child(10)",
            ".data-table td:nth-child(10)"
        }, {
            {"display", "none"}
        });
    });

    comment("≤1100px: also hide Fast (col 8) and Kind (col 4)");
    media("max-width: 1100px", [] {
        rule({
            ".data-table th:nth-child(4)",
            ".data-table td:nth-child(4)",
            ".data-table th:nth-child(8)",
            ".data-table td:nth-child(8)"
        }, {
            {"display", "none"}
        });

        rule({".data-table th", ".data-table td"}, {
            {"padding", "8px 10px"}
        });
    });

    comment("≤900px: also hide Thinking (col 7) and Label (col 3)");
    media("max-width: 900px", [] {
        rule({
            ".data-table th:nth-child(3)",
            ".data-table td:nth-child(3)",
            ".data-table th:nth-child(7)",
            ".data-table td:nth-child(7)"
        }, {
            {"display", "none"}
        });
    });

    comment("≤768px: also hide Tokens (col 6); tighten padding; stack pagination");
    media("max-width: 768px", [] {
        rule({
            ".data-table th:nth-child(6)",
            ".data-table td:nth-child(6)"
        }, {
            {"display", "none"}
        });

        rule({".data-table th", ".data-table td"}, {
            {"padding", "8px 6px"},
            {"font-size", "12px"}
        });

        rule({".data-table-pagination"}, {
            {"flex-direction", "column"},
            {"align-items", "stretch"},
            {"gap", "8px"},
            {"padding", "10px 8px"}
        });

        rule({".data-table-pagination__info"}, {
            {"text-align", "center"}
        });

        rule({".data-table-pagination__controls"}, {
            {"justify-content", "center"}
        });

        rule({".data-table-search input"}, {
            {"font-size", "14px"},
            {"padding", "8px 10px"}
        });

        rule({".data-table-wrapper"}, {
            {"border-radius", "var(--radius-sm)"}
        });

        rule({".session-key-cell"}, {
            {"max-width", "200px"}
        });

        rule({
            ".session-key-cell .session-link",
            ".session-key-cell .session-key-display-name"
        }, {
            {"overflow", "hidden"},
            {"text-overflow", "ellipsis"},
            {"white-space", "nowrap"},
            {"overflow-wrap", "normal"},
            {"word-break", "normal"}
        });

        rule({".filters"}, {
            {"flex-wrap", "wrap"},
            {"gap", "8px"}
        });
    });

    comment("≤500px: tighten further, truncate key column");
    media("max-width: 500px", [] {
        rule({".data-table th", ".data-table td"}, {
            {"padding", "6px 4px"},
            {"font-size", "11px"}
        });

        rule({".session-key-cell"}, {
            {"max-width", "140px"}
        });
    });

    return file ? 0 : 1;
}
