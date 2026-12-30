// abstraction-provenance: {"artifact_sha256": "49d38a3a99bbe18b4e4390ff898e01fea6dfe4134c25bbfb64096e008cd9a963", "source_sha256": "dc65d4759ce1efe8d0c6f037b64d65c1aa1f73b83a3cd928ceebdaf24ed53da6", "target_language": "fsharp"}
// stage-bundled-plugin-runtime.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/stage-bundled-plugin-runtime.mjs
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

module StageBundledPluginRuntime

open System
open System.Diagnostics
open System.IO
open System.Runtime.InteropServices
open System.Text.Json

type StageBundledPluginRuntimeParams =
    { Cwd: string option
      RepoRoot: string option }

let private isWindows =
    RuntimeInformation.IsOSPlatform(OSPlatform.Windows)

let private tryGetLinkTarget (path: string) =
    try
        let target = FileInfo(path).LinkTarget
        if isNull target then None else Some target
    with _ ->
        try
            let target = DirectoryInfo(path).LinkTarget
            if isNull target then None else Some target
        with _ ->
            None

let private pathExists (path: string) =
    File.Exists(path)
    || Directory.Exists(path)
    || tryGetLinkTarget path |> Option.isSome

let private isSymbolicLink (path: string) =
    tryGetLinkTarget path |> Option.isSome
    with _ -> false

let private removePathIfExists (path: string) =
    if pathExists path then
        if isSymbolicLink path then
            try
                Directory.Delete(path, false)
            with _ ->
                try
                    File.Delete(path)
                with _ ->
                    ()
        elif Directory.Exists path then
            Directory.Delete(path, true)
        else
            File.Delete(path)

let private relativeSymlinkTarget (sourcePath: string) (targetPath: string) =
    let relativeTarget =
        Path.GetRelativePath(Path.GetDirectoryName(targetPath), sourcePath)
    if String.IsNullOrEmpty(relativeTarget) then "." else relativeTarget

let private windowsErrorCode (error: exn) =
    error.HResult &&& 0xFFFF

let private shouldFallbackToCopy (error: exn) =
    isWindows
    && (match error with
        | :? UnauthorizedAccessException -> true
        | :? ArgumentException -> true
        | :? IOException ->
            let code = windowsErrorCode error
            code = 0 || code = 1 || code = 5 || code = 87
        | _ -> false)

let private isAlreadyExistsError (error: exn) =
    match error with
    | :? IOException ->
        let code = windowsErrorCode error
        code = 17 || code = 80 || code = 183
    | _ -> false

let rec private copyDirectoryContents (sourcePath: string) (targetPath: string) =
    Directory.CreateDirectory(targetPath) |> ignore
    for entry in Directory.EnumerateFileSystemEntries(sourcePath) do
        let destination = Path.Combine(targetPath, Path.GetFileName(entry))
        if Directory.Exists(entry) then
            copyDirectoryContents entry destination
        elif File.Exists(entry) then
            File.Copy(entry, destination, true)

let private copyPathFallback (sourcePath: string) (targetPath: string) =
    removePathIfExists targetPath
    Directory.CreateDirectory(Path.GetDirectoryName(targetPath)) |> ignore
    if Directory.Exists(sourcePath) then
        copyDirectoryContents sourcePath targetPath
    else
        File.Copy(sourcePath, targetPath, true)

let private createJunction (targetValue: string) (targetPath: string) =
    let command = sprintf "mklink /J \"%s\" \"%s\"" targetPath targetValue
    let startInfo = ProcessStartInfo("cmd.exe")
    startInfo.UseShellExecute <- false
    startInfo.CreateNoWindow <- true
    startInfo.RedirectStandardError <- true
    startInfo.RedirectStandardOutput <- true
    startInfo.ArgumentList.Add("/d")
    startInfo.ArgumentList.Add("/s")
    startInfo.ArgumentList.Add("/c")
    startInfo.ArgumentList.Add(command)
    use process = Process.Start(startInfo)
    if isNull process then
        raise (IOException("Unable to create junction."))
    process.WaitForExit()
    if process.ExitCode <> 0 then
        let output = process.StandardError.ReadToEnd()
        raise (IOException(if String.IsNullOrWhiteSpace(output) then "Unable to create junction." else output))

let private createSymlink
    (targetValue: string)
    (targetPath: string)
    (isDirectory: bool)
    (isJunction: bool)
    =
    if isJunction && isWindows then
        createJunction targetValue targetPath
    elif isDirectory then
        Directory.CreateSymbolicLink(targetPath, targetValue) |> ignore
    else
        File.CreateSymbolicLink(targetPath, targetValue) |> ignore

let private ensureSymlink
    (targetValue: string)
    (targetPath: string)
    (isDirectory: bool)
    (isJunction: bool)
    (fallbackSourcePath: string option)
    =
    let shouldCopy error =
        fallbackSourcePath.IsSome && shouldFallbackToCopy error

    let copyFallback () =
        match fallbackSourcePath with
        | Some sourcePath -> copyPathFallback sourcePath targetPath
        | None -> ()

    let mutable complete = false
    try
        createSymlink targetValue targetPath isDirectory isJunction
        complete <- true
    with error ->
        if shouldCopy error then
            copyFallback ()
            complete <- true
        elif not (isAlreadyExistsError error) then
            reraise ()

    if not complete then
        let alreadyMatches =
            try
                isSymbolicLink targetPath
                && tryGetLinkTarget targetPath = Some targetValue
            with _ ->
                false

        if alreadyMatches then
            complete <- true
        else
            removePathIfExists targetPath
            try
                createSymlink targetValue targetPath isDirectory isJunction
                complete <- true
            with error ->
                if shouldCopy error then
                    copyFallback ()
                    complete <- true
                else
                    reraise ()

