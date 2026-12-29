// abstraction-provenance: {"artifact_sha256": "87cb8131666523ff425c1cd6e951a6129f29681e0aa180bbb9a110107c8b82e9", "source_sha256": "f01a1a7ac46054c631b27d8f3e127238ed7417a0fe38ecb59857573bd355603f", "target_language": "fsharp"}
// guard-inventory-utils.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/guard-inventory-utils.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

module GuardInventoryUtils

open System
open System.Collections.Concurrent
open System.IO
open System.Text.Json
open System.Threading.Tasks

let normalizeRepoPath (repoRoot: string) (filePath: string) =
    let root = Path.GetFullPath(repoRoot)
    let file = Path.GetFullPath(filePath)

    Path.GetRelativePath(root, file)
        .Replace(Path.DirectorySeparatorChar, '/')
        .Replace(Path.AltDirectorySeparatorChar, '/')

let resolveRepoSpecifier (repoRoot: string) (specifier: string) (importerFile: string) =
    if specifier.StartsWith(".", StringComparison.Ordinal) then
        let importerDirectory =
            match Path.GetDirectoryName(importerFile) with
            | null
            | "" -> "."
            | directory -> directory

        Some(normalizeRepoPath repoRoot (Path.GetFullPath(Path.Combine(importerDirectory, specifier))))
    elif specifier.StartsWith("/", StringComparison.Ordinal) then
        Some(normalizeRepoPath repoRoot specifier)
    else
        None

type ExpressionKind =
    | ImportKeyword
    | OtherExpression

type SyntaxNode =
    | ImportDeclaration of moduleSpecifier: SyntaxNode option * children: SyntaxNode list
    | ExportDeclaration of moduleSpecifier: SyntaxNode option * children: SyntaxNode list
    | CallExpression of expressionKind: ExpressionKind * arguments: SyntaxNode list * children: SyntaxNode list
    | StringLiteral of text: string * children: SyntaxNode list
    | OtherNode of children: SyntaxNode list

type ModuleSpecifierVisit =
    {
        Kind: string
        Node: SyntaxNode
        Specifier: string
        SpecifierNode: SyntaxNode
    }

let visitModuleSpecifiers (_ts: obj) (sourceFile: SyntaxNode) (visit: ModuleSpecifierVisit -> unit) =
    let rec walk node =
        match node with
        | ImportDeclaration(Some(StringLiteral(text, _) as specifierNode), _) ->
            visit
                {
                    Kind = "import"
                    Node = node
                    Specifier = text
                    SpecifierNode = specifierNode
                }
        | ExportDeclaration(Some(StringLiteral(text, _) as specifierNode), _) ->
            visit
                {
                    Kind = "export"
                    Node = node
                    Specifier = text
                    SpecifierNode = specifierNode
                }
        | CallExpression(ImportKeyword, [ StringLiteral(text, _) as specifierNode ], _) ->
            visit
                {
                    Kind = "dynamic-import"
                    Node = node
                    Specifier = text
                    SpecifierNode = specifierNode
                }
        | _ -> ()

        let children =
            match node with
            | ImportDeclaration(moduleSpecifier, children)
            | ExportDeclaration(moduleSpecifier, children) ->
                (moduleSpecifier |> Option.toList) @ children
            | CallExpression(_, arguments, children) -> arguments @ children
            | StringLiteral(_, children)
            | OtherNode children -> children

        children |> List.iter walk

    walk sourceFile

type InventoryDiff<'Entry> =
    {
        Missing: 'Entry list
        Unexpected: 'Entry list
    }

