// abstraction-provenance: {"artifact_sha256": "8fb69261c50944098c7b1122051caf3bd33596962dcd2b8900cdb963706a56e7", "source_sha256": "ff0a573c1d18ce8554e3d7311f3c2ae463c9664ad4b824e0cb5888b499733213", "target_language": "fsharp"}
// ios-team-id.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/ios-team-id.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO
open System.Text
open System.Text.Json
open System.Text.RegularExpressions
open System.Xml.Linq

type Team =
    { Id: string
      IsFree: string
      Name: string }

let runCommand (command: string) (arguments: string list) (input: byte[] option) : int * string * string =
    try
        let startInfo = ProcessStartInfo()
        startInfo.FileName <- command
        startInfo.UseShellExecute <- false
        startInfo.RedirectStandardOutput <- true
        startInfo.RedirectStandardError <- true
        startInfo.RedirectStandardInput <- input.IsSome

        for argument in arguments do
            startInfo.ArgumentList.Add(argument)

        use process = new Process()
        process.StartInfo <- startInfo

        if not (process.Start()) then
            (127, "", "")
        else
            let stdoutTask = process.StandardOutput.ReadToEndAsync()
            let stderrTask = process.StandardError.ReadToEndAsync()

            match input with
            | Some bytes ->
                try
                    process.StandardInput.BaseStream.Write(bytes, 0, bytes.Length)
                    process.StandardInput.BaseStream.Flush()
                with _ ->
                    ()
                process.StandardInput.Close()
            | None ->
                ()

            process.WaitForExit()
            (process.ExitCode, stdoutTask.GetAwaiter().GetResult(), stderrTask.GetAwaiter().GetResult())
    with _ ->
        (127, "", "")

let envOrDefault name fallback =
    match Environment.GetEnvironmentVariable(name) with
    | null -> fallback
    | value -> value

let removeCarriageReturns (value: string) =
    value.Replace("\r", "")

let pythonString (value: JsonElement) =
    match value.ValueKind with
    | JsonValueKind.String -> value.GetString()
    | JsonValueKind.Null -> "None"
    | JsonValueKind.True -> "True"
    | JsonValueKind.False -> "False"
    | JsonValueKind.Undefined -> ""
    | _ -> value.GetRawText()

let pythonTruthy (value: JsonElement) =
    match value.ValueKind with
    | JsonValueKind.Null
    | JsonValueKind.False
    | JsonValueKind.Undefined -> false
    | JsonValueKind.String -> not (String.IsNullOrEmpty(value.GetString()))
    | JsonValueKind.Number ->
        try value.GetDecimal() <> 0M
        with _ -> true
    | JsonValueKind.Array -> value.GetArrayLength() <> 0
    | JsonValueKind.Object -> value.EnumerateObject().MoveNext()
    | _ -> true

let tryProperty (name: string) (value: JsonElement) =
    if value.ValueKind <> JsonValueKind.Object then
        None
    else
        value.EnumerateObject()
        |> Seq.tryPick (fun property ->
            if property.Name = name then Some property.Value else None)

let home = envOrDefault "HOME" ""
let preferencesPath =
    Path.Combine(home, "Library", "Preferences", "com.apple.dt.Xcode.plist")
let profilesDirectory =
    Path.Combine(home, "Library", "MobileDevice", "Provisioning Profiles")

let preferredTeam =
    envOrDefault
        "IOS_PREFERRED_TEAM_ID"
        (envOrDefault "OPENCLAW_IOS_DEFAULT_TEAM_ID" "Y5PE65HELJ")
    |> removeCarriageReturns

let preferredTeamName =
    envOrDefault "IOS_PREFERRED_TEAM_NAME" ""
    |> removeCarriageReturns

let allowKeychainFallback = envOrDefault "IOS_ALLOW_KEYCHAIN_TEAM_FALLBACK" "0"
let preferNonFreeTeam = envOrDefault "IOS_PREFER_NON_FREE_TEAM" "1"

let teams = ResizeArray<Team>()

let appendTeam (candidateId: string) (candidateIsFree: string) (candidateName: string) =
    let id = removeCarriageReturns candidateId
    let isFree = removeCarriageReturns candidateIsFree
    let name = removeCarriageReturns candidateName

    if id <> "" && not (teams |> Seq.exists (fun team -> team.Id = id)) then
        teams.Add({ Id = id; IsFree = isFree; Name = name })

let loadTeamsFromXcodePreferences () =
    if File.Exists(preferencesPath) then
        let exitCode, output, _ =
            runCommand "plutil"
                [ "-extract"; "IDEProvisioningTeams"; "json"; "-o"; "-"; preferencesPath ]
                None

        if exitCode = 0 then
            try
                use document = JsonDocument.Parse(output)
                let root = document.RootElement

                if root.ValueKind = JsonValueKind.Object then
                    for entry in root.EnumerateObject() do
                        let value = entry.Value

                        if value.ValueKind = JsonValueKind.Array then
                            for team in value.EnumerateArray() do
                                if team.ValueKind = JsonValueKind.Object then
                                    let id =
                                        tryProperty "teamID" team
                                        |> Option.map pythonString
                                        |> Option.defaultValue ""
                                        |> fun value -> value.Trim()

                                    if id <> "" then
                                        let isFree =
                                            match tryProperty "isFreeProvisioningTeam" team with
                                            | Some value when pythonTruthy value -> "1"
                                            | _ -> "0"

                                        let name =
                                            tryProperty "teamName" team
                                            |> Option.map pythonString
                                            |> Option.defaultValue ""
                                            |> fun value -> value.Replace("\t", " ").Trim()

                                        appendTeam id isFree name
            with _ ->
                ()

