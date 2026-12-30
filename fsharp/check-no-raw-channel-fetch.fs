// abstraction-provenance: {"artifact_sha256": "cb67cbb526fb7c0d9c57884b7412b6efa2b3892b50f986de9e29fb057a327234", "source_sha256": "e3a70dc12204181e113d6bd10329e4a0d699a4c3922e73906b5348e1fc3fd07a", "target_language": "fsharp"}
// check-no-raw-channel-fetch.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-raw-channel-fetch.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Collections.Generic

type private Token =
    { Text: string
      Line: int }

let private sourceRoots = [ "src/channels"; "src/routing"; "src/line"; "extensions" ]

// Temporary allowlist for legacy callsites. New raw fetch callsites in channel/plugin runtime
// code should be rejected and migrated to fetchWithSsrFGuard/shared channel helpers.
let private allowedRawFetchCallsites =
    [ "bluebubbles", "src/test-harness.ts", 128
      "bluebubbles", "src/types.ts", 181
      "browser", "src/browser/cdp.helpers.ts", 268
      "browser", "src/browser/client-fetch.ts", 192
      "browser", "src/browser/test-fetch.ts", 24
      "browser", "src/browser/test-fetch.ts", 27
      "chutes", "models.ts", 535
      "chutes", "models.ts", 542
      "discord", "src/monitor/gateway-plugin.ts", 322
      "discord", "src/monitor/gateway-plugin.ts", 360
      "discord", "src/voice-message.ts", 298
      "discord", "src/voice-message.ts", 333
      "elevenlabs", "speech-provider.ts", 295
      "elevenlabs", "tts.ts", 116
      "feishu", "src/monitor.webhook.test-helpers.ts", 25
      "github-copilot", "login.ts", 48
      "github-copilot", "login.ts", 80
      "googlechat", "src/auth.ts", 83
      "huggingface", "models.ts", 142
      "kilocode", "provider-models.ts", 130
      "matrix", "src/matrix/sdk/transport.ts", 112
      "microsoft-foundry", "onboard.ts", 479
      "microsoft", "speech-provider.ts", 132
      "minimax", "oauth.ts", 66
      "minimax", "oauth.ts", 107
      "minimax", "tts.ts", 52
      "msteams", "src/graph.ts", 47
      "msteams", "src/sdk.ts", 329
      "msteams", "src/sdk.ts", 370
      "ollama", "src/stream.ts", 649
      "openai", "tts.ts", 133
      "qa-channel", "src/bus-client.ts", 41
      "qa-channel", "src/bus-client.ts", 221
      "qa-lab", "src/docker-up.runtime.ts", 274
      "qa-lab", "src/gateway-child.ts", 489
      "qa-lab", "src/suite.ts", 330
      "qa-lab", "src/suite.ts", 341
      "qa-lab", "web/src/app.ts", 15
      "qa-lab", "web/src/app.ts", 23
      "qa-lab", "web/src/app.ts", 31
      "qqbot", "src/api.ts", 102
      "qqbot", "src/api.ts", 237
      "qqbot", "src/stt.ts", 81
      "qqbot", "src/tools/channel.ts", 180
      "qqbot", "src/utils/audio-convert.ts", 377
      "signal", "src/install-signal-cli.ts", 224
      "slack", "src/monitor/media.ts", 96
      "slack", "src/monitor/media.ts", 115
      "slack", "src/monitor/media.ts", 120
      "tlon", "src/tlon-api.ts", 185
      "tlon", "src/tlon-api.ts", 235
      "tlon", "src/tlon-api.ts", 289
      "venice", "models.ts", 552
      "vercel-ai-gateway", "models.ts", 181
      "voice-call", "src/providers/twilio/api.ts", 23 ]

let private isIdentifierStart c =
    Char.IsLetter c || c = '_' || c = '$'

let private isIdentifierPart c =
    Char.IsLetterOrDigit c || c = '_' || c = '$'

let private tokenize (content: string) =
    let tokens = ResizeArray<Token>()
    let mutable i = 0
    let mutable line = 1

    let addToken start finish tokenLine =
        tokens.Add({ Text = content.Substring(start, finish - start); Line = tokenLine })

    let advanceOne () =
        if content.[i] = '\n' then
            line <- line + 1
        i <- i + 1

    while i < content.Length do
        let c = content.[i]

        if Char.IsWhiteSpace c then
            advanceOne ()
        elif c = '/' && i + 1 < content.Length && content.[i + 1] = '/' then
            while i < content.Length && content.[i] <> '\n' do
                i <- i + 1
        elif c = '/' && i + 1 < content.Length && content.[i + 1] = '*' then
            i <- i + 2
            while i < content.Length && not (content.[i] = '*' && i + 1 < content.Length && content.[i + 1] = '/') do
                advanceOne ()
            if i + 1 < content.Length then
                i <- i + 2
        elif c = '\'' || c = '"' || c = '`' then
            let tokenLine = line
            let quote = c
            let start = i
            advanceOne ()
            let mutable closed = false
            while i < content.Length && not closed do
                if content.[i] = '\\' then
                    advanceOne ()
                    if i < content.Length then advanceOne ()
                elif content.[i] = quote then
                    advanceOne ()
                    closed <- true
                else
                    advanceOne ()
            addToken start i tokenLine
        elif isIdentifierStart c then
            let tokenLine = line
            let start = i
            advanceOne ()
            while i < content.Length && isIdentifierPart content.[i] do
                advanceOne ()
            addToken start i tokenLine
        else
            let tokenLine = line
            let start = i
            let twoCharacter =
                if i + 1 < content.Length then content.Substring(i, 2) else ""
            if twoCharacter = "?." || twoCharacter = "=>" || twoCharacter = "==" ||
               twoCharacter = "!=" || twoCharacter = "&&" || twoCharacter = "||" ||
               twoCharacter = "??" || twoCharacter = "++" || twoCharacter = "--" then
                i <- i + 2
            else
                advanceOne ()
            addToken start i tokenLine

    tokens.ToArray()

