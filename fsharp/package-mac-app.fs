// abstraction-provenance: {"artifact_sha256": "45add02cbe4614a631e2cbe2f6565be4061ec65c6a8bb06cc1b237a739c546bd", "source_sha256": "1b129274603f47cde5ccad04a6e83dd9bf5db7758abec191c858406dd92ddf4d", "target_language": "fsharp"}
// package-mac-app.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/package-mac-app.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.Globalization
open System.IO
open System.Numerics
open System.Text.RegularExpressions

exception BuildFailure of string

let envOrDefault name fallback =
    match Environment.GetEnvironmentVariable(name) with
    | null
    | "" -> fallback
    | value -> value

let envOrEmpty name =
    match Environment.GetEnvironmentVariable(name) with
    | null -> ""
    | value -> value

let startProcess (command: string) (arguments: string list) (workingDirectory: string option) redirectOutput =
    let info = ProcessStartInfo()
    info.FileName <- command
    info.UseShellExecute <- false
    info.RedirectStandardOutput <- redirectOutput
    info.RedirectStandardError <- false
    match workingDirectory with
    | Some directory -> info.WorkingDirectory <- directory
    | None -> ()
    for argument in arguments do
        info.ArgumentList.Add(argument)
    let process = new Process()
    process.StartInfo <- info
    process

let run (command: string) (arguments: string list) (workingDirectory: string option) =
    use process = startProcess command arguments workingDirectory false
    if not (process.Start()) then
        raise (BuildFailure(sprintf "Failed to start command: %s" command))
    process.WaitForExit()
    if process.ExitCode <> 0 then
        raise (BuildFailure(sprintf "Command failed with exit code %d: %s" process.ExitCode command))

let tryRun (command: string) (arguments: string list) (workingDirectory: string option) =
    use process = startProcess command arguments workingDirectory false
    if not (process.Start()) then
        false
    else
        process.WaitForExit()
        process.ExitCode = 0

let capture (command: string) (arguments: string list) (workingDirectory: string option) =
    use process = startProcess command arguments workingDirectory true
    if not (process.Start()) then
        raise (BuildFailure(sprintf "Failed to start command: %s" command))
    let output = process.StandardOutput.ReadToEnd()
    process.WaitForExit()
    if process.ExitCode <> 0 then
        raise (BuildFailure(sprintf "Command failed with exit code %d: %s" process.ExitCode command))
    output.TrimEnd([| '\r'; '\n' |])

let removePath path =
    if Directory.Exists(path) then
        Directory.Delete(path, true)
    elif File.Exists(path) then
        File.Delete(path)

let rec copyDirectory source destination =
    Directory.CreateDirectory(destination) |> ignore
    for entry in Directory.EnumerateFileSystemEntries(source) do
        let target = Path.Combine(destination, Path.GetFileName(entry))
        let attributes = File.GetAttributes(entry)
        if (attributes &&& FileAttributes.Directory) <> enum 0 then
            copyDirectory entry target
        else
            File.Copy(entry, target, true)

let copyDirectoryInto source destinationParent =
    let target = Path.Combine(destinationParent, Path.GetFileName(source.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar)))
    copyDirectory source target

let ensureDirectory path =
    Directory.CreateDirectory(path) |> ignore

let isMachO path =
    let output = capture "/usr/bin/file" [ path ] None
    output.Contains("Mach-O", StringComparison.Ordinal)

let architecturesFor path =
    let info = capture "/usr/bin/lipo" [ "-info"; path ] None
    let marker = "are: "
    let singleMarker = "architecture: "
    let archText =
        if info.Contains(marker, StringComparison.Ordinal) then
            info.Substring(info.LastIndexOf(marker, StringComparison.Ordinal) + marker.Length)
        elif info.Contains(singleMarker, StringComparison.Ordinal) then
            info.Substring(info.LastIndexOf(singleMarker, StringComparison.Ordinal) + singleMarker.Length)
        else
            raise (BuildFailure(sprintf "Unable to parse architectures from lipo output: %s" info))
    archText.Split([| ' '; '\t'; '\r'; '\n' |], StringSplitOptions.RemoveEmptyEntries)

