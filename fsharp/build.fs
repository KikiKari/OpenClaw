// abstraction-provenance: {"artifact_sha256": "a39f780534330d76a48b0593a99276d1a3eeb7e546438f012a05ac6e73b9a07c", "source_sha256": "b57d840ae8f4e93873b629fba6fcf02bb0383bc628d421377cbb58e477d44a7e", "target_language": "fsharp"}
// build.mjs — portiert nach fsharp
// Quelle: javascript, OpenClaw@gateway1:.web/build.mjs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Text
open System.Threading.Tasks

let escape (text: string) : string =
    text
        .Replace("&", "&amp;")
        .Replace("<", "&lt;")
        .Replace(">", "&gt;")
        .Replace("\"", "&quot;")
        .Replace("'", "&#39;")

async {
    let! readme = File.ReadAllTextAsync("README.md") |> Async.AwaitTask

    let html = $"""<!doctype html>
<html lang="de">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <title>OpenClaw · Gateway 1</title>
  <style>
    body{{font:16px/1.6 system-ui,sans-serif;background:#0b1422;color:#e9eef7;margin:0}}
    main{{max-width:1000px;margin:auto;padding:2rem}}
    nav{{display:flex;gap:1rem;flex-wrap:wrap}}
    a{{color:#8ee6da}}
    pre{{white-space:pre-wrap;overflow-wrap:anywhere;font:inherit;background:#142238;border:1px solid #304158;border-radius:8px;padding:1.5rem}}
  </style>
</head>
<body><main>
  <h1>OpenClaw · Gateway 1</h1>
  <nav aria-label="Branches">
    <a href="https://github.com/KikiKari/OpenClaw/tree/main">main</a>
    <a href="https://github.com/KikiKari/OpenClaw/tree/gateway1">gateway1</a>
    <a href="https://github.com/KikiKari/OpenClaw/tree/gateway1-abstractions">gateway1-abstractions</a>
  </nav>
  <h2>README</h2><pre>{escape readme}</pre>
</main></body></html>"""

    Directory.CreateDirectory("dist") |> ignore
    do! File.WriteAllTextAsync("dist/index.html", html, Encoding.UTF8) |> Async.AwaitTask
} |> Async.RunSynchronously
