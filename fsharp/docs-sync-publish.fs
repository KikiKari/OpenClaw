// abstraction-provenance: {"artifact_sha256": "33b5874c8cf8f3412b21379a4fb0c0fe5c4f651825905972cb3dd1f34849d912", "source_sha256": "51ab4d0a9d189c9eda9b410805bf753ea3df4406b70d58c8757e52b4551325b6", "target_language": "fsharp"}
// docs-sync-publish.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/docs-sync-publish.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO
open System.Text.Encodings.Web
open System.Text.Json
open System.Text.Json.Nodes

type Arguments =
    {
        Target: string
        SourceRepo: string
        SourceSha: string
    }

type Locale =
    {
        Language: string
        Dir: string
        NavFile: string
        TmFile: string
        NavMode: string
    }

let here = __SOURCE_DIRECTORY__
let root = Path.GetFullPath(Path.Combine(here, ".."))
let sourceDocsDir = Path.Combine(root, "docs")
let sourceConfigPath = Path.Combine(sourceDocsDir, "docs.json")

let generatedLocales =
    [
        { Language = "zh-Hans"; Dir = "zh-CN"; NavFile = "zh-Hans-navigation.json"; TmFile = "zh-CN.tm.jsonl"; NavMode = "overlay" }
        { Language = "ja"; Dir = "ja-JP"; NavFile = "ja-navigation.json"; TmFile = "ja-JP.tm.jsonl"; NavMode = "clone-en" }
        { Language = "es"; Dir = "es"; NavFile = "es-navigation.json"; TmFile = "es.tm.jsonl"; NavMode = "clone-en" }
        { Language = "pt-BR"; Dir = "pt-BR"; NavFile = "pt-BR-navigation.json"; TmFile = "pt-BR.tm.jsonl"; NavMode = "clone-en" }
        { Language = "ko"; Dir = "ko"; NavFile = "ko-navigation.json"; TmFile = "ko.tm.jsonl"; NavMode = "clone-en" }
        { Language = "de"; Dir = "de"; NavFile = "de-navigation.json"; TmFile = "de.tm.jsonl"; NavMode = "clone-en" }
        { Language = "fr"; Dir = "fr"; NavFile = "fr-navigation.json"; TmFile = "fr.tm.jsonl"; NavMode = "clone-en" }
        { Language = "ar"; Dir = "ar"; NavFile = "ar-navigation.json"; TmFile = "ar.tm.jsonl"; NavMode = "clone-en" }
        { Language = "it"; Dir = "it"; NavFile = "it-navigation.json"; TmFile = "it.tm.jsonl"; NavMode = "clone-en" }
        { Language = "tr"; Dir = "tr"; NavFile = "tr-navigation.json"; TmFile = "tr.tm.jsonl"; NavMode = "clone-en" }
        { Language = "uk"; Dir = "uk"; NavFile = "uk-navigation.json"; TmFile = "uk.tm.jsonl"; NavMode = "clone-en" }
        { Language = "id"; Dir = "id"; NavFile = "id-navigation.json"; TmFile = "id.tm.jsonl"; NavMode = "clone-en" }
        { Language = "pl"; Dir = "pl"; NavFile = "pl-navigation.json"; TmFile = "pl.tm.jsonl"; NavMode = "clone-en" }
    ]

let parseArgs (argv: string array) =
    let mutable target = ""
    let mutable sourceRepo = ""
    let mutable sourceSha = ""
    let mutable index = 0

    while index < argv.Length do
        let part = argv[index]
        match part with
        | "--target" ->
            target <- if index + 1 < argv.Length then argv[index + 1] else ""
            index <- index + 2
        | "--source-repo" ->
            sourceRepo <- if index + 1 < argv.Length then argv[index + 1] else ""
            index <- index + 2
        | "--source-sha" ->
            sourceSha <- if index + 1 < argv.Length then argv[index + 1] else ""
            index <- index + 2
        | _ -> raise (Exception(sprintf "unknown arg: %s" part))

    if String.IsNullOrEmpty(target) then
        raise (Exception("missing --target"))

    { Target = target; SourceRepo = sourceRepo; SourceSha = sourceSha }

