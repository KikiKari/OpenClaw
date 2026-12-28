// abstraction-provenance: {"artifact_sha256": "da3743b2a35f32a4edae09b21d658ba5cc4549ad520a090302a57f626da3db16", "source_sha256": "f6c7bd2581ab63fdb19f7caaff8e9c362e279303a47e4efe1873b2e652a7fbc8", "target_language": "fsharp"}
// generate-host-env-security-policy-swift.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/generate-host-env-security-policy-swift.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

module GenerateHostEnvSecurityPolicySwift

open System
open System.IO
open System.Reflection
open System.Text.Json

type HostEnvSecurityPolicy =
    { BlockedInheritedKeys: string list
      BlockedInheritedPrefixes: string list
      BlockedKeys: string list
      BlockedOverrideKeys: string list option
      BlockedOverridePrefixes: string list option
      BlockedPrefixes: string list }

let private tryGetProperty (name: string) (element: JsonElement) : JsonElement option =
    let mutable value = Unchecked.defaultof<JsonElement>
    if element.TryGetProperty(name, &value) then Some value else None

let private readStringArray (element: JsonElement) : string list =
    if element.ValueKind <> JsonValueKind.Array then
        failwith "Invalid host env security policy: expected an array of strings."

    element.EnumerateArray()
    |> Seq.map (fun item -> item.GetString())
    |> List.ofSeq

let loadHostEnvSecurityPolicy (root: JsonElement) : HostEnvSecurityPolicy =
    let requiredArray name =
        match tryGetProperty name root with
        | Some element -> readStringArray element
        | None -> failwithf "Invalid host env security policy: missing property '%s'." name

    let optionalArray name =
        match tryGetProperty name root with
        | Some element when element.ValueKind <> JsonValueKind.Null -> Some(readStringArray element)
        | _ -> None

    { BlockedInheritedKeys = requiredArray "blockedInheritedKeys"
      BlockedInheritedPrefixes = requiredArray "blockedInheritedPrefixes"
      BlockedKeys = requiredArray "blockedKeys"
      BlockedOverrideKeys = optionalArray "blockedOverrideKeys"
      BlockedOverridePrefixes = optionalArray "blockedOverridePrefixes"
      BlockedPrefixes = requiredArray "blockedPrefixes" }

let renderSwiftStringArray (items: string seq) : string =
    items
    |> Seq.map (fun item -> sprintf "        \"%s\"" item)
    |> String.concat ",\n"

[<EntryPoint>]
let main (argv: string[]) : int =
    let args = Set.ofArray argv
    let checkOnly = args.Contains "--check"
    let writeMode = args.Contains "--write" || not checkOnly

    if checkOnly && args.Contains "--write" then
        Console.Error.WriteLine "Use either --check or --write, not both."
        1
    else
        let here = Path.GetDirectoryName(Assembly.GetExecutingAssembly().Location)
        let repoRoot = Path.GetFullPath(Path.Combine(here, ".."))
        let policyPath = Path.Combine(repoRoot, "src", "infra", "host-env-security-policy.json")

        let outputPath =
            Path.Combine(repoRoot, "apps", "macos", "Sources", "OpenClaw", "HostEnvSecurityPolicy.generated.swift")

        let policy =
            use rawPolicy = JsonDocument.Parse(File.ReadAllText policyPath)
            loadHostEnvSecurityPolicy rawPolicy.RootElement

        let generated =
            let blockedInheritedKeys = renderSwiftStringArray policy.BlockedInheritedKeys
            let blockedInheritedPrefixes = renderSwiftStringArray policy.BlockedInheritedPrefixes
            let blockedKeys = renderSwiftStringArray policy.BlockedKeys
            let blockedOverrideKeys = renderSwiftStringArray (defaultArg policy.BlockedOverrideKeys [])
            let blockedOverridePrefixes = renderSwiftStringArray (defaultArg policy.BlockedOverridePrefixes [])
            let blockedPrefixes = renderSwiftStringArray policy.BlockedPrefixes

            String.concat
                "\n"
                [ "// Generated file. Do not edit directly."
                  "// Source: src/infra/host-env-security-policy.json"
                  "// Regenerate: node scripts/generate-host-env-security-policy-swift.mjs --write"
                  ""
                  "import Foundation"
                  ""
                  "enum HostEnvSecurityPolicy {"
                  "    static let blockedInheritedKeys: Set<String> = ["
                  blockedInheritedKeys
                  "    ]"
                  ""
                  "    static let blockedInheritedPrefixes: [String] = ["
                  blockedInheritedPrefixes
                  "    ]"
                  ""
                  "    static let blockedKeys: Set<String> = ["
                  blockedKeys
                  "    ]"
                  ""
                  "    static let blockedOverrideKeys: Set<String> = ["
                  blockedOverrideKeys
                  "    ]"
                  ""
                  "    static let blockedOverridePrefixes: [String] = ["
                  blockedOverridePrefixes
                  "    ]"
                  ""
                  "    static let blockedPrefixes: [String] = ["
                  blockedPrefixes
                  "    ]"
                  "}"
                  "" ]

        let current =
            if File.Exists outputPath then Some(File.ReadAllText outputPath) else None

        if checkOnly then
            if current = Some generated then
                Console.WriteLine(sprintf "OK %s" (Path.GetRelativePath(repoRoot, outputPath)))
                0
            else
                Console.Error.WriteLine(
                    String.concat
                        "\n"
                        [ sprintf "Out of date %s." (Path.GetRelativePath(repoRoot, outputPath))
                          "Run: node scripts/generate-host-env-security-policy-swift.mjs --write" ]
                )

                1
        elif writeMode then
            if current <> Some generated then File.WriteAllText(outputPath, generated)

            Console.WriteLine(sprintf "Wrote %s" (Path.GetRelativePath(repoRoot, outputPath)))
            0
        else
            0
