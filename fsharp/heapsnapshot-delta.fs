// abstraction-provenance: {"artifact_sha256": "817254b9c9c6c31d6f661c39aa6fc83bb7e0893006757dedc8b4b8a1c50b4a27", "source_sha256": "d38a1b483644fdcb8d1b3d4826eb7c89f54ac769bf87debab3ab554e0544844f", "target_language": "fsharp"}
// heapsnapshot-delta.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/.agents/skills/openclaw-test-heap-leaks/scripts/heapsnapshot-delta.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Text
open System.Text.Json
open System.Text.RegularExpressions
open System.Globalization
open System.Collections.Generic

exception Failure

let fail (message: string) =
    Console.Error.WriteLine(message)
    raise Failure

let printUsage () =
    Console.Error.WriteLine(
        "Usage: node heapsnapshot-delta.mjs <before.heapsnapshot> <after.heapsnapshot> [--top N] [--min-kb N]"
    )
    Console.Error.WriteLine(
        "   or: node heapsnapshot-delta.mjs --lane-dir <dir> [--pid PID] [--top N] [--min-kb N]"
    )

let parseIntPrefix (text: string) =
    let matched = Regex.Match(text, @"^\s*([+-]?\d+)")
    if not matched.Success then
        None
    else
        match Int32.TryParse(matched.Groups[1].Value, NumberStyles.Integer, CultureInfo.InvariantCulture) with
        | true, value -> Some value
        | _ -> None

type Options =
    { Top: int
      MinKb: int
      LaneDir: string option
      Pid: int option
      Files: string list }

let parseArgs (argv: string array) =
    let mutable top = 30
    let mutable minKb = 64
    let mutable laneDir = None
    let mutable pid = None
    let files = ResizeArray<string>()
    let mutable index = 0

    while index < argv.Length do
        let arg = argv[index]
        match arg with
        | "--top" ->
            top <- if index + 1 < argv.Length then defaultArg (parseIntPrefix argv[index + 1]) Int32.MinValue else Int32.MinValue
            index <- index + 1
        | "--min-kb" ->
            minKb <- if index + 1 < argv.Length then defaultArg (parseIntPrefix argv[index + 1]) Int32.MinValue else Int32.MinValue
            index <- index + 1
        | "--lane-dir" ->
            laneDir <- if index + 1 < argv.Length then Some argv[index + 1] else None
            index <- index + 1
        | "--pid" ->
            pid <- Some (if index + 1 < argv.Length then defaultArg (parseIntPrefix argv[index + 1]) Int32.MinValue else Int32.MinValue)
            index <- index + 1
        | _ -> files.Add(arg)
        index <- index + 1

    if top = Int32.MinValue || top <= 0 then
        fail "--top must be a positive integer"
    if minKb = Int32.MinValue || minKb < 0 then
        fail "--min-kb must be a non-negative integer"
    match pid with
    | Some value when value <= 0 -> fail "--pid must be a positive integer"
    | _ -> ()

    { Top = top
      MinKb = minKb
      LaneDir = laneDir
      Pid = pid
      Files = List.ofSeq files }

