// abstraction-provenance: {"artifact_sha256": "67242f25ca2ff337aaa2524d0ac23d41e1d553b0fbeb7f7ac0853f2880a1e62a", "source_sha256": "9c957e07ffffe5f72efb05c8d99f1f1c066ab3bff514a687173a2bec98d1c99a", "target_language": "fsharp"}
// parallels-macos-smoke.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/e2e/parallels-macos-smoke.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

// Note: This F# translation is a best-effort port of the original bash script.
// Due to the complexity and platform-specific nature of the original script (Parallels VMs, macOS-specific tools),
// some parts (especially those relying on external shell commands like `prlctl`, `npm`, `curl`, etc.)
// are implemented as stubs or require external .NET interop (e.g., via `System.Diagnostics.Process`).
// In a real-world scenario, you would wrap these calls in dedicated F# modules or use P/Invoke.

open System
open System.Diagnostics
open System.IO
open System.Text.RegularExpressions

// Helper functions for shell-like behavior
let shellQuote (s: string) =
    // Escape single quotes and wrap in single quotes
    let escaped = s.Replace("'", "'\"'\"'")
    sprintf "'%s'" escaped

let runProcess (exe: string) (args: string list) (timeoutSeconds: int) =
    let psi = ProcessStartInfo(
        FileName = exe,
        Arguments = String.Join(" ", args),
        UseShellExecute = false,
        RedirectStandardOutput = true,
        RedirectStandardError = true,
        CreateNoWindow = true
    )
    use proc = Process.Start(psi)
    let stdoutTask = proc.StandardOutput.ReadToEndAsync()
    let stderrTask = proc.StandardError.ReadToEndAsync()
    let success = proc.WaitForExit(timeoutSeconds * 1000)
    if not success then
        proc.Kill()
        raise (TimeoutException(sprintf "Process %s timed out after %d seconds" exe timeoutSeconds))
    let stdout = stdoutTask.Result
    let stderr = stderrTask.Result
    let exitCode = proc.ExitCode
    if exitCode <> 0 then
        raise (Exception(sprintf "Process %s exited with code %d. Stderr: %s" exe exitCode stderr))
    stdout

let runProcessSilent (exe: string) (args: string list) (timeoutSeconds: int) =
    try
        runProcess exe args timeoutSeconds |> ignore
        true
    with _ -> false

let runProcessWithOutput (exe: string) (args: string list) (timeoutSeconds: int) =
    try
        runProcess exe args timeoutSeconds, true
    with ex ->
        ex.Message, false

// Constants and defaults
let rootDir = Path.GetFullPath(Path.Combine(__SOURCE_DIRECTORY__, "..", ".."))
let vmName = ref "macOS Tahoe"
let snapshotHint = ref "macOS 26.3.1 latest"
let mode = ref "both"
let provider = ref "openai"
let apiKeyEnv = ref ""
let authChoice = ref ""
let authKeyFlag = ref ""
let modelId = ref ""
let installUrl = ref "https://openclaw.ai/install.sh"
let hostPort = ref 18425
let hostPortExplicit = ref false
let hostIp = ref ""
let latestVersion = ref ""
let installVersion = ref ""
let targetPackageSpec = ref ""
let keepServer = ref false
let checkLatestRef = ref true
let jsonOutput = ref false
let discordTokenEnv = ref ""
let discordGuildId = ref ""
let discordChannelId = ref ""
let snapshotId = ref ""
let snapshotState = ref ""
let snapshotName = ref ""
let guestOpenclawBin = "/opt/homebrew/bin/openclaw"
let guestOpenclawEntry = "/opt/homebrew/lib/node_modules/openclaw/openclaw.mjs"
let guestNodeBin = "/opt/homebrew/bin/node"
let guestNpmBin = "/opt/homebrew/bin/npm"
let guestCurrentUser = ref ""
let guestCurrentUserTransport = ref "prlctl"

let mainTgzDir = Path.GetTempPath() + "openclaw-parallels-smoke-" + Guid.NewGuid().ToString()
Directory.CreateDirectory(mainTgzDir) |> ignore
let mainTgzPath = ref ""
let packedMainCommitShort = ref ""
let serverPid = ref 0
let runDir = Path.GetTempPath() + "openclaw-parallels-smoke-" + Guid.NewGuid().ToString()
Directory.CreateDirectory(runDir) |> ignore
let buildLockDir = Path.Combine(Path.GetTempPath(), "openclaw-parallels-build.lock")

