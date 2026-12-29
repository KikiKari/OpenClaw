// abstraction-provenance: {"artifact_sha256": "dc5f46cf22fb6ec2d01681703f741cefd993c88dae0ffe301d4e6541237092ad", "source_sha256": "526ee1e4f01c81a8bcb90471528d37491988c1ac752503520218b10448af7551", "target_language": "fsharp"}
// package-mac-dist.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/package-mac-dist.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO

let scriptPath =
    let args = Environment.GetCommandLineArgs()
    if args.Length > 0 then args.[0] else AppContext.BaseDirectory

let scriptDirectory =
    let fullPath = Path.GetFullPath(scriptPath)
    if Directory.Exists(fullPath) then fullPath else Path.GetDirectoryName(fullPath)

let rootDir = Path.GetFullPath(Path.Combine(scriptDirectory, ".."))
let buildRoot = Path.Combine(rootDir, "apps", "macos", ".build")
let product = "OpenClaw"

let getEnvOrDefault name defaultValue =
    match Environment.GetEnvironmentVariable(name) with
    | null
    | "" -> defaultValue
    | value -> value

let run executable arguments captureOutput environmentOverrides =
    let startInfo = ProcessStartInfo()
    startInfo.FileName <- executable
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardOutput <- captureOutput
    startInfo.RedirectStandardError <- captureOutput

    for argument in arguments do
        startInfo.ArgumentList.Add(argument)

    for key, value in environmentOverrides do
        startInfo.Environment.[key] <- value

    use process = new Process()
    process.StartInfo <- startInfo
    process.Start() |> ignore

    if captureOutput then
        let stdoutTask = process.StandardOutput.ReadToEndAsync()
        let stderrTask = process.StandardError.ReadToEndAsync()
        process.WaitForExit()
        let stdout = stdoutTask.Result.TrimEnd([| '\n' |])
        stderrTask.Result |> ignore
        process.ExitCode, stdout
    else
        process.WaitForExit()
        process.ExitCode, ""

let fail message =
    Console.Error.WriteLine(message)
    Environment.Exit(1)
    failwith message

let runChecked executable arguments environmentOverrides =
    let exitCode, _ = run executable arguments false environmentOverrides
    if exitCode <> 0 then
        Environment.Exit(exitCode)
        failwith ("Command failed: " + executable)

let canonicalSparkleBuild version =
    let exitCode, output =
        run
            "node"
            [ "--import"; "tsx"; Path.Combine(rootDir, "scripts", "sparkle-build.ts"); "canonical-build"; version ]
            true
            []
    if exitCode = 0 then output else ""

let isDigits (value: string) =
    value.Length > 0 && value |> Seq.forall (fun character -> character >= '0' && character <= '9')

let tryNumericBuild value =
    if isDigits value then
        match System.Numerics.BigInteger.TryParse(value) with
        | true, number -> Some number
        | _ -> None
    else
        None

let appVersionInput =
    getEnvOrDefault
        "APP_VERSION"
        (let exitCode, output =
             run "node" [ "-p"; "require('./package.json').version" ] true [ "PWD", rootDir ]
         if exitCode = 0 then output else "0.0.0")

let buildConfig = getEnvOrDefault "BUILD_CONFIG" "release"

Environment.SetEnvironmentVariable("BUILD_ARCHS", getEnvOrDefault "BUILD_ARCHS" "all")
Environment.SetEnvironmentVariable("BUILD_CONFIG", buildConfig)
Environment.SetEnvironmentVariable("BUNDLE_ID", getEnvOrDefault "BUNDLE_ID" "ai.openclaw.mac")

let appBuild = Environment.GetEnvironmentVariable("APP_BUILD")
if String.IsNullOrEmpty(appBuild) && buildConfig = "release" then
    match tryNumericBuild (canonicalSparkleBuild appVersionInput) with
    | Some canonicalBuild ->
        Environment.SetEnvironmentVariable("APP_BUILD", canonicalBuild.ToString())
    | None -> ()

runChecked (Path.Combine(rootDir, "scripts", "package-mac-app.sh")) [] []

let app = Path.Combine(rootDir, "dist", "OpenClaw.app")
if not (Directory.Exists(app)) then
    fail ("Error: missing app bundle at " + app)

let plist = Path.Combine(app, "Contents", "Info.plist")

let readPlistValue key fallback =
    let exitCode, value =
        run
            "/usr/libexec/PlistBuddy"
            [ "-c"; "Print " + key; plist ]
            true
            []
    if exitCode = 0 then value else fallback

let version = readPlistValue "CFBundleShortVersionString" "0.0.0"
let bundleVersion = readPlistValue "CFBundleVersion" ""
let actualBundleId = readPlistValue "CFBundleIdentifier" ""
let actualFeedUrl = readPlistValue "SUFeedURL" ""

let distDir = Path.Combine(rootDir, "dist")
let zip = Path.Combine(distDir, "OpenClaw-" + version + ".zip")
let dmg = Path.Combine(distDir, "OpenClaw-" + version + ".dmg")
let notaryZip = Path.Combine(distDir, "OpenClaw-" + version + ".notary.zip")
let dsymZip = Path.Combine(distDir, "OpenClaw-" + version + ".dSYM.zip")

let skipNotarize = getEnvOrDefault "SKIP_NOTARIZE" "0"
let notarize = skipNotarize <> "1"
let skipDsym = getEnvOrDefault "SKIP_DSYM" "0"
let skipDmg = getEnvOrDefault "SKIP_DMG" "0"