type JsonStreamScanner(filePath: string) =
    let reader = new StreamReader(filePath, Encoding.UTF8, true, 1024 * 1024)
    let buffer = Array.zeroCreate<char> (1024 * 1024)
    let mutable position = 0
    let mutable length = 0
    let mutable doneReading = false

    let ensureAvailable () =
        if position >= length && not doneReading then
            length <- reader.Read(buffer, 0, buffer.Length)
            position <- 0
            if length = 0 then doneReading <- true

    member _.Peek() =
        ensureAvailable ()
        if position >= length then None else Some buffer[position]

    member _.Next() =
        ensureAvailable ()
        if position >= length then
            None
        else
            let value = buffer[position]
            position <- position + 1
            Some value

    member this.SkipWhitespace() =
        let mutable keepGoing = true
        while keepGoing do
            match this.Peek() with
            | Some c when Char.IsWhiteSpace(c) -> this.Next() |> ignore
            | _ -> keepGoing <- false

    member this.ExpectChar(expected: char) =
        match this.Next() with
        | Some actual when actual = expected -> ()
        | Some actual -> fail (sprintf "Expected %c but found %c" expected actual)
        | None -> fail (sprintf "Expected %c but found <eof>" expected)

    member this.Find(sequence: string) =
        let mutable matched = 0
        let mutable found = false
        while not found do
            match this.Next() with
            | None -> fail (sprintf "Could not find %s" sequence)
            | Some c ->
                if c = sequence[matched] then
                    matched <- matched + 1
                    if matched = sequence.Length then found <- true
                else
                    matched <- if c = sequence[0] then 1 else 0
                    if matched = sequence.Length then found <- true

    member this.ReadBalancedObject() =
        match this.Next() with
        | Some '{' -> ()
        | Some c -> fail (sprintf "Expected { but found %c" c)
        | None -> fail "Expected { but found <eof>"

        let text = StringBuilder()
        text.Append('{') |> ignore
        let mutable depth = 1
        let mutable inString = false
        let mutable escaped = false
        while depth > 0 do
            match this.Next() with
            | None -> fail "Unexpected EOF while reading JSON object"
            | Some c ->
                text.Append(c) |> ignore
                if inString then
                    if escaped then
                        escaped <- false
                    elif c = '\\' then
                        escaped <- true
                    elif c = '"' then
                        inString <- false
                elif c = '"' then
                    inString <- true
                elif c = '{' then
                    depth <- depth + 1
                elif c = '}' then
                    depth <- depth - 1
        text.ToString()

    member this.ParseNumberArray(onValue: float -> int -> unit) =
        this.SkipWhitespace()
        this.ExpectChar('[')
        this.SkipWhitespace()
        if this.Peek() = Some ']' then
            this.Next() |> ignore
        else
            let mutable token = StringBuilder()
            let mutable arrayIndex = 0
            let flush () =
                if token.Length = 0 then
                    fail "Unexpected empty number token"
                let matched = Regex.Match(token.ToString(), @"^\s*([+-]?\d+)")
                if not matched.Success then
                    fail (sprintf "Invalid numeric token: %s" (token.ToString()))
                let mutable value = 0.0
                if not (Double.TryParse(matched.Groups[1].Value, NumberStyles.Integer, CultureInfo.InvariantCulture, &value)) then
                    fail (sprintf "Invalid numeric token: %s" (token.ToString()))
                onValue value arrayIndex
                arrayIndex <- arrayIndex + 1
                token <- StringBuilder()

            let mutable finished = false
            while not finished do
                match this.Next() with
                | None -> fail "Unexpected EOF while reading number array"
                | Some ']' ->
                    flush ()
                    finished <- true
                | Some ',' -> flush ()
                | Some c when Char.IsWhiteSpace(c) -> ()
                | Some c -> token.Append(c) |> ignore

    member this.ReadJsonString() =
        this.ExpectChar('"')
        let value = StringBuilder()
        let mutable finished = false
        while not finished do
            match this.Next() with
            | None -> fail "Unexpected EOF while reading JSON string"
            | Some '"' -> finished <- true
            | Some '\\' ->
                match this.Next() with
                | None -> fail "Unexpected EOF while reading JSON string escape"
                | Some 'u' ->
                    let hex = StringBuilder()
                    for _ in 1 .. 4 do
                        match this.Next() with
                        | None -> fail "Unexpected EOF while reading JSON unicode escape"
                        | Some c -> hex.Append(c) |> ignore
                    let code = Convert.ToInt32(hex.ToString(), 16)
                    value.Append(char code) |> ignore
                | Some escaped ->
                    let decoded =
                        match escaped with
                        | 'b' -> '\b'
                        | 'f' -> '\f'
                        | 'n' -> '\n'
                        | 'r' -> '\r'
                        | 't' -> '\t'
                        | other -> other
                    value.Append(decoded) |> ignore
            | Some c -> value.Append(c) |> ignore
        value.ToString()

    member this.ParseStringArray(onValue: string -> int -> unit) =
        this.SkipWhitespace()
        this.ExpectChar('[')
        this.SkipWhitespace()
        if this.Peek() = Some ']' then
            this.Next() |> ignore
        else
            let mutable arrayIndex = 0
            let mutable finished = false
            while not finished do
                let value = this.ReadJsonString()
                onValue value arrayIndex
                arrayIndex <- arrayIndex + 1
                this.SkipWhitespace()
                match this.Next() with
                | Some ']' -> finished <- true
                | Some ',' -> this.SkipWhitespace()
                | Some c -> fail (sprintf "Expected , or ] but found %c" c)
                | None -> fail "Expected , or ] but found <eof>"

    interface IDisposable with
        member _.Dispose() = reader.Dispose()