let loadTeamsFromLegacyDefaultsKey () =
    let _, output, _ =
        runCommand "defaults"
            [ "read"; "com.apple.dt.Xcode"; "IDEProvisioningTeamIdentifiers" ]
            None

    for matched in Regex.Matches(output, "[A-Z0-9]{10}") do
        appendTeam matched.Value "0" ""

let parseTeamIdentifiersFromPlist (plistText: string) =
    try
        let root = XDocument.Parse(plistText).Root

        match root with
        | null -> []
        | _ ->
            let result = ResizeArray<string>()

            for dictElement in root.Descendants(XName.Get("dict")) do
                let elements = dictElement.Elements() |> Seq.toArray

                for index in 0 .. elements.Length - 2 do
                    if elements[index].Name.LocalName = "key"
                       && elements[index].Value = "TeamIdentifier"
                       && elements[index + 1].Name.LocalName = "array" then
                        for item in elements[index + 1].Elements() do
                            if item.Name.LocalName = "string" then
                                result.Add(item.Value)

            result |> Seq.toList
    with _ ->
        []

let loadTeamsFromXcodeManagedProfiles () =
    if Directory.Exists(profilesDirectory) then
        let profiles =
            Directory.GetFiles(profilesDirectory, "*.mobileprovision")
            |> Array.sort

        for profile in profiles do
            let exitCode, securityOutput, _ =
                runCommand "security" [ "cms"; "-D"; "-i"; profile ] None

            if exitCode = 0 then
                let securityBytes = Encoding.UTF8.GetBytes(securityOutput)
                let convertExitCode, convertedOutput, _ =
                    runCommand "plutil"
                        [ "-convert"; "xml1"; "-o"; "-"; "-" ]
                        (Some securityBytes)

                let plistText =
                    if convertExitCode = 0 then convertedOutput
                    else securityOutput

                for team in parseTeamIdentifiersFromPlist plistText do
                    appendTeam team "0" ""

let loadTeamsFromKeychain () =
    let _, output, _ =
        runCommand "security" [ "find-identity"; "-p"; "codesigning"; "-v" ] None

    for matched in Regex.Matches(output, "\\([A-Z0-9]{10}\\)") do
        appendTeam (matched.Value.Trim([| '('; ')' |])) "0" ""

let hasXcodeAccount () =
    if not (File.Exists(preferencesPath)) then
        false
    else
        let _, accounts, _ =
            runCommand "defaults"
                [ "read"; "com.apple.dt.Xcode"; "DVTDeveloperAccountManagerAppleIDLists" ]
                None

        accounts <> ""
        && not (accounts.Contains("does not exist"))
        && accounts.Contains("identifier")

let writeErrorLines (lines: string list) =
    for line in lines do
        Console.Error.WriteLine(line)

[<EntryPoint>]
let main _ =
    let explicitTeam = Environment.GetEnvironmentVariable("IOS_DEVELOPMENT_TEAM")

    if not (String.IsNullOrEmpty(explicitTeam)) then
        Console.WriteLine(explicitTeam)
        0
    else
        loadTeamsFromXcodePreferences ()
        loadTeamsFromLegacyDefaultsKey ()

        if teams.Count = 0 then
            loadTeamsFromXcodeManagedProfiles ()

        if teams.Count = 0 && allowKeychainFallback = "1" then
            loadTeamsFromKeychain ()

        if teams.Count = 0 then
            if hasXcodeAccount () then
                writeErrorLines
                    [ "An Apple account is signed in to Xcode, but no Team ID could be resolved."
                      ""
                      "On Xcode 16+, team data is not written until you build a project."
                      "To fix this, do ONE of the following:"
                      ""
                      "  1. Open the iOS project in Xcode, select your Team in Signing &"
                      "     Capabilities, and build once. Then re-run this script."
                      ""
                      "  2. Set your Team ID directly:"
                      "       export IOS_DEVELOPMENT_TEAM=<your-10-char-team-id>"
                      "     Find your Team ID at: https://developer.apple.com/account#MembershipDetailsCard" ]
            elif allowKeychainFallback = "1" then
                writeErrorLines
                    [ "No Apple Team ID found. Open Xcode or install signing certificates first." ]
            else
                writeErrorLines
                    [ "No Apple Team ID found in Xcode accounts. Open Xcode → Settings → Accounts and sign in, then retry."
                      "(Set IOS_ALLOW_KEYCHAIN_TEAM_FALLBACK=1 to allow keychain-only team detection.)" ]

            1
        else
            match teams |> Seq.tryFind (fun team -> team.Id = preferredTeam) with
            | Some team ->
                Console.WriteLine(team.Id)
                0
            | None ->
                let namedTeam =
                    if preferredTeamName <> "" then
                        let preferredName = preferredTeamName.ToLowerInvariant()
                        teams
                        |> Seq.tryFind (fun team ->
                            team.Name.ToLowerInvariant() = preferredName)
                    else
                        None

                match namedTeam with
                | Some team ->
                    Console.WriteLine(team.Id)
                    0
                | None ->
                    let nonFreeTeam =
                        if preferNonFreeTeam = "1" then
                            teams |> Seq.tryFind (fun team -> team.IsFree = "0")
                        else
                            None

                    match nonFreeTeam with
                    | Some team ->
                        Console.WriteLine(team.Id)
                        0
                    | None ->
                        Console.WriteLine(teams[0].Id)
                        0
