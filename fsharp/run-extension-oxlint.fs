// abstraction-provenance: {"artifact_sha256": "fa2457cd727b3a629e9267045fa6712422ccbc270da33e09e6ca84549c448790", "source_sha256": "12dffdae6f3576ff268694787ca9415cbb1e307cb0b7cb39a0784412c35e1318", "target_language": "fsharp"}
// run-extension-oxlint.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/run-extension-oxlint.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.Globalization
open System.IO
open System.Security.Cryptography
open System.Text
open System.Text.Json
open System.Text.Json.Nodes
open System.Threading

type RunExtensionOxlintParams =
    {
        ToolName: string
        LockName: string
        TempDirPrefix: string
        Roots: string list
        EmptyMessage: string
    }

module RunExtensionOxlint =
    let private acquireLocalHeavyCheckLockSync
        (cwd: string)
        (env: Map<string, string>)
        (toolName: string)
        (lockName: string)
        =
        let identity = String.concat "\u0000" [ cwd; toolName; lockName ]
        let hash = SHA256.HashData(Encoding.UTF8.GetBytes(identity)) |> Convert.ToHexString
        let lockPath = Path.Combine(Path.GetTempPath(), $"local-heavy-check-{hash}.lock")

        let rec acquire () =
            try
                new FileStream(lockPath, FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None)
            with :? IOException ->
                Thread.Sleep(100)
                acquire ()

        let stream = acquire ()
        fun () -> stream.Dispose()

    let private applyLocalOxlintPolicy (args: string array) (env: Map<string, string>) =
        args, env

    let private captureEnvironment () =
        Environment.GetEnvironmentVariables()
        |> Seq.cast<System.Collections.DictionaryEntry>
        |> Seq.map (fun entry -> string entry.Key, string entry.Value)
        |> Map.ofSeq

    let private startProcess
        (fileName: string)
        (arguments: string list)
        (workingDirectory: string option)
        (environment: Map<string, string>)
        =
        let startInfo = ProcessStartInfo()
        startInfo.FileName <- fileName
        startInfo.UseShellExecute <- false

        workingDirectory
        |> Option.iter (fun directory -> startInfo.WorkingDirectory <- directory)

        for argument in arguments do
            startInfo.ArgumentList.Add(argument)

        for KeyValue(key, value) in environment do
            startInfo.Environment[key] <- value

        use process = new Process()
        process.StartInfo <- startInfo

        if not (process.Start()) then
            raise (InvalidOperationException($"Failed to start process: {fileName}"))

        process.WaitForExit()
        process.ExitCode

    let private createTempDirectory (prefix: string) =
        let rec create () =
            let directory =
                Path.Combine(
                    Path.GetTempPath(),
                    prefix + Guid.NewGuid().ToString("N", CultureInfo.InvariantCulture)
                )

            try
                Directory.CreateDirectory(directory) |> ignore
                directory
            with :? IOException ->
                create ()

        create ()

    let private isTopLevelExtensionsIgnorePattern (pattern: string) =
        let normalized =
            pattern.Trim().Replace("\\", "/", StringComparison.Ordinal)

        let normalized =
            System.Text.RegularExpressions.Regex.Replace(normalized, "^\\.?/", "")

        normalized = "extensions"
        || normalized = "extensions/"
        || normalized = "extensions/**"

    let private writeTempOxlintConfig (repoRoot: string) (configPath: string) =
        let sourcePath = Path.GetFullPath(Path.Combine(repoRoot, ".oxlintrc.json"))
        let config = JsonNode.Parse(File.ReadAllText(sourcePath, Encoding.UTF8))

        match config with
        | :? JsonObject as configObject ->
            configObject.Remove("$schema") |> ignore

            match configObject["ignorePatterns"] with
            | :? JsonArray as ignorePatterns ->
                let extensionsIgnorePattern =
                    ignorePatterns
                    |> Seq.tryPick (fun patternNode ->
                        let pattern = patternNode.GetValue<string>()

                        if isTopLevelExtensionsIgnorePattern pattern then
                            Some pattern
                        else
                            None)

                match extensionsIgnorePattern with
                | Some pattern ->
                    let serializedPattern = JsonSerializer.Serialize(pattern)

                    raise (
                        InvalidOperationException(
                            $"Refusing to run extension oxlint with .oxlintrc.json ignore pattern {serializedPattern}. Remove the top-level extensions ignore so root and focused lint agree."
                        )
                    )
                | None -> ()
            | _ -> ()

            let options = JsonSerializerOptions(WriteIndented = true)
            let serialized = configObject.ToJsonString(options) + "\n"
            File.WriteAllText(configPath, serialized, Encoding.UTF8)
        | _ ->
            raise (InvalidDataException(".oxlintrc.json must contain a JSON object."))

    let rec private collectTypeScriptFiles (directoryPath: string) =
        Directory.EnumerateFileSystemEntries(directoryPath)
        |> Seq.map (fun path -> path, Path.GetFileName(path))
        |> Seq.sortWith (fun (_, firstName) (_, secondName) ->
            StringComparer.CurrentCulture.Compare(firstName, secondName))
        |> Seq.collect (fun (entryPath, entryName) ->
            let attributes = File.GetAttributes(entryPath)

            if (attributes &&& FileAttributes.ReparsePoint) <> enum<FileAttributes> 0 then
                Seq.empty
            elif (attributes &&& FileAttributes.Directory) <> enum<FileAttributes> 0 then
                collectTypeScriptFiles entryPath
            elif (attributes &&& FileAttributes.Normal) = enum<FileAttributes> 0
                 && (entryName.EndsWith(".ts", StringComparison.Ordinal)
                     || entryName.EndsWith(".tsx", StringComparison.Ordinal)) then
                let relativePath = Path.GetRelativePath(Environment.CurrentDirectory, entryPath)
                Seq.singleton (relativePath.Replace(Path.DirectorySeparatorChar, '/').Replace(Path.AltDirectorySeparatorChar, '/'))
            elif (attributes &&& FileAttributes.Directory) = enum<FileAttributes> 0 then
                Seq.empty
            elif entryName.EndsWith(".ts", StringComparison.Ordinal)
                 || entryName.EndsWith(".tsx", StringComparison.Ordinal) then
                let relativePath = Path.GetRelativePath(Environment.CurrentDirectory, entryPath)
                Seq.singleton (relativePath.Replace(Path.DirectorySeparatorChar, '/').Replace(Path.AltDirectorySeparatorChar, '/'))
            else
                Seq.empty)
        |> Seq.toArray

    let private prepareExtensionPackageBoundaryArtifacts (repoRoot: string) =
        let env = captureEnvironment ()

        let releaseLock =
            acquireLocalHeavyCheckLockSync
                repoRoot
                env
                "extension-package-boundary-artifacts"
                "extension-package-boundary-artifacts"

        let mutable exitCode = 0

        try
            let scriptPath =
                Path.GetFullPath(
                    Path.Combine(repoRoot, "scripts", "prepare-extension-package-boundary-artifacts.mjs")
                )

            exitCode <-
                startProcess
                    (Environment.ProcessPath |> Option.defaultValue "node")
                    [ scriptPath ]
                    (Some repoRoot)
                    env
        finally
            releaseLock ()

        if exitCode <> 0 then
            Environment.ExitCode <- exitCode

    let runExtensionOxlint (params: RunExtensionOxlintParams) =
        let repoRoot = Environment.CurrentDirectory
        let oxlintPath = Path.GetFullPath(Path.Combine("node_modules", ".bin", "oxlint"))
        let env = captureEnvironment ()

        let releaseLock =
            acquireLocalHeavyCheckLockSync repoRoot env params.ToolName params.LockName

        let tempDir = createTempDirectory params.TempDirPrefix
        let tempConfigPath = Path.Combine(tempDir, "oxlint.json")
        let mutable exitCode = 0

        try
            prepareExtensionPackageBoundaryArtifacts repoRoot

            let extensionFiles =
                params.Roots
                |> List.collect (fun root ->
                    Path.GetFullPath(Path.Combine(repoRoot, root))
                    |> collectTypeScriptFiles
                    |> Array.toList)

            if extensionFiles.IsEmpty then
                Console.Error.WriteLine(params.EmptyMessage)
                Environment.Exit(1)

            writeTempOxlintConfig repoRoot tempConfigPath

            let commandLineArgs =
                Environment.GetCommandLineArgs()
                |> Array.skip 1

            let baseArgs =
                Array.concat
                    [ [| "-c"; tempConfigPath |]
                      commandLineArgs
                      List.toArray extensionFiles ]

            let finalArgs, childEnv = applyLocalOxlintPolicy baseArgs env

            exitCode <-
                startProcess
                    oxlintPath
                    (Array.toList finalArgs)
                    None
                    childEnv
        finally
            try
                if Directory.Exists(tempDir) then
                    Directory.Delete(tempDir, true)
            finally
                releaseLock ()

        Environment.ExitCode <- exitCode