if buildConfig = "release" then
    if actualBundleId.EndsWith(".debug", StringComparison.Ordinal) then
        fail ("Error: release packaging produced debug bundle id '" + actualBundleId + "'.")
    if String.IsNullOrEmpty(actualFeedUrl) then
        fail "Error: release packaging produced an empty SUFeedURL."

    match tryNumericBuild (canonicalSparkleBuild version) with
    | Some canonicalBuild ->
        match tryNumericBuild bundleVersion with
        | None ->
            fail ("Error: release packaging produced non-numeric CFBundleVersion '" + bundleVersion + "'.")
        | Some actualBuild when actualBuild < canonicalBuild ->
            fail ("Error: CFBundleVersion '" + bundleVersion + "' is below the canonical Sparkle floor '" +
                  canonicalBuild.ToString() + "' for '" + version + "'.")
            Console.Error.WriteLine("Set APP_BUILD explicitly only when you need a higher correction build.")
        | _ -> ()
    | None -> ()

let deleteIfExists path =
    if File.Exists(path) then
        File.Delete(path)
    elif Directory.Exists(path) then
        Directory.Delete(path, true)

let rec copyDirectory source destination =
    Directory.CreateDirectory(destination) |> ignore

    for file in Directory.EnumerateFiles(source) do
        let target = Path.Combine(destination, Path.GetFileName(file))
        File.Copy(file, target, true)

    for directory in Directory.EnumerateDirectories(source) do
        let target = Path.Combine(destination, Path.GetFileName(directory))
        copyDirectory directory target

if notarize then
    Console.WriteLine("📦 Notary zip: " + notaryZip)
    deleteIfExists notaryZip
    runChecked "ditto" [ "-c"; "-k"; "--sequesterRsrc"; "--keepParent"; app; notaryZip ] []
    runChecked
        (Path.Combine(rootDir, "scripts", "notarize-mac-artifact.sh"))
        [ notaryZip ]
        [ "STAPLE_APP_PATH", app ]
    deleteIfExists notaryZip

Console.WriteLine("📦 Zip: " + zip)
deleteIfExists zip
runChecked "ditto" [ "-c"; "-k"; "--sequesterRsrc"; "--keepParent"; app; zip ] []

if skipDmg <> "1" then
    Console.WriteLine("💿 DMG: " + dmg)
    runChecked (Path.Combine(rootDir, "scripts", "create-dmg.sh")) [ app; dmg ] []

    if notarize then
        let signIdentity = Environment.GetEnvironmentVariable("SIGN_IDENTITY")
        if not (String.IsNullOrEmpty(signIdentity)) then
            Console.WriteLine("🔏 Signing DMG: " + dmg)
            runChecked "/usr/bin/codesign" [ "--force"; "--sign"; signIdentity; "--timestamp"; dmg ] []
        runChecked (Path.Combine(rootDir, "scripts", "notarize-mac-artifact.sh")) [ dmg ] []
else
    Console.WriteLine("💿 Skipping DMG (SKIP_DMG=1)")

let findDsym archRoot =
    if not (Directory.Exists(archRoot)) then
        ""
    else
        let rec search directory =
            try
                let directories = Directory.GetDirectories(directory)
                let matchHere =
                    directories
                    |> Array.tryFind (fun candidate ->
                        Path.GetFileName(candidate) = (buildConfig + "")
                        && false)
                match matchHere with
                | Some path -> path
                | None ->
                    let directMatch =
                        Path.GetFileName(directory) = (product + ".dSYM")
                        && Path.GetFileName(Path.GetDirectoryName(directory)) = buildConfig
                    if directMatch then
                        directory
                    else
                        directories
                        |> Array.tryPick (fun child ->
                            let found = search child
                            if String.IsNullOrEmpty(found) then None else Some found)
                        |> Option.defaultValue ""
            with
            | :? IOException -> ""
            | :? UnauthorizedAccessException -> ""

        search archRoot

if skipDsym <> "1" then
    let dsymArm64 = findDsym (Path.Combine(buildRoot, "arm64"))
    let dsymX86 = findDsym (Path.Combine(buildRoot, "x86_64"))

    if not (String.IsNullOrEmpty(dsymArm64)) || not (String.IsNullOrEmpty(dsymX86)) then
        let tmpDsym = Path.Combine(distDir, product + ".dSYM")
        deleteIfExists tmpDsym

        if not (String.IsNullOrEmpty(dsymArm64)) && not (String.IsNullOrEmpty(dsymX86)) then
            copyDirectory dsymArm64 tmpDsym

            let dwarfOut = Path.Combine(tmpDsym, "Contents", "Resources", "DWARF", product)
            let dwarfArm = Path.Combine(dsymArm64, "Contents", "Resources", "DWARF", product)
            let dwarfX86 = Path.Combine(dsymX86, "Contents", "Resources", "DWARF", product)

            if File.Exists(dwarfArm) && File.Exists(dwarfX86) then
                runChecked "/usr/bin/lipo" [ "-create"; dwarfArm; dwarfX86; "-output"; dwarfOut ] []
            else
                Console.Error.WriteLine("WARN: Missing DWARF binaries for dSYM merge (continuing)")
        else
            let source = if not (String.IsNullOrEmpty(dsymArm64)) then dsymArm64 else dsymX86
            copyDirectory source tmpDsym

        Console.WriteLine("🧩 dSYM: " + dsymZip)
        deleteIfExists dsymZip
        runChecked "ditto" [ "-c"; "-k"; "--keepParent"; tmpDsym; dsymZip ] []
        deleteIfExists tmpDsym
    else
        Console.Error.WriteLine("WARN: dSYM not found; skipping zip (set SKIP_DSYM=1 to silence)")
