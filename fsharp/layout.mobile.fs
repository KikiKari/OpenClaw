// abstraction-provenance: {"artifact_sha256": "19c948ad641cb59c1a79a2010b56697a1c4de57d838ff5676a07d4e09584ebe6", "source_sha256": "5712dd46fb92b3dc310552cb9baf6971767b66e882a9cb77625ed4ead9a18a79", "target_language": "fsharp"}
// layout.mobile.css — portiert nach fsharp
// Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/layout.mobile.css
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Text

type CssNode =
    | Comment of string
    | Style of string list * (string * string) list
    | Media of string * CssNode list

let comment text = Comment text
let style selectors declarations = Style(selectors, declarations)
let media query nodes = Media(query, nodes)

let document =
    [
        comment "===========================================\n   Mobile Layout\n   ==========================================="
        comment "Tablet and smaller: switch the left nav to a slide-over drawer."
        media "max-width: 1100px" [
            style [ ".shell"; ".shell--nav-collapsed" ] [
                "grid-template-columns", "minmax(0, 1fr)"
                "grid-template-rows", "var(--shell-topbar-height) minmax(0, 1fr)"
                "grid-template-areas", "\"topbar\" \"content\""
            ]

            style [ ".shell--chat-focus" ] [
                "grid-template-rows", "var(--shell-topbar-height) minmax(0, 1fr)"
            ]

            style [ ".shell-nav"; ".shell--nav-collapsed .shell-nav" ] [
                "position", "fixed"
                "top", "0"
                "bottom", "0"
                "left", "0"
                "z-index", "70"
                "width", "min(86vw, 320px)"
                "min-width", "0"
                "border-right", "none"
                "box-shadow", "0 30px 80px color-mix(in srgb, black 40%, transparent)"
                "transform", "translateX(-100%)"
                "opacity", "0"
                "pointer-events", "none"
                "transition", "transform var(--shell-focus-duration) var(--shell-focus-ease), opacity var(--shell-focus-duration) var(--shell-focus-ease)"
            ]

            style [ ".shell--nav-collapsed:not(.shell--nav-drawer-open) .shell-nav" ] [
                "width", "var(--shell-nav-rail-width)"
                "transform", "translateX(0)"
                "opacity", "1"
                "pointer-events", "auto"
                "box-shadow", "none"
            ]

            style [
                ".shell--nav-drawer-open .shell-nav"
                ".shell--nav-collapsed.shell--nav-drawer-open .shell-nav"
            ] [
                "transform", "translateX(0)"
                "opacity", "1"
                "pointer-events", "auto"
            ]

            style [ ".shell-nav-backdrop" ] [
                "display", "block"
                "position", "fixed"
                "inset", "0"
                "z-index", "65"
                "border", "0"
                "background", "color-mix(in srgb, black 52%, transparent)"
                "opacity", "0"
                "pointer-events", "none"
                "transition", "opacity var(--shell-focus-duration) var(--shell-focus-ease)"
            ]

            style [ ".shell--nav-drawer-open .shell-nav-backdrop" ] [
                "opacity", "1"
                "pointer-events", "auto"
            ]

            comment "Show the hamburger toggle at the same breakpoint where the drawer takes over."
            style [ ".topbar-nav-toggle" ] [
                "display", "inline-flex"
                "align-items", "center"
                "justify-content", "center"
                "width", "38px"
                "height", "38px"
                "padding", "0"
                "border", "1px solid color-mix(in srgb, var(--border) 84%, transparent)"
                "border-radius", "var(--radius-full)"
                "background", "color-mix(in srgb, var(--bg-elevated) 80%, transparent)"
                "color", "var(--muted)"
                "box-shadow", "inset 0 1px 0 color-mix(in srgb, white 8%, transparent)"
            ]

            style [ ".sidebar"; ".sidebar--collapsed" ] [
                "width", "100%"
                "min-width", "0"
                "flex", "1 1 auto"
                "flex-direction", "column"
                "align-items", "stretch"
                "border-right", "none"
            ]

            style [ ".sidebar-shell"; ".sidebar--collapsed .sidebar-shell" ] [
                "padding", "18px 16px 14px"
                "border-radius", "0"
            ]

            style [
                ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar-shell"
                ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .sidebar-shell"
            ] [
                "padding", "12px 8px 10px"
            ]

            style [ ".sidebar-shell__header" ] [
                "min-height", "0"
                "padding", "0 4px 16px"
            ]

            style [ ".sidebar-shell__header .nav-collapse-toggle" ] [
                "display", "none"
            ]

            style [ ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar-shell__header" ] [
                "justify-content", "center"
                "align-items", "center"
                "gap", "0"
                "padding", "0 2px 16px"
            ]

            style [ ".sidebar-nav"; ".sidebar--collapsed .sidebar-nav" ] [
                "flex", "1 1 auto"
                "display", "block"
                "padding", "0"
                "overflow-x", "hidden"
                "overflow-y", "auto"
                "scrollbar-width", "none"
            ]

            style [
                ".sidebar-nav::-webkit-scrollbar"
                ".sidebar--collapsed .sidebar-nav::-webkit-scrollbar"
            ] [
                "display", "none"
            ]

            style [ ".nav-section"; ".sidebar--collapsed .nav-section" ] [
                "display", "grid"
                "margin-bottom", "16px"
            ]

            style [ ".sidebar-nav .nav-section__label"; ".sidebar--collapsed .nav-section__label" ] [
                "display", "flex"
            ]

            style [ ".nav-item"; ".sidebar--collapsed .nav-item" ] [
                "margin", "0"
                "min-height", "40px"
                "padding", "0 12px"
                "font-size", "13px"
                "border-radius", "var(--radius-md)"
                "white-space", "nowrap"
                "flex", "0 0 auto"
                "width", "auto"
            ]

            style [ ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item" ] [
                "justify-content", "center"
                "width", "44px"
                "min-height", "44px"
                "padding", "0"
                "margin", "0 auto"
                "border-radius", "var(--radius-lg)"
            ]

            style [
                ".sidebar--collapsed .nav-item--active::before"
                ".sidebar--collapsed .nav-item.active::before"
            ] [
                "content", "none"
            ]

            style [
                ".sidebar--collapsed .nav-item__text"
                ".sidebar--collapsed .nav-item__external-icon"
            ] [
                "display", "inline-flex"
            ]

            style [
                ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item__text"
                ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item__external-icon"
            ] [
                "display", "none"
            ]

            style [
                ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item--active::before"
                ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item.active::before"
            ] [
                "content", "\"\""
                "position", "absolute"
                "left", "8px"
                "top", "10px"
                "bottom", "10px"
                "width", "3px"
                "border-radius", "var(--radius-full)"
                "background", "color-mix(in srgb, var(--accent) 86%, transparent)"
                "box-shadow", "0 0 14px color-mix(in srgb, var(--accent) 34%, transparent)"
            ]

            style [ ".sidebar--collapsed .sidebar-shell__footer" ] [
                "padding", "12px 8px 0"
            ]

            style [ ".sidebar--collapsed .sidebar-version" ] [
                "width", "auto"
                "min-height", "40px"
                "padding", "0 12px"
            ]

            style [ ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .sidebar-shell__footer" ] [
                "padding", "8px 0 2px"
            ]

            style [ ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .sidebar-version" ] [
                "width", "44px"
                "min-height", "44px"
                "padding", "0"
                "justify-content", "center"
            ]

            style [ ".shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar-mode-switch" ] [
                "display", "none"
            ]
        ]

        comment "Mobile-specific styles"
        media "max-width: 768px" [
            style [ ".shell" ] [
                "--shell-pad", "8px"
                "--shell-gap", "8px"
            ]

            comment "Topbar"
            style [ ".topbar" ] [
                "padding", "10px 12px"
                "min-height", "auto"
            ]

            style [ ".topnav-shell" ] [
                "flex-wrap", "wrap"
                "gap", "10px"
            ]

            style [ ".topnav-shell__actions" ] [
                "min-width", "0"
                "flex", "1 1 auto"
                "justify-content", "space-between"
                "gap", "10px"
                "align-items", "stretch"
            ]

            style [ ".topnav-shell__content" ] [
                "display", "none"
                "width", "100%"
            ]

            style [ ".topbar-nav-toggle" ] [
                "display", "inline-flex"
                "align-items", "center"
                "justify-content", "center"
                "flex-shrink", "0"
                "width", "38px"
                "height", "38px"
                "padding", "0"
                "border", "1px solid color-mix(in srgb, var(--border) 84%, transparent)"
                "border-radius", "var(--radius-full)"
                "background", "color-mix(in srgb, var(--bg-elevated) 80%, transparent)"
                "color", "var(--muted)"
                "box-shadow", "inset 0 1px 0 color-mix(in srgb, white 8%, transparent)"
            ]

            style [ ".topbar-status" ] [
                "gap", "6px"
                "width", "auto"
                "flex-wrap", "nowrap"
            ]

            style [ ".topbar-search" ] [
                "min-width", "0"
                "flex", "1"
            ]

            style [ ".topbar-theme-mode" ] [
                "display", "none"
            ]

            style [ ".sidebar-mode-switch" ] [
                "display", "block"
            ]

            style [ ".sidebar-mode-switch .topbar-theme-mode" ] [
                "display", "inline-flex"
                "width", "100%"
                "justify-content", "center"
            ]

            style [ ".topbar-status .pill" ] [
                "padding", "4px 8px"
                "font-size", "11px"
                "gap", "4px"
            ]

            style [ ".topbar-status .pill .mono" ] [
                "display", "none"
            ]

            style [ ".topbar-status .pill span:nth-child(2)" ] [
                "display", "none"
            ]

            style [ ".shell-nav"; ".shell--nav-collapsed .shell-nav" ] [
                "width", "min(92vw, 320px)"
            ]

            style [ ".shell--nav-collapsed:not(.shell--nav-drawer-open) .shell-nav" ] [
                "width", "78px"
            ]

            style [ ".sidebar-shell"; ".sidebar--collapsed .sidebar-shell" ] [
                "padding", "16px 14px 12px"
            ]

            style [ ".nav-item"; ".sidebar--collapsed .nav-item" ] [
                "font-size", "12px"
            ]

            comment "Content"
            style [ ".content-header" ] [
                "display", "none"
            ]

            comment "Hide the entire content-header on mobile chat — controls are in mobile gear menu"
            style [ ".content--chat .content-header" ] [
                "display", "none"
            ]

            style [ ".content--chat" ] [
                "gap", "2px"
            ]

            comment "Show the mobile gear toggle (lives in topbar now)"
            style [ ".chat-mobile-controls-wrapper" ] [
                "display", "flex"
                "position", "relative"
            ]

            style [ ".chat-mobile-controls-wrapper .chat-controls-mobile-toggle" ] [
                "display", "flex"
            ]

            comment "The dropdown panel — anchored below the gear in topbar"
            style [ ".chat-mobile-controls-wrapper .chat-controls-dropdown" ] [
                "display", "none"
                "position", "absolute"
                "top", "100%"
                "right", "0"
                "z-index", "100"
                "background", "var(--card, #161b22)"
                "border", "1px solid var(--border, #30363d)"
                "border-radius", "var(--radius-md)"
                "padding", "8px"
                "box-shadow", "0 8px 24px rgba(0, 0, 0, 0.4)"
                "flex-direction", "column"
                "gap", "4px"
                "min-width", "220px"
            ]

            style [ ".chat-mobile-controls-wrapper .chat-controls-dropdown.open" ] [
                "display", "flex"
            ]

            style [ ".chat-mobile-controls-wrapper .chat-controls-dropdown .chat-controls" ] [
                "display", "flex"
                "flex-direction", "column"
                "gap", "4px"
                "width", "100%"
            ]

            style [ ".chat-mobile-controls-wrapper .chat-controls-dropdown .chat-controls__session" ] [
                "min-width", "unset"
                "max-width", "unset"
                "width", "100%"
            ]

            style [ ".chat-mobile-controls-wrapper .chat-controls-dropdown .chat-controls__session select" ] [
                "width", "100%"
                "font-size", "14px"
                "padding", "10px 12px"
            ]

            style [ ".chat-mobile-controls-wrapper .chat-controls-dropdown .chat-controls__thinking" ] [
                "display", "flex"
                "flex-direction", "row"
                "gap", "6px"
                "padding", "4px 0"
                "justify-content", "center"
            ]

            style [ ".chat-mobile-controls-wrapper .chat-controls-dropdown .btn--icon" ] [
                "min-width", "44px"
                "height", "44px"
            ]

            style [ ".content" ] [
                "padding", "4px 4px 16px"
                "gap", "12px"
            ]

            comment "Cards"
            style [ ".card" ] [
                "padding", "12px"
                "border-radius", "var(--radius-md)"
            ]

            style [ ".card-title" ] [
                "font-size", "13px"
            ]

            comment "Stats"
            style [ ".stat-grid" ] [
                "gap", "8px"
                "grid-template-columns", "repeat(2, 1fr)"
            ]

            style [ ".stat" ] [
                "padding", "10px"
                "border-radius", "var(--radius-md)"
            ]

            style [ ".stat-label" ] [
                "font-size", "11px"
            ]

            style [ ".stat-value" ] [
                "font-size", "18px"
            ]

            comment "Notes"
            style [ ".note-grid" ] [
                "grid-template-columns", "1fr"
                "gap", "8px"
            ]

            comment "Forms"
            style [ ".form-grid" ] [
                "grid-template-columns", "1fr"
                "gap", "10px"
            ]

            style [ ".field input"; ".field textarea"; ".field select" ] [
                "padding", "8px 10px"
                "border-radius", "var(--radius-md)"
                "font-size", "14px"
            ]

            comment "Buttons"
            style [ ".btn" ] [
                "padding", "8px 12px"
                "font-size", "12px"
            ]

            comment "Pills"
            style [ ".pill" ] [
                "padding", "4px 10px"
                "font-size", "12px"
            ]

            comment "Chat"
            style [ ".chat-header" ] [
                "flex-direction", "column"
                "align-items", "stretch"
                "gap", "8px"
            ]

            style [ ".chat-header__left" ] [
                "flex-direction", "column"
                "align-items", "stretch"
            ]

            style [ ".chat-header__right" ] [
                "justify-content", "space-between"
            ]

            style [ ".chat-session" ] [
                "min-width", "unset"
                "width", "100%"
            ]

            style [ ".chat-thread" ] [
                "margin-top", "0"
                "padding", "0 8px 12px"
            ]

            style [ ".chat-msg" ] [
                "max-width", "90%"
            ]

            style [ ".chat-bubble" ] [
                "padding", "8px 12px"
                "border-radius", "var(--radius-md)"
            ]

            style [ ".chat-compose" ] [
                "gap", "8px"
            ]

            style [ ".chat-compose__field textarea" ] [
                "min-height", "60px"
                "padding", "8px 10px"
                "border-radius", "var(--radius-md)"
                "font-size", "14px"
            ]

            style [ ".agent-chat__input" ] [
                "margin", "0 8px 10px"
            ]

            style [ ".agent-chat__toolbar" ] [
                "padding", "4px 8px"
            ]

            style [ ".agent-chat__input-btn"; ".agent-chat__toolbar .btn--ghost" ] [
                "width", "28px"
                "height", "28px"
            ]

            style [ ".agent-chat__input-btn svg"; ".agent-chat__toolbar .btn--ghost svg" ] [
                "width", "14px"
                "height", "14px"
            ]

            comment "Log stream"
            style [ ".log-stream" ] [
                "border-radius", "var(--radius-md)"
                "max-height", "380px"
            ]

            style [ ".log-row" ] [
                "grid-template-columns", "1fr"
                "gap", "4px"
                "padding", "8px"
            ]

            style [ ".log-time" ] [
                "font-size", "10px"
            ]

            style [ ".log-level" ] [
                "font-size", "9px"
            ]

            style [ ".log-subsystem" ] [
                "font-size", "11px"
            ]

            style [ ".log-message" ] [
                "font-size", "12px"
            ]

            comment "Lists"
            style [ ".list-item" ] [
                "padding", "10px"
                "border-radius", "var(--radius-md)"
            ]

            style [ ".list-title" ] [
                "font-size", "13px"
            ]

            style [ ".list-sub" ] [
                "font-size", "11px"
            ]

            comment "Code blocks"
            style [ ".code-block" ] [
                "padding", "8px"
                "border-radius", "var(--radius-md)"
                "font-size", "11px"
            ]

            style [ ".theme-orb__trigger" ] [
                "width", "26px"
                "height", "26px"
                "font-size", "13px"
            ]
        ]

        comment "Small mobile"
        media "max-width: 400px" [
            style [ ".shell" ] [
                "--shell-pad", "4px"
            ]

            style [ ".topbar" ] [
                "padding", "8px 10px"
            ]

            style [ ".brand-title" ] [
                "font-size", "13px"
            ]

            style [ ".nav-item" ] [
                "padding", "6px 8px"
                "font-size", "11px"
            ]

            style [ ".content" ] [
                "padding", "4px 4px 12px"
                "gap", "10px"
            ]

            style [ ".card" ] [
                "padding", "10px"
            ]

            style [ ".stat" ] [
                "padding", "8px"
            ]

            style [ ".stat-value" ] [
                "font-size", "16px"
            ]

            style [ ".chat-bubble" ] [
                "padding", "8px 10px"
            ]

            style [ ".chat-compose__field textarea" ] [
                "min-height", "52px"
                "padding", "8px 10px"
                "font-size", "13px"
            ]

            style [ ".btn" ] [
                "padding", "6px 10px"
                "font-size", "11px"
            ]

            style [ ".topbar-status .pill" ] [
                "padding", "3px 6px"
                "font-size", "10px"
            ]

            style [ ".theme-orb__trigger" ] [
                "width", "24px"
                "height", "24px"
                "font-size", "12px"
            ]
        ]

        comment "===========================================\n   Sessions table – responsive column hiding\n   ==========================================="
        comment "nth-child is 1-based and includes the checkbox column (col 1)."

        comment "≤1400px: hide Verbose (col 9) and Reasoning (col 10)"
        media "max-width: 1400px" [
            style [
                ".data-table th:nth-child(9)"
                ".data-table td:nth-child(9)"
                ".data-table th:nth-child(10)"
                ".data-table td:nth-child(10)"
            ] [
                "display", "none"
            ]
        ]

        comment "≤1100px: also hide Fast (col 8) and Kind (col 4)"
        media "max-width: 1100px" [
            style [
                ".data-table th:nth-child(4)"
                ".data-table td:nth-child(4)"
                ".data-table th:nth-child(8)"
                ".data-table td:nth-child(8)"
            ] [
                "display", "none"
            ]

            style [ ".data-table th"; ".data-table td" ] [
                "padding", "8px 10px"
            ]
        ]

        comment "≤900px: also hide Thinking (col 7) and Label (col 3)"
        media "max-width: 900px" [
            style [
                ".data-table th:nth-child(3)"
                ".data-table td:nth-child(3)"
                ".data-table th:nth-child(7)"
                ".data-table td:nth-child(7)"
            ] [
                "display", "none"
            ]
        ]

        comment "≤768px: also hide Tokens (col 6); tighten padding; stack pagination"
        media "max-width: 768px" [
            style [
                ".data-table th:nth-child(6)"
                ".data-table td:nth-child(6)"
            ] [
                "display", "none"
            ]

            style [ ".data-table th"; ".data-table td" ] [
                "padding", "8px 6px"
                "font-size", "12px"
            ]

            style [ ".data-table-pagination" ] [
                "flex-direction", "column"
                "align-items", "stretch"
                "gap", "8px"
                "padding", "10px 8px"
            ]

            style [ ".data-table-pagination__info" ] [
                "text-align", "center"
            ]

            style [ ".data-table-pagination__controls" ] [
                "justify-content", "center"
            ]

            style [ ".data-table-search input" ] [
                "font-size", "14px"
                "padding", "8px 10px"
            ]

            style [ ".data-table-wrapper" ] [
                "border-radius", "var(--radius-sm)"
            ]

            style [ ".session-key-cell" ] [
                "max-width", "200px"
            ]

            style [
                ".session-key-cell .session-link"
                ".session-key-cell .session-key-display-name"
            ] [
                "overflow", "hidden"
                "text-overflow", "ellipsis"
                "white-space", "nowrap"
                "overflow-wrap", "normal"
                "word-break", "normal"
            ]

            style [ ".filters" ] [
                "flex-wrap", "wrap"
                "gap", "8px"
            ]
        ]

        comment "≤500px: tighten further, truncate key column"
        media "max-width: 500px" [
            style [ ".data-table th"; ".data-table td" ] [
                "padding", "6px 4px"
                "font-size", "11px"
            ]

            style [ ".session-key-cell" ] [
                "max-width", "140px"
            ]
        ]
    ]

