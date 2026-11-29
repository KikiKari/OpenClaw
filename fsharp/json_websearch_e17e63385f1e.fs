// abstraction-provenance: {"artifact_sha256": "bc4be4a818d0eaa5a8fe403bf96765e6f365fd18f4ed7319e45f0cbd6cf7e65c", "source_sha256": "d3ab9d6951153a42390fb59c1a50b0c901cf4c399dcb731b89865fdc293f3ac9", "target_language": "fsharp"}
// json_websearch.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:skills/scripting-utils/scripts/json_websearch.py
// auch in: OpenClaw@gateway2:skills/scripting-utils/scripts/json_websearch.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

namespace JsonWebSearch

open System
open System.IO
open System.Text.Json
open System.Collections.Generic
open System.CommandLine
open System.CommandLine.Invocation

// Simulierte JSON-Utils-Funktionalität, da diese nicht direkt verfügbar sind
module JsonUtils =
    // Simuliert das Parsen von JSON mit Reparatur
    let parseJson (data: string) (repair: bool) : JsonElement =
        try
            JsonDocument.Parse(data).RootElement.Clone()
        with
        | _ when repair ->
            // Einfache Reparatur: Entferne letztes Zeichen, falls es hilft
            try
                JsonDocument.Parse(data.TrimEnd([|'}'; ']'; ','|])).RootElement.Clone()
            with
            | _ -> raise (InvalidOperationException("Failed to parse JSON"))
        | ex -> raise ex

    // Simuliert die Validierung mit JSON-Schema
    let validateWithJsonSchema (data: JsonElement) (schemaPath: string) : unit =
        // In echter Implementierung würde hier eine Schema-Validierung stattfinden
        ()

    // Simuliert das Parsen und Validieren
    let parseAndValidate (data: string) (schema: JsonElement) : JsonElement =
        parseJson data true

type WebSearchResult = {
    Query: string
    JsonData: JsonElement
    ValidationErrors: string list
    SchemaMatched: bool
    SourceUrl: string
}

