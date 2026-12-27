// abstraction-provenance: {"artifact_sha256": "dc31c651b4edb4447243efe31fa08a3f0d04f827ac146c214d132901dc33b0ff", "source_sha256": "8f102a03732002cacc77d2ffc6fb4210aabf44652bfa80af3f96aab371d0679c", "target_language": "fsharp"}
// run.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/docker/install-sh-smoke/run.sh
// Erzeugt: 2026-12-26 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO
open System.Text.Json

type private CommandResult =
    { ExitCode: int
      StdOut: string
      StdErr: string }

let private getEnvOrDefault (name: string) (defaultValue: string) : string =
    match Environment.GetEnvironmentVariable(name) with
    | null
    | "" -> defaultValue
    | value -> value

let private installUrl =
    getEnvOrDefault "OPENCLAW_INSTALL_URL" "https://openclaw.bot/install.sh"

let private smokeMode =
    getEnvOrDefault "OPENCLAW_INSTALL_SMOKE_MODE" "install"

let private smokePreviousVersion =
    getEnvOrDefault "OPENCLAW_INSTALL_SMOKE_PREVIOUS" ""

let private skipPrevious =
    getEnvOrDefault "OPENCLAW_INSTALL_SMOKE_SKIP_PREVIOUS" "0"

let private defaultPackage = "openclaw"

let private packageName =
    getEnvOrDefault "OPENCLAW_INSTALL_PACKAGE" defaultPackage

let private freshVersion =
    getEnvOrDefault "OPENCLAW_INSTALL_FRESH_VERSION" ""

let private freshTagUrl =
    getEnvOrDefault "OPENCLAW_INSTALL_FRESH_TAG_URL" ""

let private updateBaselineVersion =
    getEnvOrDefault "OPENCLAW_INSTALL_UPDATE_BASELINE" "2026.4.10"

let private updateBaselineTagUrl =
    getEnvOrDefault "OPENCLAW_INSTALL_UPDATE_BASELINE_TAG_URL" ""

let private updateExpectVersion =
    getEnvOrDefault "OPENCLAW_INSTALL_UPDATE_EXPECT_VERSION" ""

let private updateTagUrl =
    getEnvOrDefault "OPENCLAW_INSTALL_UPDATE_TAG_URL" ""

let private latestOutPath =
    getEnvOrDefault "OPENCLAW_INSTALL_LATEST_OUT" ""

let private scriptDir =
    let baseDir =
        match Environment.ProcessPath with
        | null
        | "" -> AppContext.BaseDirectory
        | p -> Path.GetDirectoryName(p)

    if String.IsNullOrEmpty(baseDir) then
        Environment.CurrentDirectory
    else
        Path.GetFullPath(baseDir)

// Source ../install-sh-common/cli-verify.sh helper functions
let private cliVerifyPath =
    Path.GetFullPath(Path.Combine(scriptDir, "..", "install-sh-common", "cli-verify.sh"))

let private runProcess
    (fileName: string)
    (args: string list)
    (envOverrides: (string * string) list)
    (inheritStdIo: bool)
    : CommandResult =
    let psi = ProcessStartInfo()
    psi.FileName <- fileName
    psi.UseShellExecute <- false

    for arg in args do
        psi.ArgumentList.Add(arg)

    for (key, value) in envOverrides do
        psi.Environment.[key] <- value

    if not inheritStdIo then
        psi.RedirectStandardOutput <- true
        psi.RedirectStandardError <- true

    use proc = new Process()
    proc.StartInfo <- psi

    if not (proc.Start()) then
        failwithf "Failed to start process: %s" fileName

    if inheritStdIo then
        proc.WaitForExit()
        { ExitCode = proc.ExitCode
          StdOut = ""
          StdErr = "" }
    else
        let stdoutTask = proc.StandardOutput.ReadToEndAsync()
        let stderrTask = proc.StandardError.ReadToEndAsync()
        proc.WaitForExit()
        { ExitCode = proc.ExitCode
          StdOut = stdoutTask.GetAwaiter().GetResult()
          StdErr = stderrTask.GetAwaiter().GetResult() }

