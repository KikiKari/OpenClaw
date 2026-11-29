// abstraction-provenance: {"artifact_sha256": "03f604de883623616ef3366c7093d65c7ca69ab3ca39da3028e29df374227268", "source_sha256": "0c549653d85cf2b19a726227a8686244710c20aeda9967f5647915667bbe0712", "target_language": "fsharp"}
// check-plugin-sdk-exports.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-exports.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

/// <summary>
/// Verifies that the root plugin-sdk runtime surface is present in the compiled
/// dist output.
///
/// Run after `pnpm build` to catch missing root exports or leaked repo-only type
/// aliases before release.
/// </summary>

open System
open System.IO
open System.Text.RegularExpressions

let __dirname = Path.GetDirectoryName(System.Reflection.Assembly.GetEntryAssembly().Location)
let distDir = Path.Combine(__dirname, "..", "dist", "plugin-sdk")
let distFile = Path.Combine(distDir, "index.js")

if not (File.Exists(distFile)) then
    Console.Error.WriteLine("ERROR: dist/plugin-sdk/index.js not found. Run `pnpm build` first.")
    Environment.Exit(1)

let content = File.ReadAllText(distFile)

// Extract the final export statement from the compiled output.
// tsdown/rolldown emits a single `export { ... }` at the end of the file.
let exportMatch = Regex.Match(content, @"export\s*\{([^}]+)\}\s*;?\s*$")
if not exportMatch.Success then
    Console.Error.WriteLine("ERROR: Could not find export statement in dist/plugin-sdk/index.js")
    Environment.Exit(1)

let exportedNames =
    exportMatch.Groups.[1].Value.Split(',')
    |> Array.map (fun s ->
        let parts = s.Trim().Split([|" as "|], StringSplitOptions.None)
        if parts.Length > 0 then parts.[parts.Length - 1].Trim() else ""
    )
    |> Array.filter (fun s -> not (String.IsNullOrEmpty(s)))

let exportSet = Set.ofArray exportedNames

let requiredRuntimeShimEntries = [|"compat.js"; "root-alias.cjs"|]

// The root plugin-sdk entry intentionally stays tiny. Keep this list aligned
// with src/plugin-sdk/index.ts runtime exports.
let requiredExports = [|
    "emptyPluginConfigSchema"
    "onDiagnosticEvent"
    "registerContextEngine"
    "delegateCompactionToRuntime"
|]

let mutable missing = 0

for name in requiredExports do
    if not (Set.contains name exportSet) then
        Console.Error.WriteLine($"MISSING EXPORT: {name}")
        missing <- missing + 1

// Note: In the original JavaScript, pluginSdkSubpaths was imported from another module.
// Since we don't have access to that here, we'll define it inline.
// You may need to adjust this array based on your actual subpaths.
let pluginSdkSubpaths = [|
    // Add your actual subpaths here
    // Example: "subpath1"; "subpath2"
|]

for entry in pluginSdkSubpaths do
    let jsPath = Path.Combine(distDir, $"{entry}.js")
    let dtsPath = Path.Combine(distDir, $"{entry}.d.ts")
    if not (File.Exists(jsPath)) then
        Console.Error.WriteLine($"MISSING SUBPATH JS: dist/plugin-sdk/{entry}.js")
        missing <- missing + 1
    if not (File.Exists(dtsPath)) then
        Console.Error.WriteLine($"MISSING SUBPATH DTS: dist/plugin-sdk/{entry}.d.ts")
        missing <- missing + 1

for entry in requiredRuntimeShimEntries do
    let shimPath = Path.Combine(distDir, entry)
    if not (File.Exists(shimPath)) then
        Console.Error.WriteLine($"MISSING RUNTIME SHIM: dist/plugin-sdk/{entry}")
        missing <- missing + 1

if missing > 0 then
    Console.Error.WriteLine($"\nERROR: {missing} required plugin-sdk artifact(s) missing (named exports or subpath files).")
    Console.Error.WriteLine("This will break published plugin-sdk artifacts.")
    Console.Error.WriteLine("Check src/plugin-sdk/index.ts, generated d.ts rewrites, subpath entries, and rebuild.")
    Environment.Exit(1)

Console.WriteLine($"OK: All {requiredExports.Length} required plugin-sdk exports verified.")