let timeoutInstallS = 900
let timeoutUpdateDevS = 1500
let timeoutVerifyS = 60
let timeoutOnboardS = 180
let timeoutGatewayS = 60
let timeoutAgentS = 240
let timeoutPermissionS = 60
let timeoutDashboardS = 60
let timeoutSnapshotS = 180
let timeoutCurrentUserPrlctlS = 45
let timeoutDiscordS = 180

let freshMainVersion = ref "skip"
let latestInstalledVersion = ref "skip"
let upgradeMainVersion = ref "skip"
let freshGatewayStatus = ref "skip"
let upgradeGatewayStatus = ref "skip"
let freshAgentStatus = ref "skip"
let upgradeAgentStatus = ref "skip"
let freshDashboardStatus = ref "skip"
let upgradeDashboardStatus = ref "skip"
let freshDiscordStatus = ref "skip"
let upgradeDiscordStatus = ref "skip"

let say (msg: string) = printfn "==> %s" msg
let artifactLabel () =
    if not (String.IsNullOrEmpty(!targetPackageSpec)) then
        "target package tgz"
    else
        "current main tgz"

let warn (msg: string) = eprintfn "warn: %s" msg
let die (msg: string) = eprintfn "error: %s" msg; exit 1

let cleanup () =
    // cleanup_discord_smoke_messages would be called here if implemented
    if !serverPid <> 0 then
        try
            Process.GetProcessById(!serverPid).Kill()
        with _ -> ()
    Directory.Delete(mainTgzDir, true) |> ignore
    if not !keepServer then ()

let shellQuoteValue (value: string) =
    shellQuote value

// Argument parsing
let args = Environment.GetCommandLineArgs()
let mutable i = 1
while i < args.Length do
    let arg = args.[i]
    match arg with
    | "--vm" -> vmName := args.[i+1]; i <- i + 2
    | "--snapshot-hint" -> snapshotHint := args.[i+1]; i <- i + 2
    | "--mode" -> mode := args.[i+1]; i <- i + 2
    | "--provider" -> provider := args.[i+1]; i <- i + 2
    | "--api-key-env" | "--openai-api-key-env" -> apiKeyEnv := args.[i+1]; i <- i + 2
    | "--install-url" -> installUrl := args.[i+1]; i <- i + 2
    | "--host-port" -> hostPort := int args.[i+1]; hostPortExplicit := true; i <- i + 2
    | "--host-ip" -> hostIp := args.[i+1]; i <- i + 2
    | "--latest-version" -> latestVersion := args.[i+1]; i <- i + 2
    | "--install-version" -> installVersion := args.[i+1]; i <- i + 2
    | "--target-package-spec" -> targetPackageSpec := args.[i+1]; i <- i + 2
    | "--discord-token-env" -> discordTokenEnv := args.[i+1]; i <- i + 2
    | "--discord-guild-id" -> discordGuildId := args.[i+1]; i <- i + 2
    | "--discord-channel-id" -> discordChannelId := args.[i+1]; i <- i + 2
    | "--skip-latest-ref-check" -> checkLatestRef := false; i <- i + 1
    | "--keep-server" -> keepServer := true; i <- i + 1
    | "--json" -> jsonOutput := true; i <- i + 1
    | "-h" | "--help" -> printfn "Usage: ..."; exit 0
    | _ -> die $"unknown arg: %s{arg}"

// Validate mode and provider
match !mode with
| "fresh" | "upgrade" | "both" -> ()
| _ -> die $"invalid --mode: %s{!mode}"

match !provider with
| "openai" ->
    authChoice := "openai-api-key"
    authKeyFlag := "openai-api-key"
    modelId := "openai/gpt-5.4"
    if String.IsNullOrEmpty(!apiKeyEnv) then apiKeyEnv := "OPENAI_API_KEY"
| "anthropic" ->
    authChoice := "apiKey"
    authKeyFlag := "anthropic-api-key"
    modelId := "anthropic/claude-sonnet-4-6"
    if String.IsNullOrEmpty(!apiKeyEnv) then apiKeyEnv := "ANTHROPIC_API_KEY"
