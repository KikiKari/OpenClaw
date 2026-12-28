// abstraction-provenance: {"artifact_sha256": "23e94ac73a8ddd0c9d39631040a6951e4eac2abfd8bc00f7356b92d20c1a8685", "source_sha256": "5826d57477404d40d10bccd3a144f22f3f46ce4897073fa71d1d3868edfe8719", "target_language": "fsharp"}
// format-generated-module.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/format-generated-module.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Diagnostics

module FormatGeneratedModule =

    let formatGeneratedModule (source: string) (repoRoot: string, outputPath: string, errorLabel: string) : string =
        let resolvedRepoRoot = Path.GetFullPath(repoRoot)
        let resolvedOutputPath =
            let relativePath =
                if Path.IsPathRooted(outputPath) then
                    Path.GetRelativePath(resolvedRepoRoot, outputPath)
                else
                    outputPath
            Path.GetFullPath(Path.Combine(resolvedRepoRoot, relativePath))

        let directFormatterPath = Path.Combine(resolvedRepoRoot, "node_modules", ".bin", "oxfmt")
        let useDirectFormatter = 
            Environment.OSVersion.Platform <> PlatformID.Win32S && 
            Environment.OSVersion.Platform <> PlatformID.Win32Windows && 
            Environment.OSVersion.Platform <> PlatformID.Win32NT &&
            File.Exists(directFormatterPath)

        let command = if useDirectFormatter then directFormatterPath else "pnpm"
        let tempDir = Path.Combine(Path.GetTempPath(), $"openclaw-generated-format-{Guid.NewGuid():N}")
        Directory.CreateDirectory(tempDir) |> ignore
        let tempOutputPath = Path.Combine(tempDir, Path.GetFileName(resolvedOutputPath))

        try
            File.WriteAllText(tempOutputPath, source, System.Text.Encoding.UTF8)
            let args = 
                if useDirectFormatter then 
                    [ "--write"; tempOutputPath ]
                else 
                    [ "exec"; "oxfmt"; "--write"; tempOutputPath ]

            let psi = 
                ProcessStartInfo(
                    FileName = command,
                    ArgumentList = args,
                    WorkingDirectory = resolvedRepoRoot,
                    UseShellExecute = false,
                    RedirectStandardOutput = true,
                    RedirectStandardError = true,
                    CreateNoWindow = true,
                    StandardOutputEncoding = System.Text.Encoding.UTF8,
                    StandardErrorEncoding = System.Text.Encoding.UTF8
                )
            // Windows requires a shell to launch package-manager shim scripts reliably.
            if Environment.OSVersion.Platform = PlatformID.Win32NT || 
               Environment.OSVersion.Platform = PlatformID.Win32S || 
               Environment.OSVersion.Platform = PlatformID.Win32Windows then
                psi.UseShellExecute <- true
                psi.RedirectStandardOutput <- false
                psi.RedirectStandardError <- false

            use proc = Process.Start(psi)
            proc.WaitForExit()

            if proc.ExitCode <> 0 then
                let details =
                    (if proc.StandardError.EndOfStream |> not then proc.StandardError.ReadToEnd().Trim() else "") 
                    |> fun s -> if String.IsNullOrEmpty s then proc.StandardOutput.ReadToEnd().Trim() else s
                    |> fun s -> if String.IsNullOrEmpty s then (try proc.ErrorDataReceived.ToString() with _ -> "") else s
                    |> fun s -> if String.IsNullOrEmpty s then "unknown formatter failure" else s
                raise (Exception $"failed to format generated {errorLabel}: {details}")

            File.ReadAllText(tempOutputPath, System.Text.Encoding.UTF8)
        finally
            try
                Directory.Delete(tempDir, true)
            with _ -> ()
