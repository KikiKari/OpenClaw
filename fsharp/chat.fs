// abstraction-provenance: {"artifact_sha256": "0d17551b2d536c09ac429ae41590bd40cd99c5933b4a9a96f1d15fd869c8f31e", "source_sha256": "f1fb75db28e47070c42c0b401c9bdae5ac468bcd98550232038e409983691fad", "target_language": "fsharp"}
// chat.css — portiert nach fsharp
// Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/chat.css
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO

type CssNode =
    | Import of string

let nodes: CssNode list =
    [
        Import "./chat/layout.css"
        Import "./chat/text.css"
        Import "./chat/grouped.css"
        Import "./chat/tool-cards.css"
        Import "./chat/sidebar.css"
    ]

let render node =
    match node with
    | Import path -> sprintf "@import \"%s\";" path

let document =
    (nodes |> List.map render |> String.concat Environment.NewLine)
    + Environment.NewLine

let outputPath = Environment.GetCommandLineArgs().[1]
File.WriteAllText(outputPath, document)