let mergeFrameworkMachos primary destination (others: string list) =
    for file in Directory.EnumerateFiles(primary, "*", SearchOption.AllDirectories) do
        if isMachO file then
            let relative = Path.GetRelativePath(primary, file)
            let primaryArchitectures = ResizeArray<string>(architecturesFor file)
            let missingFiles = ResizeArray<string>()
            let temporaryDirectory = Path.Combine(Path.GetTempPath(), Guid.NewGuid().ToString("N"))
            ensureDirectory temporaryDirectory
            try
                for framework in others do
                    let otherFile = Path.Combine(framework, relative)
                    if not (File.Exists(otherFile)) then
                        raise (BuildFailure(sprintf "ERROR: Missing %s in %s" relative framework))
                    if isMachO otherFile then
                        for architecture in architecturesFor otherFile do
                            if not (primaryArchitectures.Contains(architecture)) then
                                let flattenedRelative = relative.Replace('/', '_').Replace('\\', '_')
                                let thinFile = Path.Combine(temporaryDirectory, sprintf "%s-%s" flattenedRelative architecture)
                                run "/usr/bin/lipo" [ "-thin"; architecture; otherFile; "-output"; thinFile ] None
                                missingFiles.Add(thinFile)
                                primaryArchitectures.Add(architecture)
                if missingFiles.Count > 0 then
                    let destinationFile = Path.Combine(destination, relative)
                    let parent = Path.GetDirectoryName(destinationFile)
                    if not (String.IsNullOrEmpty(parent)) then ensureDirectory parent
                    run "/usr/bin/lipo" (["-create"; file] @ List.ofSeq missingFiles @ ["-output"; destinationFile]) None
            finally
                removePath temporaryDirectory