type HeapFile =
    { FilePath: string
      Pid: int
      Stamp: string
      Sequence: int }

type Pair =
    { Before: string
      After: string
      Pid: int option
      SnapshotCount: int }

let parseHeapFilename (filePath: string) =
    let baseName = Path.GetFileName(filePath)
    let matched =
        Regex.Match(
            baseName,
            @"^Heap\.(?<stamp>\d{8}\.\d{6})\.(?<pid>\d+)\.0\.(?<seq>\d+)\.heapsnapshot$"
        )
    if not matched.Success then
        None
    else
        match Int32.TryParse(matched.Groups["pid"].Value), Int32.TryParse(matched.Groups["seq"].Value) with
        | (true, pid), (true, sequence) ->
            Some
                { FilePath = filePath
                  Pid = pid
                  Stamp = matched.Groups["stamp"].Value
                  Sequence = sequence }
        | _ -> None

let resolvePair (options: Options) =
    match options.LaneDir with
    | Some laneDir ->
        let entries =
            Directory.GetFiles(laneDir)
            |> Array.choose parseHeapFilename
            |> Array.filter (fun entry -> options.Pid.IsNone || options.Pid = Some entry.Pid)
            |> Array.sortWith (fun left right ->
                let pidOrder = compare left.Pid right.Pid
                if pidOrder <> 0 then pidOrder
                else
                    let stampOrder = String.CompareOrdinal(left.Stamp, right.Stamp)
                    if stampOrder <> 0 then stampOrder
                    else compare left.Sequence right.Sequence)

        if entries.Length = 0 then
            fail (sprintf "No matching heap snapshots found in %s" laneDir)

        let groups = entries |> Array.groupBy (fun entry -> entry.Pid)
        let candidates =
            groups
            |> Array.choose (fun (pid, group) ->
                if group.Length < 2 then None
                else
                    Some
                        (pid,
                         group[0],
                         group[group.Length - 1],
                         group.Length))

        if candidates.Length = 0 then
            fail (sprintf "Need at least two snapshots for one PID in %s" laneDir)

        let chosen =
            match options.Pid with
            | Some pid -> candidates |> Array.tryFind (fun (candidatePid, _, _, _) -> candidatePid = pid)
            | None ->
                candidates
                |> Array.sortWith (fun (pidA, _, _, countA) (pidB, _, _, countB) ->
                    let countOrder = compare countB countA
                    if countOrder <> 0 then countOrder else compare pidA pidB)
                |> Array.tryHead

        match chosen with
        | None -> fail (sprintf "No PID with at least two snapshots matched in %s" laneDir)
        | Some (pid, before, after, count) ->
            { Before = before.FilePath
              After = after.FilePath
              Pid = Some pid
              SnapshotCount = count }
    | None ->
        if options.Files.Length <> 2 then
            printUsage ()
            raise Failure
        { Before = options.Files[0]
          After = options.Files[1]
          Pid = None
          SnapshotCount = 2 }