let private symlinkPath (sourcePath: string) (targetPath: string) =
    ensureSymlink
        (relativeSymlinkTarget sourcePath targetPath)
        targetPath
        (Directory.Exists(sourcePath))
        false
        (Some sourcePath)

let private shouldWrapRuntimeJsFile (sourcePath: string) =
    String.Equals(Path.GetExtension(sourcePath), ".js", StringComparison.Ordinal)

let private shouldCopyRuntimeFile (sourcePath: string) =
    let relativePath = sourcePath.Replace('\\', '/')
    [ "/package.json"
      "/openclaw.plugin.json"
      "/.codex-plugin/plugin.json"
      "/.claude-plugin/plugin.json"
      "/.cursor-plugin/plugin.json"
      "/SKILL.md" ]
    |> List.exists (fun suffix -> relativePath.EndsWith(suffix, StringComparison.Ordinal))

let private writeRuntimeModuleWrapper (sourcePath: string) (targetPath: string) =
    let specifier =
        relativeSymlinkTarget sourcePath targetPath
            .Replace('\\', '/')
    let normalizedSpecifier =
        if specifier.StartsWith(".", StringComparison.Ordinal) then
            specifier
        else
            "./" + specifier
    let encodedSpecifier = JsonSerializer.Serialize(normalizedSpecifier)
    let contents =
        String.concat
            "\n"
            [ $"export * from {encodedSpecifier};"
              $"import * as module from {encodedSpecifier};"
              "export default module.default;"
              "" ]
    File.WriteAllText(targetPath, contents, Text.UTF8Encoding(false))

let rec private stagePluginRuntimeOverlay (sourceDir: string) (targetDir: string) =
    Directory.CreateDirectory(targetDir) |> ignore

    for entry in Directory.EnumerateFileSystemEntries(sourceDir) do
        let name = Path.GetFileName(entry)
        if name <> "node_modules" then
            let targetPath = Path.Combine(targetDir, name)
            let attributes = File.GetAttributes(entry)

            if isSymbolicLink entry then
                let linkTarget =
                    match tryGetLinkTarget entry with
                    | Some value -> value
                    | None -> raise (IOException($"Unable to read symbolic link: {entry}"))
                ensureSymlink
                    linkTarget
                    targetPath
                    (Directory.Exists(entry))
                    false
                    (Some entry)
            elif (attributes &&& FileAttributes.Directory) <> enum<FileAttributes> 0 then
                stagePluginRuntimeOverlay entry targetPath
            elif (attributes &&& FileAttributes.Device) = enum<FileAttributes> 0 then
                if shouldWrapRuntimeJsFile entry then
                    writeRuntimeModuleWrapper entry targetPath
                elif shouldCopyRuntimeFile entry then
                    File.Copy(entry, targetPath, true)
                else
                    symlinkPath entry targetPath

let private linkPluginNodeModules (runtimePluginDir: string) (sourcePluginNodeModulesDir: string) =
    let runtimeNodeModulesDir = Path.Combine(runtimePluginDir, "node_modules")
    removePathIfExists runtimeNodeModulesDir
    if pathExists sourcePluginNodeModulesDir then
        ensureSymlink
            sourcePluginNodeModulesDir
            runtimeNodeModulesDir
            true
            true
            (Some sourcePluginNodeModulesDir)

let stageBundledPluginRuntime (parameters: StageBundledPluginRuntimeParams option) =
    let parameters = defaultArg parameters { Cwd = None; RepoRoot = None }
    let repoRoot =
        parameters.Cwd
        |> Option.orElse parameters.RepoRoot
        |> Option.defaultValue Environment.CurrentDirectory

    let distRoot = Path.Combine(repoRoot, "dist")
    let runtimeRoot = Path.Combine(repoRoot, "dist-runtime")
    let distExtensionsRoot = Path.Combine(distRoot, "extensions")
    let runtimeExtensionsRoot = Path.Combine(runtimeRoot, "extensions")

    if not (pathExists distExtensionsRoot) then
        removePathIfExists runtimeRoot
    else
        removePathIfExists runtimeRoot
        Directory.CreateDirectory(runtimeExtensionsRoot) |> ignore

        for entry in Directory.EnumerateFileSystemEntries(distExtensionsRoot) do
            if not (isSymbolicLink entry)
               && (File.GetAttributes(entry) &&& FileAttributes.Directory) <> enum<FileAttributes> 0 then
                let pluginName = Path.GetFileName(entry)
                let runtimePluginDir = Path.Combine(runtimeExtensionsRoot, pluginName)
                let distPluginNodeModulesDir = Path.Combine(entry, "node_modules")
                stagePluginRuntimeOverlay entry runtimePluginDir
                linkPluginNodeModules runtimePluginDir distPluginNodeModulesDir

[<EntryPoint>]
let main _ =
    stageBundledPluginRuntime None
    0
