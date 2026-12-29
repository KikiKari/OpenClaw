// abstraction-provenance: {"artifact_sha256": "912d2038e268c31769e21453b2869a58259b34b3494784d271b0ae229ab68879", "source_sha256": "481f90055fd746cf4af45da5765d09d2a9289bac2b7aa0b2fecc8558803339d5", "target_language": "fsharp"}
// stage-bundled-plugin-runtime-deps.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/stage-bundled-plugin-runtime-deps.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Collections.Generic
open System.Diagnostics
open System.IO
open System.Runtime.InteropServices
open System.Text.Json
open System.Text.Json.Nodes
open System.Text.Encodings.Web
open System.Text.RegularExpressions

type PluginRuntimeDepsInstallParams =
    { fingerprint: string
      packageJson: JsonNode
      pluginDir: string
      pluginId: string
      repoRoot: string }

type PluginRuntimeDepsOptions =
    { cwd: string option
      repoRoot: string option
      installPluginRuntimeDepsImpl: (PluginRuntimeDepsInstallParams -> unit) option
      installAttempts: int option }

type private SemVersion =
    { major: int
      minor: int
      patch: int
      prerelease: string list }

type private PartialVersion =
    { major: int option
      minor: int option
      patch: int option
      prerelease: string list
      hasPrerelease: bool }

let private jsonOptions =
    JsonSerializerOptions(
        WriteIndented = true,
        Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping
    )

let private compactJsonOptions =
    JsonSerializerOptions(Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping)

let private readJson (filePath: string) =
    JsonNode.Parse(File.ReadAllText(filePath, Text.Encoding.UTF8))

let private writeJson (filePath: string) (value: JsonNode) =
    let json = value.ToJsonString(jsonOptions)
    File.WriteAllText(filePath, json + "\n", Text.UTF8Encoding(false))

let private removePathIfExists (targetPath: string) =
    if Directory.Exists(targetPath) then
        Directory.Delete(targetPath, true)
    elif File.Exists(targetPath) then
        File.Delete(targetPath)

let private makeTempDir (parentDir: string) (prefix: string) =
    Directory.CreateDirectory(parentDir) |> ignore
    let mutable candidate = ""
    let mutable created = false

    while not created do
        candidate <- Path.Combine(parentDir, prefix + Guid.NewGuid().ToString("N"))
        try
            Directory.CreateDirectory(candidate) |> ignore
            created <- true
        with :? IOException ->
            ()

    candidate

let private sanitizeTempPrefixSegment (value: string) =
    let normalized =
        Regex.Replace(
            Regex.Replace(value, "[^A-Za-z0-9._-]+", "-"),
            "-+",
            "-"
        )

    if normalized.Length > 0 then normalized else "plugin"

let private rec copyDirectory (sourcePath: string) (targetPath: string) =
    Directory.CreateDirectory(targetPath) |> ignore

    for filePath in Directory.GetFiles(sourcePath) do
        let targetFile = Path.Combine(targetPath, Path.GetFileName(filePath))
        File.Copy(filePath, targetFile, true)

    for directoryPath in Directory.GetDirectories(sourcePath) do
        let targetDirectory = Path.Combine(targetPath, Path.GetFileName(directoryPath))
        let attributes = File.GetAttributes(directoryPath)

        if (attributes &&& FileAttributes.ReparsePoint) = FileAttributes.ReparsePoint then
            let resolved = DirectoryInfo(directoryPath).ResolveLinkTarget(true)

            if not (isNull resolved) && resolved.Exists then
                if resolved.Attributes.HasFlag(FileAttributes.Directory) then
                    copyDirectory resolved.FullName targetDirectory
                else
                    File.Copy(resolved.FullName, targetDirectory, true)
        else
            copyDirectory directoryPath targetDirectory

let private replaceDir (targetPath: string) (sourcePath: string) =
    removePathIfExists targetPath

    try
        Directory.Move(sourcePath, targetPath)
    with
    | :? IOException as error when error.HResult &&& 0xFFFF = 18 ->
        copyDirectory sourcePath targetPath
        removePathIfExists sourcePath

let private dependencyNodeModulesPath (nodeModulesDir: string) (depName: string) =
    depName.Split('/')
    |> Array.fold Path.Combine nodeModulesDir

let private tryGetString (node: JsonNode) =
    if isNull node then
        None
    else
        try
            Some(node.GetValue<string>())
        with _ ->
            None