let getStringArray (element: JsonElement) =
    element.EnumerateArray()
    |> Seq.map (fun item -> item.GetString())
    |> Seq.map (fun value -> if isNull value then "" else value)
    |> Seq.toArray

type IndexSummary =
    { TypeId: int
      NameId: int
      mutable SelfSize: float
      mutable Count: int }

type SummaryEntry =
    { Type: string
      Name: string
      SelfSize: float
      Count: int }

type SnapshotSummary =
    { NodeCount: int
      Summary: Dictionary<string, SummaryEntry> }

let parseSnapshotMeta (scanner: JsonStreamScanner) =
    scanner.Find("\"snapshot\":")
    scanner.SkipWhitespace()
    let metaObjectText = scanner.ReadBalancedObject()
    use document = JsonDocument.Parse(metaObjectText)
    let root = document.RootElement
    let mutable meta = Unchecked.defaultof<JsonElement>
    if root.TryGetProperty("meta", &meta) && meta.ValueKind <> JsonValueKind.Null then
        Some meta
    else
        None

let buildSummary (filePath: string) =
    use scanner = new JsonStreamScanner(filePath)
    let meta =
        match parseSnapshotMeta scanner with
        | Some value -> value
        | None -> fail (sprintf "Invalid heap snapshot: %s" filePath)

    let nodeFields = getStringArray (meta.GetProperty("node_fields"))
    let nodeTypesElement = meta.GetProperty("node_types").EnumerateArray() |> Seq.head
    let typeNames = getStringArray nodeTypesElement
    let typeIndex = Array.IndexOf(nodeFields, "type")
    let nameIndex = Array.IndexOf(nodeFields, "name")
    let selfSizeIndex = Array.IndexOf(nodeFields, "self_size")
    if typeIndex = -1 || nameIndex = -1 || selfSizeIndex = -1 then
        fail (sprintf "Unsupported heap snapshot schema: %s" filePath)

    let summaryByIndex = Dictionary<string, IndexSummary>()
    let mutable nodeCount = 0
    let mutable currentTypeId = 0
    let mutable currentNameId = 0
    let mutable currentSelfSize = 0.0

    scanner.Find("\"nodes\":")
    scanner.ParseNumberArray(fun value index ->
        let fieldIndex = index % nodeFields.Length
        if fieldIndex = typeIndex then
            currentTypeId <- int value
        elif fieldIndex = nameIndex then
            currentNameId <- int value
        elif fieldIndex = selfSizeIndex then
            currentSelfSize <- value

        if fieldIndex = nodeFields.Length - 1 then
            let key = sprintf "%d\t%d" currentTypeId currentNameId
            match summaryByIndex.TryGetValue(key) with
            | true, current ->
                current.SelfSize <- current.SelfSize + currentSelfSize
                current.Count <- current.Count + 1
            | _ ->
                summaryByIndex[key] <-
                    { TypeId = currentTypeId
                      NameId = currentNameId
                      SelfSize = currentSelfSize
                      Count = 1 }
            nodeCount <- nodeCount + 1)

    let requiredNameIds = HashSet<int>()
    for entry in summaryByIndex.Values do
        if entry.NameId >= 0 then requiredNameIds.Add(entry.NameId) |> ignore

    let nameStrings = Dictionary<int, string>()
    scanner.Find("\"strings\":")
    scanner.ParseStringArray(fun value index ->
        if requiredNameIds.Contains(index) then
            nameStrings[index] <- value)

    let summary = Dictionary<string, SummaryEntry>()
    for entry in summaryByIndex.Values do
        let typeName =
            if entry.TypeId >= 0 && entry.TypeId < typeNames.Length then typeNames[entry.TypeId]
            else "unknown"
        let name =
            match nameStrings.TryGetValue(entry.NameId) with
            | true, value -> value
            | _ -> ""
        let key = typeName + "\t" + name
        summary[key] <-
            { Type = typeName
              Name = name
              SelfSize = entry.SelfSize
              Count = entry.Count }

    { NodeCount = nodeCount
      Summary = summary }

