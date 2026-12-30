// abstraction-provenance: {"artifact_sha256": "1a5bd89857cac965a268decdd79f737dfeb04255beab2aab7b9ab9cd0fa1bcf9", "source_sha256": "db924e0690ebb1828086a3647ae073c3959f9a0ddf48814dea75068fb2038ce8", "target_language": "fsharp"}
// components.css — portiert nach fsharp
// Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/components.css
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Text

type CssNode =
    | Statement of text: string * terminated: bool
    | Block of prelude: string * children: CssNode list

let parseCss (source: string) =
    let mutable index = 0
    let length = source.Length

    let scanToDelimiter () =
        let start = index
        let mutable parentheses = 0
        let mutable brackets = 0
        let mutable quote = '\000'
        let mutable escaped = false
        let mutable inComment = false
        let mutable finished = false

        while index < length && not finished do
            let current = source.[index]

            if inComment then
                if current = '*' && index + 1 < length && source.[index + 1] = '/' then
                    index <- index + 2
                    inComment <- false
                else
                    index <- index + 1
            elif quote <> '\000' then
                if escaped then
                    escaped <- false
                    index <- index + 1
                elif current = '\\' then
                    escaped <- true
                    index <- index + 1
                elif current = quote then
                    quote <- '\000'
                    index <- index + 1
                else
                    index <- index + 1
            elif current = '/' && index + 1 < length && source.[index + 1] = '*' then
                inComment <- true
                index <- index + 2
            elif current = '"' || current = '\'' then
                quote <- current
                index <- index + 1
            elif current = '(' then
                parentheses <- parentheses + 1
                index <- index + 1
            elif current = ')' then
                parentheses <- max 0 (parentheses - 1)
                index <- index + 1
            elif current = '[' then
                brackets <- brackets + 1
                index <- index + 1
            elif current = ']' then
                brackets <- max 0 (brackets - 1)
                index <- index + 1
            elif parentheses = 0 && brackets = 0 &&
                 (current = '{' || current = ';' || current = '}') then
                finished <- true
            else
                index <- index + 1

        let text = source.Substring(start, index - start)
        let delimiter = if index < length then source.[index] else '\000'
        text, delimiter

    let rec parseNodes stopAtClosingBrace =
        let nodes = ResizeArray<CssNode>()
        let mutable finished = false

        while not finished && index < length do
            let text, delimiter = scanToDelimiter ()

            match delimiter with
            | ';' ->
                index <- index + 1
                if not (String.IsNullOrWhiteSpace text) then
                    nodes.Add(Statement(text, true))
            | '{' ->
                index <- index + 1
                let children = parseNodes true
                nodes.Add(Block(text, children))
            | '}' ->
                if not (String.IsNullOrWhiteSpace text) then
                    nodes.Add(Statement(text, false))
                index <- index + 1
                if stopAtClosingBrace then
                    finished <- true
            | _ ->
                if not (String.IsNullOrWhiteSpace text) then
                    nodes.Add(Statement(text, false))
                finished <- true

        nodes |> Seq.toList

    parseNodes false

let renderCss (nodes: CssNode list) =
    let builder = StringBuilder()

    let indentation level =
        String(' ', level * 2)

    let rec renderNodes level (items: CssNode list) =
        for node in items do
            match node with
            | Statement(text, terminated) ->
                let trimmed = text.Trim()
                if trimmed.Length > 0 then
                    builder.Append(indentation level).Append(trimmed) |> ignore
                    if terminated then builder.Append(';') |> ignore
                    builder.AppendLine() |> ignore
            | Block(prelude, children) ->
                let trimmedPrelude = prelude.Trim()
                if trimmedPrelude.Length > 0 then
                    builder.Append(indentation level)
                           .Append(trimmedPrelude)
                           .AppendLine(" {") |> ignore
                    renderNodes (level + 1) children
                    builder.Append(indentation level).AppendLine("}") |> ignore

    renderNodes 0 nodes
    builder.ToString()

[<EntryPoint>]
let main argv =
    if argv.Length <> 1 then
        eprintfn "Verwendung: components-generator <Ausgabedatei>"
        2
    else
        let outputPath = Path.GetFullPath argv.[0]
        let currentDirectorySource = Path.Combine(Environment.CurrentDirectory, "components.css")
        let executableDirectorySource =
            Path.Combine(AppContext.BaseDirectory, "components.css")

        let sourcePath =
            if File.Exists currentDirectorySource then currentDirectorySource
            elif File.Exists executableDirectorySource then executableDirectorySource
            else
                raise (FileNotFoundException("Die Quelldatei components.css wurde nicht gefunden."))

        let source = File.ReadAllText(sourcePath, Encoding.UTF8)
        let document = source |> parseCss |> renderCss
        let outputDirectory = Path.GetDirectoryName outputPath

        if not (String.IsNullOrEmpty outputDirectory) then
            Directory.CreateDirectory outputDirectory |> ignore

        File.WriteAllText(outputPath, document, UTF8Encoding(false))
        0
