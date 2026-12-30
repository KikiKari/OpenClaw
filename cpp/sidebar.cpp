// abstraction-provenance: {"artifact_sha256": "83e503ec3adec23cf7f9ac64364fe1a44aab5690e9e5ed4a80a2638667fc1017", "source_sha256": "495ea0a0b976b10360709637ad086ec1b1fd4496c479c1d93db8b3acf95f1318", "target_language": "cpp"}
// sidebar.css — portiert nach cpp
// Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/chat/sidebar.css
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

#include <fstream>
#include <iostream>
#include <string>
#include <vector>

struct Node {
    enum class Type { Comment, Declaration, Rule, AtRule };

    Type type;
    std::string text;
    std::string value;
    std::string trailing_comment;
    std::vector<Node> children;
};

Node comment(const std::string& text) {
    return {Node::Type::Comment, text, "", "", {}};
}

Node declaration(const std::string& property, const std::string& value,
                 const std::string& trailing_comment = "") {
    return {Node::Type::Declaration, property, value, trailing_comment, {}};
}

Node rule(const std::string& selector, std::vector<Node> children) {
    return {Node::Type::Rule, selector, "", "", std::move(children)};
}

Node at_rule(const std::string& header, std::vector<Node> children) {
    return {Node::Type::AtRule, header, "", "", std::move(children)};
}

std::string indentation(int level) {
    return std::string(static_cast<std::size_t>(level) * 2, ' ');
}

void write_node(std::ostream& output, const Node& node, int level) {
    const std::string indent = indentation(level);

    if (node.type == Node::Type::Comment) {
        output << indent << "/* " << node.text << " */\n";
        return;
    }

    if (node.type == Node::Type::Declaration) {
        output << indent << node.text << ": " << node.value << ";";
        if (!node.trailing_comment.empty()) {
            output << " /* " << node.trailing_comment << " */";
        }
        output << '\n';
        return;
    }

    output << indent << node.text << " {\n";
    for (const Node& child : node.children) {
        write_node(output, child, level + 1);
    }
    output << indent << "}\n";
}

