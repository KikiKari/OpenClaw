#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "fc7ada23c300d3a73cadde4e474ec531362d443983bc606761ba1b86238efc0c", "source_sha256": "63ac92b2e676f13e73b08c12a07b49d94bcdbf50b4502d0dedb1930c65ca036e", "target_language": "ruby"}
# template.css — portiert nach ruby
# Quelle: css, workspace@local:skills/github-clones/openclaw/src/auto-reply/reply/export-html/template.css
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

# frozen_string_literal: true

class Stylesheet
  def initialize
    @lines = []
    @depth = 0
  end

  def comment(text)
    @lines << "#{indent}/* #{text} */"
  end

  def rule(selector, declarations = {})
    @lines << "#{indent}#{selector} {"
    @depth += 1
    declarations.each do |property, value|
      @lines << "#{indent}#{property}: #{value};"
    end
    @depth -= 1
    @lines << "#{indent}}"
    @lines << ""
  end

  def group(header)
    @lines << "#{indent}#{header} {"
    @depth += 1
    yield
    @depth -= 1
    @lines << "#{indent}}"
    @lines << ""
  end

  def to_s
    @lines.join("\n").rstrip + "\n"
  end

  private

  def indent
    "  " * @depth
  end
end

css = Stylesheet.new

css.rule(":root")
css.comment("{{THEME_VARS}}")
css.comment("{{BODY_BG_DECL}}")
css.comment("{{CONTAINER_BG_DECL}}")
css.comment("{{INFO_BG_DECL}}")
css.rule("*", {
  "margin" => "0",
  "padding" => "0",
  "box-sizing" => "border-box"
})

css.rule(":root", {
  "--line-height" => "18px" # 12px font * 1.5
})

css.rule("body", {
  "font-family" => 'ui-monospace, "Cascadia Code", "Source Code Pro", Menlo, Consolas, "DejaVu Sans Mono", monospace',
  "font-size" => "12px",
  "line-height" => "var(--line-height)",
  "color" => "var(--text)",
  "background" => "var(--body-bg)"
})

css.rule("#app", {
  "display" => "flex",
  "min-height" => "100vh"
})

css.comment("Sidebar")
css.rule("#sidebar", {
  "width" => "400px",
  "background" => "var(--container-bg)",
  "flex-shrink" => "0",
  "display" => "flex",
  "flex-direction" => "column",
  "position" => "sticky",
  "top" => "0",
  "height" => "100vh",
  "border-right" => "1px solid var(--dim)"
})

css.rule(".sidebar-header", {
  "padding" => "8px 12px",
  "flex-shrink" => "0"
})

css.rule(".sidebar-controls", {
  "padding" => "8px 8px 4px 8px"
})

css.rule(".sidebar-search", {
  "width" => "100%",
  "box-sizing" => "border-box",
  "padding" => "4px 8px",
  "font-size" => "11px",
  "font-family" => "inherit",
  "background" => "var(--body-bg)",
  "color" => "var(--text)",
  "border" => "1px solid var(--dim)",
  "border-radius" => "3px"
})

css.rule(".sidebar-filters", {
  "display" => "flex",
  "padding" => "4px 8px 8px 8px",
  "gap" => "4px",
  "align-items" => "center",
  "flex-wrap" => "wrap"
})

css.rule(".sidebar-search:focus", {
  "outline" => "none",
  "border-color" => "var(--accent)"
})

css.rule(".sidebar-search::placeholder", {
  "color" => "var(--muted)"
})

css.rule(".filter-btn", {
  "padding" => "3px 8px",
  "font-size" => "10px",
  "font-family" => "inherit",
  "background" => "transparent",
  "color" => "var(--muted)",
  "border" => "1px solid var(--dim)",
  "border-radius" => "3px",
  "cursor" => "pointer"
})

css.rule(".filter-btn:hover", {
  "color" => "var(--text)",
  "border-color" => "var(--text)"
})

