// abstraction-provenance: {"artifact_sha256": "92915d2d2184329335a688c083638dbf010863299f10e64e74f70cbdc538bc6e", "source_sha256": "0b3b4e977484499686a551fd17362105a07e941ccf1ee3c89f3678f47a91415e", "target_language": "fsharp"}
// github_publisher.py — portiert nach fsharp
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/github_publisher.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

module GithubPublisher

open System
open System.Collections.Generic
open System.Diagnostics
open System.IO
open System.Net
open System.Net.Http
open System.Security.Cryptography
open System.Text
open System.Text.Json
open System.Text.Json.Nodes
open System.Text.RegularExpressions

let LANGUAGES =
    set
        [ "perl5"; "powershell"; "perl6"; "tcl"; "javascript"; "ruby"; "python"
          "lua"; "shell"; "go"; "java"; "c"; "cpp"; "php"; "fsharp"; "css" ]

type HttpStatusException(statusCode: int) =
    inherit Exception(sprintf "HTTP request failed with status %d" statusCode)
    member _.StatusCode = statusCode

type Opener = HttpRequestMessage -> int -> JsonNode

let private logger = TraceSource("GithubPublisher")

let private getOrCreate (state: IDictionary<string, obj>) key (factory: unit -> 'T) =
    match state.TryGetValue(key) with
    | true, value -> value
    | false, _ ->
        let value = factory ()
        state.[key] <- box value
        box value

let private asString (value: obj) =
    match value with
    | :? string as text -> text
    | _ -> ""

let private getNodeString (node: JsonNode) key =
    if isNull node then ""
    else
        let child = node.[key]
        if isNull child then "" else child.GetValue<string>()

let private asDictionary<'T> (value: obj) =
    match value with
    | :? IDictionary<string, 'T> as dictionary -> Some dictionary
    | _ -> None

let private sha256Bytes (data: byte array) =
    SHA256.HashData(data) |> Convert.ToHexString |> fun value -> value.ToLowerInvariant()

let private httpOpen: Opener =
    fun request timeoutSeconds ->
        use client = new HttpClient()
        client.Timeout <- TimeSpan.FromSeconds(float timeoutSeconds)
        use response = client.Send(request)
        if not response.IsSuccessStatusCode then
            raise (HttpStatusException(int response.StatusCode))
        let content = response.Content.ReadAsStringAsync().GetAwaiter().GetResult()
        JsonNode.Parse(content)

let private runPythonEnqueue modulePath sha =
    let startInfo = ProcessStartInfo()
    startInfo.FileName <- "python"
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardOutput <- true
    startInfo.RedirectStandardError <- true
    startInfo.ArgumentList.Add("-c")
    startInfo.ArgumentList.Add(
        "import importlib.util,sys; s=importlib.util.spec_from_file_location('abstractions_observation_queue',sys.argv[1]); m=importlib.util.module_from_spec(s); s.loader.exec_module(m); m.enqueue('KikiKari/OpenClaw',sys.argv[2],'gateway1-abstractions')"
    )
    startInfo.ArgumentList.Add(modulePath)
    startInfo.ArgumentList.Add(sha)
    use process = Process.Start(startInfo)
    process.WaitForExit()
    if process.ExitCode <> 0 then
        raise (InvalidOperationException("observer enqueue failed"))

let flush_observer_outbox (state: IDictionary<string, obj>) (save: IDictionary<string, obj> -> unit) =
    let value = getOrCreate state "observer_commit_outbox" (fun () -> ResizeArray<string>())
    let pending =
        match value with
        | :? ResizeArray<string> as items -> items
        | _ -> raise (InvalidOperationException("invalid observer outbox"))

    if pending.Count = 0 then
        true
    else
        let modulePath =
            Path.Combine(
                AppContext.BaseDirectory,
                "..",
                "..",
                "..",
                "..",
                "work",
                "abstractions-observer",
                "observation_queue.py"
            )
            |> Path.GetFullPath

        try
            if not (File.Exists(modulePath)) then
                false
            else
                while pending.Count > 0 do
                    runPythonEnqueue modulePath pending.[0]
                    pending.RemoveAt(0)
                    save state
                true
        with
        | :? IOException
        | :? ArgumentException
        | :? InvalidOperationException
        | :? System.ComponentModel.Win32Exception
        | :? System.Data.Common.DbException -> false

let remember_publication (response: JsonNode) (state: IDictionary<string, obj>) (save: IDictionary<string, obj> -> unit) =
    let sha =
        if isNull response || isNull response.["commit"] then ""
        else getNodeString response.["commit"] "sha"

    if not (Regex.IsMatch(sha, "^[0-9a-f]{40}$")) then
        raise (InvalidOperationException("missing publication commit"))

    let value = getOrCreate state "observer_commit_outbox" (fun () -> ResizeArray<string>())
    let pending =
        match value with
        | :? ResizeArray<string> as items -> items
        | _ -> raise (InvalidOperationException("invalid observer outbox"))

    if not (pending.Contains(sha)) then
        pending.Add(sha)
        save state

    flush_observer_outbox state save

let private request (headers: IDictionary<string, string>) url methodName body =
    let result = new HttpRequestMessage(new HttpMethod(methodName), url)
    for KeyValue(key, value) in headers do
        result.Headers.TryAddWithoutValidation(key, value) |> ignore
    if not (isNull body) then
        result.Content <- new ByteArrayContent(body)
        result.Content.Headers.ContentType <- System.Net.Http.Headers.MediaTypeHeaderValue("application/json")
    result

let private encodePath (value: string) =
    Uri.EscapeDataString(value).Replace("%2F", "/", StringComparison.OrdinalIgnoreCase)

let reconcile_uncertain
    (state: IDictionary<string, obj>)
    (save: IDictionary<string, obj> -> unit)
    (headers: IDictionary<string, string>)
    (opener: Opener)
    =
    let value = getOrCreate state "observer_uncertain_publications" (fun () -> Dictionary<string, string>())
    let pending =
        match value with
        | :? IDictionary<string, string> as items -> items
        | _ -> raise (InvalidOperationException("invalid uncertain publications"))

    let baseUrl = "https://api.github.com/repos/KikiKari/OpenClaw/"

    for name, digest in pending |> Seq.map (fun pair -> pair.Key, pair.Value) |> Seq.toArray do
        try
            let query =
                "sha=gateway1-abstractions&path="
                + Uri.EscapeDataString(name)
                + "&per_page=1"

            let commitsRequest = request headers (baseUrl + "commits?" + query) "GET" null
            let commits = opener commitsRequest 60

            if not (isNull commits) && commits.AsArray().Count > 0 then
                let sha = getNodeString commits.[0] "sha"

                if Regex.IsMatch(sha, "^[0-9a-f]{40}$") then
                    let url =
                        baseUrl
                        + "contents/"
                        + encodePath name
                        + "?ref="
                        + sha

                    let item = opener (request headers url "GET" null) 60

                    if getNodeString item "encoding" = "base64" then
                        let content = getNodeString item "content"
                        let data = Convert.FromBase64String(content)

                        if sha256Bytes data = digest then
                            let receipt = JsonNode.Parse(sprintf """{"commit":{"sha":"%s"}}""" sha)
                            remember_publication receipt state save |> ignore
                            pending.Remove(name) |> ignore
                            save state
        with
        | :? IOException
        | :? FormatException
        | :? InvalidOperationException
        | :? KeyNotFoundException
        | :? HttpRequestException
        | :? HttpStatusException -> ()

let mark_uncertain name digest (state: IDictionary<string, obj>) (save: IDictionary<string, obj> -> unit) =
    let value = getOrCreate state "observer_uncertain_publications" (fun () -> Dictionary<string, string>())
    let markers =
        match value with
        | :? IDictionary<string, string> as items -> items
        | _ -> raise (InvalidOperationException("invalid uncertain publications"))

    match markers.TryGetValue(name) with
    | true, previous when previous <> digest ->
        raise (InvalidOperationException("previous publication result remains unknown"))
    | _ ->
        markers.[name] <- digest
        save state

let clear_uncertain name (state: IDictionary<string, obj>) (save: IDictionary<string, obj> -> unit) =
    let value = getOrCreate state "observer_uncertain_publications" (fun () -> Dictionary<string, string>())
    match value with
    | :? IDictionary<string, string> as markers -> markers.Remove(name) |> ignore
    | _ -> raise (InvalidOperationException("invalid uncertain publications"))
    save state

let private runGit arguments timeoutSeconds =
    let startInfo = ProcessStartInfo()
    startInfo.FileName <- "git"
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardOutput <- true
    startInfo.RedirectStandardError <- true
    startInfo.Timeout <- timeoutSeconds * 1000
    for argument in arguments do
        startInfo.ArgumentList.Add(argument)
    use process = Process.Start(startInfo)
    let output = process.StandardOutput.ReadToEnd()
    process.WaitForExit()
    if process.ExitCode <> 0 then
        raise (InvalidOperationException("git command failed"))
    output

let synchronize_checkout (root: string) (remote: string) (branch: string) =
    let rootPath = Path.GetFullPath(root)

    if not (Directory.Exists(rootPath)) then
        raise (DirectoryNotFoundException(rootPath))

    let temporary = Path.Combine(Path.GetTempPath(), "abstractions-snapshot-" + Guid.NewGuid().ToString("N"))
    Directory.CreateDirectory(temporary) |> ignore

    try
        let snapshot = Path.Combine(temporary, "repo")

        runGit
            [ "clone"; "--quiet"; "--depth=1"; "--single-branch"; "--branch"; branch; "--"; remote; snapshot ]
            300
        |> ignore

        let revision =
            runGit [ "-C"; snapshot; "rev-parse"; "HEAD" ] 30
            |> fun value -> value.Trim()

        let counts = Dictionary<string, int>()

        for language in LANGUAGES |> Seq.sort do
            let source = Path.Combine(snapshot, language)
            let target = Path.Combine(rootPath, language)

            if File.Exists(source) || (Directory.Exists(source) && (File.GetAttributes(source) &&& FileAttributes.ReparsePoint) <> enum 0) then
                raise (InvalidOperationException("language directory is a symlink"))

            if Directory.Exists(source) && (File.GetAttributes(source) &&& FileAttributes.ReparsePoint) <> enum 0 then
                raise (InvalidOperationException("language directory is a symlink"))

            if File.Exists(source) then
                raise (InvalidOperationException("invalid remote language directory"))

            if Directory.Exists(source) && not (Directory.Exists(source)) then
                raise (InvalidOperationException("invalid remote language directory"))

            if File.Exists(target) && (File.GetAttributes(target) &&& FileAttributes.ReparsePoint) <> enum 0 then
                raise (InvalidOperationException("language directory is a symlink"))

            if Directory.Exists(target) && (File.GetAttributes(target) &&& FileAttributes.ReparsePoint) <> enum 0 then
                raise (InvalidOperationException("language directory is a symlink"))

            if not (Directory.Exists(target)) then
                Directory.CreateDirectory(target) |> ignore

            let known =
                Directory.EnumerateFiles(target)
                |> Seq.filter (fun path ->
                    (File.GetAttributes(path) &&& FileAttributes.ReparsePoint) = enum 0)
                |> Seq.map (File.ReadAllBytes >> sha256Bytes)
                |> Set.ofSeq

            let files =
                if Directory.Exists(source) then
                    Directory.EnumerateFileSystemEntries(source) |> Seq.sort |> Seq.toArray
                else
                    [||]

            if files
               |> Array.exists (fun path ->
                   not (File.Exists(path))
                   || (File.GetAttributes(path) &&& FileAttributes.ReparsePoint) <> enum 0) then
                raise (InvalidOperationException("invalid remote abstraction"))

            counts.[language] <- files.Length
            let mutable known = known

            for item in files do
                let data = File.ReadAllBytes(item)
                let digest = sha256Bytes data

                if not (known.Contains(digest)) then
                    let mutable destination = Path.Combine(target, Path.GetFileName(item))

                    if File.Exists(destination) || Directory.Exists(destination) then
                        let stem = Path.GetFileNameWithoutExtension(item)
                        let extension = Path.GetExtension(item)
                        destination <- Path.Combine(target, stem + "__pool_" + digest + extension)

                    try
                        use output = new FileStream(destination, FileMode.CreateNew, FileAccess.Write, FileShare.None)
                        output.Write(data, 0, data.Length)
                    with :? IOException ->
                        if not (File.Exists(destination))
                           || (File.GetAttributes(destination) &&& FileAttributes.ReparsePoint) <> enum 0
                           || File.ReadAllBytes(destination) <> data then
                            raise (InvalidOperationException("local abstraction conflict"))

                    known <- known.Add(digest)

        revision, counts
    finally
        try
            Directory.Delete(temporary, true)
        with _ ->
            ()

let update_status_counts (path: string) (revision: string) (counts: IDictionary<string, int>) =
    let text = File.ReadAllText(path, Encoding.UTF8)

    let rows = ResizeArray<string>()
    rows.Add("## Bestand")
    rows.Add("")
    rows.Add(sprintf "GitHub-Stand: `%s`" revision)
    rows.Add("")
    rows.Add("| Zielsprache | Dateien |")
    rows.Add("|---|---:|")

    for language in LANGUAGES |> Seq.sort do
        rows.Add(sprintf "| %s | %d |" language counts.[language])

    let total = counts.Values |> Seq.sum
    rows.Add(sprintf "| **gesamt** | **%d** |" total)
    rows.Add("")
    rows.Add("")

    let pattern = "(?ms)^## Bestand\n.*?(?=^## (?:Geladene )?Quellen\n)"
    let mutable replaced = false

    let updated =
        Regex.Replace(
            text,
            pattern,
            MatchEvaluator(fun _ ->
                replaced <- true
                String.Join("\n", rows)),
            1
        )

    if not replaced then
        raise (InvalidOperationException("status inventory section missing"))

    File.WriteAllText(path, updated, Encoding.UTF8)

let preserve_status_model_section (localData: byte array) (remoteData: byte array) =
    let local = Encoding.UTF8.GetString(localData)
    let remote = Encoding.UTF8.GetString(remoteData)
    let pattern = "(?ms)^## Modellphasen und Node-Zuordnung\\s*\\n.*?(?=^## |\\z)"
    let section = Regex.Match(remote, pattern)

    if not section.Success then
        localData
    else
        let mutable replaced = false
        let updated =
            Regex.Replace(
                local,
                pattern,
                MatchEvaluator(fun _ ->
                    replaced <- true
                    section.Value),
                1
            )

        let finalText =
            if replaced then updated
            else local.TrimEnd() + "\n\n" + section.Value

        Encoding.UTF8.GetBytes(finalText)

let queue_artifact (state: IDictionary<string, obj>) (root: string) (path: string) =
    let rootPath = Path.GetFullPath(root)
    let artifactPath = Path.GetFullPath(path)

    if File.Exists(path) && (File.GetAttributes(path) &&& FileAttributes.ReparsePoint) <> enum 0 then
        raise (InvalidOperationException("artifact must not be a symlink"))

    let relative = Path.GetRelativePath(rootPath, artifactPath).Replace('\\', '/')

    if relative = ".." || relative.StartsWith("../", StringComparison.Ordinal) || Path.IsPathRooted(relative) then
        raise (InvalidOperationException("artifact is outside a language directory"))

    let firstPart = relative.Split('/').[0]

    if relative <> "STATUS.md" && not (LANGUAGES.Contains(firstPart)) then
        raise (InvalidOperationException("artifact is outside a language directory"))

    let value = getOrCreate state "ausstehende_veroeffentlichungen" (fun () -> Dictionary<string, string>())
    match value with
    | :? IDictionary<string, string> as pending ->
        pending.[relative] <- File.ReadAllBytes(artifactPath) |> sha256Bytes
    | _ -> raise (InvalidOperationException("invalid publication queue"))

let publish_pending
    (root: string)
    (state: IDictionary<string, obj>)
    (save: IDictionary<string, obj> -> unit)
    (token: string)
    (opener: Opener option)
    (sync: (string -> string * IDictionary<string, int>) option)
    =
    flush_observer_outbox state save |> ignore

    let pendingValue =
        match state.TryGetValue("ausstehende_veroeffentlichungen") with
        | true, value -> value
        | _ -> box (Dictionary<string, string>())

    let pending =
        match pendingValue with
        | :? IDictionary<string, string> as items -> items
        | _ -> raise (InvalidOperationException("invalid publication queue"))

    let uncertain =
        match state.TryGetValue("observer_uncertain_publications") with
        | true, value ->
            match value with
            | :? IDictionary<string, string> as items -> items.Count > 0
            | _ -> true
        | _ -> false

    if pending.Count = 0 && sync.IsNone && not uncertain then
        true
    elif String.IsNullOrWhiteSpace(token) then
        false
    else
        let rootPath = Path.GetFullPath(root)
        let headers = Dictionary<string, string>()
        headers.["Authorization"] <- "Bearer " + token.Trim()
        headers.["Accept"] <- "application/vnd.github+json"
        headers.["X-GitHub-Api-Version"] <- "2022-11-28"
        headers.["User-Agent"] <- "abstractions-manager"

        let opener = defaultArg opener httpOpen
        reconcile_uncertain state save headers opener

        let mutable success = true
        let mutable synced = false
        let entries =
            pending
            |> Seq.map (fun pair -> pair.Key, pair.Value)
            |> Seq.sortBy (fun (name, _) -> name = "STATUS.md")
            |> Seq.toArray

        for name, initialExpected in entries do
            try
                let path = Path.Combine(rootPath, name)

                if File.Exists(path) && (File.GetAttributes(path) &&& FileAttributes.ReparsePoint) <> enum 0 then
                    raise (InvalidOperationException("invalid queued path"))

                let resolved = Path.GetFullPath(path)
                let relative = Path.GetRelativePath(rootPath, resolved).Replace('\\', '/')

                if relative <> name || not (File.Exists(path)) then
                    raise (InvalidOperationException("invalid queued path"))

                let mutable data = File.ReadAllBytes(path)
                let mutable expected = initialExpected

                if sha256Bytes data <> expected then
                    raise (InvalidOperationException("queued artifact changed"))

                if name = "STATUS.md" && sync.IsSome then
                    if not success then
                        raise (InvalidOperationException("artifact publication incomplete"))

                    let revision, counts = sync.Value rootPath
                    synced <- true
                    update_status_counts path revision counts
                    data <- File.ReadAllBytes(path)
                    expected <- sha256Bytes data
                    pending.[name] <- expected
                    save state

                let lookup remoteName =
                    let endpoint =
                        "https://api.github.com/repos/KikiKari/OpenClaw/contents/"
                        + encodePath remoteName

                    let requestMessage =
                        request headers (endpoint + "?ref=gateway1-abstractions") "GET" null

                    try
                        endpoint, opener requestMessage 60
                    with
                    | HttpStatusException(404) -> endpoint, null

                let same (existing: JsonNode) =
                    not (isNull existing)
                    && getNodeString existing "encoding" = "base64"
                    && Convert.FromBase64String(getNodeString existing "content") = data

                let mutable endpoint, existing = lookup name

                if name = "STATUS.md"
                   && not (isNull existing)
                   && getNodeString existing "encoding" = "base64" then
                    let merged =
                        preserve_status_model_section data (Convert.FromBase64String(getNodeString existing "content"))

                    if merged <> data then
                        File.WriteAllBytes(path, merged)
                        data <- merged
                        expected <- sha256Bytes data
                        pending.[name] <- expected
                        save state

                if name = "STATUS.md" && not (isNull existing) && not (same existing) then
                    let sha = getNodeString existing "sha"

                    if String.IsNullOrEmpty(sha) then
                        raise (InvalidOperationException("missing remote status version"))

                    let body =
                        JsonSerializer.SerializeToUtf8Bytes(
                            dict
                                [ "message", box "Update abstraction status"
                                  "branch", box "gateway1-abstractions"
                                  "content", box (Convert.ToBase64String(data))
                                  "sha", box sha ]
                        )

                    mark_uncertain name expected state save
                    let receipt = opener (request headers endpoint "PUT" body) 60
                    remember_publication receipt state save |> ignore
                    clear_uncertain name state save
                elif not (isNull existing) && not (same existing) then
                    let candidate = name
                    let directory = Path.GetDirectoryName(candidate)
                    let stem = Path.GetFileNameWithoutExtension(candidate)
                    let extension = Path.GetExtension(candidate)
                    let alternate =
                        (if String.IsNullOrEmpty(directory) then "" else directory.Replace('\\', '/') + "/")
                        + stem
                        + "_"
                        + expected.Substring(0, 12)
                        + extension

                    endpoint, existing <- lookup alternate

                    if not (isNull existing) && not (same existing) then
                        raise (InvalidOperationException("remote artifact conflict"))

                if isNull existing then
                    let publishedName =
                        endpoint.Substring(endpoint.IndexOf("/contents/", StringComparison.Ordinal) + 10)
                        |> Uri.UnescapeDataString

                    let body =
                        JsonSerializer.SerializeToUtf8Bytes(
                            dict
                                [ "message", box "Publish script abstraction"
                                  "branch", box "gateway1-abstractions"
                                  "content", box (Convert.ToBase64String(data)) ]
                        )

                    mark_uncertain publishedName expected state save
                    let receipt = opener (request headers endpoint "PUT" body) 60
                    remember_publication receipt state save |> ignore
                    clear_uncertain publishedName state save

                pending.Remove(name) |> ignore
                save state
            with error ->
                match error with
                | :? IOException
                | :? InvalidOperationException
                | :? ArgumentException
                | :? KeyNotFoundException
                | :? HttpRequestException
                | :? HttpStatusException
                | :? System.Diagnostics.ProcessException ->
                    logger.TraceEvent(
                        TraceEventType.Warning,
                        0,
                        sprintf "Publication failed for %s (%s)" name (error.GetType().Name)
                    )
                    success <- false
                | _ -> reraise ()

        if sync.IsSome && not synced then
            try
                sync.Value rootPath |> ignore
            with
            | :? IOException
            | :? InvalidOperationException
            | :? System.Diagnostics.ProcessException -> success <- false

        success