let private ensureSuccess (result: CommandResult) (context: string) : unit =
    if result.ExitCode <> 0 then
        if not (String.IsNullOrEmpty(result.StdErr)) then
            eprintf "%s" result.StdErr
        failwithf "%s failed with exit code %d" context result.ExitCode

let private runCliVerifyFunction (funcName: string) (args: string list) (captureOutput: bool) : CommandResult =
    let bashArgs =
        [ "-c"
          "set -euo pipefail; source \"$1\"; shift; \"$@\""
          "_"
          cliVerifyPath
          funcName ]
        @ args

    runProcess "bash" bashArgs [] (not captureOutput)

let private quietNpmInherit (args: string list) : unit =
    let result = runCliVerifyFunction "quiet_npm" args false
    ensureSuccess result "quiet_npm"

let private quietNpmCapture (args: string list) : string =
    let result = runCliVerifyFunction "quiet_npm" args true
    ensureSuccess result "quiet_npm"
    result.StdOut.TrimEnd('\r', '\n')

let private verifyInstalledCli (pkg: string) (expectedVersion: string) : unit =
    let result = runCliVerifyFunction "verify_installed_cli" [ pkg; expectedVersion ] false
    ensureSuccess result "verify_installed_cli"

let private resolvePreviousVersion (latest: string) (rawJson: string) : Result<string, int> =
    let raw =
        if String.IsNullOrEmpty(rawJson) then
            "[]"
        else
            rawJson

    let elementToOption (elem: JsonElement) : string option =
        match elem.ValueKind with
        | JsonValueKind.Null
        | JsonValueKind.Undefined -> None
        | JsonValueKind.String ->
            match elem.GetString() with
            | null -> None
            | s -> Some s
        | _ -> Some(elem.GetRawText())

    let versions: string option list =
        try
            use doc = JsonDocument.Parse(raw)
            let root = doc.RootElement
            if root.ValueKind = JsonValueKind.Array then
                [ for item in root.EnumerateArray() -> elementToOption item ]
            else
                [ elementToOption root ]
        with :? JsonException ->
            if String.IsNullOrEmpty(raw) then [] else [ Some raw ]

    if List.isEmpty versions || String.IsNullOrEmpty(latest) then
        Error 1
    else
        let latestIndex =
            versions
            |> List.mapi (fun i v -> (i, v))
            |> List.filter (fun (_, v) -> v = Some latest)
            |> List.tryLast
            |> Option.map fst
            |> Option.defaultValue -1

        if latestIndex <= 0 then
            Ok latest
        else
            versions.[latestIndex - 1] |> Option.defaultValue latest |> Ok

let private writeLatestOutIfSet (version: string) : unit =
    if not (String.IsNullOrEmpty(latestOutPath)) then
        File.WriteAllText(latestOutPath, version)

let private runOfficialInstaller (url: string) : unit =
    let result =
        runProcess
            "bash"
            [ "-c"
              "set -euo pipefail; curl -fsSL \"$1\" | bash -s -- --no-prompt"
              "_"
              url ]
            []
            true

    ensureSuccess result "installer one-liner"