let run command (args: string list) =
    let startInfo = ProcessStartInfo()
    startInfo.FileName <- command
    startInfo.WorkingDirectory <- root
    startInfo.UseShellExecute <- false

    for arg in args do
        startInfo.ArgumentList.Add(arg)

    use process = new Process()
    process.StartInfo <- startInfo

    if not (process.Start()) then
        raise (InvalidOperationException(sprintf "failed to start command: %s" command))

    process.WaitForExit()

    if process.ExitCode <> 0 then
        raise (InvalidOperationException(sprintf "command failed with exit code %d: %s" process.ExitCode command))

let ensureDir dirPath =
    Directory.CreateDirectory(dirPath) |> ignore

let readJson filePath =
    JsonNode.Parse(File.ReadAllText(filePath))

let writeJson filePath (value: JsonNode) =
    ensureDir (Path.GetDirectoryName(filePath))

    let options =
        JsonSerializerOptions(
            WriteIndented = true,
            Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping
        )

    let json = if isNull value then "null" else value.ToJsonString(options)
    File.WriteAllText(filePath, json + "\n")

let getProperty (node: JsonNode) name =
    match node with
    | :? JsonObject as obj -> obj[name]
    | _ -> null

let isStringNode (node: JsonNode) =
    not (isNull node) && node.GetValueKind() = JsonValueKind.String

let getStringProperty (node: JsonNode) name =
    let value = getProperty node name
    if isStringNode value then value.GetValue<string>() else ""

let prefixLocalePage (entry: JsonNode) localeDir =
    if isStringNode entry then
        JsonValue.Create(localeDir + "/" + entry.GetValue<string>()) :> JsonNode
    else
        match entry with
        | :? JsonArray as array ->
            let result = JsonArray()
            for item in array do
                result.Add(prefixLocalePage item localeDir)
            result :> JsonNode
        | :? JsonObject as obj ->
            let clone = obj.DeepClone() :?> JsonObject

            let page = clone["page"]
            if isStringNode page then
                clone["page"] <- JsonValue.Create(localeDir + "/" + page.GetValue<string>())

            match clone["pages"] with
            | :? JsonArray as pages ->
                let prefixedPages = JsonArray()
                for item in pages do
                    prefixedPages.Add(prefixLocalePage item localeDir)
                clone["pages"] <- prefixedPages
            | _ -> ()

            clone :> JsonNode
        | _ ->
            if isNull entry then null else entry.DeepClone()

let cloneEnglishLanguageNav (englishNav: JsonNode) (locale: Locale) =
    if isNull englishNav then
        raise (Exception("docs/docs.json is missing navigation.languages.en"))

    let result =
        match englishNav with
        | :? JsonObject as obj -> obj.DeepClone() :?> JsonObject
        | _ -> JsonObject()

    result["language"] <- JsonValue.Create(locale.Language)

    match result["tabs"] with
    | :? JsonArray as tabs ->
        let clonedTabs = JsonArray()

        for tab in tabs do
            let clonedTab =
                match tab with
                | :? JsonObject as obj -> obj.DeepClone() :?> JsonObject
                | _ -> JsonObject()

            match clonedTab["pages"] with
            | :? JsonArray as pages ->
                let prefixedPages = JsonArray()
                for entry in pages do
                    prefixedPages.Add(prefixLocalePage entry locale.Dir)
                clonedTab["pages"] <- prefixedPages
            | _ -> ()

            match clonedTab["groups"] with
            | :? JsonArray as groups ->
                let clonedGroups = JsonArray()

                for group in groups do
                    let clonedGroup =
                        match group with
                        | :? JsonObject as obj -> obj.DeepClone() :?> JsonObject
                        | _ -> JsonObject()

                    match clonedGroup["pages"] with
                    | :? JsonArray as pages ->
                        let prefixedPages = JsonArray()
                        for entry in pages do
                            prefixedPages.Add(prefixLocalePage entry locale.Dir)
                        clonedGroup["pages"] <- prefixedPages
                    | _ -> ()

                    clonedGroups.Add(clonedGroup)

                clonedTab["groups"] <- clonedGroups
            | _ -> ()

            clonedTabs.Add(clonedTab)

        result["tabs"] <- clonedTabs
    | _ -> ()

    result :> JsonNode

let composeLocaleNav (locale: Locale) (englishNav: JsonNode) =
    if locale.NavMode = "clone-en" then
        cloneEnglishLanguageNav englishNav locale
    else
        readJson (Path.Combine(sourceDocsDir, ".i18n", locale.NavFile))