let main () =
    let scriptPath =
        if Environment.GetCommandLineArgs().Length > 0 then Environment.GetCommandLineArgs()[0]
        else "."
    let rootDir = Path.GetFullPath(Path.Combine(Path.GetDirectoryName(Path.GetFullPath(scriptPath)), ".."))
    let appRoot = Path.Combine(rootDir, "dist", "OpenClaw.app")
    let buildRoot = Path.Combine(rootDir, "apps", "macos", ".build")
    let product = "OpenClaw"
    let bundleId = envOrDefault "BUNDLE_ID" "ai.openclaw.mac.debug"

    let packageVersion =
        try
            capture "node" [ "-p"; "require('./package.json').version" ] (Some rootDir)
        with _ ->
            "0.0.0"

    let buildTimestamp = DateTime.UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", CultureInfo.InvariantCulture)

    let gitCommit =
        try capture "git" [ "rev-parse"; "--short"; "HEAD" ] (Some rootDir)
        with _ -> "unknown"

    let gitBuildNumber =
        try capture "git" [ "rev-list"; "--count"; "HEAD" ] (Some rootDir)
        with _ -> "0"

    let appVersion = envOrDefault "APP_VERSION" packageVersion
    let mutable appBuild = envOrEmpty "APP_BUILD"
    let buildConfig = envOrDefault "BUILD_CONFIG" "debug"

    let buildArchsValue =
        let requestedArchs = envOrEmpty "BUILD_ARCHS"
        if requestedArchs <> "" then requestedArchs
        elif buildConfig = "release" then "all"
        else capture "uname" [ "-m" ] None

    let buildArchsText =
        if buildArchsValue = "all" then "arm64 x86_64"
        else buildArchsValue

    let buildArchs =
        buildArchsText.Split([| ' ' |], StringSplitOptions.RemoveEmptyEntries)

    if buildArchs.Length = 0 then
        raise (BuildFailure "No build architectures were specified.")

    let primaryArch = buildArchs[0]
    let sparklePublicEdKey =
        envOrDefault "SPARKLE_PUBLIC_ED_KEY" "AGCY8w5vHirVfGGDGc8Szc5iuOqupZSh9pMj/Qs67XI="
    let mutable sparkleFeedUrl =
        envOrDefault "SPARKLE_FEED_URL" "https://raw.githubusercontent.com/openclaw/openclaw/main/appcast.xml"
    let mutable autoChecks = true

    if bundleId.EndsWith(".debug", StringComparison.Ordinal) then
        sparkleFeedUrl <- ""
        autoChecks <- false

    let buildPathForArch arch = Path.Combine(buildRoot, arch)
    let binForArch arch = Path.Combine(buildPathForArch arch, buildConfig, product)
    let sparkleFrameworkForArch arch = Path.Combine(buildPathForArch arch, buildConfig, "Sparkle.framework")

    if envOrDefault "SKIP_PNPM_INSTALL" "0" <> "1" then
        printfn "📦 Ensuring deps (pnpm install)"
        run "pnpm" [ "install"; "--no-frozen-lockfile"; "--config.node-linker=hoisted" ] (Some rootDir)
    else
        printfn "📦 Skipping pnpm install (SKIP_PNPM_INSTALL=1)"

    if appBuild = "" then
        appBuild <- gitBuildNumber
        if Regex.IsMatch(appVersion, "^[0-9]{4}\\.[0-9]{1,2}\\.[0-9]{1,2}([.-].*)?$") then
            let canonicalBuild =
                try
                    capture "node" [ "--import"; "tsx"; Path.Combine(rootDir, "scripts", "sparkle-build.ts"); "canonical-build"; appVersion ] (Some rootDir)
                with _ ->
                    raise (BuildFailure(sprintf "ERROR: Failed to derive canonical Sparkle APP_BUILD from APP_VERSION '%s'." appVersion))
            if Regex.IsMatch(canonicalBuild, "^[0-9]+$") then
                let canonicalNumber = BigInteger.Parse(canonicalBuild, CultureInfo.InvariantCulture)
                let currentNumber =
                    if Regex.IsMatch(appBuild, "^[0-9]+$") then BigInteger.Parse(appBuild, CultureInfo.InvariantCulture)
                    else BigInteger.Zero
                if canonicalNumber > currentNumber then
                    appBuild <- canonicalBuild

    if autoChecks && not (Regex.IsMatch(appBuild, "^[0-9]+$")) then
        raise (BuildFailure(sprintf "ERROR: APP_BUILD must be numeric for Sparkle compare (CFBundleVersion). Got: %s" appBuild))

    if envOrDefault "SKIP_TSC" "0" <> "1" then
        printfn "📦 Building JS (pnpm build)"
        run "pnpm" [ "build" ] (Some rootDir)
    else
        printfn "📦 Skipping JS build (SKIP_TSC=1)"

    if envOrDefault "SKIP_UI_BUILD" "0" <> "1" then
        printfn "🖥  Building Control UI (ui:build)"
        run "node" [ "scripts/ui.js"; "build" ] (Some rootDir)
    else
        printfn "🖥  Skipping Control UI build (SKIP_UI_BUILD=1)"

    let macosDirectory = Path.Combine(rootDir, "apps", "macos")
    printfn "🔨 Building %s (%s) [%s]" product buildConfig (String.Join(" ", buildArchs))
    for architecture in buildArchs do
        let buildPath = buildPathForArch architecture
        run "swift"
            [ "build"; "-c"; buildConfig; "--product"; product; "--build-path"; buildPath; "--arch"; architecture
              "-Xlinker"; "-rpath"; "-Xlinker"; "@executable_path/../Frameworks" ]
            (Some macosDirectory)

    let primaryBinary = binForArch primaryArch
    eprintfn "pkg: binary %s" primaryBinary
    printfn "🧹 Cleaning old app bundle"
    removePath appRoot
    let contents = Path.Combine(appRoot, "Contents")
    let macosContents = Path.Combine(contents, "MacOS")
    let resources = Path.Combine(contents, "Resources")
    let frameworks = Path.Combine(contents, "Frameworks")
    ensureDirectory macosContents
    ensureDirectory resources
    ensureDirectory frameworks

    printfn "📄 Copying Info.plist template"
    let infoPlistSource = Path.Combine(rootDir, "apps", "macos", "Sources", "OpenClaw", "Resources", "Info.plist")
    if not (File.Exists(infoPlistSource)) then
        raise (BuildFailure(sprintf "ERROR: Info.plist template missing at %s" infoPlistSource))
    let infoPlist = Path.Combine(contents, "Info.plist")
    File.Copy(infoPlistSource, infoPlist, true)

    let plistBuddy = "/usr/libexec/PlistBuddy"
    let setPlist key value =
        tryRun plistBuddy [ "-c"; sprintf "Set :%s %s" key value; infoPlist ] None |> ignore

    setPlist "CFBundleIdentifier" bundleId
    setPlist "CFBundleShortVersionString" appVersion
    setPlist "CFBundleVersion" appBuild
    setPlist "OpenClawBuildTimestamp" buildTimestamp
    setPlist "OpenClawGitCommit" gitCommit

    let setOrAddPlist key value kind =
        if not (tryRun plistBuddy [ "-c"; sprintf "Set :%s %s" key value; infoPlist ] None) then
            tryRun plistBuddy [ "-c"; sprintf "Add :%s %s %s" key kind value; infoPlist ] None |> ignore

    setOrAddPlist "SUFeedURL" sparkleFeedUrl "string"
    setOrAddPlist "SUPublicEDKey" sparklePublicEdKey "string"
    let automaticChecks = if autoChecks then "true" else "false"
    if not (tryRun plistBuddy [ "-c"; sprintf "Set :SUEnableAutomaticChecks %s" automaticChecks; infoPlist ] None) then
        tryRun plistBuddy [ "-c"; sprintf "Add :SUEnableAutomaticChecks bool %s" automaticChecks; infoPlist ] None |> ignore

    printfn "🚚 Copying binary"
    let appBinary = Path.Combine(macosContents, "OpenClaw")
    File.Copy(primaryBinary, appBinary, true)
    if buildArchs.Length > 1 then
        let inputs = buildArchs |> Array.map binForArch |> Array.toList
        run "/usr/bin/lipo" (["-create"] @ inputs @ ["-output"; appBinary]) None
    run "chmod" [ "+x"; appBinary ] None
    tryRun "/usr/bin/codesign" [ "--remove-signature"; appBinary ] None |> ignore

    let primarySparkleFramework = sparkleFrameworkForArch primaryArch
    if Directory.Exists(primarySparkleFramework) then
        printfn "✨ Embedding Sparkle.framework"
        copyDirectoryInto primarySparkleFramework frameworks
        if buildArchs.Length > 1 then
            let otherFrameworks =
                buildArchs
                |> Array.filter (fun architecture -> architecture <> primaryArch)
                |> Array.map sparkleFrameworkForArch
                |> Array.toList
            mergeFrameworkMachos primarySparkleFramework (Path.Combine(frameworks, "Sparkle.framework")) otherFrameworks
        run "chmod" [ "-R"; "a+rX"; Path.Combine(frameworks, "Sparkle.framework") ] None

    printfn "📦 Copying Swift 6.2 compatibility libraries"
    let xcodePath = capture "xcode-select" [ "-p" ] None
    let swiftCompatibilityLibrary =
        Path.Combine(xcodePath, "Toolchains", "XcodeDefault.xctoolchain", "usr", "lib", "swift-6.2", "macosx", "libswiftCompatibilitySpan.dylib")
    if File.Exists(swiftCompatibilityLibrary) then
        let destination = Path.Combine(frameworks, "libswiftCompatibilitySpan.dylib")
        File.Copy(swiftCompatibilityLibrary, destination, true)
        run "chmod" [ "+x"; destination ] None
    else
        eprintfn "WARN: Swift compatibility library not found at %s (continuing)" swiftCompatibilityLibrary

    printfn "🖼  Copying app icon"
    let iconSource = Path.Combine(rootDir, "apps", "macos", "Sources", "OpenClaw", "Resources", "OpenClaw.icns")
    File.Copy(iconSource, Path.Combine(resources, "OpenClaw.icns"), true)

    printfn "📦 Copying device model resources"
    let deviceModelsSource = Path.Combine(rootDir, "apps", "macos", "Sources", "OpenClaw", "Resources", "DeviceModels")
    let deviceModelsDestination = Path.Combine(resources, "DeviceModels")
    removePath deviceModelsDestination
    copyDirectory deviceModelsSource deviceModelsDestination

    printfn "📦 Copying model catalog"
    let modelCatalogSource = Path.Combine(rootDir, "node_modules", "@mariozechner", "pi-ai", "dist", "models.generated.js")
    let modelCatalogDestination = Path.Combine(resources, "models.generated.js")
    if File.Exists(modelCatalogSource) then
        File.Copy(modelCatalogSource, modelCatalogDestination, true)
    else
        eprintfn "WARN: model catalog missing at %s (continuing)" modelCatalogSource

    printfn "📦 Copying Control UI assets"
    let controlUiSource = Path.Combine(rootDir, "dist", "control-ui")
    let controlUiDestination = Path.Combine(resources, "control-ui")
    if Directory.Exists(controlUiSource) && File.Exists(Path.Combine(controlUiSource, "index.html")) then
        removePath controlUiDestination
        copyDirectory controlUiSource controlUiDestination
    else
        raise (BuildFailure(sprintf "ERROR: Control UI assets missing at %s. Run pnpm ui:build first." controlUiSource))

    printfn "📦 Copying OpenClawKit resources"
    let openClawKitBundle =
        Path.Combine(buildPathForArch primaryArch, buildConfig, "OpenClawKit_OpenClawKit.bundle")
    if Directory.Exists(openClawKitBundle) then
        let destination = Path.Combine(resources, "OpenClawKit_OpenClawKit.bundle")
        removePath destination
        copyDirectory openClawKitBundle destination
    else
        eprintfn "WARN: OpenClawKit resource bundle not found at %s (continuing)" openClawKitBundle

    printfn "📦 Copying Textual resources"
    let textualBundleDirectory = Path.Combine(buildPathForArch primaryArch, buildConfig)
    let candidates =
        [ Path.Combine(textualBundleDirectory, "textual_Textual.bundle")
          Path.Combine(textualBundleDirectory, "Textual_Textual.bundle") ]
    let mutable textualBundle =
        candidates |> List.tryFind Directory.Exists |> Option.defaultValue ""

    if textualBundle = "" then
        textualBundle <-
            Directory.EnumerateDirectories(buildRoot, "*", SearchOption.AllDirectories)
            |> Seq.tryFind (fun path ->
                let name = Path.GetFileName(path)
                name = "textual_Textual.bundle" || name = "Textual_Textual.bundle")
            |> Option.defaultValue ""

    if textualBundle <> "" && Directory.Exists(textualBundle) then
        let destination = Path.Combine(resources, Path.GetFileName(textualBundle))
        removePath destination
        copyDirectory textualBundle destination
    elif envOrDefault "ALLOW_MISSING_TEXTUAL_BUNDLE" "0" = "1" then
        eprintfn "WARN: Textual resource bundle not found (continuing due to ALLOW_MISSING_TEXTUAL_BUNDLE=1)"
    else
        raise (BuildFailure "ERROR: Textual resource bundle not found. Set ALLOW_MISSING_TEXTUAL_BUNDLE=1 to bypass.")

    printfn "⏹  Stopping any running OpenClaw"
    tryRun "killall" [ "-q"; "OpenClaw" ] None |> ignore

    printfn "🔏 Signing bundle (auto-selects signing identity if SIGN_IDENTITY is unset)"
    run (Path.Combine(rootDir, "scripts", "codesign-mac-app.sh")) [ appRoot ] None

    printfn "✅ Bundle ready at %s" appRoot
    0

try
    main ()
with
| BuildFailure message ->
    eprintfn "%s" message
    1
| error ->
    eprintfn "%s" error.Message
    1
