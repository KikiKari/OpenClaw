// abstraction-provenance: {"artifact_sha256": "c5a1b1d0fe89afc638b427d1a52bec15fe3741da82be01d6e79f226dbe6dbd9f", "source_sha256": "47740d82dac30833751ad7e0c569c7c084b01b1468243a6aebaf3f4a526f0a93", "target_language": "fsharp"}
// pplx-refresh.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@main:scripts/pplx-tools/pplx-refresh.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Diagnostics
open System.Text.RegularExpressions
open System.Text.Json
open System.Text.Json.Serialization

let here = Path.GetDirectoryName(System.Reflection.Assembly.GetExecutingAssembly().Location)
let cfg = Environment.GetEnvironmentVariable("PERPLEXITY_CONFIG_DIR") |> Option.ofObj |> Option.defaultValue (Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".perplexity-mcp"))
let profile = Environment.GetEnvironmentVariable("PERPLEXITY_PROFILE") |> Option.ofObj |> Option.defaultValue "codespace"
let cookieFile = fsi.CommandLineArgs |> Seq.skip 1 |> Seq.tryHead |> Option.defaultValue (Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "pplx-cookies.txt"))

// 1. Check cookie file
if not (File.Exists cookieFile) || (new FileInfo(cookieFile)).Length = 0L then
    eprintfn "✗ Cookie file empty/missing: %s" cookieFile
    eprintfn "  Export __Secure-next-auth.session-token from your local browser"
    eprintfn "  (DevTools → Application → Cookies → www.perplexity.ai) into that file."
    exit 1

// 2. Ensure daemon browser (run pplx-setup.sh)
let setupScript = Path.Combine(here, "pplx-setup.sh")
let startInfoSetup = ProcessStartInfo("/bin/bash", setupScript)
startInfoSetup.UseShellExecute <- false
use procSetup = new Process(StartInfo = startInfoSetup)
procSetup.Start() |> ignore
procSetup.WaitForExit()
if procSetup.ExitCode <> 0 then
    eprintfn "✗ pplx-setup.sh failed"
    exit 1

// 3. Read daemon lock file and get PID
let lockFile = Path.Combine(cfg, "daemon.lock")
if not (File.Exists lockFile) then
    eprintfn "✗ no daemon.lock at %s — is the extension running?" lockFile
    exit 1

let lockContent = File.ReadAllText(lockFile)
let lockJson = JsonDocument.Parse(lockContent)
let pid = lockJson.RootElement.GetProperty("pid").GetInt32()

// Check if process is running
let isProcessRunning pid =
    try
        let proc = Process.GetProcessById(pid)
        not proc.HasExited
    with _ -> false

if not (isProcessRunning pid) then
    eprintfn "✗ daemon pid %d not running" pid
    exit 1

// Read environment variables from /proc/<pid>/environ
let environPath = sprintf "/proc/%d/environ" pid
if not (File.Exists environPath) then
    eprintfn "✗ cannot access environment of daemon process (pid %d)" pid
    exit 1

let environContent = File.ReadAllText(environPath)
let passMatch = Regex.Match(environContent, "PERPLEXITY_VAULT_PASSPHRASE=([^\0]+)")
if not passMatch.Success then
    eprintfn "✗ no PERPLEXITY_VAULT_PASSPHRASE in daemon env"
    exit 1
let pass = passMatch.Groups.[1].Value

// 4. Locate perplexity-user-mcp dist
let npmNpxDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".npm", "_npx")
let findDist () =
    try
        Directory.EnumerateDirectories(npmNpxDir, "*perplexity-user-mcp/dist", SearchOption.AllDirectories)
        |> Seq.tryHead
    with _ -> None

let dist = findDist () |> Option.defaultValue ""
if String.IsNullOrEmpty(dist) then
    // Trigger npx to cache the package
    let startInfoNpx = ProcessStartInfo("npx", "-y perplexity-user-mcp --version")
    startInfoNpx.UseShellExecute <- false
    startInfoNpx.RedirectStandardOutput <- true
    startInfoNpx.RedirectStandardError <- true
    use procNpx = new Process(StartInfo = startInfoNpx)
    procNpx.Start() |> ignore
    procNpx.WaitForExit() |> ignore
    let distAfter = findDist ()
    defaultArg distAfter ""
else
    dist

if String.IsNullOrEmpty(dist) then
    eprintfn "✗ could not locate perplexity-user-mcp dist after npx install"
    exit 1

// 5. Inject via pplx-inject.mjs
let injectScript = Path.Combine(here, "pplx-inject.mjs")
let startInfoInject = ProcessStartInfo("node", injectScript)
startInfoInject.UseShellExecute <- false
startInfoInject.EnvironmentVariables.Add("PERPLEXITY_VAULT_PASSPHRASE", pass)
startInfoInject.EnvironmentVariables.Add("PERPLEXITY_CONFIG_DIR", cfg)
startInfoInject.EnvironmentVariables.Add("PERPLEXITY_PROFILE", profile)
startInfoInject.EnvironmentVariables.Add("PPLX_DIST", dist)
startInfoInject.ArgumentList.Add(cookieFile) |> ignore

use procInject = new Process(StartInfo = startInfoInject)
procInject.Start() |> ignore
procInject.WaitForExit()
if procInject.ExitCode <> 0 then
    eprintfn "✗ pplx-inject.mjs failed"
    exit 1

// 6. Trigger reinit
let reinitFile = Path.Combine(cfg, "profiles", profile, ".reinit")
Directory.CreateDirectory(Path.GetDirectoryName(reinitFile)) |> ignore
File.WriteAllText(reinitFile, (int64 (DateTime.UtcNow.Subtract(DateTime(1970, 1, 1))).TotalSeconds).ToString())

printfn "→ reinit triggered, waiting for daemon..."

// 7. Verify authentication
let statusFile = Path.Combine(cfg, "profiles", profile, "daemon-status.json")

let rec waitForAuth attempts =
    if attempts <= 0 then
        eprintfn "⚠️  not authenticated yet. Check: tail -20 %s/daemon.log" cfg
        exit 1
    else
        System.Threading.Thread.Sleep(1500)
        if File.Exists statusFile then
            try
                use stream = new FileStream(statusFile, FileMode.Open, FileAccess.Read, FileShare.ReadWrite)
                let json = JsonDocument.Parse(stream)
                let root = json.RootElement
                let auth = root.TryGetProperty("authenticated")
                let tier = root.TryGetProperty("tier")
                match auth, tier with
                | true, true when auth.Value.GetBoolean() ->
                    printfn "✅ authenticated — tier: %s" (tier.Value.GetString())
                    exit 0
                | _ -> waitForAuth (attempts - 1)
            with _ -> waitForAuth (attempts - 1)
        else
            waitForAuth (attempts - 1)

waitForAuth 20
