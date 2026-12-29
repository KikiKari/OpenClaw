// abstraction-provenance: {"artifact_sha256": "c9d73931131403c43a657933ab671dcea9e259ecd4f7cd70137f7a480bf2ccf9", "source_sha256": "de38bfaec055c6550caf4521d2e1fce4a2568e662cd1d591a7577b0f5eb580c3", "target_language": "fsharp"}
// tiktok-check-profile.js — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/tiktok-live/scripts/tiktok-check-profile.js
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.Globalization
open System.IO
open System.Text.Json
open System.Text.Json.Serialization
open System.Text.RegularExpressions
open System.Threading.Tasks
open Microsoft.Playwright

type Indicators =
    {
        LiveIcon: bool
        LiveBadge: bool
        LiveBorder: bool
        LiveLink: bool
        LiveIndicator: bool
    }

type ProfileResult =
    {
        Username: string
        IsLive: bool
        Timestamp: string
        Indicators: Indicators
    }

let private jsonOptions =
    JsonSerializerOptions(
        WriteIndented = true,
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase
    )

let private timestamp () =
    DateTime.UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'", CultureInfo.InvariantCulture)

let private writeJson (value: obj) =
    Console.WriteLine(JsonSerializer.Serialize(value, jsonOptions))

let private tryGetLoadAverage () =
    try
        let firstValue = File.ReadAllText("/proc/loadavg").Split([| ' '; '\t'; '\r'; '\n' |], StringSplitOptions.RemoveEmptyEntries).[0]
        Double.Parse(firstValue, CultureInfo.InvariantCulture)
    with _ ->
        try
            let startInfo = ProcessStartInfo("uptime")
            startInfo.UseShellExecute <- false
            startInfo.RedirectStandardOutput <- true
            use process = Process.Start(startInfo)
            let output = process.StandardOutput.ReadToEnd()
            process.WaitForExit()
            let matchResult = Regex.Match(output, @"load averages?:\s*([0-9]+(?:\.[0-9]+)?)", RegexOptions.IgnoreCase)
            if matchResult.Success then
                Double.Parse(matchResult.Groups.[1].Value, CultureInfo.InvariantCulture)
            else
                0.0
        with _ ->
            0.0

let private cpuCount () =
    try
        let count =
            File.ReadLines("/proc/cpuinfo")
            |> Seq.filter (fun line -> line.StartsWith("processor", StringComparison.Ordinal))
            |> Seq.length
        max 1 count
    with _ ->
        max 1 Environment.ProcessorCount

let private parseJavaScriptNumber (value: string) =
    if isNull value then
        Double.NaN
    else
        let trimmed = value.Trim()
        if trimmed = "" then
            0.0
        elif trimmed.StartsWith("0x", StringComparison.OrdinalIgnoreCase) then
            try Convert.ToInt64(trimmed.Substring(2), 16) |> double
            with _ -> Double.NaN
        elif trimmed.StartsWith("0b", StringComparison.OrdinalIgnoreCase) then
            try Convert.ToInt64(trimmed.Substring(2), 2) |> double
            with _ -> Double.NaN
        elif trimmed.StartsWith("0o", StringComparison.OrdinalIgnoreCase) then
            try Convert.ToInt64(trimmed.Substring(2), 8) |> double
            with _ -> Double.NaN
        else
            match Double.TryParse(trimmed, NumberStyles.Float, CultureInfo.InvariantCulture) with
            | true, number -> number
            | _ -> Double.NaN

let private rejectBusyNode () =
    let rawLimit = Environment.GetEnvironmentVariable("TIKTOK_MAX_LOAD_PER_CPU")
    let limit = parseJavaScriptNumber rawLimit

    if Double.IsNaN(limit) || Double.IsInfinity(limit) || limit <= 0.0 then
        false
    else
        let normalizedLoad = tryGetLoadAverage () / float (cpuCount ())
        if normalizedLoad > limit then
            Console.Error.WriteLine(
                "NODE_BUSY normalizedLoad={0} limit={1}",
                normalizedLoad.ToString("F2", CultureInfo.InvariantCulture),
                limit.ToString("G", CultureInfo.InvariantCulture)
            )
            true
        else
            false

