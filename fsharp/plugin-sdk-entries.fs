// abstraction-provenance: {"artifact_sha256": "a031de70f0f75df6bfc6aeb6187ed93e51b846c33ec027bd9adfec2a6f3b9783", "source_sha256": "699e55f009a641b1e2d4731339209c67edf668d4eb64fbac2f747528954b8ca9", "target_language": "fsharp"}
// plugin-sdk-entries.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/plugin-sdk-entries.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

module PluginSdkEntries

open System.Collections.Generic
open System.IO
open System.Text.Json

let private loadPluginSdkEntrypoints () =
    use document =
        JsonDocument.Parse(
            File.ReadAllText(Path.Combine(__SOURCE_DIRECTORY__, "plugin-sdk-entrypoints.json"))
        )

    document.RootElement.EnumerateArray()
    |> Seq.map (fun entry -> entry.GetString())
    |> Seq.toArray

let pluginSdkEntrypoints = loadPluginSdkEntrypoints ()

let pluginSdkSubpaths =
    pluginSdkEntrypoints
    |> Array.filter (fun entry -> entry <> "index")

let buildPluginSdkEntrySources () =
    let sources = Dictionary<string, string>()

    for entry in pluginSdkEntrypoints do
        sources[entry] <- "src/plugin-sdk/" + entry + ".ts"

    sources

let buildPluginSdkSpecifiers () =
    pluginSdkEntrypoints
    |> Array.map (fun entry ->
        if entry = "index" then
            "openclaw/plugin-sdk"
        else
            "openclaw/plugin-sdk/" + entry)

let buildPluginSdkPackageExports () =
    let exports = Dictionary<string, Dictionary<string, string>>()

    for entry in pluginSdkEntrypoints do
        let key =
            if entry = "index" then
                "./plugin-sdk"
            else
                "./plugin-sdk/" + entry

        let entryExports = Dictionary<string, string>()
        entryExports["types"] <- "./dist/plugin-sdk/" + entry + ".d.ts"
        entryExports["default"] <- "./dist/plugin-sdk/" + entry + ".js"
        exports[key] <- entryExports

    exports

let listPluginSdkDistArtifacts () =
    pluginSdkEntrypoints
    |> Array.collect (fun entry ->
        [|
            "dist/plugin-sdk/" + entry + ".js"
            "dist/plugin-sdk/" + entry + ".d.ts"
        |])