| "minimax" ->
    authChoice := "minimax-global-api"
    authKeyFlag := "minimax-api-key"
    modelId := "minimax/MiniMax-M2.7"
    if String.IsNullOrEmpty(!apiKeyEnv) then apiKeyEnv := "MINIMAX_API_KEY"
| _ -> die $"invalid --provider: %s{!provider}"

let apiKeyValue = Environment.GetEnvironmentVariable(!apiKeyEnv)
if String.IsNullOrEmpty(apiKeyValue) then die $"{!apiKeyEnv} is required"

let discordSmokeEnabled () =
    not (String.IsNullOrEmpty(!discordTokenEnv)) &&
    not (String.IsNullOrEmpty(!discordGuildId)) &&
    not (String.IsNullOrEmpty(!discordChannelId))

let upgradeUsesHostTgz () =
    not (String.IsNullOrEmpty(!targetPackageSpec))

let needsHostTgz () =
    !mode = "fresh" || !mode = "both" || upgradeUsesHostTgz()

let upgradeSummaryLabel () =
    if upgradeUsesHostTgz() then
        "latest->target-package"
    else
        "latest->dev"

// Stub implementations for external tools
let prlctl (args: string list) =
    // In real implementation, this would call `prlctl` via Process.Start
    // For now, return dummy output
    "running"

let prlctlSnapshotList (vmName: string) =
    // Dummy JSON output
    """{"snapshot-123": {"name": "macOS 26.3.1 latest", "state": "poweroff"}}"""

let prlctlSnapshotSwitch (vmName: string) (snapshotId: string) =
    // Dummy
    ()

let prlctlStatus (vmName: string) =
    "running"

let prlctlStart (vmName: string) =
    ()

let prlctlResume (vmName: string) =
    ()

let prlctlStop (vmName: string) =
    ()

let prlctlExec (vmName: string) (args: string list) =
    // Dummy
    ""

let prlctlExecCurrentUser (vmName: string) (args: string list) =
    prlctlExec vmName args

let resolveSnapshotInfo () =
    let json = prlctlSnapshotList !vmName
    // In real implementation, parse JSON and match snapshot hint
    snapshotId := "snapshot-123"
    snapshotState := "poweroff"
    snapshotName := !snapshotHint

let resolveHostIp () =
    if not (String.IsNullOrEmpty(!hostIp)) then
        !hostIp
    else
        // In real implementation, detect IP via `ifconfig`
        "10.211.55.2"

let isHostPortFree (port: int) =
    // In real implementation, check if port is free
    true

let allocateHostPort () =
    // In real implementation, find a free port
    18426

let resolveHostPort () =
    if isHostPortFree !hostPort then
        !hostPort
    else
        if !hostPortExplicit then
            die $"host port %d{!hostPort} already in use"
        let port = allocateHostPort()
        warn $"host port 18425 busy; using %d{port}"
        port

let wait_for_vm_status (expected: string) (timeout: int) =
    // Dummy
    true

let wait_for_current_user () =
    // Dummy
    true

let resolve_headless_guest_user () =
    // Dummy
    "user"

let guest_current_user_exec (args: string list) =
    prlctlExecCurrentUser !vmName args

let guest_current_user_sh (script: string) =
    // Dummy
    ()

let guest_current_user_tail_file (filePath: string) (lines: int) =
    // Dummy
    ""

let run_logged_guest_current_user_sh (script: string) (logPath: string) (donePath: string) (timeoutS: int) (runnerPath: string) =
    // Dummy
    0

let restore_snapshot (snapshotId: string) =
    say $"Restore snapshot {!snapshotHint} ({snapshotId})"
    prlctlSnapshotSwitch !vmName snapshotId
    let status = prlctlStatus !vmName
    if !snapshotState = "poweroff" || status.Contains("stopped") then
        wait_for_vm_status "stopped" timeoutSnapshotS || die "restored poweroff snapshot did not reach stopped state"
        say $"Start restored snapshot {!snapshotName}"
        prlctlStart !vmName
    elif status.Contains("suspended") then
        say $"Resume restored snapshot {!snapshotName}"
        prlctlResume !vmName
    wait_for_current_user() || die "desktop user did not become ready"

