// abstraction-provenance: {"artifact_sha256": "acb395028168c4698a9ce3f6607470439104ee5b29312885793da8a20896cd3b", "source_sha256": "e4304c45c5c8b4c5ceb10fa7e3d1ea05a085e5eece7a9787d7e51f3c2bb98c74", "target_language": "fsharp"}
// postinstall-bundled-plugins.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/postinstall-bundled-plugins.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

module PostinstallBundledPlugins

open System
open System.Collections
open System.Collections.Generic
open System.Diagnostics
open System.IO
open System.Text.Json

type PluginDependency =
    { name: string
      version: string
      sentinelPath: string
      pluginIds: string list }

type DirectoryEntry =
    { name: string
      isDirectory: bool
      isSymbolicLink: bool }

type ProcessResult =
    { status: int option
      stdout: string
      stderr: string }

type NpmRunner =
    { command: string
      args: string array
      env: Map<string, string> option
      shell: bool
      windowsVerbatimArguments: bool }

type Logger =
    { log: string -> unit
      warn: string -> unit }

type InstallOptions =
    { env: Map<string, string> option
      extensionsDir: string option
      packageRoot: string option
      existsSync: (string -> bool) option
      readdirSync: (string -> DirectoryEntry array) option
      readJson: (string -> JsonElement) option
      rmSync: (string -> unit) option
      runtimeDeps: PluginDependency list option
      spawnSync: (string -> string array -> string -> Map<string, string> -> bool -> bool -> ProcessResult) option
      npmRunner: NpmRunner option
      execPath: string option
      platform: string option
      comSpec: string option
      log: Logger option }

let BUNDLED_PLUGIN_INSTALL_TARGETS: PluginDependency list = []

let private scriptDirectory = __SOURCE_DIRECTORY__
let private defaultPackageRoot = Path.GetFullPath(Path.Combine(scriptDirectory, ".."))
let private defaultExtensionsDir = Path.Combine(defaultPackageRoot, "dist", "extensions")
let private disablePostinstallEnv = "OPENCLAW_DISABLE_BUNDLED_PLUGIN_POSTINSTALL"

let private defaultOptions =
    { env = None
      extensionsDir = None
      packageRoot = None
      existsSync = None
      readdirSync = None
      readJson = None
      rmSync = None
      runtimeDeps = None
      spawnSync = None
      npmRunner = None
      execPath = None
      platform = None
      comSpec = None
      log = None }

let private processEnvironment () =
    Environment.GetEnvironmentVariables()
    |> Seq.cast<DictionaryEntry>
    |> Seq.map (fun entry -> string entry.Key, string entry.Value)
    |> Map.ofSeq

let private pathExists path =
    File.Exists(path) || Directory.Exists(path)

let private readJson filePath =
    use document = JsonDocument.Parse(File.ReadAllText(filePath))
    document.RootElement.Clone()

let private readDirectory path =
    Directory.EnumerateFileSystemEntries(path)
    |> Seq.map (fun entryPath ->
        let name = Path.GetFileName(entryPath)
        let attributes = File.GetAttributes(entryPath)
        let isSymbolicLink = (attributes &&& FileAttributes.ReparsePoint) <> enum<FileAttributes> 0
        let isDirectory = (attributes &&& FileAttributes.Directory) <> enum<FileAttributes> 0
        { name = name
          isDirectory = isDirectory && not isSymbolicLink
          isSymbolicLink = isSymbolicLink })
    |> Seq.toArray

let private removePath path =
    if Directory.Exists(path) then
        Directory.Delete(path, true)
    elif File.Exists(path) then
        File.Delete(path)

let private dependencySentinelPath (depName: string) =
    Path.Combine(Array.append [| "node_modules" |] (depName.Split('/')))

let private jsonValueToString (value: JsonElement) =
    match value.ValueKind with
    | JsonValueKind.String -> value.GetString()
    | JsonValueKind.Null -> "null"
    | JsonValueKind.Undefined -> "undefined"
    | _ -> value.GetRawText()

let private collectRuntimeDeps (packageJson: JsonElement) =
    let dependencies = Dictionary<string, string>(StringComparer.Ordinal)

    let addDependencies propertyName =
        let mutable property = Unchecked.defaultof<JsonElement>

        if packageJson.ValueKind = JsonValueKind.Object
           && packageJson.TryGetProperty(propertyName, &property)
           && property.ValueKind = JsonValueKind.Object then
            for dependency in property.EnumerateObject() do
                dependencies[dependency.Name] <- jsonValueToString dependency.Value

    addDependencies "dependencies"
    addDependencies "optionalDependencies"
    dependencies