let findRawFetchCallLines (content: string) (fileName: string) =
    let tokens = tokenize content
    let count = tokens.Length
    let matchingParens = Array.create count -1
    let stack = Stack<int>()

    for i = 0 to count - 1 do
        if tokens.[i].Text = "(" then
            stack.Push i
        elif tokens.[i].Text = ")" && stack.Count > 0 then
            let opening = stack.Pop()
            matchingParens.[opening] <- i
            matchingParens.[i] <- opening

    let isCallOpening index =
        index < count
        && (tokens.[index].Text = "("
            || (tokens.[index].Text = "?."
                && index + 1 < count
                && tokens.[index + 1].Text = "("))

    let lines = ResizeArray<int>()

    for i = 0 to count - 1 do
        let mutable expressionEnd = -1

        if tokens.[i].Text = "fetch"
           && (i = 0 || (tokens.[i - 1].Text <> "." && tokens.[i - 1].Text <> "?.")) then
            expressionEnd <- i
        elif i + 2 < count
             && tokens.[i].Text = "globalThis"
             && tokens.[i + 1].Text = "."
             && tokens.[i + 2].Text = "fetch"
             && (i = 0 || (tokens.[i - 1].Text <> "." && tokens.[i - 1].Text <> "?.")) then
            expressionEnd <- i + 2

        if expressionEnd >= 0 then
            let mutable expanded = true
            while expanded do
                expanded <- false

                // Accept parentheses and non-null assertions around the callee.
                if expressionEnd + 1 < count && tokens.[expressionEnd + 1].Text = "!" then
                    expressionEnd <- expressionEnd + 1
                    expanded <- true

                if i > 0
                   && tokens.[i - 1].Text = "("
                   && matchingParens.[i - 1] = expressionEnd + 1 then
                    expressionEnd <- expressionEnd + 1
                    expanded <- true

            if isCallOpening (expressionEnd + 1) then
                lines.Add(tokens.[i].Line)

    lines.ToArray()

let findRawFetchCallLinesWithDefault (content: string) =
    findRawFetchCallLines content "source.ts"

let private isSourceFile (path: string) =
    let extension = Path.GetExtension(path).ToLowerInvariant()
    [ ".ts"; ".tsx"; ".js"; ".jsx"; ".mts"; ".cts"; ".mjs"; ".cjs" ]
    |> List.contains extension

let private normalizedPath (path: string) =
    path.Replace('\\', '/')

let private isAllowedCallsite (relativePath: string) line =
    let path = normalizedPath relativePath
    allowedRawFetchCallsites
    |> List.exists (fun (plugin, source, allowedLine) ->
        line = allowedLine
        && path.Contains("/extensions/" + plugin + "/", StringComparison.Ordinal)
        && path.EndsWith("/" + plugin + "/" + source, StringComparison.Ordinal))

let private collectFiles root =
    if Directory.Exists root then
        Directory.EnumerateFiles(root, "*", SearchOption.AllDirectories)
        |> Seq.filter isSourceFile
    else
        Seq.empty

let main () =
    let root = Directory.GetCurrentDirectory()
    let findings = ResizeArray<string>()

    for sourceRoot in sourceRoots do
        let absoluteRoot = Path.Combine(root, sourceRoot)
        for filePath in collectFiles absoluteRoot do
            let content = File.ReadAllText(filePath)
            let relativePath =
                Path.GetRelativePath(root, filePath)
                |> normalizedPath

            for line in findRawFetchCallLines content relativePath do
                if not (isAllowedCallsite relativePath line) then
                    findings.Add($"{relativePath}:{line}")

    if findings.Count > 0 then
        Console.Error.WriteLine("Found raw fetch() usage in channel/plugin runtime sources outside allowlist:")
        findings
        |> Seq.distinct
        |> Seq.sort
        |> Seq.iter Console.Error.WriteLine
        Console.Error.WriteLine("Use fetchWithSsrFGuard() or existing channel/plugin SDK wrappers for network calls.")
        1
    else
        0

[<EntryPoint>]
let entryPoint _ =
    main ()