let resolve_latest_version () =
    if not (String.IsNullOrEmpty(!latestVersion)) then
        !latestVersion
    else
        // In real implementation, call `npm view openclaw version`
        "2026.3.13"

let install_latest_release () =
    let installUrlQ = shellQuoteValue !installUrl
    let versionToInstall = if String.IsNullOrEmpty(!installVersion) then !latestVersion else !installVersion
    let versionArgQ = sprintf " --version %s" (shellQuoteValue versionToInstall)
    let script = $"""
        export OPENCLAW_NO_ONBOARD=1
        curl -fsSL {installUrlQ} -o /tmp/openclaw-install.sh
        bash /tmp/openclaw-install.sh{versionArgQ}
        {guestOpenclawBin} --version
    """
    guest_current_user_sh script

let ensure_guest_pnpm_for_dev_update () =
    // Dummy
    ()

let repair_legacy_dev_source_checkout_if_needed () =
    // Dummy
    ()

let run_dev_channel_update () =
    // Dummy
    ()

let verify_dev_channel_update () =
    // Dummy
    ()

let verify_version_contains (needle: string) =
    // Dummy
    ()

let extract_package_version_from_tgz (tgzPath: string) =
    // Dummy
    "2026.3.13"

let extract_package_build_commit_from_tgz (tgzPath: string) =
    // Dummy
    "abc1234"

let pack_main_tgz () =
    if not (String.IsNullOrEmpty(!targetPackageSpec)) then
        say $"Pack target package tgz: {!targetPackageSpec}"
        // In real implementation, call `npm pack`
        mainTgzPath := Path.Combine(mainTgzDir, "openclaw-target.tgz")
        targetPackageSpec := extract_package_version_from_tgz !mainTgzPath
        say $"Packed {!mainTgzPath}"
        say $"Target package version: {!targetPackageSpec}"
    else
        say "Pack current main tgz"
        // In real implementation, call `npm pack`
        mainTgzPath := Path.Combine(mainTgzDir, "openclaw-main-abc1234.tgz")
        packedMainCommitShort := "abc1234"
        say $"Packed {!mainTgzPath}"

let verify_target_version () =
    if not (String.IsNullOrEmpty(!targetPackageSpec)) then
        verify_version_contains !targetPackageSpec
    else
        if String.IsNullOrEmpty(!packedMainCommitShort) then die "packed main commit not captured"
        verify_version_contains !packedMainCommitShort

let current_build_commit () =
    // Dummy
    "abc1234"

let current_control_ui_ready () =
    // Dummy
    true

let acquire_build_lock () =
    // Dummy
    ()

let release_build_lock () =
    // Dummy
    ()

let ensure_current_build () =
    acquire_build_lock()
    // In real implementation, call `pnpm build`
    release_build_lock()

let stage_pack_runtime_deps () =
    // Dummy
    ()

let start_server (hostIp: string) =
    say $"Serve {artifactLabel()} on {hostIp}:{!hostPort}"
    // In real implementation, start Python HTTP server
    serverPid := 12345

let install_main_tgz (hostIp: string) (tempName: string) =
    let tgzUrlQ = shellQuoteValue $"http://{hostIp}:{!hostPort}/{Path.GetFileName(!mainTgzPath)}"
    let script = $"""
        curl -fsSL {tgzUrlQ} -o /tmp/{tempName}
        {guestNpmBin} install -g /tmp/{tempName}
        {guestOpenclawBin} --version
    """
    guest_current_user_sh script

let verify_bundle_permissions () =
    // Dummy
    ()

let run_ref_onboard () =
    // Dummy
    ()

let start_manual_gateway_if_needed () =
    // Dummy
    ()

let verify_gateway () =
    // Dummy
    true

let show_gateway_status_compat () =
    // Dummy
    ()

let verify_turn () =
    // Dummy
    ()

let resolve_dashboard_url () =
    // Dummy
    "http://127.0.0.1:18789/"

let verify_dashboard_load () =
    // Dummy
    ()

let configure_discord_smoke () =
    // Dummy
    ()

let discord_message_id_from_send_log (path: string) =
    // Dummy
    "123456"

let wait_for_discord_host_visibility (nonce: string) =
    // Dummy
    true

