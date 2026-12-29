// abstraction-provenance: {"artifact_sha256": "b6526e711bd61edda4a4bc5f3979b0fb669cd754680af2d24dfa6985aa0b1cac", "source_sha256": "601a359ab9844f73b89e1e955e7b86d167e2f656a69150775789ece8be93b965", "target_language": "fsharp"}
// tiktok-get-stream.js — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/tiktok-live/scripts/tiktok-get-stream.js
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.Globalization
open System.IO
open System.Text.Json
open System.Text.RegularExpressions
open System.Threading
open System.Threading.Tasks
open Microsoft.Playwright

type StreamItem =
    {
        url: string
        ``type``: string
        timestamp: string
    }

let timestamp () =
    DateTime.UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'", CultureInfo.InvariantCulture)

let jsonOptions = JsonSerializerOptions(WriteIndented = true)

let writeJsonToError value =
    Console.Error.WriteLine(JsonSerializer.Serialize(value))

let writeJsonToOutput value =
    Console.Out.WriteLine(JsonSerializer.Serialize(value, jsonOptions))

let parseJsonIsLive (text: string) =
    try
        use document = JsonDocument.Parse(text)
        let mutable property = Unchecked.defaultof<JsonElement>
        document.RootElement.ValueKind = JsonValueKind.Object
        && document.RootElement.TryGetProperty("isLive", &property)
        && property.ValueKind = JsonValueKind.True
    with _ ->
        false

let readCheckerOutput (username: string) =
    task {
        try
            let checkerPath = Path.Combine(AppContext.BaseDirectory, "tiktok-check-profile.js")
            let startInfo = ProcessStartInfo()
            startInfo.FileName <- "node"
            startInfo.ArgumentList.Add(checkerPath)
            startInfo.ArgumentList.Add(username)
            startInfo.UseShellExecute <- false
            startInfo.RedirectStandardOutput <- true
            startInfo.RedirectStandardError <- true
            startInfo.CreateNoWindow <- true

            use process = new Process()
            process.StartInfo <- startInfo

            if not (process.Start()) then
                return false
            else
                let stdoutTask = process.StandardOutput.ReadToEndAsync()
                let stderrTask = process.StandardError.ReadToEndAsync()

                use timeout = new CancellationTokenSource(TimeSpan.FromSeconds(60.0))

                try
                    do! process.WaitForExitAsync(timeout.Token)
                with :? OperationCanceledException ->
                    try
                        process.Kill(true)
                    with _ ->
                        ()

                    try
                        do! process.WaitForExitAsync()
                    with _ ->
                        ()

                let! stdout = stdoutTask
                let! stderr = stderrTask

                let limit = 1024 * 1024
                let stdout = if stdout.Length > limit then stdout.Substring(0, limit) else stdout
                let stderr = if stderr.Length > limit then stderr.Substring(0, limit) else stderr
                let output = if String.IsNullOrEmpty(stdout) then stderr else stdout
                return parseJsonIsLive output
        with _ ->
            return false
    }

let normalizedLoadAverage () =
    try
        let contents = File.ReadAllText("/proc/loadavg")
        let firstValue = contents.Split([| ' '; '\t'; '\r'; '\n' |], StringSplitOptions.RemoveEmptyEntries).[0]
        Double.Parse(firstValue, CultureInfo.InvariantCulture)
    with _ ->
        Double.NaN

let rejectBusyNode () =
    let rawLimit = Environment.GetEnvironmentVariable("TIKTOK_MAX_LOAD_PER_CPU")

    let limit =
        if isNull rawLimit then
            Double.NaN
        elif String.IsNullOrWhiteSpace(rawLimit) then
            0.0
        else
            match Double.TryParse(rawLimit, NumberStyles.Float, CultureInfo.InvariantCulture) with
            | true, value -> value
            | _ -> Double.NaN

    if Double.IsFinite(limit) && limit > 0.0 then
        let cpuCount = max 1 Environment.ProcessorCount
        let normalizedLoad = normalizedLoadAverage () / float cpuCount

        if normalizedLoad > limit then
            Console.Error.WriteLine(
                $"NODE_BUSY normalizedLoad={normalizedLoad.ToString("F2", CultureInfo.InvariantCulture)} limit={limit.ToString(CultureInfo.InvariantCulture)}"
            )
            true
        else
            false
    else
        false

