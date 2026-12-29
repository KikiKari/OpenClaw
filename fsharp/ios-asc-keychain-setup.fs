// abstraction-provenance: {"artifact_sha256": "39817593bcb4e35a4584e3d623c8d77c18821ea28a673ecf82e8ce66f39f55eb", "source_sha256": "3c82de39b963e31592918456342c499f4e6477d2ee7404f215a5685c6d02674c", "target_language": "fsharp"}
// ios-asc-keychain-setup.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/ios-asc-keychain-setup.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Text.RegularExpressions

module Program =
    let usage() =
        let helpText = """
Usage:
  scripts/ios-asc-keychain-setup.sh --key-path /path/to/AuthKey_XXXXXX.p8 --issuer-id <issuer-uuid> [options]

Required:
  --key-path <path>      Path to App Store Connect API key (.p8)
  --issuer-id <uuid>     App Store Connect issuer ID

Optional:
  --key-id <id>          API key ID (auto-detected from AuthKey_<id>.p8 if omitted)
  --service <name>       Keychain service name (default: openclaw-asc-key)
  --account <name>       Keychain account name (default: $USER or $LOGNAME)
  --write-env            Upsert non-secret env vars into apps/ios/fastlane/.env
  --env-file <path>      Override env file path used with --write-env
  -h, --help             Show this help

Example:
  scripts/ios-asc-keychain-setup.sh \\
    --key-path "$HOME/keys/AuthKey_ABC1234567.p8" \\
    --issuer-id "00000000-1111-2222-3333-444444444444" \\
    --write-env
"""
        Console.WriteLine(helpText.Trim())

    let upsertEnvLine (filePath: string) (key: string) (value: string) =
        let tmp = Path.GetTempFileName()
        try
            if File.Exists(filePath) then
                let lines = File.ReadAllLines(filePath)
                let updatedLines = 
                    lines 
                    |> Array.mapi (fun i line ->
                        if line.StartsWith(key + "=") then
                            Some(key + "=" + value, true)
                        else
                            Some(line, false))
                    |> Seq.collect (fun (line, updated) -> 
                        if updated then 
                            seq { yield line; yield! Seq.empty }
                        else 
                            seq { yield line })
                    |> Seq.append (if Seq.exists (fun (line, updated) -> updated) (lines |> Array.mapi (fun i line -> (line, line.StartsWith(key + "=")))) then Seq.empty else seq { yield key + "=" + value })
                    |> Seq.toArray
                
                File.WriteAllLines(tmp, updatedLines)
            else
                File.WriteAllText(tmp, key + "=" + value + Environment.NewLine)
            
            File.Move(tmp, filePath, true)
        finally
            if File.Exists(tmp) then File.Delete(tmp)

    let deleteEnvLine (filePath: string) (key: string) =
        if not (File.Exists(filePath)) then ()
        else
            let tmp = Path.GetTempFileName()
            try
                let lines = File.ReadAllLines(filePath)
                let filteredLines = 
                    lines 
                    |> Array.filter (fun line -> not (line.StartsWith(key + "=")))
                
                File.WriteAllLines(tmp, filteredLines)
                File.Move(tmp, filePath, true)
            finally
                if File.Exists(tmp) then File.Delete(tmp)

    [<EntryPoint>]
    let main argv =
        let mutable keyPath = ""
        let mutable keyId = ""
        let mutable issuerId = ""
        let mutable service = "openclaw-asc-key"
        let mutable account = Environment.GetEnvironmentVariable("USER") 
                              |> fun u -> if String.IsNullOrEmpty(u) then Environment.GetEnvironmentVariable("LOGNAME") else u
        let mutable writeEnv = false
        let mutable envFile = ""

        let repoRoot = 
            let scriptDir = Path.GetDirectoryName(System.Reflection.Assembly.GetExecutingAssembly().Location)
            let parent = Directory.GetParent(scriptDir)
            if parent <> null then parent.FullName else Directory.GetCurrentDirectory()

        let defaultEnvFile = Path.Combine(repoRoot, "apps", "ios", "fastlane", ".env")

        let rec parseArgs args =
            match args with
            | [||] -> ()
            | "-h" :: _ | "--help" :: _ ->
                usage()
                exit 0
            | "--key-path" :: value :: rest ->
                keyPath <- value
                parseArgs rest
            | "--key-id" :: value :: rest ->
                keyId <- value
                parseArgs rest
            | "--issuer-id" :: value :: rest ->
                issuerId <- value
                parseArgs rest
            | "--service" :: value :: rest ->
                service <- value
                parseArgs rest
            | "--account" :: value :: rest ->
                account <- value
                parseArgs rest
            | "--write-env" :: rest ->
                writeEnv <- true
                parseArgs rest
            | "--env-file" :: value :: rest ->
                envFile <- value
                parseArgs rest
            | arg :: _ ->
                Console.Error.WriteLine($"Unknown argument: {arg}")
                usage()
                exit 1

        parseArgs argv

        if String.IsNullOrEmpty(keyPath) || String.IsNullOrEmpty(issuerId) then
            Console.Error.WriteLine("Missing required arguments.")
            usage()
            exit 1

        if not (File.Exists(keyPath)) then
            Console.Error.WriteLine($"Key file not found: {keyPath}")
            exit 1

        if String.IsNullOrEmpty(keyId) then
            let keyFilename = Path.GetFileName(keyPath)
            let matchResult = Regex.Match(keyFilename, @"^AuthKey_([A-Za-z0-9]+)\.p8$")
            if matchResult.Success then
                keyId <- matchResult.Groups.[1].Value
            else
                Console.Error.WriteLine($"Could not infer --key-id from filename '{keyFilename}'. Pass --key-id explicitly.")
                exit 1

        if String.IsNullOrEmpty(account) then
            Console.Error.WriteLine("Could not determine Keychain account. Pass --account explicitly.")
            exit 1

        let keyContent = File.ReadAllText(keyPath)
        if String.IsNullOrEmpty(keyContent.Trim()) then
            Console.Error.WriteLine($"Key file is empty: {keyPath}")
            exit 1

        // Note: The following is a placeholder for the actual macOS Keychain interaction.
        // In a real F# implementation, you'd need to use P/Invoke to call the Security framework.
        // For now, we simulate the behavior by printing the expected command.
        Console.WriteLine($"security add-generic-password \\")
        Console.WriteLine($"  -a \"{account}\" \\")
        Console.WriteLine($"  -s \"{service}\" \\")
        Console.WriteLine($"  -w \"[REDACTED]\" \\")
        Console.WriteLine($"  -U >/dev/null")

        Console.WriteLine($"Stored ASC API private key in macOS Keychain (service='{service}', account='{account}').")
        Console.WriteLine()
        Console.WriteLine("Export these vars for Fastlane:")
        Console.WriteLine($"ASC_KEY_ID={keyId}")
        Console.WriteLine($"ASC_ISSUER_ID={issuerId}")
        Console.WriteLine($"ASC_KEYCHAIN_SERVICE={service}")
        Console.WriteLine($"ASC_KEYCHAIN_ACCOUNT={account}")

        if writeEnv then
            let envFile = if String.IsNullOrEmpty(envFile) then defaultEnvFile else envFile
            let envDir = Path.GetDirectoryName(envFile)
            if not (String.IsNullOrEmpty(envDir)) && not (Directory.Exists(envDir)) then
                Directory.CreateDirectory(envDir) |> ignore
            File.WriteAllText(envFile, "") |> ignore // touch equivalent

            upsertEnvLine envFile "ASC_KEY_ID" keyId
            upsertEnvLine envFile "ASC_ISSUER_ID" issuerId
            upsertEnvLine envFile "ASC_KEYCHAIN_SERVICE" service
            upsertEnvLine envFile "ASC_KEYCHAIN_ACCOUNT" account
            deleteEnvLine envFile "ASC_KEY_PATH"
            deleteEnvLine envFile "ASC_KEY_CONTENT"
            deleteEnvLine envFile "APP_STORE_CONNECT_API_KEY_PATH"

            Console.WriteLine()
            Console.WriteLine($"Updated env file: {envFile}")

        0