let formatNumber (value: float) =
    if value = Math.Truncate(value) then
        value.ToString("0", CultureInfo.InvariantCulture)
    else
        value.ToString("G", CultureInfo.InvariantCulture)

let formatBytes (bytes: float) =
    if abs bytes >= 1024.0 ** 2.0 then
        (bytes / (1024.0 ** 2.0)).ToString("F2", CultureInfo.InvariantCulture) + " MiB"
    elif abs bytes >= 1024.0 then
        (bytes / 1024.0).ToString("F1", CultureInfo.InvariantCulture) + " KiB"
    else
        formatNumber bytes + " B"

let formatDelta (bytes: float) =
    (if bytes >= 0.0 then "+" else "-") + formatBytes (abs bytes)

let truncate (text: string) (maxLength: int) =
    if text.Length <= maxLength then text else text.Substring(0, maxLength - 1) + "…"

type Row =
    { Type: string
      Name: string
      SizeDelta: float
      CountDelta: int
      AfterSize: float
      AfterCount: int }

let main () =
    let options = parseArgs (Environment.GetCommandLineArgs() |> Array.skip 1)
    let pair = resolvePair options
    let before = buildSummary pair.Before
    let after = buildSummary pair.After
    let minBytes = float options.MinKb * 1024.0

    let rows = ResizeArray<Row>()
    for KeyValue(key, next) in after.Summary do
        let previous =
            match before.Summary.TryGetValue(key) with
            | true, value -> value
            | _ ->
                { Type = next.Type
                  Name = next.Name
                  SelfSize = 0.0
                  Count = 0 }
        let sizeDelta = next.SelfSize - previous.SelfSize
        let countDelta = next.Count - previous.Count
        if sizeDelta >= minBytes then
            rows.Add(
                { Type = next.Type
                  Name = next.Name
                  SizeDelta = sizeDelta
                  CountDelta = countDelta
                  AfterSize = next.SelfSize
                  AfterCount = next.Count }
            )

    let sortedRows =
        rows
        |> Seq.sortWith (fun left right ->
            let sizeOrder = compare right.SizeDelta left.SizeDelta
            if sizeOrder <> 0 then sizeOrder
            else compare right.CountDelta left.CountDelta)
        |> Seq.toArray

    printfn "before: %s" pair.Before
    printfn "after:  %s" pair.After
    match pair.Pid with
    | Some pid -> printfn "pid:    %d (%d snapshots found)" pid pair.SnapshotCount
    | None -> ()
    let nodeDelta = after.NodeCount - before.NodeCount
    printfn "nodes:   %d -> %d (%s%d)" before.NodeCount after.NodeCount (if nodeDelta >= 0 then "+" else "") nodeDelta
    printfn "filter:  top=%d min=%d KiB" options.Top options.MinKb
    printfn ""

    if sortedRows.Length = 0 then
        printfn "No entries exceeded the minimum delta."
    else
        for row in sortedRows |> Array.truncate options.Top do
            let countText = sprintf "count %s%d" (if row.CountDelta >= 0 then "+" else "") row.CountDelta
            let typeText = if row.Type.Length < 16 then row.Type.PadRight(16) else row.Type
            printfn "%s  %s  %s  %s"
                ((formatDelta row.SizeDelta).PadLeft(11))
                (countText.PadLeft(10))
                typeText
                (truncate (if String.IsNullOrEmpty(row.Name) then "(empty)" else row.Name) 96)

try
    main ()
with
| Failure -> Environment.ExitCode <- 1
| ex ->
    Console.Error.WriteLine(ex.Message)
    Environment.ExitCode <- 1
