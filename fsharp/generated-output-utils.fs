// abstraction-provenance: {"artifact_sha256": "f362e5ac88c8284f69b334fb656876b622f387e3246f121ef649657c1ee72362", "source_sha256": "3c225928c07272d97d9f90c9c2134a117467308ab5be4a60ac9e89701f38b3e9", "target_language": "fsharp"}
// generated-output-utils.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/generated-output-utils.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

module GeneratedOutputUtils

open System
open System.IO
open System.Text

type WriteGeneratedOutputParams =
    {
        RepoRoot: string
        OutputPath: string
        Next: string
        Check: bool
    }

type GeneratedOutputResult =
    {
        Changed: bool
        Wrote: bool
        OutputPath: string
    }

type ReportGeneratedOutputCliParams =
    {
        ImportMetaUrl: string
        Label: string
        Run: bool -> GeneratedOutputResult
    }

let private readIfExists (path: string) : string option =
    if File.Exists(path) then
        Some(Encoding.UTF8.GetString(File.ReadAllBytes(path)))
    else
        None

let private writeTextFileIfChanged (path: string) (text: string) : bool =
    match readIfExists path with
    | Some current when current = text -> false
    | _ ->
        let directory = Path.GetDirectoryName(path)
        if not (String.IsNullOrEmpty(directory)) then
            Directory.CreateDirectory(directory) |> ignore

        File.WriteAllBytes(path, Encoding.UTF8.GetBytes(text))
        true

let writeGeneratedOutput (params': WriteGeneratedOutputParams) : GeneratedOutputResult =
    let outputPath = Path.GetFullPath(params'.OutputPath, params'.RepoRoot)
    let current = readIfExists outputPath
    let changed = current <> Some params'.Next

    if params'.Check then
        {
            Changed = changed
            Wrote = false
            OutputPath = outputPath
        }
    else
        {
            Changed = changed
            Wrote = writeTextFileIfChanged outputPath params'.Next
            OutputPath = outputPath
        }

let private pathToFileUrl (path: string) =
    let resolvedPath =
        if String.IsNullOrEmpty(path) then
            Environment.CurrentDirectory
        else
            Path.GetFullPath(path)

    Uri(resolvedPath).AbsoluteUri

let reportGeneratedOutputCli (params': ReportGeneratedOutputCliParams) : unit =
    let arguments = Environment.GetCommandLineArgs()
    let invokedPath = arguments |> Array.tryItem 1 |> Option.defaultValue ""

    if params'.ImportMetaUrl = pathToFileUrl invokedPath then
        let check = arguments |> Array.exists (fun argument -> argument = "--check")
        let result = params'.Run check

        if result.Changed then
            let relativeOutputPath =
                Path.GetRelativePath(Environment.CurrentDirectory, result.OutputPath)

            if check then
                Console.Error.WriteLine($"[{params'.Label}] stale generated output at {relativeOutputPath}")
                Environment.ExitCode <- 1
            else
                Console.WriteLine($"[{params'.Label}] wrote {relativeOutputPath}")
