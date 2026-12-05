// abstraction-provenance: {"artifact_sha256": "8ada1025006ea3fd7922600ed782e10bad0ff7b03a5389e5b803257652a3a327", "source_sha256": "735fe4b2c74b10f265f715cd4e85d574f46a7132d2e592703b5e712888470105", "target_language": "fsharp"}
// index.html — portiert nach fsharp
// Quelle: html, OpenClaw@main:index.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Text

type Attribute = string * string

type Node =
    | Doctype of string
    | Element of string * Attribute list * Node list
    | Text of string
    | Comment of string list

let voidElements =
    Set.ofList [
        "area"; "base"; "br"; "col"; "embed"; "hr"; "img"; "input";
        "link"; "meta"; "param"; "source"; "track"; "wbr"
    ]

let escapeText (s: string) =
    s.Replace("&", "&amp;").Replace("<", "&lt;").Replace(">", "&gt;")

let escapeAttr (s: string) =
    s.Replace("&", "&amp;").Replace("\"", "&quot;").Replace("<", "&lt;").Replace(">", "&gt;")

let rec renderNode (indent: int) (node: Node) : string =
    let indentStr = String.replicate (indent * 2) " "
    match node with
    | Doctype d ->
        indentStr + "<!DOCTYPE " + d + ">"
    | Text t ->
        indentStr + escapeText t
    | Comment lines ->
        let renderedLines =
            [ indentStr + "<!--" ]
            @ (lines |> List.map (fun line ->
                if line = "" then ""
                else indentStr + "  " + line))
            @ [ indentStr + "-->" ]
        String.Join("\n", renderedLines |> List.toArray)
    | Element (tag, attrs, children) ->
        let attrStr =
            attrs
            |> List.map (fun (k, v) -> sprintf " %s=\"%s\"" k (escapeAttr v))
            |> String.concat ""
        let openTag = sprintf "<%s%s" tag attrStr
        if voidElements.Contains(tag) then
            indentStr + openTag + " />"
        else
            match children with
            | [] ->
                indentStr + openTag + "></" + tag + ">"
            | [ Text t ] ->
                indentStr + openTag + ">" + escapeText t + "</" + tag + ">"
            | _ ->
                let childStr =
                    children
                    |> List.map (renderNode (indent + 1))
                    |> String.concat "\n"
                indentStr + openTag + ">\n" + childStr + "\n" + indentStr + "</" + tag + ">"

let document : Node list =
    [
        Doctype "html"
        Element ("html", [ ("lang", "de") ], [
            Element ("head", [], [
                Element ("meta", [ ("charset", "utf-8") ], [])
                Element ("link", [ ("rel", "icon"); ("href", "/favicon.ico") ], [])
                Element ("meta", [ ("name", "viewport"); ("content", "width=device-width, initial-scale=1") ], [])
                Element ("meta", [ ("name", "theme-color"); ("content", "#0b1020") ], [])
                Element ("meta", [ ("name", "description"); ("content", "OpenClaw Startseite für Repository, Dokumentation und Frontend-Branch.") ], [])
                Element ("link", [ ("rel", "apple-touch-icon"); ("href", "/logo192.png") ], [])
                Comment [
                    "manifest.json provides metadata used when your web app is installed on a"
                    "user's mobile device or desktop. See https://developers.google.com/web/fundamentals/web-app-manifest/"
                ]
                Element ("link", [ ("rel", "manifest"); ("href", "/manifest.json") ], [])
                Element ("title", [], [ Text "OpenClaw" ])
            ])
            Element ("body", [], [
                Element ("noscript", [], [ Text "You need to enable JavaScript to run this app." ])
                Element ("div", [ ("id", "root") ], [])
                Comment [
                    "This HTML file is a template."
                    "If you open it directly in the browser, you will see an empty page."
                    ""
                    "You can add webfonts, meta tags, or analytics to this file."
                    "The build step will place the bundled scripts into the <body> tag."
                    ""
                    "To begin the development, run `npm start` or `yarn start`."
                    "To create a production bundle, use `npm run build` or `yarn build`."
                ]
            ])
            Element ("script", [ ("type", "module"); ("src", "/src/index.jsx") ], [])
        ])
    ]

let renderDocument (nodes: Node list) : string =
    let sb = StringBuilder()
    nodes
    |> List.iteri (fun i node ->
        if i > 0 then sb.AppendLine() |> ignore
        sb.Append(renderNode 0 node) |> ignore)
    sb.AppendLine() |> ignore
    sb.ToString()

[<EntryPoint>]
let main argv =
    if argv.Length <> 1 then
        eprintfn "Usage: %s <output-file>" (System.Reflection.Assembly.GetExecutingAssembly().GetName().Name)
        1
    else
        let html = renderDocument document
        File.WriteAllText(argv.[0], html)
        0
