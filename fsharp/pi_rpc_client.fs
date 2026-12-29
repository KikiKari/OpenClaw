// abstraction-provenance: {"artifact_sha256": "82dfc67aa48cb865d06da93dd4ec3fd11b46d4bbef211b78296bca044f97c93e", "source_sha256": "f14dd07801a5f5f6a495d9b6bc1d89254824016634afc3ae56166d3306dda47b", "target_language": "fsharp"}
// pi_rpc_client.go — portiert nach fsharp
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/pi_rpc_client.go
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

namespace Main

open System
open System.Collections.Concurrent
open System.Diagnostics
open System.IO
open System.Runtime.InteropServices
open System.Text
open System.Text.Json
open System.Text.Json.Serialization
open System.Threading
open System.Threading.Tasks

type docsPiClientOptions =
    { SystemPrompt: string
      Thinking: string }

type docsPiCommand =
    { Executable: string
      Args: string array }

type private piEvent =
    { Type: string
      Raw: string }

[<AllowNullLiteral>]
type private RpcResponse() =
    [<JsonPropertyName("id")>]
    member val Id = "" with get, set

    [<JsonPropertyName("type")>]
    member val Type = "" with get, set

    [<JsonPropertyName("command")>]
    member val Command = "" with get, set

    [<JsonPropertyName("success")>]
    member val Success = false with get, set

    [<JsonPropertyName("error")>]
    member val Error = "" with get, set

[<AllowNullLiteral>]
type private AgentMessage() =
    [<JsonPropertyName("role")>]
    member val Role = "" with get, set

    [<JsonPropertyName("content")>]
    member val Content: JsonElement = Unchecked.defaultof<JsonElement> with get, set

    [<JsonPropertyName("stopReason")>]
    member val StopReason = "" with get, set

    [<JsonPropertyName("errorMessage")>]
    member val ErrorMessage = "" with get, set

[<AllowNullLiteral>]
type private AgentEndPayload() =
    [<JsonPropertyName("type")>]
    member val Type = "" with get, set

    [<JsonPropertyName("messages")>]
    member val Messages: AgentMessage array = null with get, set

[<AllowNullLiteral>]
type private ContentBlock() =
    [<JsonPropertyName("type")>]
    member val Type = "" with get, set

    [<JsonPropertyName("text")>]
    member val Text = "" with get, set

