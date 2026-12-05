// abstraction-provenance: {"artifact_sha256": "ef2939bb2fd146009af44533a52a235a18bae59e206b74c314c2ea2dc4302522", "source_sha256": "08fdd65a33a6ec90261b4ce48be82ca8338400da1b321dfc70a57bedabfa45aa", "target_language": "fsharp"}
// App.css — portiert nach fsharp
// Quelle: css, OpenClaw@main:src/App.css
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

type Declaration = { Property: string; Values: string list }

type Rule = { Selector: string; Declarations: Declaration list }

let single property value =
    { Property = property; Values = [ value ] }

let multi property values =
    { Property = property; Values = values }

let renderDeclaration (declaration: Declaration) =
    match declaration.Values with
    | [ value ] ->
        sprintf "  %s: %s;\n" declaration.Property value
    | values ->
        let body =
            values
            |> List.map (fun value -> "    " + value)
            |> String.concat "\n"
        sprintf "  %s:\n%s;\n" declaration.Property body

let renderRule (rule: Rule) =
    let declarations =
        rule.Declarations
        |> List.map renderDeclaration
        |> String.concat ""
    sprintf "%s {\n%s}\n" rule.Selector declarations

let renderStylesheet rules =
    rules
    |> List.map renderRule
    |> String.concat "\n"

let rules =
    [
        { Selector = ":root"
          Declarations =
            [
                single "color-scheme" "dark"
                single "font-family" "Inter, ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, \"Segoe UI\", sans-serif"
                single "background" "#0b1020"
                single "color" "#eef2ff"
            ] }
        { Selector = "*"
          Declarations =
            [
                single "box-sizing" "border-box"
            ] }
        { Selector = "body"
          Declarations =
            [
                single "margin" "0"
                single "min-width" "320px"
                single "min-height" "100vh"
                multi "background"
                    [
                        "radial-gradient(circle at 20% 20%, rgba(56, 189, 248, 0.22), transparent 30rem),"
                        "radial-gradient(circle at 80% 10%, rgba(168, 85, 247, 0.2), transparent 28rem),"
                        "linear-gradient(135deg, #050816 0%, #111827 55%, #172033 100%)"
                    ]
            ] }
        { Selector = ".page-shell"
          Declarations =
            [
                single "min-height" "100vh"
                single "display" "grid"
                single "place-items" "center"
                single "padding" "2rem"
            ] }
        { Selector = ".hero-card"
          Declarations =
            [
                single "width" "min(100%, 56rem)"
                single "padding" "clamp(2rem, 6vw, 4.5rem)"
                single "border" "1px solid rgba(148, 163, 184, 0.28)"
                single "border-radius" "2rem"
                single "background" "rgba(15, 23, 42, 0.72)"
                single "box-shadow" "0 2rem 6rem rgba(0, 0, 0, 0.35)"
                single "backdrop-filter" "blur(18px)"
            ] }
        { Selector = ".eyebrow"
          Declarations =
            [
                single "margin" "0 0 1rem"
                single "color" "#67e8f9"
                single "font-size" "0.8rem"
                single "font-weight" "700"
                single "letter-spacing" "0.18em"
                single "text-transform" "uppercase"
            ] }
        { Selector = "h1"
          Declarations =
            [
                single "margin" "0"
                single "max-width" "12ch"
                single "font-size" "clamp(2.75rem, 8vw, 6rem)"
                single "line-height" "0.95"
                single "letter-spacing" "-0.06em"
            ] }
        { Selector = ".lead"
          Declarations =
            [
                single "margin" "1.5rem 0 0"
                single "max-width" "42rem"
                single "color" "#cbd5e1"
                single "font-size" "clamp(1.05rem, 2vw, 1.35rem)"
                single "line-height" "1.65"
            ] }
        { Selector = ".link-grid"
          Declarations =
            [
                single "display" "grid"
                single "gap" "0.85rem"
                single "margin-top" "2rem"
            ] }
        { Selector = ".link-grid a"
          Declarations =
            [
                single "display" "flex"
                single "align-items" "center"
                single "justify-content" "space-between"
                single "gap" "1rem"
                single "padding" "1rem 1.15rem"
                single "border" "1px solid rgba(148, 163, 184, 0.25)"
                single "border-radius" "1rem"
                single "color" "#f8fafc"
                single "text-decoration" "none"
                single "background" "rgba(255, 255, 255, 0.06)"
            ] }
        { Selector = ".link-grid a:hover,\n.link-grid a:focus-visible"
          Declarations =
            [
                single "border-color" "rgba(103, 232, 249, 0.75)"
                single "outline" "none"
                single "background" "rgba(103, 232, 249, 0.12)"
            ] }
    ]

[<EntryPoint>]
let main argv =
    if argv.Length <> 1 then
        eprintfn "Usage: App <output-file>"
        1
    else
        let css = renderStylesheet rules
        System.IO.File.WriteAllText(argv.[0], css)
        0