css.rule(".filter-btn.active", {
  "background" => "var(--accent)",
  "color" => "var(--body-bg)",
  "border-color" => "var(--accent)"
})

css.rule(".sidebar-close", {
  "display" => "none",
  "padding" => "3px 8px",
  "font-size" => "12px",
  "font-family" => "inherit",
  "background" => "transparent",
  "color" => "var(--muted)",
  "border" => "1px solid var(--dim)",
  "border-radius" => "3px",
  "cursor" => "pointer",
  "margin-left" => "auto"
})

css.rule(".sidebar-close:hover", {
  "color" => "var(--text)",
  "border-color" => "var(--text)"
})

css.rule(".tree-container", {
  "flex" => "1",
  "overflow" => "auto",
  "padding" => "4px 0"
})

css.rule(".tree-node", {
  "padding" => "0 8px",
  "cursor" => "pointer",
  "display" => "flex",
  "align-items" => "baseline",
  "font-size" => "11px",
  "line-height" => "13px",
  "white-space" => "nowrap"
})

css.rule(".tree-node:hover", {
  "background" => "var(--selectedBg)"
})

css.rule(".tree-node.active", {
  "background" => "var(--selectedBg)"
})

css.rule(".tree-node.active .tree-content", {
  "font-weight" => "bold"
})

css.rule(".tree-node.in-path", {
  "background" => "color-mix(in srgb, var(--accent) 10%, transparent)"
})

css.rule(".tree-node:not(.in-path)", {
  "opacity" => "0.5"
})

css.rule(".tree-node:not(.in-path):hover", {
  "opacity" => "1"
})

css.rule(".tree-prefix", {
  "color" => "var(--muted)",
  "flex-shrink" => "0",
  "font-family" => "monospace",
  "white-space" => "pre"
})

css.rule(".tree-marker", {
  "color" => "var(--accent)",
  "flex-shrink" => "0"
})

css.rule(".tree-content", {
  "color" => "var(--text)"
})

css.rule(".tree-role-user", {
  "color" => "var(--accent)"
})

css.rule(".tree-role-assistant", {
  "color" => "var(--success)"
})

css.rule(".tree-role-tool", {
  "color" => "var(--muted)"
})

css.rule(".tree-muted", {
  "color" => "var(--muted)"
})

css.rule(".tree-error", {
  "color" => "var(--error)"
})

css.rule(".tree-compaction", {
  "color" => "var(--borderAccent)"
})

css.rule(".tree-branch-summary", {
  "color" => "var(--warning)"
})

css.rule(".tree-custom-message", {
  "color" => "var(--customMessageLabel)"
})

css.rule(".tree-status", {
  "padding" => "4px 12px",
  "font-size" => "10px",
  "color" => "var(--muted)",
  "flex-shrink" => "0"
})

css.comment("Main content")
css.rule("#content", {
  "flex" => "1",
  "overflow-y" => "auto",
  "padding" => "var(--line-height) calc(var(--line-height) * 2)",
  "display" => "flex",
  "flex-direction" => "column",
  "align-items" => "center"
})

css.rule("#content > *", {
  "width" => "100%",
  "max-width" => "800px"
})

css.comment("Help bar")
css.rule(".help-bar", {
  "font-size" => "11px",
  "color" => "var(--warning)",
  "margin-bottom" => "var(--line-height)",
  "display" => "flex",
  "align-items" => "center",
  "gap" => "12px"
})

css.rule(".download-json-btn", {
  "font-size" => "10px",
  "padding" => "2px 8px",
  "background" => "var(--container-bg)",
  "border" => "1px solid var(--border)",
  "border-radius" => "3px",
  "color" => "var(--text)",
  "cursor" => "pointer",
  "font-family" => "inherit"
})

css.rule(".download-json-btn:hover", {
  "background" => "var(--hover)",
  "border-color" => "var(--borderAccent)"
})

css.comment("Header")
css.rule(".header", {
  "background" => "var(--container-bg)",
  "border-radius" => "4px",
  "padding" => "var(--line-height)",
  "margin-bottom" => "var(--line-height)"
})

