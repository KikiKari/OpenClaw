#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "399ff947c0d6d76b33a8e6f7796f64b28af84206978843e8f87759af4e364802", "source_sha256": "be7071091b8a4e461f665879c436317756f6591f0bcf132f78e03c8b0bb8eb0d", "target_language": "lua"}
-- grouped.css — portiert nach lua
-- Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/chat/grouped.css
-- Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

local nodes = {}

local function comment(text)
  nodes[#nodes + 1] = { kind = "comment", text = text }
end

local function rule(selector, declarations)
  nodes[#nodes + 1] = {
    kind = "rule",
    selector = selector,
    declarations = declarations
  }
end

local function at_rule(header, children)
  nodes[#nodes + 1] = {
    kind = "at-rule",
    header = header,
    children = children
  }
end

local function make_rule(selector, declarations)
  return {
    kind = "rule",
    selector = selector,
    declarations = declarations
  }
end

comment("=============================================\n   GROUPED CHAT LAYOUT (Slack-style)\n   =============================================")
comment("Chat Group Layout - default (assistant/other on left)")
rule(".chat-group", {
  {"display", "flex"},
  {"gap", "10px"},
  {"align-items", "flex-start"},
  {"margin-bottom", "14px"},
  {"margin-left", "4px"},
  {"margin-right", "16px"}
})

comment("User messages on right")
rule(".chat-group.user", {
  {"flex-direction", "row-reverse"},
  {"justify-content", "flex-start"}
})

rule(".chat-group-messages", {
  {"display", "flex"},
  {"flex-direction", "column"},
  {"gap", "2px"},
  {"flex", "1 1 auto"},
  {"max-width", "min(900px, 68%)"},
  {"align-items", "flex-start"}
})

comment("User messages align content right")
rule(".chat-group.user .chat-group-messages", {
  {"align-items", "flex-end"}
})

rule(".chat-group.user .chat-group-footer", {
  {"justify-content", "flex-end"}
})

comment("Footer at bottom of message group (role + time)")
rule(".chat-group-footer", {
  {"display", "flex"},
  {"gap", "8px"},
  {"align-items", "baseline"},
  {"margin-top", "6px"}
})

rule(".chat-sender-name", {
  {"font-weight", "500"},
  {"font-size", "12px"},
  {"color", "var(--muted)"}
})

rule(".chat-group-timestamp", {
  {"font-size", "11px"},
  {"color", "var(--muted)"},
  {"opacity", "0.7"}
})

comment("── Group footer action buttons (TTS, delete) ──")
rule(".chat-group-footer button", {
  {"background", "none"},
  {"border", "none"},
  {"cursor", "pointer"},
  {"padding", "4px"},
  {"min-width", "24px"},
  {"min-height", "24px"},
  {"border-radius", "var(--radius-sm, 4px)"},
  {"color", "var(--muted)"},
  {"opacity", "0"},
  {"pointer-events", "none"},
  {"transition", "opacity 120ms ease-out, color 120ms ease-out, background 120ms ease-out"},
  {"display", "inline-flex"},
  {"align-items", "center"},
  {"justify-content", "center"}
})

rule(".chat-group:hover .chat-group-footer button", {
  {"opacity", "0.6"},
  {"pointer-events", "auto"}
})

rule(".chat-group-footer button:hover", {
  {"opacity", "1 !important"},
  {"background", "var(--bg-hover, rgba(255, 255, 255, 0.08))"}
})

rule(".chat-group-footer button svg", {
  {"width", "14px"},
  {"height", "14px"},
  {"fill", "none"},
  {"stroke", "currentColor"},
  {"stroke-width", "2"},
  {"stroke-linecap", "round"},
  {"stroke-linejoin", "round"}
})

rule(".chat-tts-btn--active", {
  {"opacity", "1 !important"},
  {"pointer-events", "auto !important"},
  {"color", "var(--accent)"}
})

rule(".chat-group-delete:hover", {
  {"color", "var(--danger) !important"}
})

comment("Chat divider (e.g., compaction marker)")
rule(".chat-divider", {
  {"display", "flex"},
  {"align-items", "center"},
  {"gap", "10px"},
  {"margin", "18px 8px"},
  {"color", "var(--muted)"},
  {"font-size", "11px"},
  {"letter-spacing", "0.08em"},
  {"text-transform", "uppercase"},
  {"user-select", "none"}
})

rule(".chat-divider__line", {
  {"flex", "1 1 0"},
  {"height", "1px"},
  {"background", "var(--border)"},
  {"opacity", "0.9"}
})

rule(".chat-divider__label", {
  {"padding", "2px 10px"},
  {"border", "1px solid var(--border)"},
  {"border-radius", "var(--radius-full)"},
  {"background", "rgba(255, 255, 255, 0.02)"}
})

comment("Avatar Styles")
rule(".chat-avatar", {
  {"width", "36px"},
  {"height", "36px"},
  {"border-radius", "var(--radius-md)"},
  {"background", "var(--panel-strong)"},
  {"display", "grid"},
  {"place-items", "center"},
  {"font-weight", "600"},
  {"font-size", "13px"},
  {"flex-shrink", "0"},
  {"align-self", "flex-end"},
  {"margin-bottom", "4px"},
  {"border", "1px solid var(--border)"}
})

rule(".chat-avatar.user", {
  {"background", "var(--accent-subtle)"},
  {"color", "var(--accent)"},
  {"border-color", "color-mix(in srgb, var(--accent) 20%, transparent)"}
})

rule(".chat-avatar.assistant", {
  {"background", "var(--secondary)"},
  {"color", "var(--muted)"}
})

rule(".chat-avatar.other", {
  {"background", "var(--secondary)"},
  {"color", "var(--muted)"}
})

rule(".chat-avatar.tool", {
  {"background", "var(--secondary)"},
  {"color", "var(--muted)"}
})

comment("Image avatar support")
rule("img.chat-avatar", {
  {"display", "block"},
  {"object-fit", "cover"},
  {"object-position", "center"}
})

comment("Minimal Bubble Design - dynamic width based on content")
rule(".chat-bubble", {
  {"position", "relative"},
  {"display", "block"},
  {"border", "1px solid var(--border)"},
  {"background", "var(--card)"},
  {"border-radius", "var(--radius-lg)"},
  {"padding", "10px 14px"},
  {"box-shadow", "none"},
  {"transition", "background var(--duration-fast) ease-out, border-color var(--duration-fast) ease-out"},
  {"width", "auto"},
  {"max-width", "100%"},
  {"box-sizing", "border-box"},
  {"word-wrap", "break-word"}
})

rule(".chat-bubble.has-copy", {
  {"padding-right", "70px"}
})

rule(".chat-bubble-actions", {
  {"position", "absolute"},
  {"top", "6px"},
  {"right", "8px"},
  {"display", "flex"},
  {"gap", "4px"},
  {"opacity", "0"},
  {"pointer-events", "none"},
  {"transition", "opacity 120ms ease-out"}
})

rule(".chat-bubble:hover .chat-bubble-actions", {
  {"opacity", "1"},
  {"pointer-events", "auto"}
})

at_rule("@media (hover: none)", {
  make_rule(".chat-bubble-actions", {
    {"opacity", "1"},
    {"pointer-events", "auto"}
  })
})

rule(".chat-copy-btn,\n.chat-expand-btn", {
  {"background", "var(--bg)"},
  {"color", "var(--muted)"}
})

rule(".chat-copy-btn__icon", {
  {"display", "inline-flex"},
  {"width", "14px"},
  {"height", "14px"},
  {"position", "relative"}
})

rule(".chat-copy-btn__icon svg,\n.chat-expand-btn__icon svg", {
  {"width", "14px"},
  {"height", "14px"}
})

rule(".chat-copy-btn__icon-copy,\n.chat-copy-btn__icon-check", {
  {"position", "absolute"},
  {"top", "0"},
  {"left", "0"},
  {"transition", "opacity 150ms ease"}
})

rule(".chat-copy-btn__icon-check", {
  {"opacity", "0"}
})

rule('.chat-copy-btn[data-copied="1"] .chat-copy-btn__icon-copy', {
  {"opacity", "0"}
})

rule('.chat-copy-btn[data-copied="1"] .chat-copy-btn__icon-check', {
  {"opacity", "1"}
})

rule('.chat-copy-btn[data-copying="1"]', {
  {"opacity", "0"},
  {"pointer-events", "none"}
})

rule('.chat-copy-btn[data-error="1"]', {
  {"border-color", "var(--danger-subtle)"},
  {"background", "var(--danger-subtle)"},
  {"color", "var(--danger)"}
})

rule('.chat-copy-btn[data-copied="1"]', {
  {"border-color", "var(--ok-subtle)"},
  {"background", "var(--ok-subtle)"},
  {"color", "var(--ok)"}
})

rule(".chat-copy-btn:focus-visible,\n.chat-expand-btn:focus-visible", {
  {"outline", "2px solid var(--accent)"},
  {"outline-offset", "2px"}
})

rule(".chat-expand-btn__icon", {
  {"display", "inline-flex"},
  {"width", "14px"},
  {"height", "14px"}
})

comment("Light mode: restore borders")
at_rule(':root[data-theme-mode="light"]', {
  make_rule(".chat-bubble", {
    {"border-color", "var(--border)"},
    {"box-shadow", "inset 0 1px 0 var(--card-highlight)"}
  })
})

rule(".chat-bubble:hover", {
  {"background", "var(--bg-hover)"}
})

comment("User bubbles have different styling")
rule(".chat-group.user .chat-bubble", {
  {"background", "var(--accent-subtle)"},
  {"border-color", "transparent"}
})

at_rule(':root[data-theme-mode="light"]', {
  make_rule(".chat-group.user .chat-bubble", {
    {"border-color", "color-mix(in srgb, var(--accent) 20%, transparent)"},
    {"background", "var(--accent-subtle)"}
  })
})

rule(".chat-group.user .chat-bubble:hover", {
  {"background", "color-mix(in srgb, var(--accent) 20%, transparent)"}
})

comment("Streaming animation")
rule(".chat-bubble.streaming", {
  {"animation", "pulsing-border 1.5s ease-out infinite"}
})

at_rule("@keyframes pulsing-border", {
  make_rule("0%,\n100%", {
    {"border-color", "var(--border)"}
  }),
  make_rule("50%", {
    {"border-color", "var(--accent)"}
  })
})

comment("Fade-in animation for new messages")
rule(".chat-bubble.fade-in", {
  {"animation", "fade-in 200ms ease-out"}
})

at_rule("@keyframes fade-in", {
  make_rule("from", {
    {"opacity", "0"},
    {"transform", "translateY(4px)"}
  }),
  make_rule("to", {
    {"opacity", "1"},
    {"transform", "translateY(0)"}
  })
})

comment("── Message metadata (tokens, cost, model, context %) ──")
rule(".msg-meta", {
  {"display", "inline-flex"},
  {"align-items", "center"},
  {"gap", "8px"},
  {"font-size", "11px"},
  {"line-height", "1"},
  {"color", "var(--muted)"},
  {"margin-top", "4px"},
  {"flex-wrap", "wrap"}
})

rule(".msg-meta__tokens,\n.msg-meta__cache,\n.msg-meta__cost,\n.msg-meta__ctx,\n.msg-meta__model", {
  {"display", "inline-flex"},
  {"align-items", "center"},
  {"gap", "2px"},
  {"white-space", "nowrap"}
})

rule(".msg-meta__model", {
  {"background", "var(--bg-hover, rgba(255, 255, 255, 0.06))"},
  {"padding", "1px 6px"},
  {"border-radius", "var(--radius-sm, 4px)"},
  {"font-family", "var(--font-mono, monospace)"}
})

rule(".msg-meta__cost", {
  {"color", "var(--ok)"}
})

rule(".msg-meta__ctx--warn", {
  {"color", "var(--warn)"}
})

rule(".msg-meta__ctx--danger", {
  {"color", "var(--danger)"}
})

comment("── Delete confirmation popover ──")
rule(".chat-delete-wrap", {
  {"position", "relative"},
  {"display", "inline-flex"}
})

rule(".chat-delete-confirm", {
  {"position", "absolute"},
  {"bottom", "calc(100% + 6px)"},
  {"background", "var(--card, #1a1a1a)"},
  {"border", "1px solid var(--border, rgba(255, 255, 255, 0.1))"},
  {"border-radius", "var(--radius-md, 8px)"},
  {"padding", "12px"},
  {"min-width", "200px"},
  {"max-width", "calc(100vw - 48px)"},
  {"box-shadow", "0 8px 24px rgba(0, 0, 0, 0.4)"},
  {"z-index", "100"},
  {"animation", "scale-in 0.15s ease-out"}
})

rule(".chat-delete-confirm--left", {
  {"right", "0"}
})

rule(".chat-delete-confirm--right", {
  {"left", "0"}
})

rule(".chat-delete-confirm__text", {
  {"margin", "0 0 8px"},
  {"font-size", "13px"},
  {"font-weight", "500"},
  {"color", "var(--fg, #fff)"}
})

rule(".chat-delete-confirm__remember", {
  {"display", "flex"},
  {"align-items", "center"},
  {"gap", "6px"},
  {"font-size", "11px"},
  {"color", "var(--muted, #888)"},
  {"margin-bottom", "10px"},
  {"cursor", "pointer"},
  {"user-select", "none"}
})

rule(".chat-delete-confirm__check", {
  {"width", "14px"},
  {"height", "14px"},
  {"accent-color", "var(--accent)"},
  {"cursor", "pointer"}
})

rule(".chat-delete-confirm__actions", {
  {"display", "flex"},
  {"gap", "6px"},
  {"justify-content", "flex-end"}
})

rule(".chat-delete-confirm__cancel,\n.chat-delete-confirm__yes", {
  {"border", "none"},
  {"border-radius", "var(--radius-sm, 4px)"},
  {"padding", "4px 12px"},
  {"font-size", "12px"},
  {"font-weight", "500"},
  {"cursor", "pointer"},
  {"transition", "background 120ms ease-out"}
})

rule(".chat-delete-confirm__cancel", {
  {"background", "var(--bg-hover, rgba(255, 255, 255, 0.08))"},
  {"color", "var(--muted, #888)"}
})

rule(".chat-delete-confirm__cancel:hover", {
  {"background", "rgba(255, 255, 255, 0.12)"}
})

rule(".chat-delete-confirm__yes", {
  {"background", "var(--danger)"},
  {"color", "#fff"}
})

rule(".chat-delete-confirm__yes:hover", {
  {"background", "#dc2626"}
})

at_rule("@media (max-width: 768px)", {
  make_rule(".chat-group", {
    {"margin-left", "0"},
    {"margin-right", "0"}
  }),
  make_rule(".chat-group-messages", {
    {"max-width", "82%"}
  })
})

at_rule("@media (max-width: 400px)", {
  make_rule(".chat-group-messages", {
    {"max-width", "100%"}
  }),
  make_rule(".chat-avatar,\nimg.chat-avatar", {
    {"display", "none"}
  })
})

local function render(nodes_to_render, level)
  local output = {}
  local indent = string.rep("  ", level)

  for _, node in ipairs(nodes_to_render) do
    if node.kind == "comment" then
      output[#output + 1] = indent .. "/* " .. node.text .. " */"
    elseif node.kind == "rule" then
      output[#output + 1] = indent .. node.selector .. " {"
      for _, declaration in ipairs(node.declarations) do
        output[#output + 1] = indent .. "  " .. declaration[1] .. ": " .. declaration[2] .. ";"
      end
      output[#output + 1] = indent .. "}"
    elseif node.kind == "at-rule" then
      output[#output + 1] = indent .. node.header .. " {"
      local children = render(node.children, level + 1)
      for _, line in ipairs(children) do
        output[#output + 1] = line
      end
      output[#output + 1] = indent .. "}"
    end
  end

  return output
end

local path = arg[1]
if not path or path == "" then
  io.stderr:write("Usage: lua grouped.lua <output.css>\n")
  os.exit(1)
end

local file, err = io.open(path, "wb")
if not file then
  io.stderr:write("Cannot open output file: " .. tostring(err) .. "\n")
  os.exit(1)
end

local lines = render(nodes, 0)
file:write(table.concat(lines, "\n"), "\n")
file:close()