let private runInstallSmoke () : int =
    if not (String.IsNullOrEmpty(freshVersion)) && not (String.IsNullOrEmpty(freshTagUrl)) then
        printfn "package=%s latest=%s source=%s" packageName freshVersion freshTagUrl
        printfn "==> Install latest release tarball"
        quietNpmInherit [ "install"; "-g"; "--omit=optional"; freshTagUrl ]

        printfn "==> Verify installed version"
        writeLatestOutIfSet freshVersion
        verifyInstalledCli packageName freshVersion

        printfn "OK"
        0
    else
        printfn "==> Resolve npm versions"
        let resolved =
            if skipPrevious = "1" then
                let latest = quietNpmCapture [ "view"; packageName; "version" ]
                Ok(latest, latest)
            elif not (String.IsNullOrEmpty(smokePreviousVersion)) then
                let latest = quietNpmCapture [ "view"; packageName; "version" ]
                Ok(latest, smokePreviousVersion)
            else
                let latest = quietNpmCapture [ "view"; packageName; "dist-tags.latest" ]
                let versionsJson = quietNpmCapture [ "view"; packageName; "versions"; "--json" ]
                match resolvePreviousVersion latest versionsJson with
                | Ok previous -> Ok(latest, previous)
                | Error code -> Error code

        match resolved with
        | Error code -> code
        | Ok(latestVersion, previousVersion) ->
            printfn "package=%s latest=%s previous=%s" packageName latestVersion previousVersion

            if skipPrevious = "1" then
                printfn "==> Skip preinstall previous (OPENCLAW_INSTALL_SMOKE_SKIP_PREVIOUS=1)"
            else
                printfn "==> Preinstall previous (forces installer upgrade path)"
                quietNpmInherit [ "install"; "-g"; sprintf "%s@%s" packageName previousVersion ]

            printfn "==> Run official installer one-liner"
            runOfficialInstaller installUrl

            printfn "==> Verify installed version"
            writeLatestOutIfSet latestVersion
            verifyInstalledCli packageName latestVersion

            printfn "OK"
            0

let private tryGetProperty (elem: JsonElement) (name: string) : JsonElement option =
    if elem.ValueKind = JsonValueKind.Object then
        let mutable value = Unchecked.defaultof<JsonElement>
        if elem.TryGetProperty(name, &value) then
            Some value
        else
            None
    else
        None

let private getRawJsonOrNull (elemOpt: JsonElement option) : string =
    match elemOpt with
    | None -> "undefined"
    | Some e -> e.GetRawText()

let private getStringOrNull (elemOpt: JsonElement option) : string option =
    match elemOpt with
    | Some e when e.ValueKind = JsonValueKind.String ->
        match e.GetString() with
        | null -> None
        | s -> Some s
    | _ -> None

let private validateUpdateJson
    (updateJson: string)
    (expectedVersion: string)
    (baselineVersion: string)
    (expectedUrl: string)
    : unit =
    let raw =
        if String.IsNullOrEmpty(updateJson) then
            "{}"
        else
            updateJson

    use doc = JsonDocument.Parse(raw)
    let payload = doc.RootElement

    let statusOpt = tryGetProperty payload "status"
    match statusOpt with
    | Some s when s.ValueKind = JsonValueKind.String && s.GetString() = "ok" -> ()
    | _ -> failwithf "expected update status ok, got %s" (getRawJsonOrNull statusOpt)

    let beforeVersionElem =
        tryGetProperty payload "before"
        |> Option.bind (fun b -> tryGetProperty b "version")

    match getStringOrNull beforeVersionElem with
    | Some v when v = baselineVersion -> ()
    | _ -> failwithf "expected before.version %s, got %s" baselineVersion (getRawJsonOrNull beforeVersionElem)

    let afterVersionElem =
        tryGetProperty payload "after"
        |> Option.bind (fun a -> tryGetProperty a "version")

    match getStringOrNull afterVersionElem with
    | Some v when v = expectedVersion -> ()
    | _ -> failwithf "expected after.version %s, got %s" expectedVersion (getRawJsonOrNull afterVersionElem)

    match tryGetProperty payload "reason" with
    | None -> ()
    | Some r when r.ValueKind = JsonValueKind.Null || r.ValueKind = JsonValueKind.Undefined -> ()
    | Some r -> failwithf "expected no failure reason, got %s" (r.GetRawText())

    let steps =
        match tryGetProperty payload "steps" with
        | Some s when s.ValueKind = JsonValueKind.Array -> [ for item in s.EnumerateArray() -> item ]
        | _ -> []

    let updateStep =
        steps
        |> List.tryFind (fun step ->
            match tryGetProperty step "name" with
            | Some n when n.ValueKind = JsonValueKind.String && n.GetString() = "global update" -> true
            | _ -> false)

    match updateStep with
    | None -> failwith "missing global update step in update JSON"
    | Some step ->
        let exitCode =
            match tryGetProperty step "exitCode" with
            | Some ec when ec.ValueKind = JsonValueKind.Number ->
                let mutable d = 1.0
                if ec.TryGetDouble(&d) then d else 1.0
            | Some ec when ec.ValueKind = JsonValueKind.String ->
                match Double.TryParse(ec.GetString()) with
                | true, d -> d
                | _ -> 1.0
            | Some ec when ec.ValueKind = JsonValueKind.Null -> 0.0
            | _ -> 1.0

        if exitCode <> 0.0 then
            failwithf "global update step failed: %s" (step.GetRawText())

        match tryGetProperty step "command" with
        | Some cmd when cmd.ValueKind = JsonValueKind.String ->
            let cmdStr = cmd.GetString()
            if isNull cmdStr || not (cmdStr.Contains(expectedUrl, StringComparison.Ordinal)) then
                failwithf "global update step missing expected tgz URL: %s" (step.GetRawText())
        | _ -> failwithf "global update step missing expected tgz URL: %s" (step.GetRawText())