int main(int argc, char* argv[]) {
    if (argc != 2) {
        return 1;
    }

    const std::vector<Node> stylesheet = {
        comment("Split View Layout"),
        rule(".chat-split-container", {
            declaration("display", "flex"),
            declaration("gap", "0"),
            declaration("flex", "1"),
            declaration("min-height", "0"),
            declaration("height", "100%"),
        }),
        rule(".chat-main", {
            declaration("min-width", "312px"),
            declaration("display", "flex"),
            declaration("flex-direction", "column"),
            declaration("overflow", "hidden"),
            comment("Smooth transition when sidebar opens/closes"),
            declaration("transition", "flex 250ms ease-out"),
        }),
        rule(".chat-sidebar", {
            declaration("flex", "1"),
            declaration("min-width", "300px"),
            declaration("border-left", "1px solid var(--border)"),
            declaration("display", "flex"),
            declaration("flex-direction", "column"),
            declaration("overflow", "hidden"),
            declaration("animation", "slide-in 200ms ease-out"),
        }),
        at_rule("@keyframes slide-in", {
            rule("from", {
                declaration("opacity", "0"),
                declaration("transform", "translateX(20px)"),
            }),
            rule("to", {
                declaration("opacity", "1"),
                declaration("transform", "translateX(0)"),
            }),
        }),

        comment("Sidebar Panel"),
        rule(".sidebar-panel", {
            declaration("display", "flex"),
            declaration("flex-direction", "column"),
            declaration("height", "100%"),
            declaration("background", "var(--panel)"),
        }),
        rule(".sidebar-header", {
            declaration("display", "flex"),
            declaration("justify-content", "space-between"),
            declaration("align-items", "center"),
            declaration("padding", "12px 16px"),
            declaration("border-bottom", "1px solid var(--border)"),
            declaration("flex-shrink", "0"),
            declaration("position", "sticky"),
            declaration("top", "0"),
            declaration("z-index", "10"),
            declaration("background", "var(--panel)"),
        }),
        comment("Smaller close button for sidebar"),
        rule(".sidebar-header .btn", {
            declaration("padding", "4px 8px"),
            declaration("font-size", "14px"),
            declaration("min-width", "auto"),
            declaration("line-height", "1"),
        }),
        rule(".sidebar-title", {
            declaration("font-weight", "600"),
            declaration("font-size", "14px"),
        }),
        rule(".sidebar-content", {
            declaration("flex", "1"),
            declaration("overflow", "auto"),
            declaration("padding", "16px"),
        }),
        rule(".sidebar-markdown", {
            declaration("font-size", "14px"),
            declaration("line-height", "1.6"),
            declaration("color", "var(--text)"),
        }),

        comment("── Headings ──"),
        rule(".sidebar-markdown :where(h1)", {
            declaration("font-size", "1.65em"),
            declaration("font-weight", "700"),
            declaration("letter-spacing", "-0.025em"),
            declaration("margin", "1.6em 0 0.6em"),
            declaration("padding-bottom", "0.35em"),
            declaration("border-bottom", "1px solid var(--border)"),
            declaration("line-height", "1.25"),
        }),
        rule(".sidebar-markdown :where(h2)", {
            declaration("font-size", "1.35em"),
            declaration("font-weight", "650"),
            declaration("letter-spacing", "-0.02em"),
            declaration("margin", "1.4em 0 0.5em"),
            declaration("padding-bottom", "0.25em"),
            declaration("border-bottom", "1px solid var(--border)"),
            declaration("line-height", "1.3"),
        }),
        rule(".sidebar-markdown :where(h3)", {
            declaration("font-size", "1.15em"),
            declaration("font-weight", "600"),
            declaration("letter-spacing", "-0.01em"),
            declaration("margin", "1.2em 0 0.4em"),
            declaration("line-height", "1.35"),
        }),
        rule(".sidebar-markdown :where(h4, h5, h6)", {
            declaration("font-size", "1em"),
            declaration("font-weight", "600"),
            declaration("margin", "1em 0 0.35em"),
            declaration("line-height", "1.4"),
            declaration("color", "var(--text-strong)"),
        }),
        rule(".sidebar-markdown > :where(h1, h2, h3, h4, h5, h6):first-child", {
            declaration("margin-top", "0"),
        }),

        comment("── Paragraphs & spacing ──"),
        rule(".sidebar-markdown :where(p, ul, ol, pre, blockquote, table, details)", {
            declaration("margin", "0"),
        }),
        rule(".sidebar-markdown :where(p + p, p + ul, p + ol, p + pre, p + blockquote, p + table, p + details)", {
            declaration("margin-top", "0.75em"),
        }),
        rule(".sidebar-markdown :where(h1 + p, h2 + p, h3 + p, h4 + p)", {
            declaration("margin-top", "0"),
        }),

        comment("── Lists ──"),
        rule(".sidebar-markdown :where(ul, ol)", {
            declaration("padding-left", "1.6em"),
        }),
        rule(".sidebar-markdown :where(li + li)", {
            declaration("margin-top", "0.3em"),
        }),
        rule(".sidebar-markdown :where(li > p)", {
            declaration("margin-top", "0.25em"),
        }),
        rule(".sidebar-markdown :where(li > ul, li > ol)", {
            declaration("margin-top", "0.25em"),
        }),

        comment("── Links ──"),
        rule(".sidebar-markdown :where(a)", {
            declaration("color", "var(--accent)"),
            declaration("text-decoration", "underline"),
            declaration("text-underline-offset", "2px"),
            declaration("text-decoration-color", "color-mix(in srgb, var(--accent) 40%, transparent)"),
            declaration("transition", "text-decoration-color var(--duration-fast) ease"),
        }),
        rule(".sidebar-markdown :where(a:hover)", {
            declaration("text-decoration-color", "var(--accent)"),
        }),

        comment("── Inline code ──"),
        rule(".sidebar-markdown code", {
            declaration("font-family", "var(--mono)"),
            declaration("font-size", "0.88em"),
        }),
        rule(".sidebar-markdown :where(:not(pre) > code)", {
            declaration("padding", "0.15em 0.4em"),
            declaration("border-radius", "var(--radius-sm)"),
            declaration("background", "rgba(0, 0, 0, 0.12)"),
            declaration("border", "1px solid var(--border)"),
        }),
        rule(":root[data-theme-mode=\"light\"] .sidebar-markdown :where(:not(pre) > code)", {
            declaration("background", "rgba(0, 0, 0, 0.06)"),
        }),

        comment("── Code blocks ──"),
        rule(".sidebar-markdown pre", {
            declaration("background", "rgba(0, 0, 0, 0.12)"),
            declaration("border", "1px solid var(--border)"),
            declaration("border-radius", "var(--radius-md)"),
            declaration("padding", "14px 16px"),
            declaration("overflow-x", "auto"),
            declaration("margin-top", "0.75em"),
        }),
        rule(":root[data-theme-mode=\"light\"] .sidebar-markdown pre", {
            declaration("background", "rgba(0, 0, 0, 0.04)"),
        }),
        rule(".sidebar-markdown :where(pre code)", {
            declaration("background", "none"),
            declaration("border", "none"),
            declaration("padding", "0"),
            declaration("font-size", "12.5px"),
            declaration("line-height", "1.55"),
        }),

        comment("── Blockquotes ──"),
        rule(".sidebar-markdown :where(blockquote)", {
            declaration("border-left", "3px solid var(--border-strong)"),
            declaration("padding", "8px 14px"),
            declaration("margin-left", "0"),
            declaration("margin-top", "0.75em"),
            declaration("color", "var(--muted)"),
            declaration("background", "rgba(255, 255, 255, 0.02)"),
            declaration("border-radius", "0 var(--radius-sm) var(--radius-sm) 0"),
        }),
        rule(":root[data-theme-mode=\"light\"] .sidebar-markdown :where(blockquote)", {
            declaration("background", "rgba(0, 0, 0, 0.025)"),
        }),
        rule(".sidebar-markdown :where(blockquote blockquote)", {
            declaration("margin-top", "8px"),
        }),

        comment("── Tables ──"),
        rule(".sidebar-markdown :where(table)", {
            declaration("margin-top", "0.75em"),
            declaration("border-collapse", "collapse"),
            declaration("width", "100%"),
            declaration("font-size", "13px"),
            declaration("display", "block"),
            declaration("overflow-x", "auto"),
        }),
        rule(".sidebar-markdown :where(th, td)", {
            declaration("border", "1px solid var(--border)"),
            declaration("padding", "8px 12px"),
            declaration("text-align", "left"),
            declaration("vertical-align", "top"),
        }),
        rule(".sidebar-markdown :where(th)", {
            declaration("font-weight", "600"),
            declaration("font-size", "12px"),
            declaration("color", "var(--muted)"),
            declaration("background", "var(--secondary)"),
            declaration("text-transform", "uppercase"),
            declaration("letter-spacing", "0.03em"),
        }),
        rule(".sidebar-markdown :where(tbody tr:hover)", {
            declaration("background", "var(--bg-hover)"),
        }),

        comment("── Horizontal rules ──"),
        rule(".sidebar-markdown :where(hr)", {
            declaration("border", "none"),
            declaration("border-top", "1px solid var(--border)"),
            declaration("margin", "1.5em 0"),
        }),

        comment("── Bold / italic ──"),
        rule(".sidebar-markdown :where(strong)", {
            declaration("font-weight", "600"),
            declaration("color", "var(--text-strong)"),
        }),

        comment("── Images ──"),
        rule(".sidebar-markdown .markdown-inline-image", {
            declaration("display", "block"),
            declaration("max-width", "100%"),
            declaration("max-height", "420px"),
            declaration("width", "auto"),
            declaration("height", "auto"),
            declaration("border", "1px solid var(--border)"),
            declaration("border-radius", "var(--radius-md)"),
            declaration("background", "color-mix(in srgb, var(--secondary) 70%, transparent)"),
            declaration("object-fit", "contain"),
            declaration("margin-top", "0.75em"),
        }),

        comment("── Details / summary ──"),
        rule(".sidebar-markdown :where(details)", {
            declaration("margin-top", "0.75em"),
            declaration("border", "1px solid var(--border)"),
            declaration("border-radius", "var(--radius-md)"),
            declaration("background", "var(--bg-elevated)"),
            declaration("overflow", "hidden"),
        }),
        rule(".sidebar-markdown :where(summary)", {
            declaration("cursor", "pointer"),
            declaration("padding", "8px 12px"),
            declaration("font-weight", "500"),
            declaration("font-size", "13px"),
            declaration("user-select", "none"),
            declaration("transition", "background var(--duration-fast) ease"),
        }),
        rule(".sidebar-markdown :where(summary:hover)", {
            declaration("background", "var(--bg-hover)"),
        }),
        rule(".sidebar-markdown :where(details[open] > :not(summary))", {
            declaration("padding", "0 12px 10px"),
        }),

        at_rule("@media (max-width: 768px)", {
            rule(".chat-split-container--open", {
                declaration("position", "fixed"),
                declaration("top", "0"),
                declaration("left", "0"),
                declaration("right", "0"),
                declaration("bottom", "0"),
                declaration("z-index", "1000"),
            }),
            rule(".chat-split-container--open .chat-main", {
                declaration("display", "none", "Hide chat on mobile when sidebar open"),
            }),
            rule(".chat-split-container--open .chat-sidebar", {
                declaration("width", "100%"),
                declaration("min-width", "0"),
                declaration("border-left", "none"),
            }),
        }),
    };

    std::ofstream output(argv[1], std::ios::binary);
    if (!output) {
        return 1;
    }

    for (const Node& node : stylesheet) {
        write_node(output, node, 0);
    }

    return output ? 0 : 1;
}
