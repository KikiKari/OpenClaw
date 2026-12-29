// abstraction-provenance: {"artifact_sha256": "3dca2b357b501d48baac750831b0152ebd72044d8a6bff24fb6be34dde81685c", "source_sha256": "f198925e5c21dc828628def1707ba79512014dafa5a425580bbf80881a4b0ed7", "target_language": "fsharp"}
// ghsa-patch.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/ghsa-patch.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

open System
open System.Collections.Generic
open System.Diagnostics
open System.IO
open System.Text
open System.Text.Encodings.Web
open System.Text.Json
open System.Text.Json.Nodes
open System.Text.RegularExpressions

module GhsaPatch =
    let private jsonOptions =
        let options = JsonSerializerOptions(WriteIndented = true)
        options.Encoder <- JavaScriptEncoder.UnsafeRelaxedJsonEscaping
        options

    let private usage () =
        Console.Error.WriteLine(
            String.Join(
                "\n",
                [| "Usage:"
                   "  node scripts/ghsa-patch.mjs --ghsa <GHSA-id-or-url> [--repo owner/name]"
                   "    --summary <text> --severity <low|medium|high|critical>"
                   "    --description-file <path>"
                   "    --vulnerable-version-range <range>"
                   "    --patched-versions <range-or-null>"
                   "    [--package openclaw] [--ecosystem npm] [--cvss <vector>]" |]
            )
        )

    let private fail message : 'a =
        Console.Error.WriteLine(message)
        Environment.Exit(1)
        raise (InvalidOperationException(message))

    let private parseArgs (argv: string array) =
        let result = Dictionary<string, string>(StringComparer.Ordinal)
        let mutable i = 0

        while i < argv.Length do
            let arg = argv[i]

            if not (arg.StartsWith("--", StringComparison.Ordinal)) then
                fail $"Unexpected argument: {arg}"

            let key = arg.Substring(2)
            let value = if i + 1 < argv.Length then argv[i + 1] else null

            if String.IsNullOrEmpty(value) || value.StartsWith("--", StringComparison.Ordinal) then
                fail $"Missing value for --{key}"

            result[key] <- value
            i <- i + 2

        result

    let private runProcess executable (arguments: string list) =
        let startInfo = ProcessStartInfo()
        startInfo.FileName <- executable
        startInfo.UseShellExecute <- false
        startInfo.RedirectStandardOutput <- true
        startInfo.RedirectStandardError <- true
        startInfo.StandardOutputEncoding <- Encoding.UTF8
        startInfo.StandardErrorEncoding <- Encoding.UTF8

        for argument in arguments do
            startInfo.ArgumentList.Add(argument)

        use process = new Process()
        process.StartInfo <- startInfo

        if not (process.Start()) then
            fail $"Could not start {executable}"

        let stdoutTask = process.StandardOutput.ReadToEndAsync()
        let stderrTask = process.StandardError.ReadToEndAsync()
        process.WaitForExit()

        stdoutTask.GetAwaiter().GetResult(),
        stderrTask.GetAwaiter().GetResult(),
        process.ExitCode

    let private runGh arguments =
        let stdout, stderr, status = runProcess "gh" arguments

        if status <> 0 then
            let error = stderr.Trim()
            let output = stdout.Trim()

            if error <> "" then
                fail error
            elif output <> "" then
                fail output
            else
                fail $"gh {String.Join(" ", arguments)} failed"

        stdout

    let private deriveRepoFromOrigin () =
        let stdout, stderr, status =
            runProcess "git" [ "remote"; "get-url"; "origin" ]

        if status <> 0 then
            let error = stderr.Trim()
            if error <> "" then fail error else fail "git remote get-url origin failed"

        let remote = stdout.Trim()
        let matched = Regex.Match(remote, "github\\.com[/:]([^/]+)/([^/.]+)(?:\\.git)?$")

        if not matched.Success then
            fail $"Could not parse origin remote: {remote}"

        $"{matched.Groups[1].Value}/{matched.Groups[2].Value}"

    let private parseGhsaId value =
        let matched =
            Regex.Match(value, "GHSA-[a-z0-9]{4}-[a-z0-9]{4}-[a-z0-9]{4}", RegexOptions.IgnoreCase)

        if not matched.Success then
            fail $"Could not parse GHSA id from: {value}"

        matched.Value

    let private propertyString (element: JsonElement) name =
        let mutable property = Unchecked.defaultof<JsonElement>

        if element.ValueKind = JsonValueKind.Object
           && element.TryGetProperty(name, &property)
           && property.ValueKind = JsonValueKind.String then
            property.GetString()
        else
            null

    let private propertyElement (element: JsonElement) name =
        let mutable property = Unchecked.defaultof<JsonElement>

        if element.ValueKind = JsonValueKind.Object
           && element.TryGetProperty(name, &property) then
            Some property
        else
            None

    let private jsTruthy (element: JsonElement) =
        match element.ValueKind with
        | JsonValueKind.Null
        | JsonValueKind.Undefined
        | JsonValueKind.False -> false
        | JsonValueKind.String -> not (String.IsNullOrEmpty(element.GetString()))
        | JsonValueKind.Number -> element.GetDouble() <> 0.0
        | _ -> true

    let private main argv =
        let args = parseArgs argv

        let get name =
            match args.TryGetValue(name) with
            | true, value -> value
            | _ -> null

        if String.IsNullOrEmpty(get "ghsa")
           || String.IsNullOrEmpty(get "summary")
           || String.IsNullOrEmpty(get "severity")
           || String.IsNullOrEmpty(get "description-file") then
            usage ()
            Environment.Exit(1)

        let repo =
            let supplied = get "repo"
            if String.IsNullOrEmpty(supplied) then deriveRepoFromOrigin () else supplied

        let ghsaId = parseGhsaId (get "ghsa")
        let advisoryPath = $"/repos/{repo}/security-advisories/{ghsaId}"
        let descriptionPath = Path.GetFullPath(get "description-file")

        if not (File.Exists(descriptionPath)) then
            fail $"Description file does not exist: {descriptionPath}"

        let currentJson =
            runGh [ "api"; "-H"; "X-GitHub-Api-Version: 2022-11-28"; advisoryPath ]

        use currentDocument = JsonDocument.Parse(currentJson)
        let current = currentDocument.RootElement

        let cvssArgument = get "cvss"

        let restoredCvss =
            if not (String.IsNullOrEmpty(cvssArgument)) then
                Some cvssArgument
            else
                match propertyElement current "cvss" with
                | Some cvss ->
                    match propertyElement cvss "vector_string" with
                    | Some vector when jsTruthy vector ->
                        Some(
                            if vector.ValueKind = JsonValueKind.String then
                                vector.GetString()
                            else
                                vector.ToString()
                        )
                    | _ -> None
                | None -> None

        let ecosystem =
            let value = get "ecosystem"
            if String.IsNullOrEmpty(value) then "npm" else value

        let packageName =
            let value = get "package"
            if String.IsNullOrEmpty(value) then "openclaw" else value

        let vulnerableRange = get "vulnerable-version-range"
        let patchedVersionsRaw = get "patched-versions"

        if String.IsNullOrEmpty(vulnerableRange) then
            fail "Missing --vulnerable-version-range"

        if isNull patchedVersionsRaw then
            fail "Missing --patched-versions"

        let patchedVersions =
            if patchedVersionsRaw = "null" then null else patchedVersionsRaw

        let description = File.ReadAllText(descriptionPath, Encoding.UTF8)

        let payload =
            {| summary = get "summary"
               severity = get "severity"
               description = description
               vulnerabilities =
                   [| {| package = {| ecosystem = ecosystem; name = packageName |}
                         vulnerable_version_range = vulnerableRange
                         patched_versions = patchedVersions
                         vulnerable_functions = [||] |} |] |}

        let patchFile =
            Path.Combine(
                Path.GetTempPath(),
                $"ghsa-patch-{Guid.NewGuid():D}.json"
            )

        let payloadJson = JsonSerializer.Serialize(payload, jsonOptions)
        File.WriteAllText(patchFile, payloadJson + "\n", UTF8Encoding(false))

        runGh
            [ "api"
              "-H"
              "X-GitHub-Api-Version: 2022-11-28"
              "-X"
              "PATCH"
              advisoryPath
              "--input"
              patchFile ]
        |> ignore

        match restoredCvss with
        | Some vector ->
            runGh
                [ "api"
                  "-H"
                  "X-GitHub-Api-Version: 2022-11-28"
                  "-X"
                  "PATCH"
                  advisoryPath
                  "-f"
                  $"cvss_vector_string={vector}" ]
            |> ignore
        | None -> ()

        let refreshedJson =
            runGh [ "api"; "-H"; "X-GitHub-Api-Version: 2022-11-28"; advisoryPath ]

        use refreshedDocument = JsonDocument.Parse(refreshedJson)
        let refreshed = refreshedDocument.RootElement
        let output = JsonObject()

        for name in
            [| "html_url"
               "state"
               "severity"
               "summary"
               "vulnerabilities"
               "cvss"
               "updated_at" |] do
            match propertyElement refreshed name with
            | Some value -> output[name] <- JsonNode.Parse(value.GetRawText())
            | None -> ()

        Console.WriteLine(output.ToJsonString(jsonOptions))
        0

    [<EntryPoint>]
    let entryPoint argv = main argv