css.rule(".header h1", {
  "font-size" => "12px",
  "font-weight" => "bold",
  "color" => "var(--borderAccent)",
  "margin-bottom" => "var(--line-height)"
})

css.rule(".header-info", {
  "display" => "flex",
  "flex-direction" => "column",
  "gap" => "0",
  "font-size" => "11px"
})

css.rule(".info-item", {
  "color" => "var(--dim)",
  "display" => "flex",
  "align-items" => "baseline"
})

css.rule(".info-label", {
  "font-weight" => "600",
  "margin-right" => "8px",
  "min-width" => "100px"
})

css.rule(".info-value", {
  "color" => "var(--text)",
  "flex" => "1"
})

css.comment("Messages")
css.rule("#messages", {
  "display" => "flex",
  "flex-direction" => "column",
  "gap" => "var(--line-height)"
})

css.rule(".message-timestamp", {
  "font-size" => "10px",
  "color" => "var(--dim)",
  "opacity" => "0.8"
})

css.rule(".user-message", {
  "background" => "var(--userMessageBg)",
  "color" => "var(--userMessageText)",
  "padding" => "var(--line-height)",
  "border-radius" => "4px",
  "position" => "relative"
})

css.rule(".assistant-message", {
  "padding" => "0",
  "position" => "relative"
})

css.comment("Copy link button - appears on hover")
css.rule(".copy-link-btn", {
  "position" => "absolute",
  "top" => "8px",
  "right" => "8px",
  "width" => "28px",
  "height" => "28px",
  "padding" => "6px",
  "background" => "var(--container-bg)",
  "border" => "1px solid var(--dim)",
  "border-radius" => "4px",
  "color" => "var(--muted)",
  "cursor" => "pointer",
  "opacity" => "0",
  "transition" => "opacity 0.15s, background 0.15s, color 0.15s",
  "display" => "flex",
  "align-items" => "center",
  "justify-content" => "center",
  "z-index" => "10"
})

css.rule(".user-message:hover .copy-link-btn, .assistant-message:hover .copy-link-btn", {
  "opacity" => "1"
})

css.rule(".copy-link-btn:hover", {
  "background" => "var(--accent)",
  "color" => "var(--body-bg)",
  "border-color" => "var(--accent)"
})

css.rule(".copy-link-btn.copied", {
  "background" => "var(--success, #22c55e)",
  "color" => "white",
  "border-color" => "var(--success, #22c55e)"
})

css.comment("Highlight effect for deep-linked messages")
css.rule(".user-message.highlight, .assistant-message.highlight", {
  "animation" => "highlight-pulse 2s ease-out"
})

css.group("@keyframes highlight-pulse") do
  css.rule("0%", {
    "box-shadow" => "0 0 0 3px var(--accent)"
  })
  css.rule("100%", {
    "box-shadow" => "0 0 0 0 transparent"
  })
end

css.rule(".assistant-message > .message-timestamp", {
  "padding-left" => "var(--line-height)"
})

css.rule(".assistant-text", {
  "padding" => "var(--line-height)",
  "padding-bottom" => "0"
})

css.rule(".message-timestamp + .assistant-text, .message-timestamp + .thinking-block", {
  "padding-top" => "0"
})

css.rule(".thinking-block + .assistant-text", {
  "padding-top" => "0"
})

css.rule(".thinking-text", {
  "padding" => "var(--line-height)",
  "color" => "var(--thinkingText)",
  "font-style" => "italic",
  "white-space" => "pre-wrap"
})

css.rule(".message-timestamp + .thinking-block .thinking-text, .message-timestamp + .thinking-block .thinking-collapsed", {
  "padding-top" => "0"
})

css.rule(".thinking-collapsed", {
  "display" => "none",
  "padding" => "var(--line-height)",
  "color" => "var(--thinkingText)",
  "font-style" => "italic"
})

css.comment("Tool execution")
css.rule(".tool-execution", {
  "padding" => "var(--line-height)",
  "border-radius" => "4px"
})

