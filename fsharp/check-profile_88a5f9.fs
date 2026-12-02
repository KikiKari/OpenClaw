// abstraction-provenance: {"artifact_sha256": "1c0837af5ec64dbd64536b950f7059618a3f71dcb32be6f31347ed9c4df3e938", "source_sha256": "88a5f9a4aff0e1b8e6e4e360625cee96c265ef41648fe27846945d2aea686943", "target_language": "fsharp"}
// check-profile.js — portiert nach fsharp
// Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-profile.js
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

open System
open System.Net.Http
open Playwright
open System.Text.Json
open System.Threading.Tasks

[<EntryPoint>]
let main argv =
    if argv.Length < 1 then
        Console.Error.WriteLine("Usage: dotnet check-profile.dll <username>")
        exit 1

    let username = argv.[0]

    async {
        use playwright = new Playwright()
        do! playwright.InstallAsync() |> Async.AwaitTask |> Async.Ignore

        let! browserType = playwright.Chromium.LaunchAsync(new BrowserTypeLaunchOptions(Headless = true)) |> Async.AwaitTask
        use! browser = browserType
        use! context = browser.NewContextAsync(new BrowserNewContextOptions(
            UserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
            Viewport = new ViewportSize(Width = 1920, Height = 1080)
        )) |> Async.AwaitTask
        use! page = context.NewPageAsync() |> Async.AwaitTask

        try
            do! page.GotoAsync(sprintf "https://www.tiktok.com/@%s" username, 
                                 new PageGotoOptions(WaitUntil = WaitUntilState.DomContentLoaded, Timeout = 30000.0)) 
                |> Async.AwaitTask

            do! page.WaitForTimeoutAsync(2000) |> Async.AwaitTask |> Async.Ignore

            // DSGVO-Banner schließen
            let consentSelectors = 
                [ "button:has-text(\"Verstanden\")"
                  "[data-e2e=\"cookie-banner-accept\"]"
                  "button:has-text(\"Accept\")"
                  "button:has-text(\"Akzeptieren\")"
                  "button:has-text(\"Alle akzeptieren\")"
                  "button:has-text(\"Allow all\")"
                  "button:has-text(\"Accept all\")" ]

            let mutable consentAccepted = false
            for selector in consentSelectors do
                let! btn = page.QuerySelectorAsync(selector) |> Async.AwaitTask
                if not (isNull btn) then
                    do! btn.ClickAsync() |> Async.AwaitTask |> Async.Ignore
                    do! page.WaitForTimeoutAsync(1000) |> Async.AwaitTask |> Async.Ignore
                    consentAccepted <- true
                    break

            // Warte auf vollständiges Laden
            do! page.WaitForTimeoutAsync(3000) |> Async.AwaitTask |> Async.Ignore
            try
                do! page.WaitForLoadStateAsync(PageLoadState.NetworkIdle, new PageWaitForLoadStateOptions(Timeout = 5000.0)) 
                    |> Async.AwaitTask 
                    |> Async.Ignore
            with _ -> ()
            do! page.WaitForTimeoutAsync(2000) |> Async.AwaitTask |> Async.Ignore

            // Check 1: data-e2e="live-icon"
            let! liveIcon = page.QuerySelectorAsync("[data-e2e=\"live-icon\"]") |> Async.AwaitTask

            // Check 2: LIVE Badge (exakter Text-Match, nicht substring)
            let! liveBadge = page.Locator("text=/^LIVE$/i").First() |> Async.AwaitTask
            let liveBadgeVisible = 
                try 
                    liveBadge.IsVisibleAsync() |> Async.AwaitTask |> Async.RunSynchronously
                with _ -> false

            // Check 3: Roter Rahmen um Profilbild
            let mutable hasLiveBorder = false
            let profileSelectors = 
                [ "img[data-e2e=\"avatar\"]"
                  "div[data-e2e=\"profile-avatar\"] img"
                  "[class*=\"avatar\"] img" ]

            for selector in profileSelectors do
                let! profileImg = page.QuerySelectorAsync(selector) |> Async.AwaitTask
                if not (isNull profileImg) then
                    let! styles = 
                        profileImg.EvaluateAsync<Func<obj, obj>>(fun el ->
                            let computed = el?window?.getComputedStyle?(el)
                            let parent = el?parentElement
                            let parentComputed = if isNull parent then null else el?window?.getComputedStyle?(parent)
                            {
                                borderColor = computed?borderColor
                                outlineColor = computed?outlineColor
                                boxShadow = computed?boxShadow
                                parentBorderColor = parentComputed?borderColor
                            }) |> Async.AwaitTask

                    let redIndicators = 
                        [ styles.borderColor; styles.outlineColor; styles.parentBorderColor ]
                    for color in redIndicators do
                        if not (isNull color) && 
                           (color.ToString().Contains("255") || 
                            color.ToString().Contains("fe2c55") || 
                            color.ToString().Contains("#fe2c")) then
                            hasLiveBorder <- true
                            break

                    if not (isNull styles.boxShadow) && 
                       (styles.boxShadow.ToString().Contains("255") || 
                        styles.boxShadow.ToString().Contains("254")) then
                        hasLiveBorder <- true

                    if hasLiveBorder then break

            // Check 4: Live-Link
            let! liveLink = page.QuerySelectorAsync("a[href*=\"/live\"]") |> Async.AwaitTask
            let hasLiveLink = not (isNull liveLink)

            // Check 5: Live-Indikator Klasse
            let! liveIndicator = page.QuerySelectorAsync("[class*=\"live-indicator\"], div[class*=\"LiveBadge\"]") |> Async.AwaitTask

            let isLive = not (isNull liveIcon) || liveBadgeVisible || hasLiveBorder || hasLiveLink || not (isNull liveIndicator)

            let url = page.Url

            let result = 
                JsonDocument.Parse(sprintf """
                    {
                        "username": "%s",
                        "isLive": %b,
                        "url": "%s",
                        "timestamp": "%s",
                        "indicators": {
                            "liveIcon": %b,
                            "liveBadge": %b,
                            "liveBorder": %b,
                            "liveLink": %b,
                            "liveIndicator": %b
                        }
                    }
                    """ username isLive url (DateTime.UtcNow.ToString("o")) 
                        (not (isNull liveIcon)) liveBadgeVisible hasLiveBorder hasLiveLink (not (isNull liveIndicator)))

            Console.WriteLine(JsonSerializer.Serialize(result, new JsonSerializerOptions(PropertyNamingPolicy = JsonNamingPolicy.CamelCase, WriteIndented = true)))

            do! browser.CloseAsync() |> Async.AwaitTask |> Async.Ignore
            exit (if isLive then 0 else 1)

        with error ->
            do! browser.CloseAsync() |> Async.AwaitTask |> Async.Ignore
            Console.Error.WriteLine(sprintf """{"error": true, "message": "%s"}""" (error.Message))
            exit 1
    } |> Async.RunSynchronously

    0