let post_host_discord_message (nonce: string) (idFile: string) =
    // Dummy
    File.WriteAllText(idFile, "123456\n")

let wait_for_guest_discord_readback (nonce: string) =
    // Dummy
    true

let run_discord_roundtrip_smoke (phase: string) =
    // Dummy
    ()

let phase_log_path (phaseId: string) =
    Path.Combine(runDir, phaseId + ".log")

let extract_last_version (logPath: string) =
    // Dummy
    "2026.3.13 (abc1234)"

let show_log_excerpt (logPath: string) =
    warn $"log tail: {logPath}"
    // Dummy
    ()

let show_restore_timeout_diagnostics () =
    // Dummy
    ()

let phase_run (phaseId: string) (timeoutS: int) (action: unit -> unit) =
    let logPath = phase_log_path phaseId
    say phaseId
    let startTime = DateTime.Now
    let timedOut = ref false
    try
        action()
    with ex ->
        if DateTime.Now - startTime > TimeSpan.FromSeconds(float timeoutS) then
            timedOut := true
            warn $"{phaseId} timed out after {timeoutS}s"
            File.AppendAllText(logPath, $"timeout after {timeoutS}s\n")
            if phaseId.Contains("restore-snapshot") then
                show_restore_timeout_diagnostics()
            show_log_excerpt logPath
            exit 124
        else
            warn $"{phaseId} failed"
            show_log_excerpt logPath
            exit 1
    0

let write_summary_json () =
    let summaryPath = Path.Combine(runDir, "summary.json")
    // In real implementation, serialize to JSON
    summaryPath

let capture_latest_ref_failure () =
    // Dummy
    0

let run_fresh_main_lane (snapshotId: string) (hostIp: string) =
    phase_run "fresh.restore-snapshot" timeoutSnapshotS (fun () -> restore_snapshot snapshotId)
    phase_run "fresh.install-main" timeoutInstallS (fun () -> install_main_tgz hostIp "openclaw-main-fresh.tgz")
    freshMainVersion := extract_last_version (phase_log_path "fresh.install-main")
    phase_run "fresh.verify-main-version" timeoutVerifyS (fun () -> verify_target_version())
    phase_run "fresh.verify-bundle-permissions" timeoutPermissionS (fun () -> verify_bundle_permissions())
    phase_run "fresh.onboard-ref" timeoutOnboardS (fun () -> run_ref_onboard())
    phase_run "fresh.gateway-start" timeoutGatewayS (fun () -> start_manual_gateway_if_needed())
    phase_run "fresh.gateway-status" timeoutGatewayS (fun () -> verify_gateway())
    freshGatewayStatus := "pass"
    phase_run "fresh.dashboard-load" timeoutDashboardS (fun () -> verify_dashboard_load())
    freshDashboardStatus := "pass"
    phase_run "fresh.first-agent-turn" timeoutAgentS (fun () -> verify_turn())
    freshAgentStatus := "pass"
    if discordSmokeEnabled() then
        freshDiscordStatus := "fail"
        phase_run "fresh.discord-config" timeoutGatewayS (fun () -> configure_discord_smoke())
        phase_run "fresh.discord-roundtrip" timeoutDiscordS (fun () -> run_discord_roundtrip_smoke "fresh")
        freshDiscordStatus := "pass"