css.rule(".tool-execution + .tool-execution", {
  "margin-top" => "var(--line-height)"
})

css.rule(".assistant-text + .tool-execution", {
  "margin-top" => "var(--line-height)"
})

css.rule(".tool-execution.pending", {
  "background" => "var(--toolPendingBg)"
})

css.rule(".tool-execution.success", {
  "background" => "var(--toolSuccessBg)"
})

css.rule(".tool-execution.error", {
  "background" => "var(--toolErrorBg)"
})

css.rule(".tool-header, .tool-name", {
  "font-weight" => "bold"
})

css.rule(".tool-path", {
  "color" => "var(--accent)",
  "word-break" => "break-all"
})

css.rule(".line-numbers", {
  "color" => "var(--warning)"
})

css.rule(".line-count", {
  "color" => "var(--dim)"
})

css.rule(".tool-command", {
  "font-weight" => "bold",
  "white-space" => "pre-wrap",
  "word-wrap" => "break-word",
  "overflow-wrap" => "break-word",
  "word-break" => "break-word"
})

css.rule(".tool-output", {
  "margin-top" => "var(--line-height)",
  "color" => "var(--toolOutput)",
  "word-wrap" => "break-word",
  "overflow-wrap" => "break-word",
  "word-break" => "break-word",
  "font-family" => "inherit",
  "overflow-x" => "auto"
})

css.rule(".tool-output > div, .output-preview, .output-full", {
  "margin" => "0",
  "padding" => "0",
  "line-height" => "var(--line-height)"
})

css.rule(".tool-output pre", {
  "margin" => "0",
  "padding" => "0",
  "font-family" => "inherit",
  "color" => "inherit",
  "white-space" => "pre-wrap",
  "word-wrap" => "break-word",
  "overflow-wrap" => "break-word"
})

css.rule(".tool-output code", {
  "padding" => "0",
  "background" => "none",
  "color" => "var(--text)"
})

css.rule(".tool-output.expandable", {
  "cursor" => "pointer"
})

css.rule(".tool-output.expandable:hover", {
  "opacity" => "0.9"
})

css.rule(".tool-output.expandable .output-full", {
  "display" => "none"
})

css.rule(".tool-output.expandable.expanded .output-preview", {
  "display" => "none"
})

css.rule(".tool-output.expandable.expanded .output-full", {
  "display" => "block"
})

css.rule(".ansi-line", {
  "white-space" => "pre-wrap"
})

css.rule(".tool-images")

css.rule(".tool-image", {
  "max-width" => "100%",
  "max-height" => "500px",
  "border-radius" => "4px",
  "margin" => "var(--line-height) 0"
})

css.rule(".expand-hint", {
  "color" => "var(--toolOutput)"
})

css.comment("Diff")
css.rule(".tool-diff", {
  "font-size" => "11px",
  "overflow-x" => "auto",
  "white-space" => "pre"
})

css.rule(".diff-added", {
  "color" => "var(--toolDiffAdded)"
})

css.rule(".diff-removed", {
  "color" => "var(--toolDiffRemoved)"
})

css.rule(".diff-context", {
  "color" => "var(--toolDiffContext)"
})

css.comment("Model change")
css.rule(".model-change", {
  "padding" => "0 var(--line-height)",
  "color" => "var(--dim)",
  "font-size" => "11px"
})

css.rule(".model-name", {
  "color" => "var(--borderAccent)",
  "font-weight" => "bold"
})

css.comment("Compaction / Branch Summary - matches customMessage colors from TUI")
css.rule(".compaction", {
  "background" => "var(--customMessageBg)",
  "border-radius" => "4px",
  "padding" => "var(--line-height)",
  "cursor" => "pointer"
})

css.rule(".compaction-label", {
  "color" => "var(--customMessageLabel)",
  "font-weight" => "bold"
})

css.rule(".compaction-collapsed", {
  "color" => "var(--customMessageText)"
})