let private readInstalledDependencyVersion (nodeModulesDir: string) (depName: string) =
    let packageJsonPath =
        Path.Combine(dependencyNodeModulesPath nodeModulesDir depName, "package.json")

    if not (File.Exists(packageJsonPath)) then
        None
    else
        let packageJson = readJson packageJsonPath
        packageJson["version"] |> tryGetString

let private parsePartialVersion (input: string) =
    let value =
        input.Trim()
        |> fun s -> if s.StartsWith("v", StringComparison.OrdinalIgnoreCase) then s.Substring(1) else s

    let withoutBuild = value.Split('+')[0]
    let coreAndPre = withoutBuild.Split('-', 2)
    let coreParts = coreAndPre[0].Split('.')

    let parsePart (part: string) =
        if String.IsNullOrWhiteSpace(part) || part = "*" || part.Equals("x", StringComparison.OrdinalIgnoreCase) then
            None
        else
            match Int32.TryParse(part) with
            | true, number when number >= 0 -> Some number
            | _ -> None

    let prerelease =
        if coreAndPre.Length > 1 then
            coreAndPre[1].Split('.') |> Array.toList
        else
            []

    { major = if coreParts.Length > 0 then parsePart coreParts[0] else None
      minor = if coreParts.Length > 1 then parsePart coreParts[1] else None
      patch = if coreParts.Length > 2 then parsePart coreParts[2] else None
      prerelease = prerelease
      hasPrerelease = coreAndPre.Length > 1 }

let private parseSemVersion (input: string) =
    let partial = parsePartialVersion input

    match partial.major, partial.minor, partial.patch with
    | Some major, Some minor, Some patch ->
        Some
            { major = major
              minor = minor
              patch = patch
              prerelease = partial.prerelease }
    | _ -> None

let private comparePrerelease (left: string list) (right: string list) =
    match left.IsEmpty, right.IsEmpty with
    | true, true -> 0
    | true, false -> 1
    | false, true -> -1
    | _ ->
        let rec compareParts l r =
            match l, r with
            | [], [] -> 0
            | [], _ -> -1
            | _, [] -> 1
            | lh :: lt, rh :: rt ->
                let lNumber, lNumeric = Int32.TryParse(lh)
                let rNumber, rNumeric = Int32.TryParse(rh)

                let comparison =
                    if lNumeric && rNumeric then compare lNumber rNumber
                    elif lNumeric then -1
                    elif rNumeric then 1
                    else String.CompareOrdinal(lh, rh)

                if comparison <> 0 then comparison else compareParts lt rt

        compareParts left right

let private compareSemVersion (left: SemVersion) (right: SemVersion) =
    let core =
        compare left.major right.major
        |> fun result -> if result <> 0 then result else compare left.minor right.minor
        |> fun result -> if result <> 0 then result else compare left.patch right.patch

    if core <> 0 then core else comparePrerelease left.prerelease right.prerelease

let private compareVersionToPartial (version: SemVersion) (partial: PartialVersion) =
    let parts = [ partial.major; partial.minor; partial.patch ]
    let actual = [ version.major; version.minor; version.patch ]

    let rec compareKnown a b =
        match a, b with
        | [], [] -> 0
        | _, None :: _ -> 0
        | av :: at, Some bv :: bt ->
            let comparison = compare av bv
            if comparison <> 0 then comparison else compareKnown at bt
        | _ -> 0

    let coreComparison = compareKnown actual parts

    if coreComparison <> 0 then
        coreComparison
    elif partial.hasPrerelease then
        comparePrerelease version.prerelease partial.prerelease
    elif version.prerelease.IsEmpty then
        0
    else
        -1

