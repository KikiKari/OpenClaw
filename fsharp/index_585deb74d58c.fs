// abstraction-provenance: {"artifact_sha256": "8087f487dc557f67e9ef0bfa4f2a0ecb7fddf701a4a5329e9a188d17d723ccb9", "source_sha256": "daf22c296c801d3d533083361cc59fbdc22e5bfe528aa4bad1973b54cc5448a4", "target_language": "fsharp"}
// index.css — portiert nach fsharp
// Quelle: css, OpenClaw@main:src/index.css
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

type Declaration = { Property: string; Value: string }
type Rule = { Selector: string; Declarations: Declaration list }

let renderDeclaration (declaration: Declaration) =
    let lines = declaration.Value.Split('\n')
    let firstLine = lines.[0]
    let continuationLines =
        lines
        |> Array.skip 1
        |> Array.map (fun line -> "    " + line)
    let renderedLines =
        Array.append [| sprintf "  %s: %s" declaration.Property firstLine |] continuationLines
    (String.concat "\n" renderedLines) + ";"

let renderRule (rule: Rule) =
    let declarations =
        rule.Declarations
        |> List.map renderDeclaration
        |> String.concat "\n"
    sprintf "%s {\n%s\n}" rule.Selector declarations

let renderStylesheet (rules: Rule list) =
    rules
    |> List.map renderRule
    |> String.concat "\n\n"
    |> fun css -> css + "\n"

let stylesheet =
    [
        {
            Selector = "body"
            Declarations =
                [
                    { Property = "margin"; Value = "0" }
                    {
                        Property = "font-family"
                        Value = "-apple-system, BlinkMacSystemFont, 'Segoe UI', 'Roboto', 'Oxygen',\n'Ubuntu', 'Cantarell', 'Fira Sans', 'Droid Sans', 'Helvetica Neue',\nsans-serif"
                    }
                    { Property = "-webkit-font-smoothing"; Value = "antialiased" }
                    { Property = "-moz-osx-font-smoothing"; Value = "grayscale" }
                ]
        }
        {
            Selector = "code"
            Declarations =
                [
                    {
                        Property = "font-family"
                        Value = "source-code-pro, Menlo, Monaco, Consolas, 'Courier New',\nmonospace"
                    }
                ]
        }
    ]

[<EntryPoint>]
let main argv =
    if argv.Length <> 1 then
        eprintfn "Usage: %s <output-file>" (System.Reflection.Assembly.GetExecutingAssembly().GetName().Name)
        1
    else
        let css = renderStylesheet stylesheet
        System.IO.File.WriteAllText(argv.[0], css)
        0
