// abstraction-provenance: {"artifact_sha256": "abfeb6158f51adbe8f435d2b0bfd5c9d7427e008a642b7548f24e3502a7dbf48", "source_sha256": "40b902ee3739509c4b2ef72ed57b4d983e5b509f6e446d20ab14d630d9773322", "target_language": "fsharp"}
// json_batch_processor.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:skills/json-utils/scripts/json_batch_processor.py
// auch in: OpenClaw@gateway2:skills/json-utils/scripts/json_batch_processor.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

module JsonBatchProcessor

open System
open System.IO
open System.Text.Json
open System.Threading.Tasks
open System.Collections.Generic
open System.Text.Encodings.Web
open System.Text.Unicode

// Assuming these types exist or need to be defined based on context
type JSONProcessingError = exn
type ValidationResult<'T> = Result<'T, string>

// Simplified version of BatchResult since F# doesn't have classes in the same way
type BatchResult = {
    Index: int
    Source: string
    Success: bool
    Data: obj option
    Error: string option
}

let toDict (result: BatchResult) =
    dict [
        "index", box result.Index
        "source", box result.Source
        "success", box result.Success
        "data", box result.Data
        "error", box result.Error
    ]

let readJsonl (filePath: string) : seq<obj> =
    seq {
        use reader = new StreamReader(filePath, Text.Encoding.UTF8)
        let mutable lineNum = 1
        while not reader.EndOfStream do
            let line = reader.ReadLine().Trim()
            if not(String.IsNullOrWhiteSpace(line)) then
                try
                    let parsed = JsonSerializer.Deserialize<obj>(line)
                    yield parsed
                with
                | :? JsonException as e ->
                    yield {
                        Index = lineNum
                        Source = sprintf "%s:%d" filePath lineNum
                        Success = false
                        Data = None
                        Error = Some($"JSON decode error: {e.Message}")
                    } :> obj
            lineNum <- lineNum + 1
    }

let processBatch (inputs: 'a list) (processor: 'a -> int -> Task<BatchResult>) (maxWorkers: int) : Task<List<BatchResult>> =
    async {
        let results = List<BatchResult>()
        let tasks = inputs |> List.mapi (fun idx input -> processor input idx)
        
        // Using Async.Parallel with throttling via SemaphoreSlim would be more idiomatic
        // But keeping it simple here by just awaiting all tasks
        let! taskResults = tasks |> List.map Async.AwaitTask |> Async.Parallel
        Array.iter (fun r -> results.Add(r)) taskResults
        
        results.Sort(fun a b -> compare a.Index b.Index)
        return results
    } |> Async.StartAsTask

let processFileBatch (filePaths: string list) (repair: bool) (validateModel: Type option) (maxWorkers: int) : Task<List<BatchResult>> =
    let processor (path: string) (idx: int) : Task<BatchResult> =
        async {
            try
                let content = File.ReadAllText(path, Text.Encoding.UTF8)
                // Placeholder for actual parsing logic that should handle repair/validation
                let data = JsonSerializer.Deserialize<obj>(content) // Simplified
                
                return {
                    Index = idx
                    Source = path
                    Success = true
                    Data = Some(data)
                    Error = None
                }
            with
            | :? JSONProcessingError as e ->
                return {
                    Index = idx
                    Source = path
                    Success = false
                    Data = None
                    Error = Some(e.Message)
                }
            | e ->
                return {
                    Index = idx
                    Source = path
                    Success = false
                    Data = None
                    Error = Some($"{e.GetType().Name}: {e.Message}")
                }
        } |> Async.StartAsTask
        
    processBatch filePaths processor maxWorkers

let processJsonlFile (filePath: string) (repair: bool) (validateModel: Type option) : List<BatchResult> =
    let results = List<BatchResult>()
    
    use reader = new StreamReader(filePath, Text.Encoding.UTF8)
    let mutable lineNum = 1
    while not reader.EndOfStream do
        let line = reader.ReadLine().Trim()
        if not(String.IsNullOrWhiteSpace(line)) then
            try
                // Placeholder for actual parsing logic that should handle repair/validation
                let data = JsonSerializer.Deserialize<obj>(line) // Simplified
                
                results.Add({
                    Index = lineNum
                    Source = sprintf "%s:%d" filePath lineNum
                    Success = true
                    Data = Some(data)
                    Error = None
                })
            with
            | :? JSONProcessingError as e ->
                results.Add({
                    Index = lineNum
                    Source = sprintf "%s:%d" filePath lineNum
                    Success = false
                    Data = None
                    Error = Some(e.Message)
                })
        lineNum <- lineNum + 1
    
    results

let writeJsonl (results: BatchResult list) (outputPath: string) (onlySuccessful: bool) =
    use writer = new StreamWriter(outputPath, false, Text.Encoding.UTF8)
    for result in results do
        if (not onlySuccessful || result.Success) then
            let options = JsonSerializerOptions()
            options.Encoder <- JavaScriptEncoder.Create(UnicodeRanges.All)
            let json = JsonSerializer.Serialize(toDict result, options)
            writer.WriteLine(json)

[<EntryPoint>]
let main argv =
    let parser = ArgumentParser.Create<unit>()
    let inputs = ref [""]
    let isJsonl = ref false
    let repair = ref true
    let workers = ref 4
    let output = ref ""
    let summary = ref false
    
    parser.AddArgument(new Argument<string[]>("inputs", "JSON files to process"))
           .RegisterTo(inputs)
           
    parser.AddOption(new Option<bool>("--jsonl", defaultValue = false, description = "Treat inputs as JSON-Lines files"))
           .RegisterTo(isJsonl)
           
    parser.AddOption(new Option<bool>("--repair", defaultValue = true, description = "Enable JSON repair"))
           .RegisterTo(repair)
           
    parser.AddOption(new Option<int>("--workers", defaultValue = 4, description = "Parallel workers"))
           .RegisterTo(workers)
           
    parser.AddOption(new Option<string>("--output", description = "Output JSON-Lines file"))
           .RegisterTo(output)
           
    parser.AddOption(new Option<bool>("--summary", defaultValue = false, description = "Show summary only"))
           .RegisterTo(summary)
    
    let! parseResult = parser.ParseAsync(argv)
    
    let allResults = List<BatchResult>()
    
    if !isJsonl then
        // JSON-Lines mode
        for inputPath in !inputs do
            let results = processJsonlFile inputPath !repair None
            allResults.AddRange(results)
    else
        // Standard JSON batch
        let filePaths = !inputs |> List.ofArray
        let task = processFileBatch filePaths !repair None !workers
        allResults.AddRange(task.Result)
    
    // Output
    let successful = allResults |> Seq.filter (fun r -> r.Success) |> Seq.length
    let failed = allResults.Count - successful
    
    if !summary then
        printfn $"Processed: {allResults.Count}"
        printfn $"Successful: {successful}"
        printfn $"Failed: {failed}"
    else
        for result in allResults do
            if result.Success then
                printfn $"{JsonSerializer.Serialize(result.Data.Value)}"
            else
                eprintfn $"ERROR [{result.Source}]: {result.Error.Value}"
    
    // Optional: JSONL output
    if not(String.IsNullOrEmpty(!output)) then
        writeJsonl (Seq.toList allResults) !output false
        eprintfn $"\nResults written to: {!output}"
    
    // Exit code
    if failed = 0 then 0 else 1
