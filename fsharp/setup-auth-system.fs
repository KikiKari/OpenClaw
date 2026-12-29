// abstraction-provenance: {"artifact_sha256": "c6c762f42a23c2322da90319026a8ecd6e253cf10db9627c99ffbd4a667a1fc1", "source_sha256": "cb5f3c66f2f8ef6dd2ba9a71832aceb3d4c3af596567dad4241cf94d8e3fd8ba", "target_language": "fsharp"}
// setup-auth-system.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/setup-auth-system.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO

// Setup OpenClaw Auth Management System
// Run this once to set up:
// 1. Long-lived Claude Code token
// 2. Auth monitoring with notifications
// 3. Instructions for Termux widgets

let scriptDir = Path.GetFullPath(__SOURCE_DIRECTORY__)

let run (fileName: string) (arguments: string list) =
    let startInfo = ProcessStartInfo()
    startInfo.FileName <- fileName
    startInfo.UseShellExecute <- false

    for argument in arguments do
        startInfo.ArgumentList.Add(argument)

    try
        use process = Process.Start(startInfo)
        if isNull process then
            Console.Error.WriteLine(sprintf "%s: could not start process" fileName)
            127
        else
            process.WaitForExit()
            process.ExitCode
    with ex ->
        Console.Error.WriteLine(sprintf "%s: %s" fileName ex.Message)
        127

let runChecked fileName arguments =
    let exitCode = run fileName arguments
    if exitCode <> 0 then
        Environment.Exit(exitCode)

let runIgnoringFailure fileName arguments =
    run fileName arguments |> ignore

let writeLine (text: string) = Console.WriteLine(text)
let readLine () = defaultArg (Option.ofObj (Console.ReadLine())) ""

writeLine "=== OpenClaw Auth System Setup ==="
writeLine ""

writeLine "Step 1: Checking current auth status..."
runIgnoringFailure (Path.Combine(scriptDir, "claude-auth-status.sh")) [ "full" ]
writeLine ""

writeLine "Step 2: Long-lived token setup"
writeLine ""
writeLine "Option A: Use 'claude setup-token' (recommended)"
writeLine "  - Creates a long-lived API token"
writeLine "  - No daily re-auth needed"
writeLine "  - Run: claude setup-token"
writeLine ""
writeLine "Would you like to set up a long-lived token now? [y/N]"
let setupToken = readLine ()

if setupToken.StartsWith("y", StringComparison.OrdinalIgnoreCase) then
    writeLine ""
    writeLine "Opening https://console.anthropic.com/settings/api-keys"
    writeLine "Create a new key or copy existing one, then paste below."
    writeLine ""
    runChecked "claude" [ "setup-token" ]

writeLine ""

writeLine "Step 3: Auth monitoring setup"
writeLine ""
writeLine "The auth monitor checks expiry every 30 minutes and notifies you."
writeLine ""
writeLine "Configure notification channels:"
writeLine ""
writeLine "  ntfy.sh: Free push notifications to your phone"
writeLine "  1. Install ntfy app on your phone"
writeLine "  2. Subscribe to a topic (e.g., 'openclaw-alerts')"
writeLine ""
writeLine "Enter ntfy.sh topic (or leave blank to skip):"
let ntfyTopic = readLine ()

writeLine ""
writeLine "  OpenClaw message: Send warning via OpenClaw itself"
writeLine "Enter your phone number for alerts (or leave blank to skip):"
let phoneNumber = readLine ()

let serviceFile = Path.Combine(scriptDir, "systemd", "openclaw-auth-monitor.service")

if ntfyTopic <> "" then
    let expression =
        sprintf "s|# Environment=NOTIFY_NTFY=.*|Environment=NOTIFY_NTFY=%s|" ntfyTopic
    runChecked "sed" [ "-i"; expression; serviceFile ]

if phoneNumber <> "" then
    let expression =
        sprintf "s|# Environment=NOTIFY_PHONE=.*|Environment=NOTIFY_PHONE=%s|" phoneNumber
    runChecked "sed" [ "-i"; expression; serviceFile ]

writeLine ""
writeLine "Installing systemd timer..."

let userSystemdDirectory =
    Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),
        ".config",
        "systemd",
        "user"
    )

Directory.CreateDirectory(userSystemdDirectory) |> ignore

File.Copy(
    serviceFile,
    Path.Combine(userSystemdDirectory, "openclaw-auth-monitor.service"),
    true
)

File.Copy(
    Path.Combine(scriptDir, "systemd", "openclaw-auth-monitor.timer"),
    Path.Combine(userSystemdDirectory, "openclaw-auth-monitor.timer"),
    true
)

runChecked "systemctl" [ "--user"; "daemon-reload" ]
runChecked "systemctl" [ "--user"; "enable"; "--now"; "openclaw-auth-monitor.timer" ]

writeLine "Auth monitor installed and running."
writeLine ""

writeLine "Step 4: Termux widget setup (for phone)"
writeLine ""
writeLine "To set up quick auth from your phone:"
writeLine ""
writeLine "1. Install Termux and Termux:Widget from F-Droid"
writeLine "2. Create ~/.shortcuts/ directory in Termux:"
writeLine "   mkdir -p ~/.shortcuts"
writeLine ""
writeLine "3. Copy the widget scripts:"
writeLine(sprintf "   scp %s/termux-quick-auth.sh phone:~/.shortcuts/ClawdAuth" scriptDir)
writeLine(sprintf "   scp %s/termux-auth-widget.sh phone:~/.shortcuts/ClawdAuth-Full" scriptDir)
writeLine ""
writeLine "4. Make them executable on phone:"
writeLine "   ssh phone 'chmod +x ~/.shortcuts/Clawd*'"
writeLine ""
writeLine "5. Add Termux:Widget to your home screen"
writeLine "6. Tap the widget to see your auth scripts"
writeLine ""
writeLine "The quick widget (ClawdAuth) shows status and opens auth URL if needed."
writeLine "The full widget (ClawdAuth-Full) provides guided re-auth flow."
writeLine ""

writeLine "=== Setup Complete ==="
writeLine ""
writeLine "What's configured:"
writeLine(sprintf "  - Auth status: %s/claude-auth-status.sh" scriptDir)
writeLine(sprintf "  - Mobile re-auth: %s/mobile-reauth.sh" scriptDir)
writeLine "  - Auth monitor: systemctl --user status openclaw-auth-monitor.timer"
writeLine ""
writeLine "Quick commands:"
writeLine(sprintf "  Check auth:  %s/claude-auth-status.sh" scriptDir)
writeLine(sprintf "  Re-auth:     %s/mobile-reauth.sh" scriptDir)
writeLine(sprintf "  Test monitor: %s/auth-monitor.sh" scriptDir)
writeLine ""