let private runUpdateSmoke () : int =
    if String.IsNullOrEmpty(updateExpectVersion) then
        eprintfn "ERROR: OPENCLAW_INSTALL_UPDATE_EXPECT_VERSION is required for update mode"
        1
    elif String.IsNullOrEmpty(updateTagUrl) then
        eprintfn "ERROR: OPENCLAW_INSTALL_UPDATE_TAG_URL is required for update mode"
        1
    else
        printfn "package=%s baseline=%s target=%s" packageName updateBaselineVersion updateExpectVersion
        printfn "==> Install baseline release"
        if not (String.IsNullOrEmpty(updateBaselineTagUrl)) then
            quietNpmInherit [ "install"; "-g"; "--omit=optional"; updateBaselineTagUrl ]
        else
            quietNpmInherit [ "install"; "-g"; "--omit=optional"; sprintf "%s@%s" packageName updateBaselineVersion ]

        verifyInstalledCli packageName updateBaselineVersion

        printfn "==> Run openclaw update from host-served tgz"
        let updateResult =
            runProcess
                "openclaw"
                [ "update"; "--tag"; updateTagUrl; "--yes"; "--json" ]
                [ ("npm_config_omit", "optional"); ("NPM_CONFIG_OMIT", "optional") ]
                false

        let updateJson = updateResult.StdOut.TrimEnd('\r', '\n')
        let updateStderr = updateResult.StdErr.TrimEnd('\r', '\n')

        printfn "%s" updateJson
        if not (String.IsNullOrEmpty(updateStderr)) then
            eprintfn "%s" updateStderr

        if updateResult.ExitCode <> 0 then
            eprintfn "ERROR: openclaw update failed with exit code %d" updateResult.ExitCode
            updateResult.ExitCode
        else
            validateUpdateJson updateJson updateExpectVersion updateBaselineVersion updateTagUrl

            printfn "==> Verify updated version"
            verifyInstalledCli packageName updateExpectVersion

            printfn "OK"
            0

[<EntryPoint>]
let main _argv =
    try
        match smokeMode with
        | "install" -> runInstallSmoke ()
        | "update" -> runUpdateSmoke ()
        | _ ->
            eprintfn "ERROR: unsupported OPENCLAW_INSTALL_SMOKE_MODE=%s" smokeMode
            1
    with ex ->
        eprintfn "%s" ex.Message
        1
