// abstraction-provenance: {"artifact_sha256": "2b03bd9b07bf93ad1787d1e9695a140124e979e65b1cc8a5d87dedfc3a16133f", "source_sha256": "d00d873eeab51d166892e3bc7f2dd08b6f535b2c11988d1bb7bc0c123b76e82d", "target_language": "fsharp"}
// process.go — portiert nach fsharp
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/process.go
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Collections
open System.Collections.Generic
open System.Globalization
open System.IO
open System.Text
open System.Threading
open YamlDotNet.Serialization

type docsTranslator =
    abstract Translate: CancellationToken * string * string * string -> string

type TMEntry =
    {
        CacheKey: string
        SegmentID: string
        SourcePath: string
        TextHash: string
        Text: string
        Translated: string
        Provider: string
        Model: string
        SrcLang: string
        TgtLang: string
        UpdatedAt: string
    }

type TranslationMemory =
    abstract Get: string -> TMEntry option
    abstract Put: TMEntry -> unit

type Segment =
    {
        mutable CacheKey: string
        SegmentID: string
        TextHash: string
        Text: string
        mutable Translated: string
    }

module Process =

    let private utf8Length (value: string) =
        Encoding.UTF8.GetByteCount(value)

    let private utcTimestamp () =
        DateTime.UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", CultureInfo.InvariantCulture)

    let private normalizeYamlValue (value: obj) : obj =
        let rec normalize (current: obj) : obj =
            match current with
            | null -> null
            | :? IDictionary as mapping ->
                let result = Dictionary<string, obj>()
                for entry in mapping do
                    let item = entry :?> DictionaryEntry
                    result[Convert.ToString(item.Key, CultureInfo.InvariantCulture)] <- normalize item.Value
                result :> obj
            | :? string -> current
            | :? IEnumerable as sequence ->
                sequence
                |> Seq.cast<obj>
                |> Seq.map normalize
                |> Seq.toArray
                :> obj
            | _ -> current
        normalize value

    let private parseFrontMatter (frontMatter: string) =
        let deserializer = DeserializerBuilder().Build()
        let parsed = deserializer.Deserialize<obj>(StringReader(frontMatter))
        match normalizeYamlValue parsed with
        | :? Dictionary<string, obj> as mapping -> mapping
        | _ -> Dictionary<string, obj>()

    let processFile
        (ctx: CancellationToken)
        (translator: docsTranslator)
        (tm: TranslationMemory)
        (docsRoot: string)
        (filePath: string)
        (srcLang: string)
        (tgtLang: string)
        : bool * string * exn option =
        let mutable outputPath = ""
        try
            let absPath, relPath = resolveDocsPath docsRoot filePath
            let content = File.ReadAllBytes(absPath)
            let frontMatter, initialBody = splitFrontMatter (Encoding.UTF8.GetString(content))

            let frontData =
                if frontMatter <> "" then
                    try
                        parseFrontMatter frontMatter
                    with ex ->
                        raise (InvalidOperationException(sprintf "frontmatter parse failed for %s: %s" relPath ex.Message, ex))
                else
                    Dictionary<string, obj>()

            translateFrontMatter ctx translator tm frontData relPath srcLang tgtLang

            let body = translateHTMLBlocks ctx translator initialBody srcLang tgtLang
            let segments = extractSegments body relPath
            let namespaceValue = cacheNamespace()

            for seg in segments do
                seg.CacheKey <- cacheKey namespaceValue srcLang tgtLang seg.SegmentID seg.TextHash
                match tm.Get(seg.CacheKey) with
                | Some entry ->
                    seg.Translated <- entry.Translated
                | None ->
                    let translated =
                        try
                            translator.Translate(ctx, seg.Text, srcLang, tgtLang)
                        with ex ->
                            raise (InvalidOperationException(sprintf "translate failed (%s): %s" relPath ex.Message, ex))

                    seg.Translated <- translated
                    tm.Put
                        {
                            CacheKey = seg.CacheKey
                            SegmentID = seg.SegmentID
                            SourcePath = relPath
                            TextHash = seg.TextHash
                            Text = seg.Text
                            Translated = translated
                            Provider = docsPiProvider()
                            Model = docsPiModel()
                            SrcLang = srcLang
                            TgtLang = tgtLang
                            UpdatedAt = utcTimestamp()
                        }

            let translatedBody = applyTranslations body segments
            let encodedFront = encodeFrontMatter frontData relPath content
            outputPath <- Path.Combine(docsRoot, tgtLang, relPath)
            let outputDirectory = Path.GetDirectoryName(outputPath)
            if not (String.IsNullOrEmpty(outputDirectory)) then
                Directory.CreateDirectory(outputDirectory) |> ignore

            let output = encodedFront + translatedBody
            try
                File.WriteAllBytes(outputPath, Encoding.UTF8.GetBytes(output))
                false, outputPath, None
            with ex ->
                false, outputPath, Some ex
        with ex ->
            false, outputPath, Some ex

    and splitFrontMatter (content: string) : string * string =
        if not (content.StartsWith("---", StringComparison.Ordinal)) then
            "", content
        else
            let lines = content.Split([| '\n' |], StringSplitOptions.None)
            if lines.Length < 2 then
                "", content
            else
                let mutable endIndex = -1
                let mutable index = 1
                while index < lines.Length && endIndex = -1 do
                    if lines[index].Trim() = "---" then
                        endIndex <- index
                    index <- index + 1

                if endIndex = -1 then
                    "", content
                else
                    let front = String.Join("\n", lines[1 .. endIndex - 1])
                    let mutable body = String.Join("\n", lines[endIndex + 1 ..])
                    if body.StartsWith("\n", StringComparison.Ordinal) then
                        body <- body.Substring(1)
                    front, body

    and encodeFrontMatter (frontData: Dictionary<string, obj>) (relPath: string) (source: byte[]) =
        frontData["x-i18n"] <-
            dict [
                "source_path", box relPath
                "source_hash", box (hashBytes source)
                "provider", box (docsPiProvider())
                "model", box (docsPiModel())
                "workflow", box workflowVersion
                "generated_at", box (utcTimestamp())
            ]
            :> obj

        let serializer = SerializerBuilder().Build()
        sprintf "---\n%s---\n\n" (serializer.Serialize(frontData))

    and translateFrontMatter
        (ctx: CancellationToken)
        (translator: docsTranslator)
        (tm: TranslationMemory)
        (data: Dictionary<string, obj>)
        (relPath: string)
        (srcLang: string)
        (tgtLang: string)
        : unit =
        if data.Count <> 0 then
            match data.TryGetValue("summary") with
            | true, (:? string as summary) ->
                if docsI18nVerboseLogs() then
                    Console.Error.WriteLine(sprintf "docs-i18n: frontmatter start %s field=summary bytes=%d" relPath (utf8Length summary))
                let translated = translateSnippet ctx translator tm (relPath + ":frontmatter:summary") summary srcLang tgtLang
                if docsI18nVerboseLogs() then
                    Console.Error.WriteLine(sprintf "docs-i18n: frontmatter done %s field=summary out_bytes=%d" relPath (utf8Length translated))
                data["summary"] <- box translated
            | _ -> ()

            match data.TryGetValue("title") with
            | true, (:? string as title) ->
                if docsI18nVerboseLogs() then
                    Console.Error.WriteLine(sprintf "docs-i18n: frontmatter start %s field=title bytes=%d" relPath (utf8Length title))
                let translated = translateSnippet ctx translator tm (relPath + ":frontmatter:title") title srcLang tgtLang
                if docsI18nVerboseLogs() then
                    Console.Error.WriteLine(sprintf "docs-i18n: frontmatter done %s field=title out_bytes=%d" relPath (utf8Length translated))
                data["title"] <- box translated
            | _ -> ()

            match data.TryGetValue("read_when") with
            | true, (:? (obj array) as readWhen) ->
                let translated =
                    readWhen
                    |> Array.mapi (fun idx item ->
                        match item with
                        | :? string as textValue ->
                            if docsI18nVerboseLogs() then
                                Console.Error.WriteLine(sprintf "docs-i18n: frontmatter start %s field=read_when[%d] bytes=%d" relPath idx (utf8Length textValue))
                            let value =
                                translateSnippet
                                    ctx
                                    translator
                                    tm
                                    (sprintf "%s:frontmatter:read_when:%d" relPath idx)
                                    textValue
                                    srcLang
                                    tgtLang
                            if docsI18nVerboseLogs() then
                                Console.Error.WriteLine(sprintf "docs-i18n: frontmatter done %s field=read_when[%d] out_bytes=%d" relPath idx (utf8Length value))
                            box value
                        | _ -> item)
                data["read_when"] <- box translated
            | _ -> ()

    and docsI18nVerboseLogs () =
        let value =
            Environment.GetEnvironmentVariable("OPENCLAW_DOCS_I18N_VERBOSE_LOGS")
            |> Option.ofObj
            |> Option.defaultValue ""
            |> fun value -> value.Trim()

        if value = "" then
            false
        else
            match value.ToLowerInvariant() with
            | "1"
            | "true"
            | "yes"
            | "on"
            | "debug"
            | "verbose" -> true
            | _ -> false

    and translateSnippet
        (ctx: CancellationToken)
        (translator: docsTranslator)
        (tm: TranslationMemory)
        (segmentID: string)
        (textValue: string)
        (srcLang: string)
        (tgtLang: string)
        : string =
        if String.IsNullOrWhiteSpace(textValue) then
            textValue
        else
            let namespaceValue = cacheNamespace()
            let textHash = hashText textValue
            let ck = cacheKey namespaceValue srcLang tgtLang segmentID textHash

            match tm.Get(ck) with
            | Some entry -> entry.Translated
            | None ->
                let translated = translator.Translate(ctx, textValue, srcLang, tgtLang)
                let mutable finalTranslation = translated
                let mutable shouldCache = true

                match validateFrontmatterScalarTranslation textValue translated with
                | Some validationError ->
                    Console.Error.WriteLine(sprintf "docs-i18n: frontmatter fallback %s reason=%s" segmentID validationError)
                    finalTranslation <- textValue
                    shouldCache <- false
                | None -> ()

                let entry =
                    {
                        CacheKey = ck
                        SegmentID = segmentID
                        SourcePath = segmentID
                        TextHash = textHash
                        Text = textValue
                        Translated = finalTranslation
                        Provider = docsPiProvider()
                        Model = docsPiModel()
                        SrcLang = srcLang
                        TgtLang = tgtLang
                        UpdatedAt = utcTimestamp()
                    }

                if shouldCache then
                    tm.Put entry

                finalTranslation

    and validateFrontmatterScalarTranslation (source: string) (translated: string) : string option =
        let trimmed = translated.Trim()
        let lower = trimmed.ToLowerInvariant()

        if trimmed = "" then
            Some "empty translation"
        elif lower.Contains("<frontmatter>") || lower.Contains("</frontmatter>") || lower.Contains("<body>") || lower.Contains("</body>") then
            Some "tagged document wrapper detected"
        elif trimmed.Contains("[[[FM_") then
            Some "frontmatter marker leaked into scalar translation"
        elif trimmed.Contains("\n---\n") || trimmed.StartsWith("---\n", StringComparison.Ordinal) then
            Some "yaml document boundary detected"
        elif not (source.Contains("\n")) && trimmed.Split([| '\n' |], StringSplitOptions.None).Length - 1 >= 3 then
            Some "unexpected multiline expansion"
        else
            let sourceLength = utf8Length (source.Trim())
            let translatedLength = utf8Length trimmed
            let limit = max 512 (sourceLength * 8 + 256)

            if sourceLength > 0 && translatedLength > limit then
                Some(sprintf "unexpected size expansion source=%d translated=%d" sourceLength translatedLength)
            else
                [ "title:"; "summary:"; "read_when:" ]
                |> List.tryPick (fun key ->
                    if lower.Contains("\n" + key) || lower.StartsWith(key, StringComparison.Ordinal) then
                        Some "frontmatter key leaked into scalar translation"
                    else
                        None)