css.rule(".compaction-content", {
  "display" => "none",
  "color" => "var(--customMessageText)",
  "white-space" => "pre-wrap",
  "margin-top" => "var(--line-height)"
})

css.rule(".compaction.expanded .compaction-collapsed", {
  "display" => "none"
})

css.rule(".compaction.expanded .compaction-content", {
  "display" => "block"
})

css.comment("System prompt")
css.rule(".system-prompt", {
  "background" => "var(--customMessageBg)",
  "padding" => "var(--line-height)",
  "border-radius" => "4px",
  "margin-bottom" => "var(--line-height)"
})

css.rule(".system-prompt.expandable", {
  "cursor" => "pointer"
})

css.rule(".system-prompt-header", {
  "font-weight" => "bold",
  "color" => "var(--customMessageLabel)"
})

css.rule(".system-prompt-preview", {
  "color" => "var(--customMessageText)",
  "white-space" => "pre-wrap",
  "word-wrap" => "break-word",
  "font-size" => "11px",
  "margin-top" => "var(--line-height)"
})

css.rule(".system-prompt-expand-hint", {
  "color" => "var(--muted)",
  "font-style" => "italic",
  "margin-top" => "4px"
})

css.rule(".system-prompt-full", {
  "display" => "none",
  "color" => "var(--customMessageText)",
  "white-space" => "pre-wrap",
  "word-wrap" => "break-word",
  "font-size" => "11px",
  "margin-top" => "var(--line-height)"
})

css.rule(".system-prompt.expanded .system-prompt-preview, .system-prompt.expanded .system-prompt-expand-hint", {
  "display" => "none"
})

css.rule(".system-prompt.expanded .system-prompt-full", {
  "display" => "block"
})

css.rule(".system-prompt.provider-prompt", {
  "border-left" => "3px solid var(--warning)"
})

css.rule(".system-prompt-note", {
  "font-size" => "10px",
  "font-style" => "italic",
  "color" => "var(--muted)",
  "margin-top" => "4px"
})

css.comment("Tools list")
css.rule(".tools-list", {
  "background" => "var(--customMessageBg)",
  "padding" => "var(--line-height)",
  "border-radius" => "4px",
  "margin-bottom" => "var(--line-height)"
})

css.rule(".tools-header", {
  "font-weight" => "bold",
  "color" => "var(--customMessageLabel)",
  "margin-bottom" => "var(--line-height)"
})

css.rule(".tool-item", {
  "font-size" => "11px"
})

css.rule(".tool-item-name", {
  "font-weight" => "bold",
  "color" => "var(--text)"
})

css.rule(".tool-item-desc", {
  "color" => "var(--dim)"
})

css.rule(".tool-params-hint", {
  "color" => "var(--muted)",
  "font-style" => "italic"
})

css.rule(".tool-item:has(.tool-params-hint)", {
  "cursor" => "pointer"
})

css.rule(".tool-params-hint::after", {
  "content" => '"[click to show parameters]"'
})

css.rule(".tool-item.params-expanded .tool-params-hint::after", {
  "content" => '"[hide parameters]"'
})

css.rule(".tool-params-content", {
  "display" => "none",
  "margin-top" => "4px",
  "margin-left" => "12px",
  "padding-left" => "8px",
  "border-left" => "1px solid var(--dim)"
})

css.rule(".tool-item.params-expanded .tool-params-content", {
  "display" => "block"
})

css.rule(".tool-param", {
  "margin-bottom" => "4px",
  "font-size" => "11px"
})

css.rule(".tool-param-name", {
  "font-weight" => "bold",
  "color" => "var(--text)"
})

css.rule(".tool-param-type", {
  "color" => "var(--dim)",
  "font-style" => "italic"
})

css.rule(".tool-param-required", {
  "color" => "var(--warning, #e8a838)",
  "font-size" => "10px"
})

css.rule(".tool-param-optional", {
  "color" => "var(--dim)",
  "font-size" => "10px"
})

css.rule(".tool-param-desc", {
  "color" => "var(--dim)",
  "margin-left" => "8px"
})