let private satisfiesComparator (version: SemVersion) (token: string) =
    let trimmed = token.Trim()

    if trimmed = "" || trimmed = "*" || trimmed.Equals("x", StringComparison.OrdinalIgnoreCase) then
        true
    else
        let operator, versionText =
            if trimmed.StartsWith(">=") then ">=", trimmed.Substring(2)
            elif trimmed.StartsWith("<=") then "<=", trimmed.Substring(2)
            elif trimmed.StartsWith(">") then ">", trimmed.Substring(1)
            elif trimmed.StartsWith("<") then "<", trimmed.Substring(1)
            elif trimmed.StartsWith("=") then "=", trimmed.Substring(1)
            elif trimmed.StartsWith("^") then "^", trimmed.Substring(1)
            elif trimmed.StartsWith("~") then "~", trimmed.Substring(1)
            else "", trimmed

        let partial = parsePartialVersion versionText

        match operator with
        | "^" ->
            match partial.major, partial.minor, partial.patch with
            | Some major, Some minor, Some patch ->
                let lower = { major = major; minor = minor; patch = patch; prerelease = partial.prerelease }
                let upper =
                    if major > 0 then { major = major + 1; minor = 0; patch = 0; prerelease = [] }
                    elif minor > 0 then { major = 0; minor = minor + 1; patch = 0; prerelease = [] }
                    else { major = 0; minor = 0; patch = patch + 1; prerelease = [] }

                compareSemVersion version lower >= 0 && compareSemVersion version upper < 0
            | Some major, Some minor, None ->
                let lower = { major = major; minor = minor; patch = 0; prerelease = [] }
                let upper =
                    if major > 0 then { major = major + 1; minor = 0; patch = 0; prerelease = [] }
                    else { major = 0; minor = minor + 1; patch = 0; prerelease = [] }

                compareSemVersion version lower >= 0 && compareSemVersion version upper < 0
            | Some major, None, _ ->
                let lower = { major = major; minor = 0; patch = 0; prerelease = [] }
                let upper = { major = major + 1; minor = 0; patch = 0; prerelease = [] }
                compareSemVersion version lower >= 0 && compareSemVersion version upper < 0
            | _ -> false
        | "~" ->
            match partial.major, partial.minor with
            | Some major, Some minor ->
                let patch = defaultArg partial.patch 0
                let lower = { major = major; minor = minor; patch = patch; prerelease = partial.prerelease }
                let upper = { major = major; minor = minor + 1; patch = 0; prerelease = [] }
                compareSemVersion version lower >= 0 && compareSemVersion version upper < 0
            | Some major, None ->
                let lower = { major = major; minor = 0; patch = 0; prerelease = [] }
                let upper = { major = major + 1; minor = 0; patch = 0; prerelease = [] }
                compareSemVersion version lower >= 0 && compareSemVersion version upper < 0
            | _ -> false
        | ">=" -> compareVersionToPartial version partial >= 0
        | ">" ->
            if partial.patch.IsNone then compareVersionToPartial version partial >= 0
            else compareVersionToPartial version partial > 0
        | "<=" ->
            if partial.patch.IsNone then compareVersionToPartial version partial < 0
            else compareVersionToPartial version partial <= 0
        | "<" -> compareVersionToPartial version partial < 0
        | "="
        | "" ->
            match partial.major, partial.minor, partial.patch with
            | Some _, Some _, Some _ -> compareVersionToPartial version partial = 0
            | _ -> compareVersionToPartial version partial = 0
        | _ -> false

let private dependencyVersionSatisfied (spec: string) (installedVersion: string) =
    match parseSemVersion installedVersion with
    | None -> false
    | Some version ->
        let alternatives = spec.Split("||", StringSplitOptions.None)

        alternatives
        |> Array.exists (fun alternative ->
            let normalized =
                Regex.Replace(alternative.Trim(), @"\s+-\s+", " - ")

            let hyphenMatch = Regex.Match(normalized, @"^(.+?)\s+-\s+(.+)$")

            let matches =
                if hyphenMatch.Success then
                    let lower = parsePartialVersion hyphenMatch.Groups[1].Value
                    let upper = parsePartialVersion hyphenMatch.Groups[2].Value
                    compareVersionToPartial version lower >= 0
                    && compareVersionToPartial version upper <= 0
                else
                    let tokens =
                        Regex.Matches(normalized, @"(?:>=|<=|>|<|=|\^|~)?\s*[^ \t]+")
                        |> Seq.cast<Match>
                        |> Seq.map (fun m -> m.Value.Replace(" ", ""))
                        |> Seq.toArray

                    tokens.Length = 0 || tokens |> Array.forall (satisfiesComparator version)

            let explicitPrerelease =
                alternative.Contains("-")
                && alternative.Split(' ')
                   |> Array.exists (fun token ->
                       let token = token.TrimStart('>', '<', '=', '^', '~')
                       token.Contains("-"))

            matches && (version.prerelease.IsEmpty || explicitPrerelease))

