// abstraction-provenance: {"artifact_sha256": "0b286bf720984876b6103b02f4a2c8b8931b418ac5d562838d4690ce00fde6d7", "source_sha256": "969958657b3b071c8b5067af0ac0287ac68f3fbc6c5832a0339555e3a87d3357", "target_language": "fsharp"}
// glossary.go — portiert nach fsharp
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/glossary.go
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Text
open System.Text.Json

type GlossaryEntry =
    {
        Source: string
        Target: string
    }

let private parseEntry (element: JsonElement) =
    let mutable source = ""
    let mutable target = ""

    match element.ValueKind with
    | JsonValueKind.Null ->
        { Source = source; Target = target }
    | JsonValueKind.Object ->
        for property in element.EnumerateObject() do
            if String.Equals(property.Name, "source", StringComparison.OrdinalIgnoreCase) then
                match property.Value.ValueKind with
                | JsonValueKind.String -> source <- property.Value.GetString()
                | JsonValueKind.Null -> ()
                | _ -> raise (JsonException("source must be a string"))
            elif String.Equals(property.Name, "target", StringComparison.OrdinalIgnoreCase) then
                match property.Value.ValueKind with
                | JsonValueKind.String -> target <- property.Value.GetString()
                | JsonValueKind.Null -> ()
                | _ -> raise (JsonException("target must be a string"))

        { Source = source; Target = target }
    | _ ->
        raise (JsonException("glossary entry must be an object"))

let LoadGlossary (path: string) : Result<GlossaryEntry list option, exn> =
    let fileResult =
        try
            Ok (File.ReadAllBytes(path))
        with
        | :? FileNotFoundException -> Ok [||]
        | :? DirectoryNotFoundException -> Ok [||]
        | ex -> Error ex

    match fileResult with
    | Error ex -> Error ex
    | Ok data when data.Length = 0 && not (File.Exists(path)) -> Ok None
    | Ok data ->
        try
            use document = JsonDocument.Parse(Encoding.UTF8.GetString(data))
            let root = document.RootElement

            match root.ValueKind with
            | JsonValueKind.Null -> Ok None
            | JsonValueKind.Array ->
                let entries = ResizeArray<GlossaryEntry>()
                let enumerator = root.EnumerateArray()
                while enumerator.MoveNext() do
                    entries.Add(parseEntry enumerator.Current)
                Ok (Some (List.ofSeq entries))
            | _ ->
                raise (JsonException("glossary must be an array"))
        with ex ->
            Error (Exception("glossary parse failed: " + ex.Message, ex))