css.comment("Hook/custom messages")
css.rule(".hook-message", {
  "background" => "var(--customMessageBg)",
  "color" => "var(--customMessageText)",
  "padding" => "var(--line-height)",
  "border-radius" => "4px"
})

css.rule(".hook-type", {
  "color" => "var(--customMessageLabel)",
  "font-weight" => "bold"
})

css.comment("Branch summary")
css.rule(".branch-summary", {
  "background" => "var(--customMessageBg)",
  "padding" => "var(--line-height)",
  "border-radius" => "4px"
})

css.rule(".branch-summary-header", {
  "font-weight" => "bold",
  "color" => "var(--borderAccent)"
})

css.comment("Error")
css.rule(".error-text", {
  "color" => "var(--error)",
  "padding" => "0 var(--line-height)"
})

css.rule(".tool-error", {
  "color" => "var(--error)"
})

css.comment("Images")
css.rule(".message-images", {
  "margin-bottom" => "12px"
})

css.rule(".message-image", {
  "max-width" => "100%",
  "max-height" => "400px",
  "border-radius" => "4px",
  "margin" => "var(--line-height) 0"
})

css.comment("Markdown content")
css.rule(".markdown-content h1, .markdown-content h2, .markdown-content h3, .markdown-content h4, .markdown-content h5, .markdown-content h6", {
  "color" => "var(--mdHeading)",
  "margin" => "var(--line-height) 0 0 0",
  "font-weight" => "bold"
})

%w[h1 h2 h3 h4 h5 h6].each do |heading|
  css.rule(".markdown-content #{heading}", {
    "font-size" => "1em"
  })
end

css.rule(".markdown-content p", {
  "margin" => "0"
})

css.rule(".markdown-content p + p", {
  "margin-top" => "var(--line-height)"
})

css.rule(".markdown-content a", {
  "color" => "var(--mdLink)",
  "text-decoration" => "underline"
})

css.rule(".markdown-content code", {
  "background" => "rgba(128, 128, 128, 0.2)",
  "color" => "var(--mdCode)",
  "padding" => "0 4px",
  "border-radius" => "3px",
  "font-family" => "inherit"
})

css.rule(".markdown-content pre", {
  "background" => "transparent",
  "margin" => "var(--line-height) 0",
  "overflow-x" => "auto"
})

css.rule(".markdown-content pre code", {
  "display" => "block",
  "background" => "none",
  "color" => "var(--text)"
})

css.rule(".markdown-content blockquote", {
  "border-left" => "3px solid var(--mdQuoteBorder)",
  "padding-left" => "var(--line-height)",
  "margin" => "var(--line-height) 0",
  "color" => "var(--mdQuote)",
  "font-style" => "italic"
})

css.rule(".markdown-content ul, .markdown-content ol", {
  "margin" => "var(--line-height) 0",
  "padding-left" => "calc(var(--line-height) * 2)"
})

css.rule(".markdown-content li", {
  "margin" => "0"
})

css.rule(".markdown-content li::marker", {
  "color" => "var(--mdListBullet)"
})

css.rule(".markdown-content hr", {
  "border" => "none",
  "border-top" => "1px solid var(--mdHr)",
  "margin" => "var(--line-height) 0"
})

css.rule(".markdown-content table", {
  "border-collapse" => "collapse",
  "margin" => "0.5em 0",
  "width" => "100%"
})

css.rule(".markdown-content th, .markdown-content td", {
  "border" => "1px solid var(--mdCodeBlockBorder)",
  "padding" => "6px 10px",
  "text-align" => "left"
})

css.rule(".markdown-content th", {
  "background" => "rgba(128, 128, 128, 0.1)",
  "font-weight" => "bold"
})

css.rule(".markdown-content img", {
  "max-width" => "100%",
  "border-radius" => "4px"
})

css.comment("Syntax highlighting")
css.rule(".hljs", {
  "background" => "transparent",
  "color" => "var(--text)"
})

