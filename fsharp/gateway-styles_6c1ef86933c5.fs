// abstraction-provenance: {"artifact_sha256": "3b3283b59ce8667f8c1558ebb87551499699f291353d8d55eb18259e632d1cde", "source_sha256": "47d390b58fc734629c213c66e58cb7f0c68bbd896bac294215d12289e5e21c07", "target_language": "fsharp"}
// gateway-styles.css — portiert nach fsharp
// Quelle: css, OpenClaw@main:examples/gateway-styles.css
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

open System.IO
open System.Text

type Declaration =
    { Property: string
      Value: string }

type Rule =
    { Selectors: string list
      Declarations: Declaration list }

type Stylesheet =
    { Comment: string option
      Rules: Rule list }

let decl property value =
    { Property = property
      Value = value }

let rule selectors declarations =
    { Selectors = selectors
      Declarations = declarations }

let stylesheet =
    { Comment = Some "OpenClaw Gateway Dashboard"
      Rules =
        [ rule [ "*"; "*::before"; "*::after" ]
            [ decl "box-sizing" "border-box"
              decl "margin" "0"
              decl "padding" "0" ]
          rule [ ":root" ]
            [ decl "--bg" "#0d1117"
              decl "--surface" "#161b22"
              decl "--border" "#30363d"
              decl "--text" "#e6edf3"
              decl "--muted" "#8b949e"
              decl "--green" "#3fb950"
              decl "--yellow" "#d29922"
              decl "--red" "#f85149"
              decl "--accent" "#58a6ff" ]
          rule [ "body" ]
            [ decl "background" "var(--bg)"
              decl "color" "var(--text)"
              decl "font-family" "-apple-system, BlinkMacSystemFont, \"Segoe UI\", sans-serif"
              decl "min-height" "100vh" ]
          rule [ "header" ]
            [ decl "display" "flex"
              decl "align-items" "center"
              decl "gap" "1rem"
              decl "padding" "1.25rem 2rem"
              decl "border-bottom" "1px solid var(--border)"
              decl "background" "var(--surface)" ]
          rule [ "header h1" ]
            [ decl "font-size" "1.25rem"
              decl "color" "var(--accent)" ]
          rule [ ".badge" ]
            [ decl "padding" ".25rem .75rem"
              decl "border-radius" "999px"
              decl "font-size" ".75rem"
              decl "font-weight" "600"
              decl "background" "var(--border)"
              decl "color" "var(--muted)" ]
          rule [ ".badge.ok" ]
            [ decl "background" "#1a3a2a"
              decl "color" "var(--green)" ]
          rule [ ".badge.warn" ]
            [ decl "background" "#3a2e0a"
              decl "color" "var(--yellow)" ]
          rule [ ".badge.error" ]
            [ decl "background" "#3a1010"
              decl "color" "var(--red)" ]
          rule [ "main" ]
            [ decl "padding" "2rem"
              decl "max-width" "960px"
              decl "margin" "0 auto" ]
          rule [ ".grid" ]
            [ decl "display" "grid"
              decl "grid-template-columns" "repeat(auto-fit, minmax(260px, 1fr))"
              decl "gap" "1rem"
              decl "margin-bottom" "2rem" ]
          rule [ ".card" ]
            [ decl "background" "var(--surface)"
              decl "border" "1px solid var(--border)"
              decl "border-radius" "8px"
              decl "padding" "1.25rem"
              decl "position" "relative" ]
          rule [ ".card h2" ]
            [ decl "font-size" "1rem"
              decl "margin-bottom" ".25rem" ]
          rule [ ".card .endpoint" ]
            [ decl "font-size" ".8rem"
              decl "color" "var(--muted)" ]
          rule [ ".status-dot" ]
            [ decl "position" "absolute"
              decl "top" "1.25rem"
              decl "right" "1.25rem"
              decl "width" "10px"
              decl "height" "10px"
              decl "border-radius" "50%"
              decl "background" "var(--border)" ]
          rule [ ".status-dot.green" ]
            [ decl "background" "var(--green)"
              decl "box-shadow" "0 0 6px var(--green)" ]
          rule [ ".status-dot.red" ]
            [ decl "background" "var(--red)"
              decl "box-shadow" "0 0 6px var(--red)" ]
          rule [ ".metrics h2" ]
            [ decl "font-size" "1rem"
              decl "margin-bottom" "1rem" ]
          rule [ "table" ]
            [ decl "width" "100%"
              decl "border-collapse" "collapse"
              decl "font-size" ".875rem" ]
          rule [ "th"; "td" ]
            [ decl "padding" ".625rem 1rem"
              decl "text-align" "left"
              decl "border-bottom" "1px solid var(--border)" ]
          rule [ "th" ]
            [ decl "color" "var(--muted)"
              decl "font-weight" "500" ]
          rule [ "tr:last-child td" ]
            [ decl "border-bottom" "none" ] ] }

let render (sheet: Stylesheet) =
    let sb = StringBuilder()

    match sheet.Comment with
    | Some comment ->
        sb.Append("/* ").Append(comment).AppendLine(" */") |> ignore
        sb.AppendLine() |> ignore
    | None -> ()

    sheet.Rules
    |> List.iteri (fun index currentRule ->
        if index > 0 then
            sb.AppendLine() |> ignore

        sb.AppendLine(String.concat ", " currentRule.Selectors + " {") |> ignore

        currentRule.Declarations
        |> List.iter (fun declaration ->
            sb.Append("  ")
              .Append(declaration.Property)
              .Append(": ")
              .Append(declaration.Value)
              .AppendLine(";")
            |> ignore)

        sb.AppendLine("}") |> ignore)

    sb.ToString()

[<EntryPoint>]
let main argv =
    let path =
        if argv.Length > 0 then argv.[0]
        else "gateway-styles.css"

    File.WriteAllText(path, render stylesheet, UTF8Encoding(false))
    0
