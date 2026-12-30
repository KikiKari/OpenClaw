// abstraction-provenance: {"artifact_sha256": "555e056e69c16f495b18c62a2256227fda25b1bd9882c31893779e0c2a73179c", "source_sha256": "be7071091b8a4e461f665879c436317756f6591f0bcf132f78e03c8b0bb8eb0d", "target_language": "go"}
// grouped.css — portiert nach go
// Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/chat/grouped.css
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"fmt"
	"os"
	"strings"
)

type Declaration struct {
	Property string
	Value    string
}

type Node struct {
	Kind     string
	Text     string
	Decls    []Declaration
	Children []Node
}

func comment(text string) Node {
	return Node{Kind: "comment", Text: text}
}

func rule(selector string, declarations ...Declaration) Node {
	return Node{Kind: "rule", Text: selector, Decls: declarations}
}

func atRule(header string, children ...Node) Node {
	return Node{Kind: "at", Text: header, Children: children}
}

func declarations(pairs ...string) []Declaration {
	if len(pairs)%2 != 0 {
		panic("declarations require property/value pairs")
	}
	result := make([]Declaration, 0, len(pairs)/2)
	for i := 0; i < len(pairs); i += 2 {
		result = append(result, Declaration{Property: pairs[i], Value: pairs[i+1]})
	}
	return result
}

func d(pairs ...string) []Declaration {
	return declarations(pairs...)
}

func renderNode(builder *strings.Builder, node Node, depth int) {
	indent := strings.Repeat("  ", depth)

	switch node.Kind {
	case "comment":
		builder.WriteString(indent)
		builder.WriteString("/* ")
		builder.WriteString(node.Text)
		builder.WriteString(" */\n")
	case "rule":
		builder.WriteString(indent)
		builder.WriteString(node.Text)
		builder.WriteString(" {\n")
		for _, declaration := range node.Decls {
			builder.WriteString(strings.Repeat("  ", depth+1))
			builder.WriteString(declaration.Property)
			builder.WriteString(": ")
			builder.WriteString(declaration.Value)
			builder.WriteString(";\n")
		}
		builder.WriteString(indent)
		builder.WriteString("}\n")
	case "at":
		builder.WriteString(indent)
		builder.WriteString(node.Text)
		builder.WriteString(" {\n")
		for _, child := range node.Children {
			renderNode(builder, child, depth+1)
		}
		builder.WriteString(indent)
		builder.WriteString("}\n")
	}
}