let addOrReplaceStream (items: StreamItem list) (item: StreamItem) =
    if items |> List.exists (fun existing -> existing.url = item.url) then
        items
        |> List.map (fun existing -> if existing.url = item.url then item else existing)
    else
        items @ [ item ]

let quality (url: string) =
    let suffixRanks =
        [|
            "_origin.", 600
            "_uhd_60.", 550
            "_uhd.", 540
            "_hd_60.", 500
            "_hd.", 450
            "_sd.", 350
            "_ld.", 250
        |]

    match suffixRanks |> Array.tryFind (fun (suffix, _) -> url.Contains(suffix, StringComparison.Ordinal)) with
    | Some(_, rank) -> rank
    | None ->
        let matched = Regex.Match(url, @"(\d+)p")
        if matched.Success then
            match Int32.TryParse(matched.Groups.[1].Value, NumberStyles.Integer, CultureInfo.InvariantCulture) with
            | true, value -> value
            | _ -> 0
        else
            0

let getAdvertisedUrlsScript =
    """
expected => {
    const node = document.querySelector('#SIGI_STATE');
    const info = node && JSON.parse(node.textContent)?.LiveRoom?.liveRoomUserInfo;
    if (String(info?.user?.uniqueId || '').toLowerCase() !== expected.toLowerCase() || Number(info?.liveRoom?.status) !== 2) return [];
    const urls = new Set(); let visited = 0;
    const domains = ['tiktokcdn.com', 'tiktokcdn-eu.com', 'tiktokcdn-us.com', 'tiktokcdn-in.com', 'ttlivecdn.com'];
    function visit(value, depth) {
        if (depth > 20 || ++visited > 50000 || urls.size >= 100) return;
        if (typeof value === 'string') {
            if (value.length < 524288 && /^[{[]/.test(value)) { try { visit(JSON.parse(value), depth + 1); } catch (_) {} }
            try {
                const u = new URL(value), host = u.hostname.toLowerCase(), exp = Number(u.searchParams.get('expire'));
                if (u.protocol === 'https:' && !u.username && !u.password && domains.some(d => host === d || host.endsWith('.' + d)) && /\.(flv|m3u8)(?:$|\?)/i.test(u.pathname + u.search) && (!exp || exp * 1000 > Date.now())) urls.add(u.href);
            } catch (_) {}
        } else if (value && typeof value === 'object') for (const item of Object.values(value)) visit(item, depth + 1);
    }
    visit(info.liveRoom, 0); return [...urls];
}
"""