let private stagedRuntimeDepPruneRules =
    Map.ofList [ "@larksuiteoapi/node-sdk", [ "types" ] ]

let private runtimeDepsStagingVersion = 2

let private objectEntries (node: JsonNode) =
    match node with
    | :? JsonObject as jsonObject ->
        jsonObject
        |> Seq.map (fun pair -> pair.Key, pair.Value)
        |> Seq.toList
    | _ -> []

let private collectInstalledRuntimeClosure (rootNodeModulesDir: string) (dependencySpecs: (string * string) list) =
    let closure = HashSet<string>(StringComparer.Ordinal)
    let queue = Queue<string * string>(dependencySpecs)
    let mutable valid = true

    while queue.Count > 0 && valid do
        let depName, spec = queue.Dequeue()
        let installedVersion = readInstalledDependencyVersion rootNodeModulesDir depName

        match installedVersion with
        | None -> valid <- false
        | Some version when not (dependencyVersionSatisfied spec version) -> valid <- false
        | Some _ ->
            if closure.Add(depName) then
                let packageJsonPath =
                    Path.Combine(dependencyNodeModulesPath rootNodeModulesDir depName, "package.json")

                let packageJson = readJson packageJsonPath

                for childName, childSpec in objectEntries packageJson["dependencies"] do
                    match tryGetString childSpec with
                    | Some childVersion -> queue.Enqueue(childName, childVersion)
                    | None -> ()

                for childName, childSpec in objectEntries packageJson["optionalDependencies"] do
                    match tryGetString childSpec with
                    | Some childVersion -> queue.Enqueue(childName, childVersion)
                    | None -> ()

    if valid then Some(closure |> Seq.toList) else None

let private pruneStagedInstalledDependencyCargo (nodeModulesDir: string) (depName: string) =
    match Map.tryFind depName stagedRuntimeDepPruneRules with
    | None -> ()
    | Some prunePaths ->
        let depRoot = dependencyNodeModulesPath nodeModulesDir depName
        for relativePath in prunePaths do
            removePathIfExists(Path.Combine(depRoot, relativePath))

let private pruneStagedRuntimeDependencyCargo (nodeModulesDir: string) =
    for depName in stagedRuntimeDepPruneRules |> Map.toSeq |> Seq.map fst do
        pruneStagedInstalledDependencyCargo nodeModulesDir depName

let private listBundledPluginRuntimeDirs (repoRoot: string) =
    let extensionsRoot = Path.Combine(repoRoot, "dist", "extensions")

    if not (Directory.Exists(extensionsRoot)) then
        []
    else
        Directory.GetDirectories(extensionsRoot)
        |> Array.filter (fun pluginDir -> File.Exists(Path.Combine(pluginDir, "package.json")))
        |> Array.toList

let private hasRuntimeDeps (packageJson: JsonNode) =
    not (List.isEmpty (objectEntries packageJson["dependencies"]))
    || not (List.isEmpty (objectEntries packageJson["optionalDependencies"]))

let private shouldStageRuntimeDeps (packageJson: JsonNode) =
    let stageNode = packageJson["openclaw"]?["bundle"]?["stageRuntimeDependencies"]

    match stageNode |> tryGetString with
    | Some _ -> false
    | None ->
        if isNull stageNode then false
        else
            try stageNode.GetValue<bool>()
            with _ -> false

let private sanitizeBundledManifestForRuntimeInstall (pluginDir: string) =
    let manifestPath = Path.Combine(pluginDir, "package.json")
    let packageJson = readJson manifestPath
    let mutable changed = false

    match packageJson with
    | :? JsonObject as jsonObject ->
        for key in [ "peerDependencies"; "peerDependenciesMeta"; "devDependencies" ] do
            if jsonObject.ContainsKey(key) then
                jsonObject.Remove(key) |> ignore
                changed <- true
    | _ -> ()

    if changed then writeJson manifestPath packageJson
    packageJson

let private resolveRuntimeDepsStampPath (pluginDir: string) =
    Path.Combine(pluginDir, ".openclaw-runtime-deps-stamp.json")