let private stableSortWith (compareEntries: 'Entry -> 'Entry -> int) (entries: 'Entry list) =
    entries
    |> List.mapi (fun index entry -> index, entry)
    |> List.sortWith (fun (leftIndex, left) (rightIndex, right) ->
        let result = compareEntries left right
        if result = 0 then compare leftIndex rightIndex else result)
    |> List.map snd

let diffInventoryEntries
    (expected: 'Entry list)
    (actual: 'Entry list)
    (compareEntries: 'Entry -> 'Entry -> int)
    =
    let jsonOptions = JsonSerializerOptions()
    let key entry = JsonSerializer.Serialize(entry, jsonOptions)

    let expectedKeys = HashSet<string>(expected |> List.map key)
    let actualKeys = HashSet<string>(actual |> List.map key)

    {
        Missing =
            expected
            |> List.filter (fun entry -> not (actualKeys.Contains(key entry)))
            |> stableSortWith compareEntries
        Unexpected =
            actual
            |> List.filter (fun entry -> not (expectedKeys.Contains(key entry)))
            |> stableSortWith compareEntries
    }

let writeLine (stream: TextWriter) (text: string) =
    stream.Write(text + "\n")

type TypeScriptApi<'SourceFile, 'ScriptKind, 'ScriptTarget> =
    {
        ScriptKindTS: 'ScriptKind
        ScriptTargetLatest: 'ScriptTarget
        CreateSourceFile: string -> string -> 'ScriptTarget -> bool -> 'ScriptKind -> 'SourceFile
    }

type CollectTypeScriptInventoryParams<'SourceFile, 'ScriptKind, 'ScriptTarget, 'Entry> =
    {
        Ts: TypeScriptApi<'SourceFile, 'ScriptKind, 'ScriptTarget>
        ScriptKind: 'ScriptKind option
        Files: string list
        ShouldParseSource: (string -> string -> bool) option
        CollectEntries: 'SourceFile -> string -> 'Entry list
        CompareEntries: 'Entry -> 'Entry -> int
    }

let private parsedTypeScriptSourceCache = ConcurrentDictionary<string, obj>()

let collectTypeScriptInventory
    (params': CollectTypeScriptInventoryParams<'SourceFile, 'ScriptKind, 'ScriptTarget, 'Entry>)
    : Task<'Entry list> =
    task {
        let inventory = ResizeArray<'Entry>()
        let scriptKind = defaultArg params'.ScriptKind params'.Ts.ScriptKindTS
        let cacheKeyFor filePath = $"{scriptKind}:{filePath}"

        for filePath in params'.Files do
            let cacheKey = cacheKeyFor filePath

            match parsedTypeScriptSourceCache.TryGetValue(cacheKey) with
            | true, cachedSourceFile ->
                inventory.AddRange(params'.CollectEntries (unbox<'SourceFile> cachedSourceFile) filePath)
            | false, _ ->
                let! source = File.ReadAllTextAsync(filePath)

                let shouldParse =
                    match params'.ShouldParseSource with
                    | Some predicate -> predicate source filePath
                    | None -> true

                if shouldParse then
                    let sourceFile =
                        params'.Ts.CreateSourceFile
                            filePath
                            source
                            params'.Ts.ScriptTargetLatest
                            true
                            scriptKind

                    let storedSourceFile =
                        parsedTypeScriptSourceCache.GetOrAdd(cacheKey, fun _ -> box sourceFile)

                    inventory.AddRange(params'.CollectEntries (unbox<'SourceFile> storedSourceFile) filePath)

        return inventory |> Seq.toList |> stableSortWith params'.CompareEntries
    }

type InventoryStreams =
    {
        Stdout: TextWriter
        Stderr: TextWriter
    }

type RunBaselineInventoryCheckParams<'Entry> =
    {
        Argv: string list
        Io: InventoryStreams option
        CollectActual: unit -> Task<'Entry list>
        ReadExpected: unit -> Task<'Entry list>
        DiffInventory: 'Entry list -> 'Entry list -> InventoryDiff<'Entry>
        FormatInventoryHuman: 'Entry list -> string
        FormatEntry: 'Entry -> string
    }

let runBaselineInventoryCheck (params': RunBaselineInventoryCheckParams<'Entry>) : Task<int> =
    task {
        let streams =
            defaultArg
                params'.Io
                {
                    Stdout = Console.Out
                    Stderr = Console.Error
                }

        let json = params'.Argv |> List.contains "--json"
        let! actual = params'.CollectActual()
        let! expected = params'.ReadExpected()
        let diff = params'.DiffInventory expected actual
        let matchesBaseline = diff.Missing.IsEmpty && diff.Unexpected.IsEmpty

        if json then
            let options = JsonSerializerOptions(WriteIndented = true)
            writeLine streams.Stdout (JsonSerializer.Serialize(actual, options))
        else
            writeLine streams.Stdout (params'.FormatInventoryHuman actual)

            if matchesBaseline then
                writeLine streams.Stdout $"Baseline matches ({actual.Length} entries)."
            else
                writeLine
                    streams.Stdout
                    $"Baseline mismatch ({diff.Unexpected.Length} unexpected, {diff.Missing.Length} missing)."

                if not diff.Unexpected.IsEmpty then
                    writeLine streams.Stderr "Unexpected entries:"

                    for entry in diff.Unexpected do
                        writeLine streams.Stderr $"- {params'.FormatEntry entry}"

                if not diff.Missing.IsEmpty then
                    writeLine streams.Stderr "Missing baseline entries:"

                    for entry in diff.Missing do
                        writeLine streams.Stderr $"- {params'.FormatEntry entry}"

        return if matchesBaseline then 0 else 1
    }
