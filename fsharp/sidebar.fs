// abstraction-provenance: {"artifact_sha256": "d22e3966bd913bf767b9e6cdbee568378231a659b5be914b01e6a2b42e204ecd", "source_sha256": "495ea0a0b976b10360709637ad086ec1b1fd4496c479c1d93db8b3acf95f1318", "target_language": "fsharp"}
// sidebar.css — portiert nach fsharp
// Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/chat/sidebar.css
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Text

type CssItem =
    | Declaration of string * string
    | InlineComment of string

type CssNode =
    | StyleRule of string * CssItem list
    | GroupRule of string * CssNode list
    | Comment of string

let decl name value = Declaration(name, value)
let rule selector items = StyleRule(selector, items)
let group prelude nodes = GroupRule(prelude, nodes)
let comment text = Comment text

let stylesheet =
    [
        comment "Split View Layout"
        rule ".chat-split-container" [
            decl "display" "flex"
            decl "gap" "0"
            decl "flex" "1"
            decl "min-height" "0"
            decl "height" "100%"
        ]

        rule ".chat-main" [
            decl "min-width" "312px"
            decl "display" "flex"
            decl "flex-direction" "column"
            decl "overflow" "hidden"
            InlineComment "Smooth transition when sidebar opens/closes"
            decl "transition" "flex 250ms ease-out"
        ]

        rule ".chat-sidebar" [
            decl "flex" "1"
            decl "min-width" "300px"
            decl "border-left" "1px solid var(--border)"
            decl "display" "flex"
            decl "flex-direction" "column"
            decl "overflow" "hidden"
            decl "animation" "slide-in 200ms ease-out"
        ]

        group "@keyframes slide-in" [
            rule "from" [
                decl "opacity" "0"
                decl "transform" "translateX(20px)"
            ]
            rule "to" [
                decl "opacity" "1"
                decl "transform" "translateX(0)"
            ]
        ]

        comment "Sidebar Panel"
        rule ".sidebar-panel" [
            decl "display" "flex"
            decl "flex-direction" "column"
            decl "height" "100%"
            decl "background" "var(--panel)"
        ]

        rule ".sidebar-header" [
            decl "display" "flex"
            decl "justify-content" "space-between"
            decl "align-items" "center"
            decl "padding" "12px 16px"
            decl "border-bottom" "1px solid var(--border)"
            decl "flex-shrink" "0"
            decl "position" "sticky"
            decl "top" "0"
            decl "z-index" "10"
            decl "background" "var(--panel)"
        ]

        comment "Smaller close button for sidebar"
        rule ".sidebar-header .btn" [
            decl "padding" "4px 8px"
            decl "font-size" "14px"
            decl "min-width" "auto"
            decl "line-height" "1"
        ]

        rule ".sidebar-title" [
            decl "font-weight" "600"
            decl "font-size" "14px"
        ]

        rule ".sidebar-content" [
            decl "flex" "1"
            decl "overflow" "auto"
            decl "padding" "16px"
        ]

        rule ".sidebar-markdown" [
            decl "font-size" "14px"
            decl "line-height" "1.6"
            decl "color" "var(--text)"
        ]

        comment "── Headings ──"
        rule ".sidebar-markdown :where(h1)" [
            decl "font-size" "1.65em"
            decl "font-weight" "700"
            decl "letter-spacing" "-0.025em"
            decl "margin" "1.6em 0 0.6em"
            decl "padding-bottom" "0.35em"
            decl "border-bottom" "1px solid var(--border)"
            decl "line-height" "1.25"
        ]

        rule ".sidebar-markdown :where(h2)" [
            decl "font-size" "1.35em"
            decl "font-weight" "650"
            decl "letter-spacing" "-0.02em"
            decl "margin" "1.4em 0 0.5em"
            decl "padding-bottom" "0.25em"
            decl "border-bottom" "1px solid var(--border)"
            decl "line-height" "1.3"
        ]

        rule ".sidebar-markdown :where(h3)" [
            decl "font-size" "1.15em"
            decl "font-weight" "600"
            decl "letter-spacing" "-0.01em"
            decl "margin" "1.2em 0 0.4em"
            decl "line-height" "1.35"
        ]

        rule ".sidebar-markdown :where(h4, h5, h6)" [
            decl "font-size" "1em"
            decl "font-weight" "600"
            decl "margin" "1em 0 0.35em"
            decl "line-height" "1.4"
            decl "color" "var(--text-strong)"
        ]

        rule ".sidebar-markdown > :where(h1, h2, h3, h4, h5, h6):first-child" [
            decl "margin-top" "0"
        ]

        comment "── Paragraphs & spacing ──"
        rule ".sidebar-markdown :where(p, ul, ol, pre, blockquote, table, details)" [
            decl "margin" "0"
        ]

        rule ".sidebar-markdown :where(p + p, p + ul, p + ol, p + pre, p + blockquote, p + table, p + details)" [
            decl "margin-top" "0.75em"
        ]

        rule ".sidebar-markdown :where(h1 + p, h2 + p, h3 + p, h4 + p)" [
            decl "margin-top" "0"
        ]

        comment "── Lists ──"
        rule ".sidebar-markdown :where(ul, ol)" [
            decl "padding-left" "1.6em"
        ]

        rule ".sidebar-markdown :where(li + li)" [
            decl "margin-top" "0.3em"
        ]

        rule ".sidebar-markdown :where(li > p)" [
            decl "margin-top" "0.25em"
        ]

        rule ".sidebar-markdown :where(li > ul, li > ol)" [
            decl "margin-top" "0.25em"
        ]

        comment "── Links ──"
        rule ".sidebar-markdown :where(a)" [
            decl "color" "var(--accent)"
            decl "text-decoration" "underline"
            decl "text-underline-offset" "2px"
            decl "text-decoration-color" "color-mix(in srgb, var(--accent) 40%, transparent)"
            decl "transition" "text-decoration-color var(--duration-fast) ease"
        ]

        rule ".sidebar-markdown :where(a:hover)" [
            decl "text-decoration-color" "var(--accent)"
        ]

        comment "── Inline code ──"
        rule ".sidebar-markdown code" [
            decl "font-family" "var(--mono)"
            decl "font-size" "0.88em"
        ]

        rule ".sidebar-markdown :where(:not(pre) > code)" [
            decl "padding" "0.15em 0.4em"
            decl "border-radius" "var(--radius-sm)"
            decl "background" "rgba(0, 0, 0, 0.12)"
            decl "border" "1px solid var(--border)"
        ]

        rule ":root[data-theme-mode=\"light\"] .sidebar-markdown :where(:not(pre) > code)" [
            decl "background" "rgba(0, 0, 0, 0.06)"
        ]

        comment "── Code blocks ──"
        rule ".sidebar-markdown pre" [
            decl "background" "rgba(0, 0, 0, 0.12)"
            decl "border" "1px solid var(--border)"
            decl "border-radius" "var(--radius-md)"
            decl "padding" "14px 16px"
            decl "overflow-x" "auto"
            decl "margin-top" "0.75em"
        ]

        rule ":root[data-theme-mode=\"light\"] .sidebar-markdown pre" [
            decl "background" "rgba(0, 0, 0, 0.04)"
        ]

        rule ".sidebar-markdown :where(pre code)" [
            decl "background" "none"
            decl "border" "none"
            decl "padding" "0"
            decl "font-size" "12.5px"
            decl "line-height" "1.55"
        ]

        comment "── Blockquotes ──"
        rule ".sidebar-markdown :where(blockquote)" [
            decl "border-left" "3px solid var(--border-strong)"
            decl "padding" "8px 14px"
            decl "margin-left" "0"
            decl "margin-top" "0.75em"
            decl "color" "var(--muted)"
            decl "background" "rgba(255, 255, 255, 0.02)"
            decl "border-radius" "0 var(--radius-sm) var(--radius-sm) 0"
        ]

        rule ":root[data-theme-mode=\"light\"] .sidebar-markdown :where(blockquote)" [
            decl "background" "rgba(0, 0, 0, 0.025)"
        ]

        rule ".sidebar-markdown :where(blockquote blockquote)" [
            decl "margin-top" "8px"
        ]

        comment "── Tables ──"
        rule ".sidebar-markdown :where(table)" [
            decl "margin-top" "0.75em"
            decl "border-collapse" "collapse"
            decl "width" "100%"
            decl "font-size" "13px"
            decl "display" "block"
            decl "overflow-x" "auto"
        ]

        rule ".sidebar-markdown :where(th, td)" [
            decl "border" "1px solid var(--border)"
            decl "padding" "8px 12px"
            decl "text-align" "left"
            decl "vertical-align" "top"
        ]

        rule ".sidebar-markdown :where(th)" [
            decl "font-weight" "600"
            decl "font-size" "12px"
            decl "color" "var(--muted)"
            decl "background" "var(--secondary)"
            decl "text-transform" "uppercase"
            decl "letter-spacing" "0.03em"
        ]

        rule ".sidebar-markdown :where(tbody tr:hover)" [
            decl "background" "var(--bg-hover)"
        ]

        comment "── Horizontal rules ──"
        rule ".sidebar-markdown :where(hr)" [
            decl "border" "none"
            decl "border-top" "1px solid var(--border)"
            decl "margin" "1.5em 0"
        ]

        comment "── Bold / italic ──"
        rule ".sidebar-markdown :where(strong)" [
            decl "font-weight" "600"
            decl "color" "var(--text-strong)"
        ]

        comment "── Images ──"
        rule ".sidebar-markdown .markdown-inline-image" [
            decl "display" "block"
            decl "max-width" "100%"
            decl "max-height" "420px"
            decl "width" "auto"
            decl "height" "auto"
            decl "border" "1px solid var(--border)"
            decl "border-radius" "var(--radius-md)"
            decl "background" "color-mix(in srgb, var(--secondary) 70%, transparent)"
            decl "object-fit" "contain"
            decl "margin-top" "0.75em"
        ]

        comment "── Details / summary ──"
        rule ".sidebar-markdown :where(details)" [
            decl "margin-top" "0.75em"
            decl "border" "1px solid var(--border)"
            decl "border-radius" "var(--radius-md)"
            decl "background" "var(--bg-elevated)"
            decl "overflow" "hidden"
        ]

        rule ".sidebar-markdown :where(summary)" [
            decl "cursor" "pointer"
            decl "padding" "8px 12px"
            decl "font-weight" "500"
            decl "font-size" "13px"
            decl "user-select" "none"
            decl "transition" "background var(--duration-fast) ease"
        ]

        rule ".sidebar-markdown :where(summary:hover)" [
            decl "background" "var(--bg-hover)"
        ]

        rule ".sidebar-markdown :where(details[open] > :not(summary))" [
            decl "padding" "0 12px 10px"
        ]

        group "@media (max-width: 768px)" [
            rule ".chat-split-container--open" [
                decl "position" "fixed"
                decl "top" "0"
                decl "left" "0"
                decl "right" "0"
                decl "bottom" "0"
                decl "z-index" "1000"
            ]

            rule ".chat-split-container--open .chat-main" [
                decl "display" "none"
                InlineComment "Hide chat on mobile when sidebar open"
            ]

            rule ".chat-split-container--open .chat-sidebar" [
                decl "width" "100%"
                decl "min-width" "0"
                decl "border-left" "none"
            ]
        ]
    ]

let rec renderNode indent node =
    let padding = String.replicate indent " "

    match node with
    | Comment text ->
        padding + "/* " + text + " */"
    | StyleRule (selector, items) ->
        let renderedItems =
            items
            |> List.map (function
                | Declaration (name, value) -> padding + "  " + name + ": " + value + ";"
                | InlineComment text -> padding + "  /* " + text + " */")
            |> String.concat "\n"

        padding + selector + " {\n" + renderedItems + "\n" + padding + "}"
    | GroupRule (prelude, nodes) ->
        let renderedNodes =
            nodes
            |> List.map (renderNode (indent + 2))
            |> String.concat "\n\n"

        padding + prelude + " {\n" + renderedNodes + "\n" + padding + "}"

[<EntryPoint>]
let main argv =
    if argv.Length <> 1 then
        eprintfn "Usage: sidebar-css <output-file>"
        1
    else
        let css =
            stylesheet
            |> List.map (renderNode 0)
            |> String.concat "\n\n"

        File.WriteAllText(argv.[0], css + "\n", UTF8Encoding(false))
        0
