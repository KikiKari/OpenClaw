// abstraction-provenance: {"artifact_sha256": "c01d3564b1e20f6c81413ad6c24fc3942ccf63b0c3dba28f6f487cc7df63739b", "source_sha256": "f68a161573356fe83ce98ebe454cffaef6896f81d310cd932a9847500e671f9b", "target_language": "fsharp"}
// json_processor.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:skills/json-utils/scripts/json_processor.py
// auch in: OpenClaw@gateway2:skills/json-utils/scripts/json_processor.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

module JsonProcessor

open System
open System.IO
open System.Text.RegularExpressions
open System.Text.Json
open System.Text.Json.Serialization

exception JSONProcessingError of string
exception JSONValidationError of string
exception JSONRepairError of string

let HAS_JSON_REPAIR = false // Fallback wird verwendet, da json_repair nicht verfügbar ist

let repairJsonString (rawJson: string) : string =
    let cleaned = rawJson.Trim()
    
    // Entferne JavaScript-Kommentare
    let cleaned = Regex.Replace(cleaned, @"//.*?\n", "\n")
    let cleaned = Regex.Replace(cleaned, @"/\*.*?\*/", "", RegexOptions.Singleline)
    
    // Entferne trailing commas vor ] oder }
    let cleaned = Regex.Replace(cleaned, @",(\s*[}\]])", "$1")
    
    cleaned

let parseJson (rawInput: string) (repair: bool) : obj =
    let input = rawInput.Trim()
    
    // Versuche direktes Parsing
    try
        let doc = JsonDocument.Parse input
        doc.RootElement.Clone() :> obj
    with _ ->
        // Extrahiere JSON aus Markdown-Codeblöcken
        let patterns = 
            [   @"```json\s*(.*?)\s*```"
                @"```\s*(\{.*?\})\s*```"
                @"```\s*(\[.*?\])\s*```" ]
        
        let rec tryParseFromPattern (content: string) (patterns: string list) : obj option =
            match patterns with
            | [] -> None
            | pattern :: rest ->
                let matches = Regex.Matches(content, pattern, RegexOptions.Singleline)
                if matches.Count > 0 then
                    let mutable result = None
                    for m in matches do
                        let group = m.Groups.[1].Value
                        try
                            let parsed = JsonDocument.Parse group
                            result <- Some (parsed.RootElement.Clone() :> obj)
                            break
                        with _ -> ()
                    match result with
                    | Some r -> Some r
                    | None -> tryParseFromPattern content rest
                else
                    tryParseFromPattern content rest
        
        match tryParseFromPattern input patterns with
        | Some obj -> obj
        | None ->
            if repair then
                try
                    let repaired = repairJsonString input
                    let doc = JsonDocument.Parse repaired
                    doc.RootElement.Clone() :> obj
                with ex ->
                    raise (JSONProcessingError(sprintf "Could not parse JSON even after repair: %s" ex.Message))
            else
                raise (JSONProcessingError "Could not parse JSON")

let parseAndValidate<'T when 'T: (new: unit -> 'T) and 'T: null> 
    (rawInput: string) 
    (repair: bool) 
    (strict: bool) : 'T =
    try
        let data = parseJson rawInput repair
        // In F# nutzen wir System.Text.Json direkt, da Pydantic fehlt
        // Wir nehmen an, dass die Deserialisierung ausreicht
        let options = JsonSerializerOptions()
        options.PropertyNameCaseInsensitive <- true
        use stream = new MemoryStream()
        use writer = new Utf8JsonWriter(stream)
        // Daten müssen in JSON zurückgeschrieben werden, um sie zu deserialisieren
        let jsonElement = data :?> JsonElement
        jsonElement.WriteTo writer
        writer.Flush()
        stream.Position <- 0L
        JsonSerializer.Deserialize<'T>(stream, options)
    with ex ->
        raise (JSONValidationError(sprintf "JSON parsing or validation failed: %s" ex.Message))

type ToolCall = {
    [<JsonPropertyName("tool")>]
    Tool: string
    [<JsonPropertyName("arguments")>]
    Arguments: Map<string, obj>
    [<JsonPropertyName("reasoning")>]
    Reasoning: string option
}

let validateToolCall (rawJson: string) (toolName: string option) : Map<string, obj> =
    let toolCall = parseAndValidate<ToolCall> rawJson true false
    
    match toolName with
    | Some expected when toolCall.Tool <> expected ->
        raise (JSONValidationError(sprintf "Expected tool '%s', got '%s'" expected toolCall.Tool))
    | _ -> ()
    
    Map [
        "tool", toolCall.Tool :> obj
        "arguments", (toolCall.Arguments :> obj)
        "reasoning", (toolCall.Reasoning :> obj)
    ]

let safeJsonLoads (rawInput: string) (defaultVal: 'T) (repair: bool) : 'T =
    try
        let parsed = parseJson rawInput repair
        let options = JsonSerializerOptions()
        options.PropertyNameCaseInsensitive <- true
        use stream = new MemoryStream()
        use writer = new Utf8JsonWriter(stream)
        let jsonElement = parsed :?> JsonElement
        jsonElement.WriteTo writer
        writer.Flush()
        stream.Position <- 0L
        JsonSerializer.Deserialize<'T>(stream, options)
    with _ ->
        defaultVal

let extractJsonFromText (text: string) : obj list =
    let patterns = 
        [   @"\{[^{}]*(?:\{[^{}]*\}[^{}]*)*\}"  // Objekte
            @"\[[^\[\]]*(?:\[[^\[\]*\][^\[\]]*)*\]" ] // Arrays
    
    let results = ResizeArray<obj>()
    
    for pattern in patterns do
        let matches = Regex.Matches(text, pattern, RegexOptions.Singleline)
        for m in matches do
            try
                let parsed = parseJson m.Value true
                results.Add parsed
            with _ -> ()
    
    List.ofSeq results

// CLI-Interface
[<EntryPoint>]
let main argv =
    try
        let mutable input = ""
        let mutable isFile = false
        let mutable repair = true
        let mutable pretty = false
        
        let rec parseArgs args =
            match args with
            | [] -> ()
            | "-f" :: rest 
            | "--file" :: rest ->
                isFile <- true
                parseArgs rest
            | "-r" :: rest 
            | "--repair" :: rest ->
                repair <- true
                parseArgs rest
            | "--no-repair" :: rest ->
                repair <- false
                parseArgs rest
            | "-p" :: rest 
            | "--pretty" :: rest ->
                pretty <- true
                parseArgs rest
            | h :: _ when h.StartsWith("-") ->
                eprintfn "Unknown option: %s" h
                exit 1
            | i :: _ ->
                input <- i
        
        parseArgs (List.ofArray argv)
        
        if String.IsNullOrEmpty input then
            eprintfn "Error: input is required"
            exit 1
        
        let content =
            if isFile then
                File.ReadAllText input
            else
                input
        
        let result = parseJson content repair
        
        let options = JsonSerializerOptions()
        if pretty then
            options.WriteIndented <- true
        options.Encoder <- System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping
        
        let jsonStr =
            match result with
            | :? JsonElement as elem ->
                let mutable buffer = ReadOnlySpan<byte>()
                use stream = new MemoryStream()
                use writer = new Utf8JsonWriter(stream, options)
                elem.WriteTo writer
                writer.Flush()
                let arr = stream.ToArray()
                Encoding.UTF8.GetString arr
            | _ -> "null"
        
        printfn "%s" jsonStr
        0
    with
    | JSONProcessingError msg ->
        eprintfn "Error: %s" msg
        1
    | ex ->
        eprintfn "Unexpected error: %s" ex.Message
        1