let private checkLiveStatus (username: string) : Task<bool option> =
    task {
        let mutable browser: IBrowser = null

        try
            let! playwright = Playwright.CreateAsync()

            try
                let executablePath =
                    if File.Exists("/snap/bin/chromium") then "/snap/bin/chromium"
                    else null

                let! launchedBrowser =
                    playwright.Chromium.LaunchAsync(
                        BrowserTypeLaunchOptions(
                            Headless = true,
                            ExecutablePath = executablePath
                        )
                    )

                browser <- launchedBrowser

                let! context =
                    browser.NewContextAsync(
                        BrowserNewContextOptions(
                            UserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
                            ViewportSize = ViewportSize(Width = 1920, Height = 1080)
                        )
                    )

                let! page = context.NewPageAsync()

                // Zur Profilseite navigieren
                let! _ =
                    page.GotoAsync(
                        $"https://www.tiktok.com/@{username}",
                        PageGotoOptions(
                            WaitUntil = WaitUntilState.DOMContentLoaded,
                            Timeout = 30000.0
                        )
                    )

                // Auf den initialen Seitenaufbau warten
                do! page.WaitForTimeoutAsync(2000.0)

                // DSGVO-Banner schließen – mehrere Varianten probieren
                // Variante 1: „Verstanden“-Button (deutsch)
                let! verstandenButton =
                    page.QuerySelectorAsync(
                        "button:has-text(\"Verstanden\"), [data-e2e=\"cookie-banner-accept\"], button:has-text(\"Accept\")"
                    )

                if not (isNull verstandenButton) then
                    try
                        do! verstandenButton.ClickAsync()
                    with _ ->
                        ()
                    do! page.WaitForTimeoutAsync(1000.0)

                // Variante 2: Andere Cookie-Buttons
                let cookieSelectors =
                    [|
                        "button:has-text(\"Akzeptieren\")"
                        "button:has-text(\"Alle akzeptieren\")"
                        "button:has-text(\"Allow all\")"
                        "button:has-text(\"Accept all\")"
                        "button.TUXButton:has-text(\"Accept\")"
                        "[data-testid=\"cookie-policy-banner-accept\"]"
                    |]

                let mutable cookieButtonFound = false
                for selector in cookieSelectors do
                    if not cookieButtonFound then
                        let! button = page.QuerySelectorAsync(selector)
                        if not (isNull button) then
                            try
                                do! button.ClickAsync()
                            with _ ->
                                ()
                            do! page.WaitForTimeoutAsync(500.0)
                            cookieButtonFound <- true

                // Auf das vollständige Laden warten
                do! page.WaitForTimeoutAsync(3000.0)

                // Zusätzlich auf network idle für API-Aufrufe warten
                try
                    do!
                        page.WaitForLoadStateAsync(
                            LoadState.NetworkIdle,
                            PageWaitForLoadStateOptions(Timeout = 5000.0)
                        )
                with _ ->
                    ()

                // Noch einmal auf die Live-Status-Prüfung durch TikTok warten
                do! page.WaitForTimeoutAsync(2000.0)

                // Screenshot zur Fehlersuche, optional nur bei DEBUG=1
                if Environment.GetEnvironmentVariable("DEBUG") = "1" then
                    do!
                        page.ScreenshotAsync(
                            PageScreenshotOptions(Path = $"/tmp/tiktok-{username}.png")
                        )
                        |> Task.Ignore

                // Nach LIVE-Indikatoren suchen
                // Methode 1: data-e2e="live-icon"
                let profileScope =
                    page.Locator(
                        "[data-e2e=\"creator-page-header\"], [data-e2e=\"profile-avatar\"]"
                    )

                let liveIcon = profileScope.Locator("[data-e2e=\"live-icon\"]").First
                let! liveIconVisible =
                    task {
                        try
                            return! liveIcon.IsVisibleAsync()
                        with _ ->
                            return false
                    }

                // Methode 2: LIVE-Text/Badge im Profilkopf oder Avatar
                let profileBadge =
                    profileScope.GetByText(Regex("^LIVE$", RegexOptions.IgnoreCase)).First

                let! liveBadgeVisible =
                    task {
                        try
                            return! profileBadge.IsVisibleAsync()
                        with _ ->
                            return false
                    }

                // Methode 3: Roter Rahmen um das Profilbild – mehrere Selektoren
                let profileSelectors =
                    [|
                        "img[data-e2e=\"avatar\"]"
                        "div[data-e2e=\"profile-avatar\"] img"
                        "[data-e2e=\"creator-page-header\"] img[alt*=\"profile\"]"
                    |]

                let mutable hasLiveBorder = false

                for selector in profileSelectors do
                    if not hasLiveBorder then
                        let! profileImg = page.QuerySelectorAsync(selector)

                        if not (isNull profileImg) then
                            let! styles =
                                profileImg.EvaluateAsync<string array>(
                                    """el => {
                                        const computed = window.getComputedStyle(el);
                                        const parent = el.parentElement;
                                        const parentComputed = parent ? window.getComputedStyle(parent) : null;
                                        return [
                                            computed.borderColor || "",
                                            computed.outlineColor || "",
                                            computed.boxShadow || "",
                                            parentComputed ? parentComputed.borderColor || "" : ""
                                        ];
                                    }"""
                                )

                            // Auf rote bzw. live-farbige Rahmen prüfen
                            let redIndicators = [| styles.[0]; styles.[1]; styles.[3] |]

                            for color in redIndicators do
                                if not (isNull color)
                                   && (color.Contains("255", StringComparison.Ordinal)
                                       || color.Contains("red", StringComparison.Ordinal)
                                       || color.Contains("rgb(254", StringComparison.Ordinal)
                                       || color.Contains("fe2c55", StringComparison.Ordinal)
                                       || color.Contains("#fe2c", StringComparison.Ordinal)) then
                                    hasLiveBorder <- true

                            // Box-Shadow für den Live-Indikator (TikTok nutzt oft Glow-Effekte)
                            if not (isNull styles.[2])
                               && (styles.[2].Contains("255", StringComparison.Ordinal)
                                   || styles.[2].Contains("254", StringComparison.Ordinal)) then
                                hasLiveBorder <- true

                // Methode 4: Live-Link oder Live-Button
                let! liveLink =
                    page.QuerySelectorAsync($"a[href*=\"/@{username}/live\"]")
                let hasLiveLink = not (isNull liveLink)

                // Methode 5: Pulsierenden roten Punkt (Live-Indikator) prüfen
                let liveIndicator =
                    profileScope
                        .Locator("[class*=\"live-indicator\"], div[class*=\"LiveBadge\"]")
                        .First

                let! liveIndicatorVisible =
                    task {
                        try
                            return! liveIndicator.IsVisibleAsync()
                        with _ ->
                            return false
                    }

                let isLive =
                    liveIconVisible
                    || liveBadgeVisible
                    || hasLiveBorder
                    || hasLiveLink
                    || liveIndicatorVisible

                let result =
                    {
                        Username = username
                        IsLive = isLive
                        Timestamp = timestamp ()
                        Indicators =
                            {
                                LiveIcon = liveIconVisible
                                LiveBadge = liveBadgeVisible
                                LiveBorder = hasLiveBorder
                                LiveLink = hasLiveLink
                                LiveIndicator = liveIndicatorVisible
                            }
                    }

                writeJson result
                do! browser.CloseAsync()
                return Some isLive
            finally
                playwright.Dispose()
        with error ->
            if not (isNull browser) then
                try
                    do! browser.CloseAsync()
                with _ ->
                    ()

            writeJson
                {| Error = true
                   Message = error.Message
                   Stack = error.StackTrace
                   Timestamp = timestamp () |}

            return None
    }

[<EntryPoint>]
let main argv =
    if argv.Length = 0 || String.IsNullOrEmpty(argv.[0]) then
        Console.Error.WriteLine("Usage: node tiktok-check-profile.js <username>")
        1
    else
        let username = Regex.Replace(argv.[0], "^@+", "")

        if String.IsNullOrEmpty(username) then
            Console.Error.WriteLine("Username must not be empty")
            1
        elif rejectBusyNode () then
            75
        else
            try
                match checkLiveStatus username |> fun task -> task.GetAwaiter().GetResult() with
                | Some true -> 0
                | Some false
                | None -> 1
            with error ->
                writeJson
                    {| Error = true
                       Message = error.Message
                       Timestamp = timestamp () |}
                1