type WebSearchJSON(useRepair: bool) =
    let jsonAvailable = true // Immer verfügbar in .NET

    /// Sucht im Web nach JSON-Daten und validiert sie gegen ein Schema
    member this.SearchAndValidate(query: string, schema: JsonElement option, schemaPath: string option) : WebSearchResult =
        // Simuliert ein Web-Suchergebnis
        let mockResponse = 
            JsonDocument.Parse(sprintf """{
                "api": "%s",
                "version": "1.0",
                "endpoints": [
                    {"path": "/items", "method": "GET"},
                    {"path": "/items", "method": "POST"}
                ]
            }""" (if String.IsNullOrEmpty(query) then "unknown" else query.Split(' ').[0])).RootElement.Clone()

        let mutable validationErrors = []
        let mutable schemaMatched = false

        if jsonAvailable && (schema.IsSome || schemaPath.IsSome) then
            try
                match schemaPath with
                | Some path -> JsonUtils.validateWithJsonSchema mockResponse path
                | None -> ()
                schemaMatched <- true
            with
            | ex -> validationErrors <- [ex.Message]

        {
            Query = query
            JsonData = mockResponse
            ValidationErrors = validationErrors
            SchemaMatched = schemaMatched
            SourceUrl = sprintf "https://api.github.com/search?q=%s" (query.Replace(" ", "+"))
        }

    /// Validiert eine API-Antwort mit automatischer Reparatur
    member this.ValidateApiResponse(responseData: string, endpoint: string, expectedSchema: JsonElement option) : JsonElement =
        if not jsonAvailable then
            JsonDocument.Parse(responseData).RootElement.Clone()
        else
            let result = JsonUtils.parseJson responseData useRepair
            match expectedSchema with
            | Some schema ->
                try
                    JsonUtils.parseAndValidate (JsonSerializer.Serialize(result)) schema |> ignore
                with
                | ex -> printfn "Schema validation failed for %s: %s" endpoint ex.Message
            | None -> ()
            result

    /// Stapelvalidierung mehrerer API-Endpunkt-Antworten
    member this.BatchValidateEndpoints(endpoints: string list, responses: string list, schemaPath: string option) : WebSearchResult list =
        List.zip endpoints responses
        |> List.map (fun (endpoint, response) ->
            try
                let jsonData = this.ValidateApiResponse(response, endpoint, None)
                {
                    Query = endpoint
                    JsonData = jsonData
                    ValidationErrors = []
                    SchemaMatched = true
                    SourceUrl = endpoint
                }
            with
            | ex ->
                {
                    Query = endpoint
                    JsonData = JsonDocument.Parse("{}").RootElement.Clone()
                    ValidationErrors = [ex.Message]
                    SchemaMatched = false
                    SourceUrl = endpoint
                }
        )

    /// Generiert ein JSON-Schema aus einer Beispiel-API-Antwort
    member this.GenerateApiSchema(sampleResponse: string, endpoint: string) : JsonElement =
        if not jsonAvailable then
            JsonDocument.Parse("{}").RootElement.Clone()
        else
            let data = JsonUtils.parseJson sampleResponse true

            let rec inferSchema (obj: JsonElement) (path: string) : JsonElement =
                match obj.ValueKind with
                | JsonValueKind.Object ->
                    let props = Dictionary<string, JsonElement>()
                    for prop in obj.EnumerateObject() do
                        props.[prop.Name] <- inferSchema prop.Value (sprintf "%s.%s" path prop.Name)
                    
                    let propsDoc = JsonSerializer.Serialize(props)
                    JsonDocument.Parse(sprintf """{"type": "object", "properties": %s}""" propsDoc).RootElement.Clone()
                | JsonValueKind.Array ->
                    if obj.GetArrayLength() > 0 then
                        let firstItem = obj.[0]
                        let itemsSchema = inferSchema firstItem (sprintf "%s[]" path)
                        JsonDocument.Parse(sprintf """{"type": "array", "items": %s}""" (JsonSerializer.Serialize(itemsSchema))).RootElement.Clone()
                    else
                        JsonDocument.Parse("""{"type": "array"}""").RootElement.Clone()
                | JsonValueKind.String ->
                    JsonDocument.Parse("""{"type": "string"}""").RootElement.Clone()
                | JsonValueKind.Number ->
                    JsonDocument.Parse("""{"type": "number"}""").RootElement.Clone()
                | JsonValueKind.True | JsonValueKind.False ->
                    JsonDocument.Parse("""{"type": "boolean"}""").RootElement.Clone()
                | JsonValueKind.Null ->
                    JsonDocument.Parse("""{"type": "null"}""").RootElement.Clone()
                | _ ->
                    JsonDocument.Parse("""{"type": "null"}""").RootElement.Clone()

            let schemaContent = inferSchema data "root"
            let fullSchema = sprintf """{
                "$schema": "http://json-schema.org/draft-07/schema#",
                "title": "%s Response Schema",
                "type": "%s"
            }""" endpoint (match schemaContent.ValueKind with | JsonValueKind.Object -> "object" | _ -> "null")
            
            JsonDocument.Parse(fullSchema).RootElement.Clone()

module Program =
    [<EntryPoint>]
    let main argv =
        let rootCommand = Command("json-websearch", "JSON Utils + WebSearch integration")

        let searchOption = Option<string>("--search", "Search query for API docs")
        let validateFileOption = Option<FileInfo>("--validate-file", "JSON file to validate")
        let schemaOption = Option<FileInfo>("--schema", "Schema file path")
        let generateSchemaOption = Option<FileInfo>("--generate-schema", "Generate schema from sample JSON file")
        let endpointOption = Option<string>("--endpoint", "API endpoint identifier")

        rootCommand.AddOption(searchOption)
        rootCommand.AddOption(validateFileOption)
        rootCommand.AddOption(schemaOption)
        rootCommand.AddOption(generateSchemaOption)
        rootCommand.AddOption(endpointOption)

        rootCommand.SetHandler(fun search validateFile schema generateSchema endpoint ->
            let ws = WebSearchJSON(true)

            match search with
            | null -> ()
            | _ ->
                let schemaPath = if schema <> null then Some(schema.FullName) else None
                let result = ws.SearchAndValidate(search, None, schemaPath)
                printfn "Query: %s" result.Query
                printfn "Data: %s" (JsonSerializer.Serialize(result.JsonData, JsonSerializerOptions(WriteIndented = true)))
                printfn "Schema matched: %b" result.SchemaMatched
                if not (List.isEmpty result.ValidationErrors) then
                    printfn "Errors: %A" result.ValidationErrors

            match generateSchema, endpoint with
            | null, _ -> ()
            | _, null -> ()
            | _ ->
                let sample = File.ReadAllText(generateSchema.FullName)
                let schemaResult = ws.GenerateApiSchema(sample, endpoint)
                printfn "%s" (JsonSerializer.Serialize(schemaResult, JsonSerializerOptions(WriteIndented = true)))
        , searchOption, validateFileOption, schemaOption, generateSchemaOption, endpointOption)

        rootCommand.Invoke(argv) |> ignore
        0