let render nodes =
    let output = StringBuilder()

    let indent level =
        String(' ', level * 2)

    let rec writeNodes level (items: CssNode list) =
        for node in items do
            match node with
            | Comment text ->
                let lines = text.Split('\n')
                output.Append(indent level).Append("/* ").Append(lines.[0]).AppendLine() |> ignore
                for i in 1 .. lines.Length - 1 do
                    output.Append(indent level).Append("   ").AppendLine(lines.[i]) |> ignore
                output.Append(indent level).Append("*/").AppendLine() |> ignore
            | Style (selectors, declarations) ->
                output.Append(indent level).AppendLine(String.Join(",\n" + indent level, selectors)) |> ignore
                output.Append(indent level).AppendLine("{") |> ignore
                for propertyName, value in declarations do
                    output.Append(indent (level + 1))
                          .Append(propertyName)
                          .Append(": ")
                          .Append(value)
                          .AppendLine(";") |> ignore
                output.Append(indent level).AppendLine("}") |> ignore
            | Media (query, children) ->
                output.Append(indent level).Append("@media (").Append(query).AppendLine(") {") |> ignore
                writeNodes (level + 1) children
                output.Append(indent level).AppendLine("}") |> ignore

    writeNodes 0 nodes
    output.ToString()

[<EntryPoint>]
let main argv =
    if argv.Length <> 1 then
        invalidArg "argv" "Provide the output file path as the sole parameter."

    File.WriteAllText(argv.[0], render document, UTF8Encoding(false))
    0