let private sortOrdinalCulture (values: string list) =
    values |> List.sortWith (fun left right -> String.Compare(left, right, StringComparison.CurrentCulture))

let discoverBundledPluginRuntimeDeps (options: InstallOptions) =
    let extensionsDir = defaultArg options.extensionsDir defaultExtensionsDir
    let exists = defaultArg options.existsSync pathExists
    let readDir = defaultArg options.readdirSync readDirectory
    let readJsonFile = defaultArg options.readJson readJson
    let deps = Dictionary<string, PluginDependency>(StringComparer.Ordinal)

    for target in BUNDLED_PLUGIN_INSTALL_TARGETS do
        deps[target.name] <-
            { target with
                sentinelPath = dependencySentinelPath target.name
                pluginIds = target.pluginIds }

    if not (exists extensionsDir) then
        deps.Values
        |> Seq.toList
        |> List.sortWith (fun left right -> String.Compare(left.name, right.name, StringComparison.CurrentCulture))
    else
        for entry in readDir extensionsDir do
            if entry.isDirectory then
                let pluginId = entry.name
                let packageJsonPath = Path.Combine(extensionsDir, pluginId, "package.json")

                if exists packageJsonPath then
                    try
                        let packageJson = readJsonFile packageJsonPath

                        for KeyValue(name, version) in collectRuntimeDeps packageJson do
                            match deps.TryGetValue(name) with
                            | true, existing ->
                                if existing.version = version && not (List.contains pluginId existing.pluginIds) then
                                    deps[name] <-
                                        { existing with
                                            pluginIds = existing.pluginIds @ [ pluginId ] }
                            | false, _ ->
                                deps[name] <-
                                    { name = name
                                      version = version
                                      sentinelPath = dependencySentinelPath name
                                      pluginIds = [ pluginId ] }
                    with _ ->
                        // Ignore malformed plugin manifests; runtime will surface those separately.
                        ()

        deps.Values
        |> Seq.map (fun dep ->
            { dep with
                pluginIds = sortOrdinalCulture dep.pluginIds })
        |> Seq.sortWith (fun left right -> String.Compare(left.name, right.name, StringComparison.CurrentCulture))
        |> Seq.toList

let createNestedNpmInstallEnv (env: Map<string, string>) =
    env
    |> Map.remove "npm_config_global"
    |> Map.remove "npm_config_location"
    |> Map.remove "npm_config_prefix"

let isSourceCheckoutRoot (packageRoot: string) (existsSync: string -> bool) =
    existsSync (Path.Combine(packageRoot, ".git"))
    && existsSync (Path.Combine(packageRoot, "src"))
    && existsSync (Path.Combine(packageRoot, "extensions"))

let pruneBundledPluginSourceNodeModules (options: InstallOptions) =
    let extensionsDir =
        defaultArg options.extensionsDir (Path.Combine(defaultPackageRoot, "extensions"))

    let exists = defaultArg options.existsSync pathExists
    let readDir = defaultArg options.readdirSync readDirectory
    let remove = defaultArg options.rmSync removePath

    if exists extensionsDir then
        for entry in readDir extensionsDir do
            if entry.isDirectory && not entry.isSymbolicLink then
                let pluginDir = Path.Combine(extensionsDir, entry.name)

                if exists (Path.Combine(pluginDir, "package.json")) then
                    remove (Path.Combine(pluginDir, "node_modules"))

let private getLogger options =
    defaultArg
        options.log
        { log = fun message -> Console.WriteLine(message)
          warn = fun message -> Console.Error.WriteLine(message) }

let private stringOfException (error: exn) =
    "Error: " + error.Message

let private shouldRunBundledPluginPostinstall
    (env: Map<string, string>)
    (extensionsDir: string)
    (exists: string -> bool)
    =
    let disabled =
        match Map.tryFind disablePostinstallEnv env with
        | Some value -> not (String.IsNullOrWhiteSpace(value.Trim()))
        | None -> false

    not disabled && exists extensionsDir

let private resolveNpmRunner
    (env: Map<string, string>)
    (execPath: string option)
    (platform: string option)
    (comSpec: string option)
    (npmArgs: string array)
    =
    let isWindows =
        defaultArg platform (Environment.OSVersion.Platform.ToString())
        |> fun value -> value.StartsWith("Win", StringComparison.OrdinalIgnoreCase)

    if isWindows then
        let command =
            defaultArg
                comSpec
                (match Map.tryFind "COMSPEC" env with
                 | Some value -> value
                 | None -> "cmd.exe")

        { command = command
          args = Array.append [| "/d"; "/s"; "/c" |] (Array.append [| "npm" |] npmArgs)
          env = None
          shell = true
          windowsVerbatimArguments = true }
    else
        let npmCommand =
            match Map.tryFind "npm_execpath" env with
            | Some path when not (String.IsNullOrWhiteSpace(path)) ->
                match execPath with
                | Some nodePath when not (String.IsNullOrWhiteSpace(nodePath)) ->
                    path
                | _ -> "npm"
            | _ -> "npm"

        { command = npmCommand
          args = npmArgs
          env = None
          shell = false
          windowsVerbatimArguments = false }