module PiRpcClient =
    let private jsonOptions =
        JsonSerializerOptions(PropertyNameCaseInsensitive = true)

    let private getDocsPiAgentDir () =
        let cacheDir =
            try
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData)
                |> fun path ->
                    if String.IsNullOrWhiteSpace(path) then Path.GetTempPath() else path
            with _ ->
                Path.GetTempPath()

        let dir = Path.Combine(cacheDir, "openclaw", "docs-i18n", "agent")
        Directory.CreateDirectory(dir) |> ignore
        dir

    let private resolveDocsPiAgentDir () =
        let overrideDir = Environment.GetEnvironmentVariable("PI_CODING_AGENT_DIR")
        if not (String.IsNullOrWhiteSpace(overrideDir)) then
            Directory.CreateDirectory(overrideDir) |> ignore
            overrideDir
        else
            getDocsPiAgentDir ()

    let private isTerminalPiStopReason (stopReason: string) =
        match if isNull stopReason then "" else stopReason.Trim().ToLowerInvariant() with
        | "error"
        | "terminated"
        | "cancelled"
        | "canceled"
        | "aborted" -> true
        | _ -> false

    let private previewPiAssistantText (text: string) =
        let trimmed =
            if isNull text then ""
            else
                text.Trim()
                    .Replace("\n", " ")
                    .Split([| ' '; '\t'; '\r'; '\n'; '\f'; '\v' |], StringSplitOptions.RemoveEmptyEntries)
                |> String.concat " "

        if trimmed.Length <= 160 then
            trimmed
        else
            trimmed.Substring(0, 160) + "..."

    let private formatPiAgentError (message: AgentMessage) (assistantText: string) =
        let parts = ResizeArray<string>()

        if not (String.IsNullOrWhiteSpace(message.ErrorMessage)) then
            parts.Add(message.ErrorMessage.Trim())

        if not (String.IsNullOrWhiteSpace(message.StopReason)) then
            parts.Add("stopReason=" + message.StopReason.Trim())

        let preview = previewPiAssistantText assistantText
        if preview <> "" then
            parts.Add("assistant=" + preview)

        if parts.Count = 0 then
            parts.Add("unknown error")

        Exception("pi error: " + String.Join("; ", parts))

    let private extractContentText (content: JsonElement) =
        match content.ValueKind with
        | JsonValueKind.Undefined
        | JsonValueKind.Null -> ""
        | JsonValueKind.String -> content.GetString()
        | JsonValueKind.Array ->
            content.EnumerateArray()
            |> Seq.choose (fun block ->
                if block.ValueKind = JsonValueKind.Object
                   && block.TryGetProperty("type", &Unchecked.defaultof<JsonElement>) then
                    let mutable blockType = Unchecked.defaultof<JsonElement>
                    let mutable blockText = Unchecked.defaultof<JsonElement>

                    if block.TryGetProperty("type", &blockType)
                       && blockType.ValueKind = JsonValueKind.String
                       && blockType.GetString() = "text"
                       && block.TryGetProperty("text", &blockText)
                       && blockText.ValueKind = JsonValueKind.String then
                        let text = blockText.GetString()
                        if String.IsNullOrEmpty(text) then None else Some text
                    else
                        None
                else
                    None)
            |> String.concat ""
        | _ ->
            raise (JsonException("content must be a string or an array of content blocks"))

    let private extractTranslationResult (raw: string) =
        let payload = JsonSerializer.Deserialize<AgentEndPayload>(raw, jsonOptions)

        if isNull payload then
            raise (JsonException("invalid agent_end payload"))

        let messages = if isNull payload.Messages then [||] else payload.Messages

        messages
        |> Array.rev
        |> Array.tryFind (fun message -> not (isNull message) && message.Role = "assistant")
        |> function
            | None -> raise (Exception("assistant message not found"))
            | Some message ->
                let text =
                    try
                        extractContentText message.Content
                    with _ ->
                        ""

                if not (String.IsNullOrEmpty(message.ErrorMessage))
                   || isTerminalPiStopReason message.StopReason then
                    raise (formatPiAgentError message text)

                extractContentText message.Content

    let private decodeRpcResponse (raw: string) =
        let response = JsonSerializer.Deserialize<RpcResponse>(raw, jsonOptions)
        if isNull response then raise (JsonException("invalid RPC response"))
        response

    [<DllImport("libc", EntryPoint = "kill", SetLastError = true)>]
    extern int private killProcess(int pid, int signal)

    type docsPiClient private (process: Process, stdin: Stream, events: BlockingCollection<piEvent>, closed: CancellationTokenSource) =
        let stderr = StringBuilder()
        let stderrLock = obj ()
        let promptLock = obj ()
        let mutable requestId = 0L
        let mutable closeStarted = 0

        do
            Task.Run(fun () ->
                try
                    let text = process.StandardError.ReadToEnd()
                    lock stderrLock (fun () -> stderr.Append(text) |> ignore)
                with _ -> ())
            |> ignore

            Task.Run(fun () ->
                try
                    let mutable reading = true
                    while reading && not closed.IsCancellationRequested do
                        let line = process.StandardOutput.ReadLine()
                        if isNull line then
                            reading <- false
                        else
                            let trimmed = line.Trim()
                            if trimmed <> "" then
                                try
                                    use document = JsonDocument.Parse(trimmed)
                                    let mutable typeElement = Unchecked.defaultof<JsonElement>
                                    if document.RootElement.ValueKind = JsonValueKind.Object
                                       && document.RootElement.TryGetProperty("type", &typeElement)
                                       && typeElement.ValueKind = JsonValueKind.String then
                                        let eventType = typeElement.GetString()
                                        if not (String.IsNullOrEmpty(eventType)) then
                                            try
                                                events.Add(
                                                    { Type = eventType
                                                      Raw = trimmed },
                                                    closed.Token
                                                )
                                            with
                                            | :? OperationCanceledException -> reading <- false
                                            | :? InvalidOperationException -> reading <- false
                                with _ ->
                                    ()
                with _ ->
                    ()
                finally
                    try
                        events.CompleteAdding()
                    with _ ->
                        ())
            |> ignore

        member _.Prompt(ctx: CancellationToken, message: string) =
            lock promptLock (fun () ->
                let id = Interlocked.Increment(&requestId)
                let command =
                    {| ``type`` = "prompt"
                       id = sprintf "req-%d" id
                       message = message |}
                let payload = JsonSerializer.Serialize(command, jsonOptions) + "\n"
                let bytes = Encoding.UTF8.GetBytes(payload)
                stdin.Write(bytes, 0, bytes.Length)
                stdin.Flush()

                let linked = CancellationTokenSource.CreateLinkedTokenSource(ctx, closed.Token)
                try
                    let mutable result: string option = None
                    while result.IsNone do
                        try
                            let event = events.Take(linked.Token)
                            if event.Type = "response" then
                                let response = decodeRpcResponse event.Raw
                                if not response.Success then
                                    if String.IsNullOrWhiteSpace(response.Error) then
                                        raise (Exception("pi prompt failed"))
                                    else
                                        raise (Exception(response.Error.Trim()))
                            elif event.Type = "agent_end" then
                                result <- Some(extractTranslationResult event.Raw)
                        with
                        | :? OperationCanceledException ->
                            if ctx.IsCancellationRequested then
                                raise (OperationCanceledException(ctx))
                            else
                                raise (Exception("pi process closed"))
                        | :? InvalidOperationException ->
                            raise (Exception("pi event stream closed"))

                    result.Value
                finally
                    linked.Dispose())

        member _.Stderr() =
            lock stderrLock (fun () -> stderr.ToString())

        member _.Close() =
            if Interlocked.Exchange(&closeStarted, 1) = 0 then
                closed.Cancel()

                try
                    stdin.Close()
                with _ ->
                    ()

                try
                    if not process.HasExited then
                        if OperatingSystem.IsWindows() then
                            process.CloseMainWindow() |> ignore
                        else
                            killProcess(process.Id, 15) |> ignore
                with _ ->
                    ()

                try
                    if not (process.WaitForExit(2000)) then
                        process.Kill()
                        process.WaitForExit()
                with _ ->
                    ()

            ()

    let startDocsPiClient (ctx: CancellationToken) (options: docsPiClientOptions) =
        let command = resolveDocsPiCommand ctx

        let args = ResizeArray<string>(command.Args)
        args.Add("--mode")
        args.Add("rpc")

        let provider = docsPiProviderArg()
        if not (String.IsNullOrEmpty(provider)) && not (docsPiOmitProvider()) then
            args.Add("--provider")
            args.Add(provider)

        args.Add("--model")
        args.Add(docsPiModelRef())
        args.Add("--thinking")
        args.Add(options.Thinking)
        args.Add("--no-session")

        if not (String.IsNullOrWhiteSpace(options.SystemPrompt)) then
            args.Add("--system-prompt")
            args.Add(options.SystemPrompt)

        let startInfo = ProcessStartInfo()
        startInfo.FileName <- command.Executable
        startInfo.UseShellExecute <- false
        startInfo.RedirectStandardInput <- true
        startInfo.RedirectStandardOutput <- true
        startInfo.RedirectStandardError <- true
        for arg in args do
            startInfo.ArgumentList.Add(arg)

        startInfo.Environment["PI_CODING_AGENT_DIR"] <- resolveDocsPiAgentDir ()

        let process = new Process()
        process.StartInfo <- startInfo

        if not (process.Start()) then
            process.Dispose()
            raise (Exception("failed to start pi process"))

        new docsPiClient(
            process,
            process.StandardInput.BaseStream,
            new BlockingCollection<piEvent>(256),
            new CancellationTokenSource()
        )