let private createRuntimeDepsFingerprint (packageJson: JsonNode) =
    let pruneRules =
        JsonArray(
            stagedRuntimeDepPruneRules
            |> Map.toSeq
            |> Seq.map (fun (name, paths) ->
                JsonArray(
                    JsonNode.op_Implicit(name),
                    JsonArray(paths |> List.map (fun path -> JsonNode.op_Implicit(path)) |> List.toArray)
                )
            )
            |> Seq.toArray
        )

    let fingerprintNode =
        JsonObject(
            [ KeyValuePair("packageJson", packageJson.DeepClone())
              KeyValuePair("pruneRules", pruneRules)
              KeyValuePair("version", JsonValue.Create(runtimeDepsStagingVersion)) ]
        )

    use sha = System.Security.Cryptography.SHA256.Create()
    let bytes = Text.Encoding.UTF8.GetBytes(fingerprintNode.ToJsonString(compactJsonOptions))
    sha.ComputeHash(bytes) |> Convert.ToHexString |> fun value -> value.ToLowerInvariant()

let private readRuntimeDepsStamp (stampPath: string) =
    if not (File.Exists(stampPath)) then
        None
    else
        try
            Some(readJson stampPath)
        with _ ->
            None

let private stageInstalledRootRuntimeDeps (params: PluginRuntimeDepsInstallParams) =
    let packageJson = params.packageJson
    let dependencySpecs =
        (objectEntries packageJson["dependencies"] @ objectEntries packageJson["optionalDependencies"])
        |> List.choose (fun (name, spec) -> tryGetString spec |> Option.map (fun value -> name, value))

    let rootNodeModulesDir = Path.Combine(params.repoRoot, "node_modules")

    if dependencySpecs.IsEmpty || not (Directory.Exists(rootNodeModulesDir)) then
        false
    else
        match collectInstalledRuntimeClosure rootNodeModulesDir dependencySpecs with
        | None -> false
        | Some dependencyNames ->
            let nodeModulesDir = Path.Combine(params.pluginDir, "node_modules")
            let stampPath = resolveRuntimeDepsStampPath params.pluginDir
            let stagingParent =
                makeTempDir
                    Path.GetTempPath()
                    ("openclaw-runtime-deps-" + sanitizeTempPrefixSegment(Path.GetFileName(params.pluginDir)) + "-")

            let stagedNodeModulesDir = Path.Combine(stagingParent, "node_modules")

            try
                for depName in dependencyNames do
                    let sourcePath = dependencyNodeModulesPath rootNodeModulesDir depName
                    let targetPath = dependencyNodeModulesPath stagedNodeModulesDir depName
                    Directory.CreateDirectory(Path.GetDirectoryName(targetPath)) |> ignore
                    copyDirectory sourcePath targetPath

                pruneStagedRuntimeDependencyCargo stagedNodeModulesDir
                replaceDir nodeModulesDir stagedNodeModulesDir

                let stamp =
                    JsonObject(
                        [ KeyValuePair("fingerprint", JsonValue.Create(params.fingerprint))
                          KeyValuePair(
                              "generatedAt",
                              JsonValue.Create(DateTime.UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'"))
                          ) ]
                    )

                writeJson stampPath stamp
                true
            finally
                removePathIfExists stagingParent

let private installPluginRuntimeDeps (params: PluginRuntimeDepsInstallParams) =
    if stageInstalledRootRuntimeDeps params then
        ()
    else
        let nodeModulesDir = Path.Combine(params.pluginDir, "node_modules")
        let stampPath = resolveRuntimeDepsStampPath params.pluginDir
        let tempInstallDir =
            makeTempDir
                Path.GetTempPath()
                ("openclaw-runtime-deps-" + sanitizeTempPrefixSegment(params.pluginId) + "-")

        try
            writeJson (Path.Combine(tempInstallDir, "package.json")) params.packageJson

            let startInfo = ProcessStartInfo()
            startInfo.WorkingDirectory <- tempInstallDir
            startInfo.UseShellExecute <- false
            startInfo.RedirectStandardOutput <- true
            startInfo.RedirectStandardError <- true
            startInfo.Environment["npm_config_ignore_scripts"] <- "true"

            if RuntimeInformation.IsOSPlatform(OSPlatform.Windows) then
                startInfo.FileName <- Environment.GetEnvironmentVariable("ComSpec") |> Option.ofObj |> Option.defaultValue "cmd.exe"
                startInfo.ArgumentList.Add("/d")
                startInfo.ArgumentList.Add("/s")
                startInfo.ArgumentList.Add("/c")
                startInfo.ArgumentList.Add("npm install --omit=dev --silent --ignore-scripts --legacy-peer-deps --package-lock=false")
            else
                startInfo.FileName <- "npm"
                for argument in
                    [ "install"
                      "--omit=dev"
                      "--silent"
                      "--ignore-scripts"
                      "--legacy-peer-deps"
                      "--package-lock=false" ] do
                    startInfo.ArgumentList.Add(argument)

            use process = new Process(StartInfo = startInfo)
            process.Start() |> ignore

            let stdoutTask = process.StandardOutput.ReadToEndAsync()
            let stderrTask = process.StandardError.ReadToEndAsync()
            process.WaitForExit()
            let stdout = stdoutTask.GetAwaiter().GetResult()
            let stderr = stderrTask.GetAwaiter().GetResult()

            if process.ExitCode <> 0 then
                let output =
                    [ stderr; stdout ]
                    |> List.filter (String.IsNullOrEmpty >> not)
                    |> String.concat "\n"
                    |> fun text -> text.Trim()

                let details = if output.Length > 0 then output else "npm install failed"
                failwith $"failed to stage bundled runtime deps for {params.pluginId}: {details}"

            let stagedNodeModulesDir = Path.Combine(tempInstallDir, "node_modules")

            if not (Directory.Exists(stagedNodeModulesDir)) then
                failwith $"failed to stage bundled runtime deps for {params.pluginId}: npm install produced no node_modules directory"

            pruneStagedRuntimeDependencyCargo stagedNodeModulesDir
            replaceDir nodeModulesDir stagedNodeModulesDir

            let stamp =
                JsonObject(
                    [ KeyValuePair("fingerprint", JsonValue.Create(params.fingerprint))
                      KeyValuePair(
                          "generatedAt",
                          JsonValue.Create(DateTime.UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'"))
                      ) ]
                )

            writeJson stampPath stamp
        finally
            removePathIfExists tempInstallDir

let private installPluginRuntimeDepsWithRetries
    (attempts: int)
    (install: PluginRuntimeDepsInstallParams -> unit)
    (installParams: PluginRuntimeDepsInstallParams)
    =
    let mutable lastError: exn option = None
    let totalAttempts = max 0 attempts
    let mutable attempt = 1
    let mutable complete = false

    while attempt <= totalAttempts && not complete do
        try
            install installParams
            complete <- true
        with error ->
            lastError <- Some error
            attempt <- attempt + 1

    if not complete then
        match lastError with
        | Some error -> raise error
        | None -> invalidOp "No installation attempts were made."

let stageBundledPluginRuntimeDeps (options: PluginRuntimeDepsOptions) =
    let repoRoot =
        options.cwd
        |> Option.orElse options.repoRoot
        |> Option.defaultValue Environment.CurrentDirectory

    let installImplementation =
        options.installPluginRuntimeDepsImpl
        |> Option.defaultValue installPluginRuntimeDeps

    let installAttempts = options.installAttempts |> Option.defaultValue 3

    for pluginDir in listBundledPluginRuntimeDirs repoRoot do
        let pluginId = Path.GetFileName(pluginDir)
        let packageJson = sanitizeBundledManifestForRuntimeInstall pluginDir
        let nodeModulesDir = Path.Combine(pluginDir, "node_modules")
        let stampPath = resolveRuntimeDepsStampPath pluginDir

        if not (hasRuntimeDeps packageJson) || not (shouldStageRuntimeDeps packageJson) then
            removePathIfExists nodeModulesDir
            removePathIfExists stampPath
        else
            let fingerprint = createRuntimeDepsFingerprint packageJson
            let stamp = readRuntimeDepsStamp stampPath

            let existingFingerprint =
                stamp
                |> Option.bind (fun value -> value["fingerprint"] |> tryGetString)

            if not (Directory.Exists(nodeModulesDir) && existingFingerprint = Some fingerprint) then
                let installParams =
                    { fingerprint = fingerprint
                      packageJson = packageJson
                      pluginDir = pluginDir
                      pluginId = pluginId
                      repoRoot = repoRoot }

                installPluginRuntimeDepsWithRetries installAttempts installImplementation installParams

let defaultPluginRuntimeDepsOptions =
    { cwd = None
      repoRoot = None
      installPluginRuntimeDepsImpl = None
      installAttempts = None }

[<EntryPoint>]
let main _ =
    stageBundledPluginRuntimeDeps defaultPluginRuntimeDepsOptions
    0