css.rule(".hljs-comment, .hljs-quote", {
  "color" => "var(--syntaxComment)"
})

css.rule(".hljs-keyword, .hljs-selector-tag", {
  "color" => "var(--syntaxKeyword)"
})

css.rule(".hljs-number, .hljs-literal", {
  "color" => "var(--syntaxNumber)"
})

css.rule(".hljs-string, .hljs-doctag", {
  "color" => "var(--syntaxString)"
})

css.comment("Function names: hljs v11 uses .hljs-title.function_ compound class")
css.rule(".hljs-function, .hljs-title, .hljs-title.function_, .hljs-section, .hljs-name", {
  "color" => "var(--syntaxFunction)"
})

css.comment("Types: hljs v11 uses .hljs-title.class_ for class names")
css.rule(".hljs-type, .hljs-class, .hljs-title.class_, .hljs-built_in", {
  "color" => "var(--syntaxType)"
})

css.rule(".hljs-attr, .hljs-variable, .hljs-variable.language_, .hljs-params, .hljs-property", {
  "color" => "var(--syntaxVariable)"
})

css.rule(".hljs-meta, .hljs-meta .hljs-keyword, .hljs-meta .hljs-string", {
  "color" => "var(--syntaxKeyword)"
})

css.rule(".hljs-operator", {
  "color" => "var(--syntaxOperator)"
})

css.rule(".hljs-punctuation", {
  "color" => "var(--syntaxPunctuation)"
})

css.rule(".hljs-subst", {
  "color" => "var(--text)"
})

css.comment("Footer")
css.rule(".footer", {
  "margin-top" => "48px",
  "padding" => "20px",
  "text-align" => "center",
  "color" => "var(--dim)",
  "font-size" => "10px"
})

css.comment("Mobile")
css.rule("#hamburger", {
  "display" => "none",
  "position" => "fixed",
  "top" => "10px",
  "left" => "10px",
  "z-index" => "100",
  "padding" => "3px 8px",
  "font-size" => "12px",
  "font-family" => "inherit",
  "background" => "transparent",
  "color" => "var(--muted)",
  "border" => "1px solid var(--dim)",
  "border-radius" => "3px",
  "cursor" => "pointer"
})

css.rule("#hamburger:hover", {
  "color" => "var(--text)",
  "border-color" => "var(--text)"
})

css.rule("#sidebar-overlay", {
  "display" => "none",
  "position" => "fixed",
  "top" => "0",
  "left" => "0",
  "right" => "0",
  "bottom" => "0",
  "background" => "rgba(0, 0, 0, 0.5)",
  "z-index" => "98"
})

css.group("@media (max-width: 900px)") do
  css.rule("#sidebar", {
    "position" => "fixed",
    "left" => "-400px",
    "width" => "400px",
    "top" => "0",
    "bottom" => "0",
    "height" => "100vh",
    "z-index" => "99",
    "transition" => "left 0.3s"
  })

  css.rule("#sidebar.open", {
    "left" => "0"
  })

  css.rule("#sidebar-overlay.open", {
    "display" => "block"
  })

  css.rule("#hamburger", {
    "display" => "block"
  })

  css.rule(".sidebar-close", {
    "display" => "block"
  })

  css.rule("#content", {
    "padding" => "var(--line-height) 16px"
  })

  css.rule("#content > *", {
    "max-width" => "100%"
  })
end

css.group("@media (max-width: 500px)") do
  css.rule("#sidebar", {
    "width" => "100vw",
    "left" => "-100vw"
  })
end

css.group("@media print") do
  css.rule("#sidebar, #sidebar-toggle", {
    "display" => "none !important"
  })

  css.rule("body", {
    "background" => "white",
    "color" => "black"
  })

  css.rule("#content", {
    "max-width" => "none"
  })
end

output_path = ARGV.fetch(0) do
  abort("Usage: ruby #{File.basename($PROGRAM_NAME)} OUTPUT_FILE")
end

File.write(output_path, css.to_s)