let composeDocsConfig () =
    let sourceConfig = readJson sourceConfigPath
    let navigation = getProperty sourceConfig "navigation"
    let languagesNode = getProperty navigation "languages"

    match languagesNode with
    | :? JsonArray as languages ->
        let englishNav =
            languages
            |> Seq.tryFind (fun entry -> getStringProperty entry "language" = "en")
            |> Option.defaultValue null

        let generatedLanguageSet =
            generatedLocales
            |> List.map (fun locale -> locale.Language)
            |> Set.ofList

        let withoutGenerated =
            languages
            |> Seq.filter (fun entry ->
                not (generatedLanguageSet.Contains(getStringProperty entry "language")))
            |> Seq.toList

        let enIndex =
            withoutGenerated
            |> List.tryFindIndex (fun entry -> getStringProperty entry "language" = "en")

        let generated =
            generatedLocales
            |> List.map (fun locale -> composeLocaleNav locale englishNav)

        let finalLanguages =
            match enIndex with
            | None -> withoutGenerated @ generated
            | Some index ->
                withoutGenerated
                |> List.take (index + 1)
                |> fun before -> before @ generated @ List.skip (index + 1) withoutGenerated

        let result =
            match sourceConfig with
            | :? JsonObject as obj -> obj.DeepClone() :?> JsonObject
            | _ -> JsonObject()

        let clonedNavigation =
            match navigation with
            | :? JsonObject as obj -> obj.DeepClone() :?> JsonObject
            | _ -> JsonObject()

        let outputLanguages = JsonArray()
        for language in finalLanguages do
            outputLanguages.Add(if isNull language then null else language.DeepClone())

        clonedNavigation["languages"] <- outputLanguages
        result["navigation"] <- clonedNavigation
        result :> JsonNode
    | _ ->
        raise (Exception("docs/docs.json is missing navigation.languages"))

let syncDocsTree targetRoot =
    let targetDocsDir = Path.Combine(targetRoot, "docs")
    ensureDir targetDocsDir

    let localeFilters =
        generatedLocales
        |> List.collect (fun locale ->
            [
                "--filter"
                "P " + locale.Dir + "/"
                "--filter"
                "P .i18n/" + locale.TmFile
                "--exclude"
                locale.Dir + "/"
                "--exclude"
                ".i18n/" + locale.TmFile
            ])

    let sourceDocsWithSeparator =
        sourceDocsDir.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar)
        + string Path.DirectorySeparatorChar

    let targetDocsWithSeparator =
        targetDocsDir.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar)
        + string Path.DirectorySeparatorChar

    run "rsync" (
        [
            "-a"
            "--delete"
            "--filter"
            "P .i18n/README.md"
            "--exclude"
            ".i18n/README.md"
        ]
        @ localeFilters
        @ [ sourceDocsWithSeparator; targetDocsWithSeparator ]
    )

    for locale in generatedLocales do
        let sourceTmPath = Path.Combine(sourceDocsDir, ".i18n", locale.TmFile)
        let targetTmPath = Path.Combine(targetDocsDir, ".i18n", locale.TmFile)

        if not (File.Exists(targetTmPath)) && File.Exists(sourceTmPath) then
            ensureDir (Path.GetDirectoryName(targetTmPath))
            File.Copy(sourceTmPath, targetTmPath)

    writeJson (Path.Combine(targetDocsDir, "docs.json")) (composeDocsConfig())

let writeSyncMetadata targetRoot args =
    let metadata = JsonObject()
    metadata["repository"] <- JsonValue.Create(if String.IsNullOrEmpty(args.SourceRepo) then "" else args.SourceRepo)
    metadata["sha"] <- JsonValue.Create(if String.IsNullOrEmpty(args.SourceSha) then "" else args.SourceSha)
    metadata["syncedAt"] <- JsonValue.Create(DateTimeOffset.UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'"))
    writeJson (Path.Combine(targetRoot, ".openclaw-sync", "source.json")) metadata

[<EntryPoint>]
let main argv =
    let args = parseArgs argv
    let targetRoot = Path.GetFullPath(args.Target)

    if not (Directory.Exists(targetRoot)) then
        raise (Exception(sprintf "target does not exist: %s" targetRoot))

    syncDocsTree targetRoot
    writeSyncMetadata targetRoot args
    0