func document() []Node {
	return []Node{
		comment("=============================================\n   GROUPED CHAT LAYOUT (Slack-style)\n   ============================================="),

		comment("Chat Group Layout - default (assistant/other on left)"),
		rule(".chat-group", d(
			"display", "flex",
			"gap", "10px",
			"align-items", "flex-start",
			"margin-bottom", "14px",
			"margin-left", "4px",
			"margin-right", "16px",
		)...),

		comment("User messages on right"),
		rule(".chat-group.user", d(
			"flex-direction", "row-reverse",
			"justify-content", "flex-start",
		)...),

		rule(".chat-group-messages", d(
			"display", "flex",
			"flex-direction", "column",
			"gap", "2px",
			"flex", "1 1 auto",
			"max-width", "min(900px, 68%)",
			"align-items", "flex-start",
		)...),

		comment("User messages align content right"),
		rule(".chat-group.user .chat-group-messages", d(
			"align-items", "flex-end",
		)...),
		rule(".chat-group.user .chat-group-footer", d(
			"justify-content", "flex-end",
		)...),

		comment("Footer at bottom of message group (role + time)"),
		rule(".chat-group-footer", d(
			"display", "flex",
			"gap", "8px",
			"align-items", "baseline",
			"margin-top", "6px",
		)...),
		rule(".chat-sender-name", d(
			"font-weight", "500",
			"font-size", "12px",
			"color", "var(--muted)",
		)...),
		rule(".chat-group-timestamp", d(
			"font-size", "11px",
			"color", "var(--muted)",
			"opacity", "0.7",
		)...),

		comment("── Group footer action buttons (TTS, delete) ──"),
		rule(".chat-group-footer button", d(
			"background", "none",
			"border", "none",
			"cursor", "pointer",
			"padding", "4px",
			"min-width", "24px",
			"min-height", "24px",
			"border-radius", "var(--radius-sm, 4px)",
			"color", "var(--muted)",
			"opacity", "0",
			"pointer-events", "none",
			"transition", "opacity 120ms ease-out, color 120ms ease-out, background 120ms ease-out",
			"display", "inline-flex",
			"align-items", "center",
			"justify-content", "center",
		)...),
		rule(".chat-group:hover .chat-group-footer button", d(
			"opacity", "0.6",
			"pointer-events", "auto",
		)...),
		rule(".chat-group-footer button:hover", d(
			"opacity", "1 !important",
			"background", "var(--bg-hover, rgba(255, 255, 255, 0.08))",
		)...),
		rule(".chat-group-footer button svg", d(
			"width", "14px",
			"height", "14px",
			"fill", "none",
			"stroke", "currentColor",
			"stroke-width", "2",
			"stroke-linecap", "round",
			"stroke-linejoin", "round",
		)...),
		rule(".chat-tts-btn--active", d(
			"opacity", "1 !important",
			"pointer-events", "auto !important",
			"color", "var(--accent)",
		)...),
		rule(".chat-group-delete:hover", d(
			"color", "var(--danger) !important",
		)...),

		comment("Chat divider (e.g., compaction marker)"),
		rule(".chat-divider", d(
			"display", "flex",
			"align-items", "center",
			"gap", "10px",
			"margin", "18px 8px",
			"color", "var(--muted)",
			"font-size", "11px",
			"letter-spacing", "0.08em",
			"text-transform", "uppercase",
			"user-select", "none",
		)...),
		rule(".chat-divider__line", d(
			"flex", "1 1 0",
			"height", "1px",
			"background", "var(--border)",
			"opacity", "0.9",
		)...),
		rule(".chat-divider__label", d(
			"padding", "2px 10px",
			"border", "1px solid var(--border)",
			"border-radius", "var(--radius-full)",
			"background", "rgba(255, 255, 255, 0.02)",
		)...),

		comment("Avatar Styles"),
		rule(".chat-avatar", d(
			"width", "36px",
			"height", "36px",
			"border-radius", "var(--radius-md)",
			"background", "var(--panel-strong)",
			"display", "grid",
			"place-items", "center",
			"font-weight", "600",
			"font-size", "13px",
			"flex-shrink", "0",
			"align-self", "flex-end",
			"margin-bottom", "4px",
			"border", "1px solid var(--border)",
		)...),
		rule(".chat-avatar.user", d(
			"background", "var(--accent-subtle)",
			"color", "var(--accent)",
			"border-color", "color-mix(in srgb, var(--accent) 20%, transparent)",
		)...),
		rule(".chat-avatar.assistant", d(
			"background", "var(--secondary)",
			"color", "var(--muted)",
		)...),
		rule(".chat-avatar.other", d(
			"background", "var(--secondary)",
			"color", "var(--muted)",
		)...),
		rule(".chat-avatar.tool", d(
			"background", "var(--secondary)",
			"color", "var(--muted)",
		)...),

		comment("Image avatar support"),
		rule("img.chat-avatar", d(
			"display", "block",
			"object-fit", "cover",
			"object-position", "center",
		)...),

		comment("Minimal Bubble Design - dynamic width based on content"),
		rule(".chat-bubble", d(
			"position", "relative",
			"display", "block",
			"border", "1px solid var(--border)",
			"background", "var(--card)",
			"border-radius", "var(--radius-lg)",
			"padding", "10px 14px",
			"box-shadow", "none",
			"transition", "background var(--duration-fast) ease-out, border-color var(--duration-fast) ease-out",
			"width", "auto",
			"max-width", "100%",
			"box-sizing", "border-box",
			"word-wrap", "break-word",
		)...),
		rule(".chat-bubble.has-copy", d(
			"padding-right", "70px",
		)...),
		rule(".chat-bubble-actions", d(
			"position", "absolute",
			"top", "6px",
			"right", "8px",
			"display", "flex",
			"gap", "4px",
			"opacity", "0",
			"pointer-events", "none",
			"transition", "opacity 120ms ease-out",
		)...),
		rule(".chat-bubble:hover .chat-bubble-actions", d(
			"opacity", "1",
			"pointer-events", "auto",
		)...),
		atRule("@media (hover: none)",
			rule(".chat-bubble-actions", d(
				"opacity", "1",
				"pointer-events", "auto",
			)...),
		),
		rule(".chat-copy-btn,\n.chat-expand-btn", d(
			"background", "var(--bg)",
			"color", "var(--muted)",
		)...),
		rule(".chat-copy-btn__icon", d(
			"display", "inline-flex",
			"width", "14px",
			"height", "14px",
			"position", "relative",
		)...),
		rule(".chat-copy-btn__icon svg,\n.chat-expand-btn__icon svg", d(
			"width", "14px",
			"height", "14px",
		)...),
		rule(".chat-copy-btn__icon-copy,\n.chat-copy-btn__icon-check", d(
			"position", "absolute",
			"top", "0",
			"left", "0",
			"transition", "opacity 150ms ease",
		)...),
		rule(".chat-copy-btn__icon-check", d(
			"opacity", "0",
		)...),
		rule(".chat-copy-btn[data-copied=\"1\"] .chat-copy-btn__icon-copy", d(
			"opacity", "0",
		)...),
		rule(".chat-copy-btn[data-copied=\"1\"] .chat-copy-btn__icon-check", d(
			"opacity", "1",
		)...),
		rule(".chat-copy-btn[data-copying=\"1\"]", d(
			"opacity", "0",
			"pointer-events", "none",
		)...),
		rule(".chat-copy-btn[data-error=\"1\"]", d(
			"border-color", "var(--danger-subtle)",
			"background", "var(--danger-subtle)",
			"color", "var(--danger)",
		)...),
		rule(".chat-copy-btn[data-copied=\"1\"]", d(
			"border-color", "var(--ok-subtle)",
			"background", "var(--ok-subtle)",
			"color", "var(--ok)",
		)...),
		rule(".chat-copy-btn:focus-visible,\n.chat-expand-btn:focus-visible", d(
			"outline", "2px solid var(--accent)",
			"outline-offset", "2px",
		)...),
		rule(".chat-expand-btn__icon", d(
			"display", "inline-flex",
			"width", "14px",
			"height", "14px",
		)...),

		comment("Light mode: restore borders"),
		rule(":root[data-theme-mode=\"light\"] .chat-bubble", d(
			"border-color", "var(--border)",
			"box-shadow", "inset 0 1px 0 var(--card-highlight)",
		)...),
		rule(".chat-bubble:hover", d(
			"background", "var(--bg-hover)",
		)...),

		comment("User bubbles have different styling"),
		rule(".chat-group.user .chat-bubble", d(
			"background", "var(--accent-subtle)",
			"border-color", "transparent",
		)...),
		rule(":root[data-theme-mode=\"light\"] .chat-group.user .chat-bubble", d(
			"border-color", "color-mix(in srgb, var(--accent) 20%, transparent)",
			"background", "var(--accent-subtle)",
		)...),
		rule(".chat-group.user .chat-bubble:hover", d(
			"background", "color-mix(in srgb, var(--accent) 20%, transparent)",
		)...),

		comment("Streaming animation"),
		rule(".chat-bubble.streaming", d(
			"animation", "pulsing-border 1.5s ease-out infinite",
		)...),
		atRule("@keyframes pulsing-border",
			rule("0%,\n100%", d(
				"border-color", "var(--border)",
			)...),
			rule("50%", d(
				"border-color", "var(--accent)",
			)...),
		),

		comment("Fade-in animation for new messages"),
		rule(".chat-bubble.fade-in", d(
			"animation", "fade-in 200ms ease-out",
		)...),
		atRule("@keyframes fade-in",
			rule("from", d(
				"opacity", "0",
				"transform", "translateY(4px)",
			)...),
			rule("to", d(
				"opacity", "1",
				"transform", "translateY(0)",
			)...),
		),

		comment("── Message metadata (tokens, cost, model, context %) ──"),
		rule(".msg-meta", d(
			"display", "inline-flex",
			"align-items", "center",
			"gap", "8px",
			"font-size", "11px",
			"line-height", "1",
			"color", "var(--muted)",
			"margin-top", "4px",
			"flex-wrap", "wrap",
		)...),
		rule(".msg-meta__tokens,\n.msg-meta__cache,\n.msg-meta__cost,\n.msg-meta__ctx,\n.msg-meta__model", d(
			"display", "inline-flex",
			"align-items", "center",
			"gap", "2px",
			"white-space", "nowrap",
		)...),
		rule(".msg-meta__model", d(
			"background", "var(--bg-hover, rgba(255, 255, 255, 0.06))",
			"padding", "1px 6px",
			"border-radius", "var(--radius-sm, 4px)",
			"font-family", "var(--font-mono, monospace)",
		)...),
		rule(".msg-meta__cost", d(
			"color", "var(--ok)",
		)...),
		rule(".msg-meta__ctx--warn", d(
			"color", "var(--warn)",
		)...),
		rule(".msg-meta__ctx--danger", d(
			"color", "var(--danger)",
		)...),

		comment("── Delete confirmation popover ──"),
		rule(".chat-delete-wrap", d(
			"position", "relative",
			"display", "inline-flex",
		)...),
		rule(".chat-delete-confirm", d(
			"position", "absolute",
			"bottom", "calc(100% + 6px)",
			"background", "var(--card, #1a1a1a)",
			"border", "1px solid var(--border, rgba(255, 255, 255, 0.1))",
			"border-radius", "var(--radius-md, 8px)",
			"padding", "12px",
			"min-width", "200px",
			"max-width", "calc(100vw - 48px)",
			"box-shadow", "0 8px 24px rgba(0, 0, 0, 0.4)",
			"z-index", "100",
			"animation", "scale-in 0.15s ease-out",
		)...),
		rule(".chat-delete-confirm--left", d(
			"right", "0",
		)...),
		rule(".chat-delete-confirm--right", d(
			"left", "0",
		)...),
		rule(".chat-delete-confirm__text", d(
			"margin", "0 0 8px",
			"font-size", "13px",
			"font-weight", "500",
			"color", "var(--fg, #fff)",
		)...),
		rule(".chat-delete-confirm__remember", d(
			"display", "flex",
			"align-items", "center",
			"gap", "6px",
			"font-size", "11px",
			"color", "var(--muted, #888)",
			"margin-bottom", "10px",
			"cursor", "pointer",
			"user-select", "none",
		)...),
		rule(".chat-delete-confirm__check", d(
			"width", "14px",
			"height", "14px",
			"accent-color", "var(--accent)",
			"cursor", "pointer",
		)...),
		rule(".chat-delete-confirm__actions", d(
			"display", "flex",
			"gap", "6px",
			"justify-content", "flex-end",
		)...),
		rule(".chat-delete-confirm__cancel,\n.chat-delete-confirm__yes", d(
			"border", "none",
			"border-radius", "var(--radius-sm, 4px)",
			"padding", "4px 12px",
			"font-size", "12px",
			"font-weight", "500",
			"cursor", "pointer",
			"transition", "background 120ms ease-out",
		)...),
		rule(".chat-delete-confirm__cancel", d(
			"background", "var(--bg-hover, rgba(255, 255, 255, 0.08))",
			"color", "var(--muted, #888)",
		)...),
		rule(".chat-delete-confirm__cancel:hover", d(
			"background", "rgba(255, 255, 255, 0.12)",
		)...),
		rule(".chat-delete-confirm__yes", d(
			"background", "var(--danger)",
			"color", "#fff",
		)...),
		rule(".chat-delete-confirm__yes:hover", d(
			"background", "#dc2626",
		)...),

		atRule("@media (max-width: 768px)",
			rule(".chat-group", d(
				"margin-left", "0",
				"margin-right", "0",
			)...),
			rule(".chat-group-messages", d(
				"max-width", "82%",
			)...),
		),
		atRule("@media (max-width: 400px)",
			rule(".chat-group-messages", d(
				"max-width", "100%",
			)...),
			rule(".chat-avatar,\nimg.chat-avatar", d(
				"display", "none",
			)...),
		),
	}
}

func main() {
	if len(os.Args) != 2 {
		fmt.Fprintln(os.Stderr, "usage: grouped <output.css>")
		os.Exit(2)
	}

	var builder strings.Builder
	for _, node := range document() {
		renderNode(&builder, node, 0)
		builder.WriteByte('\n')
	}

	if err := os.WriteFile(os.Args[1], []byte(builder.String()), 0644); err != nil {
		fmt.Fprintf(os.Stderr, "cannot write %s: %v\n", os.Args[1], err)
		os.Exit(1)
	}
}
