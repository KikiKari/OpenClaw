// abstraction-provenance: {"artifact_sha256": "be1c15ad8ee38dcdc05043c47ffa0431256964e745da7c6e694c5be3a8b78ad5", "source_sha256": "44c9196ec2dbaf8ef45323397e44f66d128313ddae44f9dfc8bba7439fe6e844", "target_language": "fsharp"}
// sync-plugin-sdk-exports.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/sync-plugin-sdk-exports.mjs
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO
open System.Text
open System.Text.Json
open System.Text.Json.Nodes

let runNode (code: string) (input: string option) =
    let startInfo = ProcessStartInfo()
    startInfo.FileName <- "node"
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardInput <- true
    startInfo.RedirectStandardOutput <- true
    startInfo.RedirectStandardError <- true
    startInfo.ArgumentList.Add("--input-type=module")
    startInfo.ArgumentList.Add("-e")
    startInfo.ArgumentList.Add(code)

    use process = new Process()
    process.StartInfo <- startInfo
    process.Start() |> ignore

    match input with
    | Some text -> process.StandardInput.Write(text)
    | None -> ()

    process.StandardInput.Close()
    let output = process.StandardOutput.ReadToEnd()
    let error = process.StandardError.ReadToEnd()
    process.WaitForExit()

    if process.ExitCode <> 0 then
        failwith error

    output

let cloneNode (node: JsonNode) =
    if isNull node then null
    else JsonNode.Parse(node.ToJsonString())

let jsStringifyCode =
    "let s=''; for await (const chunk of process.stdin) s+=chunk; const value=JSON.parse(s); process.stdout.write(JSON.stringify(value));"

let jsPrettyStringifyCode =
    "let s=''; for await (const chunk of process.stdin) s+=chunk; const value=JSON.parse(s); process.stdout.write(JSON.stringify(value,null,2));"

let packageJsonPath = Path.Combine(Environment.CurrentDirectory, "package.json")
let packageJson = JsonNode.Parse(File.ReadAllText(packageJsonPath)) :?> JsonObject

let currentExports =
    match packageJson["exports"] with
    | null -> JsonObject() :> JsonNode
    | value -> value

let syncedPluginSdkExportsJson =
    runNode
        "import { buildPluginSdkPackageExports } from './lib/plugin-sdk-entries.mjs'; process.stdout.write(JSON.stringify(buildPluginSdkPackageExports()));"
        None

let syncedPluginSdkExports =
    JsonNode.Parse(syncedPluginSdkExportsJson) :?> JsonObject

let entries (node: JsonNode) =
    match node with
    | :? JsonObject as obj ->
        obj
        |> Seq.map (fun (KeyValue(key, value)) -> key, value)
        |> Seq.toArray
    | :? JsonArray as array ->
        array
        |> Seq.mapi (fun index value -> string index, value)
        |> Seq.toArray
    | _ when not (isNull node) && node.GetValueKind() = JsonValueKind.String ->
        let value = node.GetValue<string>()
        value
        |> Seq.mapi (fun index character -> string index, JsonValue.Create(string character) :> JsonNode)
        |> Seq.toArray
    | _ -> [||]

let nextExports = JsonObject()
let mutable insertedPluginSdkExports = false

let insertSyncedExports () =
    for KeyValue(key, value) in syncedPluginSdkExports do
        nextExports[key] <- cloneNode value

for key, value in entries currentExports do
    if key.StartsWith("./plugin-sdk", StringComparison.Ordinal) then
        if not insertedPluginSdkExports then
            insertSyncedExports ()
            insertedPluginSdkExports <- true
    else
        nextExports[key] <- cloneNode value

        if key = "." && not insertedPluginSdkExports then
            insertSyncedExports ()
            insertedPluginSdkExports <- true

if not insertedPluginSdkExports then
    insertSyncedExports ()

let currentExportsJson =
    runNode jsStringifyCode (Some(currentExports.ToJsonString()))

let nextExportsJson =
    runNode jsStringifyCode (Some(nextExports.ToJsonString()))

if Environment.GetCommandLineArgs() |> Array.contains "--check" then
    if currentExportsJson <> nextExportsJson then
        Console.Error.WriteLine("plugin-sdk exports out of sync. Run `pnpm plugin-sdk:sync-exports`.")
        Environment.Exit(1)
    else
        Console.WriteLine("plugin-sdk exports synced.")
        Environment.Exit(0)
else
    packageJson["exports"] <- nextExports
    let packageJsonJson =
        runNode jsPrettyStringifyCode (Some(packageJson.ToJsonString()))
    File.WriteAllText(packageJsonPath, packageJsonJson + "\n", UTF8Encoding(false))