let getStreamUrl (username: string) =
    task {
        let! isLive = readCheckerOutput username

        if not isLive then
            writeJsonToError
                {| username = username
                   isLive = false
                   error = "User is not currently live."
                   timestamp = timestamp () |}

            return false
        else
            let mutable browser: IBrowser = null

            try
                let! playwright = Playwright.CreateAsync()

                let executablePath =
                    if File.Exists("/snap/bin/chromium") then
                        "/snap/bin/chromium"
                    else
                        null

                let launchOptions = BrowserTypeLaunchOptions(Headless = true, ExecutablePath = executablePath)
                let! launchedBrowser = playwright.Chromium.LaunchAsync(launchOptions)
                browser <- launchedBrowser

                let context =
                    BrowserNewContextOptions(
                        UserAgent =
                            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
                    )

                let! browserContext = browser.NewContextAsync(context)
                let! page = browserContext.NewPageAsync()
                let mutable flvUrls: StreamItem list = []

                page.Request.Add(fun request ->
                    let url = request.Url

                    if url.Contains(".flv", StringComparison.Ordinal)
                       || url.Contains("pull-flv", StringComparison.Ordinal) then
                        flvUrls <-
                            addOrReplaceStream flvUrls
                                {
                                    url = url
                                    ``type`` = request.ResourceType.ToString().ToLowerInvariant()
                                    timestamp = timestamp ()
                                })

                try
                    let gotoOptions = PageGotoOptions(WaitUntil = WaitUntilState.Load, Timeout = 60000.0)
                    let! _ = page.GotoAsync($"https://www.tiktok.com/@{username}/live", gotoOptions)

                    do! page.WaitForTimeoutAsync(3000.0)

                    let! acceptButton = page.QuerySelectorAsync("button[data-e2e=\"cookie-banner-accept\"]")

                    if not (isNull acceptButton) then
                        do! acceptButton.ClickAsync()
                        do! page.WaitForTimeoutAsync(1000.0)

                    do! page.WaitForTimeoutAsync(8000.0)
                    do! page.WaitForTimeoutAsync(10000.0)

                    let! video = page.QuerySelectorAsync("video")

                    if not (isNull video) then
                        try
                            let! _ = video.EvaluateAsync<obj>("v => v.play()")
                            ()
                        with _ ->
                            ()

                        do! page.WaitForTimeoutAsync(3000.0)

                    try
                        let! advertised = page.EvaluateAsync<string array>(getAdvertisedUrlsScript, username)

                        if not (isNull advertised) then
                            for url in advertised do
                                flvUrls <-
                                    addOrReplaceStream flvUrls
                                        {
                                            url = url
                                            ``type`` = "metadata"
                                            timestamp = timestamp ()
                                        }
                    with _ ->
                        ()

                    do! browser.CloseAsync()
                    browser <- null

                    if not (List.isEmpty flvUrls) then
                        let uniqueUrls =
                            flvUrls
                            |> List.mapi (fun index item -> index, item)
                            |> List.sortWith (fun (indexA, itemA) (indexB, itemB) ->
                                let rankComparison = compare (quality itemB.url) (quality itemA.url)
                                if rankComparison <> 0 then rankComparison else compare indexA indexB)
                            |> List.map snd
                            |> List.toArray

                        writeJsonToOutput
                            {| username = username
                               isLive = true
                               streamCount = uniqueUrls.Length
                               streams = uniqueUrls
                               vlcCommand = $"vlc \"{uniqueUrls.[0].url}\""
                               timestamp = timestamp () |}

                        return true
                    else
                        writeJsonToError
                            {| username = username
                               isLive = false
                               error = "No stream URLs found - user may not be live"
                               timestamp = timestamp () |}

                        return false
                with error ->
                    if not (isNull browser) then
                        try
                            do! browser.CloseAsync()
                        with _ ->
                            ()

                    writeJsonToError
                        {| error = true
                           message = error.Message
                           timestamp = timestamp () |}

                    return false
            with error ->
                if not (isNull browser) then
                    try
                        do! browser.CloseAsync()
                    with _ ->
                        ()

                writeJsonToError
                    {| error = true
                       message = error.Message
                       timestamp = timestamp () |}

                return false
    }

[<EntryPoint>]
let main argv =
    if argv.Length = 0 || String.IsNullOrEmpty(argv.[0]) then
        Console.Error.WriteLine("Usage: node tiktok-get-stream.js <username>")
        1
    else
        let username = argv.[0].TrimStart('@')

        if String.IsNullOrEmpty(username) then
            Console.Error.WriteLine("Username must not be empty")
            1
        elif rejectBusyNode () then
            75
        else
            try
                getStreamUrl username
                    .GetAwaiter()
                    .GetResult()
                |> fun success -> if success then 0 else 1
            with error ->
                writeJsonToError
                    {| error = true
                       message = error.Message
                       timestamp = timestamp () |}

                1