let private spawnProcess
    (command: string)
    (args: string array)
    (cwd: string)
    (env: Map<string, string>)
    (_shell: bool)
    (_windowsVerbatimArguments: bool)
    =
    use process = new Process()
    let startInfo = ProcessStartInfo()
    startInfo.FileName <- command
    startInfo.WorkingDirectory <- cwd
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardOutput <- true
    startInfo.RedirectStandardError <- true

    for argument in args do
        startInfo.ArgumentList.Add(argument)

    startInfo.Environment.Clear()

    for KeyValue(key, value) in env do
        startInfo.Environment[key] <- value

    process.StartInfo <- startInfo

    if not (process.Start()) then
        { status = None
          stdout = ""
          stderr = "" }
    else
        let stdoutTask = process.StandardOutput.ReadToEndAsync()
        let stderrTask = process.StandardError.ReadToEndAsync()
        process.WaitForExit()
        { status = Some process.ExitCode
          stdout = stdoutTask.GetAwaiter().GetResult()
          stderr = stderrTask.GetAwaiter().GetResult() }

let runBundledPluginPostinstall (options: InstallOptions) =
    let env = defaultArg options.env (processEnvironment ())
    let extensionsDir = defaultArg options.extensionsDir defaultExtensionsDir
    let packageRoot = defaultArg options.packageRoot defaultPackageRoot
    let exists = defaultArg options.existsSync pathExists
    let logger = getLogger options

    let disabled =
        match Map.tryFind disablePostinstallEnv env with
        | Some value -> not (String.IsNullOrWhiteSpace(value.Trim()))
        | None -> false

    if not disabled then
        if isSourceCheckoutRoot packageRoot exists then
            try
                pruneBundledPluginSourceNodeModules
                    { options with
                        extensionsDir = Some(Path.Combine(packageRoot, "extensions"))
                        existsSync = Some exists }
            with error ->
                logger.warn (
                    "[postinstall] could not prune bundled plugin source node_modules: "
                    + stringOfException error
                )
        elif shouldRunBundledPluginPostinstall env extensionsDir exists then
            let runtimeDeps =
                defaultArg
                    options.runtimeDeps
                    (discoverBundledPluginRuntimeDeps
                        { options with
                            extensionsDir = Some extensionsDir
                            existsSync = Some exists })

            let missingSpecs =
                runtimeDeps
                |> List.filter (fun dep -> not (exists (Path.Combine(packageRoot, dep.sentinelPath))))
                |> List.map (fun dep -> dep.name + "@" + dep.version)

            if not missingSpecs.IsEmpty then
                try
                    let nestedEnv = createNestedNpmInstallEnv env
                    let npmRunner =
                        defaultArg
                            options.npmRunner
                            (resolveNpmRunner
                                nestedEnv
                                options.execPath
                                options.platform
                                options.comSpec
                                (Array.ofList
                                    ([ "install"
                                       "--omit=dev"
                                       "--no-save"
                                       "--package-lock=false" ]
                                     @ missingSpecs)))

                    let spawn = defaultArg options.spawnSync spawnProcess
                    let result =
                        spawn
                            npmRunner.command
                            npmRunner.args
                            packageRoot
                            (defaultArg npmRunner.env nestedEnv)
                            npmRunner.shell
                            npmRunner.windowsVerbatimArguments

                    if result.status <> Some 0 then
                        let output =
                            [ result.stderr; result.stdout ]
                            |> List.filter (String.IsNullOrEmpty >> not)
                            |> String.concat "\n"
                            |> fun text -> text.Trim()

                        raise (InvalidOperationException(if output = "" then "npm install failed" else output))

                    logger.log (
                        "[postinstall] installed bundled plugin deps: "
                        + String.Join(", ", missingSpecs)
                    )
                with error ->
                    // Non-fatal: gateway will surface the missing dep via doctor.
                    logger.warn (
                        "[postinstall] could not install bundled plugin deps: "
                        + stringOfException error
                    )

[<EntryPoint>]
let main _ =
    runBundledPluginPostinstall defaultOptions
    0
