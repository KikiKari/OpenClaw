// abstraction-provenance: {"artifact_sha256": "387e2e7208a5c062741bd00d276de989174b21ca58cfc594867c383c560ff772", "source_sha256": "3e3cdceba2daa893e260551c8c5f09937f94be1153307185c7fc7c24c0896750", "target_language": "fsharp"}
// quick_validate.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:skills/skill-creator/scripts/quick_validate.py
// auch in: OpenClaw@gateway2:skills/skill-creator/scripts/quick_validate.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Text.RegularExpressions

let MAX_SKILL_NAME_LENGTH = 64

let private extractFrontmatter (content: string) =
    let lines = content.Split('\n', StringSplitOptions.None)
    if lines.Length = 0 || lines.[0].Trim() <> "---" then None
    else
        let mutable i = 1
        while i < lines.Length do
            if lines.[i].Trim() = "---" then
                return Some (String.concat "\n" lines.[1..i-1])
            i <- i + 1
        None

let private parseSimpleFrontmatter (frontmatterText: string) =
    let mutable parsed = Map.empty<string, string>
    let mutable currentKey = None
    let lines = frontmatterText.Split('\n', StringSplitOptions.None)
    for rawLine in lines do
        let stripped = rawLine.Trim()
        if not (String.IsNullOrEmpty stripped) && not (stripped.StartsWith "#") then
            let isIndented = rawLine.Length > 0 && System.Char.IsWhiteSpace rawLine.[0]
            if isIndented then
                match currentKey with
                | Some key ->
                    let currentValue = match Map.tryFind key parsed with Some v -> v | None -> ""
                    parsed <- parsed.Add(key, if currentValue = "" then stripped else currentValue + "\n" + stripped)
                | None -> return None
            else
                if not (stripped.Contains ":") then return None
                let parts = stripped.Split([| ':' |], 2)
                let key = parts.[0].Trim()
                let value = parts.[1].Trim()
                if String.IsNullOrEmpty key then return None
                let value =
                    if (value.StartsWith "\"" && value.EndsWith "\"") || (value.StartsWith "'" && value.EndsWith "'") then
                        value.Substring(1, value.Length - 2)
                    else
                        value
                parsed <- parsed.Add(key, value)
                currentKey <- Some key
    Some parsed

let private validateSkill (skillPath: string) =
    let skillDir = Path.Combine(skillPath)
    let skillMd = Path.Combine(skillDir, "SKILL.md")
    if not (File.Exists skillMd) then
        false, "SKILL.md not found"
    else
        try
            let content = File.ReadAllText(skillMd, System.Text.Encoding.UTF8)
            let frontmatterText = extractFrontmatter content
            match frontmatterText with
            | None -> false, "Invalid frontmatter format"
            | Some fmText ->
                let allowedProperties = set ["name"; "description"; "license"; "allowed-tools"; "metadata"]
                let frontmatter =
                    try
                        let yaml = require "js-yaml"
                        let parsed = yaml.safeLoad fmText
                        if parsed :? System.Collections.Generic.IDictionary<string, obj> then
                            let dict = parsed :?> System.Collections.Generic.IDictionary<string, obj>
                            dict |> Seq.map (fun kvp -> kvp.Key, kvp.Value.ToString()) |> Map.ofSeq
                        else
                            Map.empty
                    with
                    | :? System.IO.FileNotFoundException -> parseSimpleFrontmatter fmText |> Option.defaultValue Map.empty
                    | _ -> Map.empty

                let unexpectedKeys = Set.ofList (Map.keys frontmatter |> Seq.toList) - allowedProperties
                if not (Set.isEmpty unexpectedKeys) then
                    let allowed = String.concat ", " (Set.toArray allowedProperties |> Array.sort)
                    let unexpected = String.concat ", " (Set.toArray unexpectedKeys |> Array.sort)
                    false, sprintf "Unexpected key(s) in SKILL.md frontmatter: %s. Allowed properties are: %s" unexpected allowed
                else
                    if not (Map.containsKey "name" frontmatter) then
                        false, "Missing 'name' in frontmatter"
                    elif not (Map.containsKey "description" frontmatter) then
                        false, "Missing 'description' in frontmatter"
                    else
                        let name = Map.tryFind "name" frontmatter |> Option.defaultValue ""
                        if not (name :? string) then
                            false, sprintf "Name must be a string, got %s" (name.GetType().Name)
                        else
                            let nameStr = (name :?> string).Trim()
                            if not (Regex.IsMatch(nameStr, @"^[a-z0-9-]+$")) then
                                false, sprintf "Name '%s' should be hyphen-case (lowercase letters, digits, and hyphens only)" nameStr
                            elif nameStr.StartsWith "-" || nameStr.EndsWith "-" || nameStr.Contains "--" then
                                false, sprintf "Name '%s' cannot start/end with hyphen or contain consecutive hyphens" nameStr
                            elif nameStr.Length > MAX_SKILL_NAME_LENGTH then
                                false, sprintf "Name is too long (%d characters). Maximum is %d characters." nameStr.Length MAX_SKILL_NAME_LENGTH
                            else
                                let description = Map.tryFind "description" frontmatter |> Option.defaultValue ""
                                if not (description :? string) then
                                    false, sprintf "Description must be a string, got %s" (description.GetType().Name)
                                else
                                    let descStr = (description :?> string).Trim()
                                    if descStr.Contains "<" || descStr.Contains ">" then
                                        false, "Description cannot contain angle brackets (< or >)"
                                    elif descStr.Length > 1024 then
                                        false, sprintf "Description is too long (%d characters). Maximum is 1024 characters." descStr.Length
                                    else
                                        true, "Skill is valid!"
        with
        | :? IOException as e -> false, sprintf "Could not read SKILL.md: %s" e.Message
        | _ -> false, "Could not read SKILL.md"

[<EntryPoint>]
let main argv =
    if argv.Length <> 1 then
        printfn "Usage: python quick_validate.py <skill_directory>"
        1
    else
        let valid, message = validateSkill argv.[0]
        printfn "%s" message
        if valid then 0 else 1