let run_upgrade_lane (snapshotId: string) (hostIp: string) =
    phase_run "upgrade.restore-snapshot" timeoutSnapshotS (fun () -> restore_snapshot snapshotId)
    phase_run "upgrade.install-latest" timeoutInstallS (fun () -> install_latest_release())
    latestInstalledVersion := extract_last_version (phase_log_path "upgrade.install-latest")
    phase_run "upgrade.verify-latest-version" timeoutVerifyS (fun () -> verify_version_contains !latestVersion)
    if !checkLatestRef then
        if phase_run "upgrade.latest-ref-precheck" timeoutOnboardS (fun () -> capture_latest_ref_failure()) = 0 then
            upgradePrecheckStatus := "latest-ref-pass"
        else
            upgradePrecheckStatus := "latest-ref-fail"
    else
        upgradePrecheckStatus := "skipped"
    if upgradeUsesHostTgz() then
        phase_run "upgrade.install-main" timeoutInstallS (fun () -> install_main_tgz hostIp "openclaw-main-upgrade.tgz")
        upgradeMainVersion := extract_last_version (phase_log_path "upgrade.install-main")
        phase_run "upgrade.verify-main-version" timeoutVerifyS (fun () -> verify_target_version())
        phase_run "upgrade.verify-bundle-permissions" timeoutPermissionS (fun () -> verify_bundle_permissions())
    else
        phase_run "upgrade.update-dev" timeoutUpdateDevS (fun () -> run_dev_channel_update())
        upgradeMainVersion := extract_last_version (phase_log_path "upgrade.update-dev")
        phase_run "upgrade.verify-dev-channel" timeoutVerifyS (fun () -> verify_dev_channel_update())
    phase_run "upgrade.onboard-ref" timeoutOnboardS (fun () -> run_ref_onboard())
    phase_run "upgrade.gateway-start" timeoutGatewayS (fun () -> start_manual_gateway_if_needed())
    phase_run "upgrade.gateway-status" timeoutGatewayS (fun () -> verify_gateway())
    upgradeGatewayStatus := "pass"
    phase_run "upgrade.dashboard-load" timeoutDashboardS (fun () -> verify_dashboard_load())
    upgradeDashboardStatus := "pass"
    phase_run "upgrade.first-agent-turn" timeoutAgentS (fun () -> verify_turn())
    upgradeAgentStatus := "pass"
    if discordSmokeEnabled() then
        upgradeDiscordStatus := "fail"
        phase_run "upgrade.discord-config" timeoutGatewayS (fun () -> configure_discord_smoke())
        phase_run "upgrade.discord-roundtrip" timeoutDiscordS (fun () -> run_discord_roundtrip_smoke "upgrade")
        upgradeDiscordStatus := "pass"

// Main execution
resolveSnapshotInfo()
if String.IsNullOrEmpty(!snapshotId) then die "failed to resolve snapshot id"
if String.IsNullOrEmpty(!snapshotName) then snapshotName := !snapshotHint
latestVersion := resolve_latest_version()
if String.IsNullOrEmpty(!installVersion) then installVersion := !latestVersion
hostIp := resolveHostIp()
hostPort := resolveHostPort()

say $"VM: {!vmName}"
say $"Snapshot hint: {!snapshotHint}"
say $"Resolved snapshot: {!snapshotName} [{!snapshotState}]"
say $"Latest npm version: {!latestVersion}"
say $"Current head: abc1234" // In real implementation, call `git rev-parse --short HEAD`

if needsHostTgz() then
    pack_main_tgz()
    start_server !hostIp

let freshRc = ref 0
let upgradeRc = ref 0

if !mode = "fresh" || !mode = "both" then
    try
        run_fresh_main_lane !snapshotId !hostIp
        freshMainStatus := "pass"
    with _ ->
        freshMainStatus := "fail"

if !mode = "upgrade" || !mode = "both" then
    try
        run_upgrade_lane !snapshotId !hostIp
        upgradeStatus := "pass"
    with _ ->
        upgradeStatus := "fail"

if not !keepServer && !serverPid <> 0 then
    try
        Process.GetProcessById(!serverPid).Kill()
    with _ -> ()
    serverPid := 0

let summaryJsonPath = write_summary_json()

if !jsonOutput then
    File.ReadAllText(summaryJsonPath) |> printfn "%s"
else
    printfn "\nSummary:"
    if not (String.IsNullOrEmpty(!targetPackageSpec)) then
        printfn "  target-package: %s" !targetPackageSpec
    if not (String.IsNullOrEmpty(!installVersion)) then
        printfn "  baseline-install-version: %s" !installVersion
    printfn "  fresh-main: %s (%s) discord=%s" !freshMainStatus !freshMainVersion !freshDiscordStatus
    printfn "  latest precheck: %s (%s)" !upgradePrecheckStatus !latestInstalledVersion
    printfn "  %s: %s (%s) discord=%s" (upgradeSummaryLabel()) !upgradeStatus !upgradeMainVersion !upgradeDiscordStatus
    printfn "  logs: %s" runDir
    printfn "  summary: %s" summaryJsonPath

if !freshMainStatus = "fail" || !upgradeStatus = "fail" then
    exit 1
