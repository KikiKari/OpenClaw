#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "5c3e29a6051d81fa4c1c26aa4a0c02a62353c56b8937c2de6fd2f78ab1a7ff41", "source_sha256": "be7071091b8a4e461f665879c436317756f6591f0bcf132f78e03c8b0bb8eb0d", "target_language": "javascript"}
// grouped.css — portiert nach javascript
// Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/chat/grouped.css
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

const fs = require("node:fs");

const comment = (text) => ({ type: "comment", text });
const rule = (selector, declarations) => ({ type: "rule", selector, declarations });
const atRule = (header, children) => ({ type: "container", header, children });

const document = [
  comment("=============================================\n   GROUPED CHAT LAYOUT (Slack-style)\n   ============================================="),

  comment("Chat Group Layout - default (assistant/other on left)"),
  rule(".chat-group", [
    ["display", "flex"],
    ["gap", "10px"],
    ["align-items", "flex-start"],
    ["margin-bottom", "14px"],
    ["margin-left", "4px"],
    ["margin-right", "16px"],
  ]),

  comment("User messages on right"),
  rule(".chat-group.user", [
    ["flex-direction", "row-reverse"],
    ["justify-content", "flex-start"],
  ]),

  rule(".chat-group-messages", [
    ["display", "flex"],
    ["flex-direction", "column"],
    ["gap", "2px"],
    ["flex", "1 1 auto"],
    ["max-width", "min(900px, 68%)"],
    ["align-items", "flex-start"],
  ]),

  comment("User messages align content right"),
  rule(".chat-group.user .chat-group-messages", [["align-items", "flex-end"]]),
  rule(".chat-group.user .chat-group-footer", [["justify-content", "flex-end"]]),

  comment("Footer at bottom of message group (role + time)"),
  rule(".chat-group-footer", [
    ["display", "flex"],
    ["gap", "8px"],
    ["align-items", "baseline"],
    ["margin-top", "6px"],
  ]),
  rule(".chat-sender-name", [
    ["font-weight", "500"],
    ["font-size", "12px"],
    ["color", "var(--muted)"],
  ]),
  rule(".chat-group-timestamp", [
    ["font-size", "11px"],
    ["color", "var(--muted)"],
    ["opacity", "0.7"],
  ]),

  comment("── Group footer action buttons (TTS, delete) ──"),
  rule(".chat-group-footer button", [
    ["background", "none"],
    ["border", "none"],
    ["cursor", "pointer"],
    ["padding", "4px"],
    ["min-width", "24px"],
    ["min-height", "24px"],
    ["border-radius", "var(--radius-sm, 4px)"],
    ["color", "var(--muted)"],
    ["opacity", "0"],
    ["pointer-events", "none"],
    ["transition", "opacity 120ms ease-out, color 120ms ease-out, background 120ms ease-out"],
    ["display", "inline-flex"],
    ["align-items", "center"],
    ["justify-content", "center"],
  ]),
  rule(".chat-group:hover .chat-group-footer button", [
    ["opacity", "0.6"],
    ["pointer-events", "auto"],
  ]),
  rule(".chat-group-footer button:hover", [
    ["opacity", "1 !important"],
    ["background", "var(--bg-hover, rgba(255, 255, 255, 0.08))"],
  ]),
  rule(".chat-group-footer button svg", [
    ["width", "14px"],
    ["height", "14px"],
    ["fill", "none"],
    ["stroke", "currentColor"],
    ["stroke-width", "2"],
    ["stroke-linecap", "round"],
    ["stroke-linejoin", "round"],
  ]),
  rule(".chat-tts-btn--active", [
    ["opacity", "1 !important"],
    ["pointer-events", "auto !important"],
    ["color", "var(--accent)"],
  ]),
  rule(".chat-group-delete:hover", [["color", "var(--danger) !important"]]),

  comment("Chat divider (e.g., compaction marker)"),
  rule(".chat-divider", [
    ["display", "flex"],
    ["align-items", "center"],
    ["gap", "10px"],
    ["margin", "18px 8px"],
    ["color", "var(--muted)"],
    ["font-size", "11px"],
    ["letter-spacing", "0.08em"],
    ["text-transform", "uppercase"],
    ["user-select", "none"],
  ]),
  rule(".chat-divider__line", [
    ["flex", "1 1 0"],
    ["height", "1px"],
    ["background", "var(--border)"],
    ["opacity", "0.9"],
  ]),
  rule(".chat-divider__label", [
    ["padding", "2px 10px"],
    ["border", "1px solid var(--border)"],
    ["border-radius", "var(--radius-full)"],
    ["background", "rgba(255, 255, 255, 0.02)"],
  ]),

  comment("Avatar Styles"),
  rule(".chat-avatar", [
    ["width", "36px"],
    ["height", "36px"],
    ["border-radius", "var(--radius-md)"],
    ["background", "var(--panel-strong)"],
    ["display", "grid"],
    ["place-items", "center"],
    ["font-weight", "600"],
    ["font-size", "13px"],
    ["flex-shrink", "0"],
    ["align-self", "flex-end"],
    ["margin-bottom", "4px"],
    ["border", "1px solid var(--border)"],
  ]),
  rule(".chat-avatar.user", [
    ["background", "var(--accent-subtle)"],
    ["color", "var(--accent)"],
    ["border-color", "color-mix(in srgb, var(--accent) 20%, transparent)"],
  ]),
  rule(".chat-avatar.assistant", [
    ["background", "var(--secondary)"],
    ["color", "var(--muted)"],
  ]),
  rule(".chat-avatar.other", [
    ["background", "var(--secondary)"],
    ["color", "var(--muted)"],
  ]),
  rule(".chat-avatar.tool", [
    ["background", "var(--secondary)"],
    ["color", "var(--muted)"],
  ]),

  comment("Image avatar support"),
  rule("img.chat-avatar", [
    ["display", "block"],
    ["object-fit", "cover"],
    ["object-position", "center"],
  ]),

  comment("Minimal Bubble Design - dynamic width based on content"),
  rule(".chat-bubble", [
    ["position", "relative"],
    ["display", "block"],
    ["border", "1px solid var(--border)"],
    ["background", "var(--card)"],
    ["border-radius", "var(--radius-lg)"],
    ["padding", "10px 14px"],
    ["box-shadow", "none"],
    ["transition", "background var(--duration-fast) ease-out, border-color var(--duration-fast) ease-out"],
    ["width", "auto"],
    ["max-width", "100%"],
    ["box-sizing", "border-box"],
    ["word-wrap", "break-word"],
  ]),
  rule(".chat-bubble.has-copy", [["padding-right", "70px"]]),
  rule(".chat-bubble-actions", [
    ["position", "absolute"],
    ["top", "6px"],
    ["right", "8px"],
    ["display", "flex"],
    ["gap", "4px"],
    ["opacity", "0"],
    ["pointer-events", "none"],
    ["transition", "opacity 120ms ease-out"],
  ]),
  rule(".chat-bubble:hover .chat-bubble-actions", [
    ["opacity", "1"],
    ["pointer-events", "auto"],
  ]),
  atRule("@media (hover: none)", [
    rule(".chat-bubble-actions", [
      ["opacity", "1"],
      ["pointer-events", "auto"],
    ]),
  ]),
  rule(".chat-copy-btn,\n.chat-expand-btn", [
    ["background", "var(--bg)"],
    ["color", "var(--muted)"],
  ]),
  rule(".chat-copy-btn__icon", [
    ["display", "inline-flex"],
    ["width", "14px"],
    ["height", "14px"],
    ["position", "relative"],
  ]),
  rule(".chat-copy-btn__icon svg,\n.chat-expand-btn__icon svg", [
    ["width", "14px"],
    ["height", "14px"],
  ]),
  rule(".chat-copy-btn__icon-copy,\n.chat-copy-btn__icon-check", [
    ["position", "absolute"],
    ["top", "0"],
    ["left", "0"],
    ["transition", "opacity 150ms ease"],
  ]),
  rule(".chat-copy-btn__icon-check", [["opacity", "0"]]),
  rule('.chat-copy-btn[data-copied="1"] .chat-copy-btn__icon-copy', [["opacity", "0"]]),
  rule('.chat-copy-btn[data-copied="1"] .chat-copy-btn__icon-check', [["opacity", "1"]]),
  rule('.chat-copy-btn[data-copying="1"]', [
    ["opacity", "0"],
    ["pointer-events", "none"],
  ]),
  rule('.chat-copy-btn[data-error="1"]', [
    ["border-color", "var(--danger-subtle)"],
    ["background", "var(--danger-subtle)"],
    ["color", "var(--danger)"],
  ]),
  rule('.chat-copy-btn[data-copied="1"]', [
    ["border-color", "var(--ok-subtle)"],
    ["background", "var(--ok-subtle)"],
    ["color", "var(--ok)"],
  ]),
  rule(".chat-copy-btn:focus-visible,\n.chat-expand-btn:focus-visible", [
    ["outline", "2px solid var(--accent)"],
    ["outline-offset", "2px"],
  ]),
  rule(".chat-expand-btn__icon", [
    ["display", "inline-flex"],
    ["width", "14px"],
    ["height", "14px"],
  ]),

  comment("Light mode: restore borders"),
  rule(':root[data-theme-mode="light"] .chat-bubble', [
    ["border-color", "var(--border)"],
    ["box-shadow", "inset 0 1px 0 var(--card-highlight)"],
  ]),
  rule(".chat-bubble:hover", [["background", "var(--bg-hover)"]]),

  comment("User bubbles have different styling"),
  rule(".chat-group.user .chat-bubble", [
    ["background", "var(--accent-subtle)"],
    ["border-color", "transparent"],
  ]),
  rule(':root[data-theme-mode="light"] .chat-group.user .chat-bubble', [
    ["border-color", "color-mix(in srgb, var(--accent) 20%, transparent)"],
    ["background", "var(--accent-subtle)"],
  ]),
  rule(".chat-group.user .chat-bubble:hover", [
    ["background", "color-mix(in srgb, var(--accent) 20%, transparent)"],
  ]),

  comment("Streaming animation"),
  rule(".chat-bubble.streaming", [["animation", "pulsing-border 1.5s ease-out infinite"]]),
  atRule("@keyframes pulsing-border", [
    rule("0%,\n100%", [["border-color", "var(--border)"]]),
    rule("50%", [["border-color", "var(--accent)"]]),
  ]),

  comment("Fade-in animation for new messages"),
  rule(".chat-bubble.fade-in", [["animation", "fade-in 200ms ease-out"]]),
  atRule("@keyframes fade-in", [
    rule("from", [
      ["opacity", "0"],
      ["transform", "translateY(4px)"],
    ]),
    rule("to", [
      ["opacity", "1"],
      ["transform", "translateY(0)"],
    ]),
  ]),

  comment("── Message metadata (tokens, cost, model, context %) ──"),
  rule(".msg-meta", [
    ["display", "inline-flex"],
    ["align-items", "center"],
    ["gap", "8px"],
    ["font-size", "11px"],
    ["line-height", "1"],
    ["color", "var(--muted)"],
    ["margin-top", "4px"],
    ["flex-wrap", "wrap"],
  ]),
  rule(".msg-meta__tokens,\n.msg-meta__cache,\n.msg-meta__cost,\n.msg-meta__ctx,\n.msg-meta__model", [
    ["display", "inline-flex"],
    ["align-items", "center"],
    ["gap", "2px"],
    ["white-space", "nowrap"],
  ]),
  rule(".msg-meta__model", [
    ["background", "var(--bg-hover, rgba(255, 255, 255, 0.06))"],
    ["padding", "1px 6px"],
    ["border-radius", "var(--radius-sm, 4px)"],
    ["font-family", "var(--font-mono, monospace)"],
  ]),
  rule(".msg-meta__cost", [["color", "var(--ok)"]]),
  rule(".msg-meta__ctx--warn", [["color", "var(--warn)"]]),
  rule(".msg-meta__ctx--danger", [["color", "var(--danger)"]]),

  comment("── Delete confirmation popover ──"),
  rule(".chat-delete-wrap", [
    ["position", "relative"],
    ["display", "inline-flex"],
  ]),
  rule(".chat-delete-confirm", [
    ["position", "absolute"],
    ["bottom", "calc(100% + 6px)"],
    ["background", "var(--card, #1a1a1a)"],
    ["border", "1px solid var(--border, rgba(255, 255, 255, 0.1))"],
    ["border-radius", "var(--radius-md, 8px)"],
    ["padding", "12px"],
    ["min-width", "200px"],
    ["max-width", "calc(100vw - 48px)"],
    ["box-shadow", "0 8px 24px rgba(0, 0, 0, 0.4)"],
    ["z-index", "100"],
    ["animation", "scale-in 0.15s ease-out"],
  ]),
  rule(".chat-delete-confirm--left", [["right", "0"]]),
  rule(".chat-delete-confirm--right", [["left", "0"]]),
  rule(".chat-delete-confirm__text", [
    ["margin", "0 0 8px"],
    ["font-size", "13px"],
    ["font-weight", "500"],
    ["color", "var(--fg, #fff)"],
  ]),
  rule(".chat-delete-confirm__remember", [
    ["display", "flex"],
    ["align-items", "center"],
    ["gap", "6px"],
    ["font-size", "11px"],
    ["color", "var(--muted, #888)"],
    ["margin-bottom", "10px"],
    ["cursor", "pointer"],
    ["user-select", "none"],
  ]),
  rule(".chat-delete-confirm__check", [
    ["width", "14px"],
    ["height", "14px"],
    ["accent-color", "var(--accent)"],
    ["cursor", "pointer"],
  ]),
  rule(".chat-delete-confirm__actions", [
    ["display", "flex"],
    ["gap", "6px"],
    ["justify-content", "flex-end"],
  ]),
  rule(".chat-delete-confirm__cancel,\n.chat-delete-confirm__yes", [
    ["border", "none"],
    ["border-radius", "var(--radius-sm, 4px)"],
    ["padding", "4px 12px"],
    ["font-size", "12px"],
    ["font-weight", "500"],
    ["cursor", "pointer"],
    ["transition", "background 120ms ease-out"],
  ]),
  rule(".chat-delete-confirm__cancel", [
    ["background", "var(--bg-hover, rgba(255, 255, 255, 0.08))"],
    ["color", "var(--muted, #888)"],
  ]),
  rule(".chat-delete-confirm__cancel:hover", [
    ["background", "rgba(255, 255, 255, 0.12)"],
  ]),
  rule(".chat-delete-confirm__yes", [
    ["background", "var(--danger)"],
    ["color", "#fff"],
  ]),
  rule(".chat-delete-confirm__yes:hover", [["background", "#dc2626"]]),

  atRule("@media (max-width: 768px)", [
    rule(".chat-group", [
      ["margin-left", "0"],
      ["margin-right", "0"],
    ]),
    rule(".chat-group-messages", [["max-width", "82%"]]),
  ]),

  atRule("@media (max-width: 400px)", [
    rule(".chat-group-messages", [["max-width", "100%"]]),
    rule(".chat-avatar,\nimg.chat-avatar", [["display", "none"]]),
  ]),
];

function render(nodes, depth = 0) {
  const indent = "  ".repeat(depth);
  const output = [];

  for (const node of nodes) {
    if (node.type === "comment") {
      const lines = node.text.split("\n");
      output.push(`${indent}/* ${lines[0]}`);
      for (const line of lines.slice(1)) {
        output.push(`${indent}${line}`);
      }
      output.push(`${indent} */`);
      continue;
    }

    if (node.type === "rule") {
      output.push(`${indent}${node.selector} {`);
      for (const [property, value] of node.declarations) {
        output.push(`${indent}  ${property}: ${value};`);
      }
      output.push(`${indent}}`);
      continue;
    }

    output.push(`${indent}${node.header} {`);
    output.push(render(node.children, depth + 1));
    output.push(`${indent}}`);
  }

  return output.filter((line) => line !== "").join("\n");
}

const outputPath = process.argv[2];
if (!outputPath) {
  console.error("Usage: node grouped.js <output-file>");
  process.exitCode = 1;
} else {
  fs.writeFileSync(outputPath, `${render(document)}\n`, "utf8");
}
