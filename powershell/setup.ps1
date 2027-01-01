#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "7254eca8d22e939c75125d6923096f4a0a32e293327cb597eb7ccc54a9de828c", "source_sha256": "53a6908a18055c2a46b63b5da3ddbf4ea5f6b1867c1482c1dcc8903c3ab7b89a", "target_language": "powershell"}
# setup.sh — portiert nach powershell
# Quelle: shell, Manager: setup.sh
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

# One-time host setup for rootless OpenClaw in Podman. Uses the current
# non-root user throughout, builds or pulls the image into that user's Podman
# store, writes config under ~/.openclaw by default, and uses the repo-local
# launch script at ./scripts/run-openclaw-podman.sh.
#
# Usage: ./scripts/podman/setup.ps1 [--quadlet|--container]
#   --quadlet   Install a Podman Quadlet as the current user's systemd service
#   --container Only install image + config; you start the container manually (default)
#   Or set OPENCLAW_PODMAN_QUADLET=1 (or 0) to choose without a flag.
#
# After this, start the gateway manually:
#   ./scripts/run-openclaw-podman.sh launch
#   ./scripts/run-openclaw-podman.sh launch setup
# Or, if you used --quadlet:
#   systemctl --user start openclaw.service

$ErrorActionPreference = 'Stop'

function Fail {
    param([string]$Message)
    [Console]::Error.WriteLine($Message)
    exit 1
}

function Require-Command {
    param([string]$Name)
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        Fail "Missing dependency: $Name"
    }
}

function Invoke-CheckedNative {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter()][string[]]$NativeArguments = @()
    )
    & $Name @NativeArguments
    if ($global:LASTEXITCODE -ne 0) {
        Fail "Command failed: $Name"
    }
}

function Test-NativeSuccess {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter()][string[]]$NativeArguments = @()
    )
    & $Name @NativeArguments *> $null
    return ($global:LASTEXITCODE -eq 0)
}

function Validate-SingleLineValue {
    param([string]$Label, [string]$Value)
    if ($Value.Contains("`n") -or $Value.Contains("`r")) {
        Fail "Invalid $Label`: control characters are not allowed."
    }
}

function Validate-AbsolutePath {
    param([string]$Label, [string]$Value)
    Validate-SingleLineValue $Label $Value
    if (-not $Value.StartsWith('/')) {
        Fail "Invalid $Label`: expected an absolute path."
    }
    if ($Value.Contains('//')) {
        Fail "Invalid $Label`: repeated slashes are not allowed."
    }
    if ($Value -match '(^|/)\.($|/)|(^|/)\.\.($|/)') {
        Fail "Invalid $Label`: dot path segments are not allowed."
    }
}

function Validate-MountSourcePath {
    param([string]$Label, [string]$Value)
    Validate-AbsolutePath $Label $Value
    if ($Value.Contains(':')) {
        Fail "Invalid $Label`: ':' is not allowed in Podman bind-mount source paths."
    }
}

function Validate-ContainerName {
    param([string]$Value)
    Validate-SingleLineValue 'container name' $Value
    if ($Value -notmatch '^[A-Za-z0-9][A-Za-z0-9_.-]*$') {
        Fail "Invalid container name: $Value"
    }
}

function Validate-ImageName {
    param([string]$Value)
    Validate-SingleLineValue 'image name' $Value
    if ($Value -match '^(oci-archive|docker-archive|dir|oci|containers-storage|docker-daemon|archive):') {
        Fail "Invalid image name: transport prefixes are not allowed: $Value"
    }
    if ($Value -notmatch '^[A-Za-z0-9][A-Za-z0-9._/:@-]*$') {
        Fail "Invalid image name: $Value"
    }
}

function Get-PathItem {
    param([string]$Path)
    try {
        return Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    }
    catch {
        return $null
    }
}

function Test-IsSymlink {
    param([System.IO.FileSystemInfo]$Item)
    return (($Item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)
}

function Ensure-SafeExistingDirectory {
    param([string]$Label, [string]$Directory)
    Validate-AbsolutePath $Label $Directory
    $item = Get-PathItem $Directory
    if ($null -eq $item -or -not $item.PSIsContainer) {
        Fail "Missing $Label`: $Directory"
    }
    if (Test-IsSymlink $item) {
        Fail "Unsafe $Label`: symlinks are not allowed ($Directory)"
    }
}

function Get-StatValue {
    param([string]$Path, [ValidateSet('uid', 'mode')][string]$Kind)

    if ($IsLinux) {
        $format = if ($Kind -eq 'uid') { '%u' } else { '%a' }
        $result = & stat -c $format -- $Path 2>$null
    }
    else {
        $format = if ($Kind -eq 'uid') { '%u' } else { '%Lp' }
        $result = & stat -f $format $Path 2>$null
    }
    if ($global:LASTEXITCODE -ne 0) {
        Fail "Unable to inspect path: $Path"
    }
    return ([string]$result).Trim()
}

function Ensure-PrivateExistingDirectoryOwnedByUser {
    param([string]$Label, [string]$Directory)
    Ensure-SafeExistingDirectory $Label $Directory
    $uid = Get-StatValue $Directory 'uid'
    $currentUid = (& id -u).Trim()
    if ($global:LASTEXITCODE -ne 0 -or $uid -ne $currentUid) {
        Fail "Unsafe $Label`: not owned by current user ($Directory)"
    }

    $modeText = Get-StatValue $Directory 'mode'
    try {
        $mode = [Convert]::ToInt32($modeText, 8)
    }
    catch {
        Fail "Unable to inspect permissions for $Directory"
    }
    if (($mode -band 18) -ne 0) {
        Fail "Unsafe $Label`: group/other writable ($Directory)"
    }
}

function Ensure-SafeWriteFilePath {
    param([string]$Label, [string]$File)
    Validate-AbsolutePath $Label $File
    $item = Get-PathItem $File
    if ($null -ne $item) {
        if (Test-IsSymlink $item) {
            Fail "Unsafe $Label`: symlinks are not allowed ($File)"
        }
        if ($item.PSIsContainer) {
            Fail "Unsafe $Label`: expected a regular file ($File)"
        }
    }
    $parent = [System.IO.Path]::GetDirectoryName($File)
    Ensure-SafeExistingDirectory "$Label parent directory" $parent
}

function Set-FileMode {
    param([string]$Path, [string]$Mode)
    & chmod $Mode -- $Path 2>$null
    if ($global:LASTEXITCODE -ne 0) {
        Fail "Unable to set permissions on $Path"
    }
}

function Write-FileAtomically {
    param([string]$File, [string]$Mode, [string]$Content)
    Ensure-SafeWriteFilePath 'output file' $File
    $directory = [System.IO.Path]::GetDirectoryName($File)
    $temporary = Join-Path $directory ('.tmp.' + [Guid]::NewGuid().ToString('N'))
    try {
        [System.IO.File]::WriteAllText(
            $temporary,
            $Content,
            [System.Text.UTF8Encoding]::new($false)
        )
        Set-FileMode $temporary $Mode
        [System.IO.File]::Move($temporary, $File, $true)
    }
    finally {
        if (Test-Path -LiteralPath $temporary) {
            Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue
        }
    }
}

function Validate-Port {
    param([string]$Label, [string]$Value)
    if ($Value -notmatch '^[0-9]{1,5}$') {
        Fail "Invalid $Label`: must be numeric."
    }
    $number = [int]::Parse($Value, [Globalization.CultureInfo]::InvariantCulture)
    if ($number -lt 1 -or $number -gt 65535) {
        Fail "Invalid $Label`: out of range."
    }
}

function Resolve-UserHome {
    param([string]$User)

    if (Get-Command getent -ErrorAction SilentlyContinue) {
        $entry = & getent passwd $User 2>$null
        if ($global:LASTEXITCODE -eq 0 -and $entry) {
            $fields = ([string]$entry).Split(':')
            if ($fields.Count -ge 6 -and $fields[5]) {
                return $fields[5]
            }
        }
    }
    if (Test-Path -LiteralPath '/etc/passwd') {
        foreach ($line in [System.IO.File]::ReadLines('/etc/passwd')) {
            $fields = $line.Split(':')
            if ($fields.Count -ge 6 -and $fields[0] -ceq $User -and $fields[5]) {
                return $fields[5]
            }
        }
    }
    return "/home/$User"
}

function New-GatewayToken {
    $bytes = [byte[]]::new(32)
    [System.Security.Cryptography.RandomNumberGenerator]::Fill($bytes)
    return [Convert]::ToHexString($bytes).ToLowerInvariant()
}

function Seed-LocalControlUiOrigins {
    param([string]$File, [string]$Port)

    Ensure-SafeWriteFilePath 'config file' $File
    $directory = [System.IO.Path]::GetDirectoryName($File)
    $temporary = Join-Path $directory ('.config.tmp.' + [Guid]::NewGuid().ToString('N'))

    try {
        try {
            $data = Get-Content -LiteralPath $File -Raw -ErrorAction Stop |
                ConvertFrom-Json -AsHashtable -ErrorAction Stop
        }
        catch {
            [Console]::Error.WriteLine(
                "Warning: unable to seed gateway.controlUi.allowedOrigins in $File`: existing config is not strict JSON ($($_.Exception.Message)). Leaving file unchanged."
            )
            return
        }

        if ($data -isnot [System.Collections.IDictionary]) {
            [Console]::Error.WriteLine("$File`: expected top-level object")
            return
        }

        if (-not $data.Contains('gateway')) {
            $data['gateway'] = [ordered]@{}
        }
        $gateway = $data['gateway']
        if ($gateway -isnot [System.Collections.IDictionary]) {
            [Console]::Error.WriteLine("$File`: expected gateway object")
            return
        }
        if (-not $gateway.Contains('mode')) {
            $gateway['mode'] = 'local'
        }
        if (-not $gateway.Contains('controlUi')) {
            $gateway['controlUi'] = [ordered]@{}
        }
        $controlUi = $gateway['controlUi']
        if ($controlUi -isnot [System.Collections.IDictionary]) {
            [Console]::Error.WriteLine("$File`: expected gateway.controlUi object")
            return
        }

        $cleaned = [System.Collections.Generic.List[string]]::new()
        $allowed = $controlUi['allowedOrigins']
        if ($allowed -is [System.Collections.IList]) {
            foreach ($origin in $allowed) {
                if ($origin -isnot [string]) {
                    continue
                }
                $normalized = $origin.Trim()
                if (-not $normalized) {
                    continue
                }
                if ($normalized.StartsWith('http://', [StringComparison]::Ordinal)) {
                    $hostPort = $normalized.Substring(7)
                    $host = $hostPort.Split(':', 2)[0]
                    if ($host -ceq '127.0.0.1' -or $host -ceq 'localhost') {
                        continue
                    }
                }
                $cleaned.Add($normalized)
            }
        }

        $cleaned.Add("http://127.0.0.1:$Port")
        $cleaned.Add("http://localhost:$Port")
        $controlUi['allowedOrigins'] = @($cleaned.ToArray())

        $json = ConvertTo-Json -InputObject $data -Depth 100
        [System.IO.File]::WriteAllText(
            $temporary,
            $json + "`n",
            [System.Text.UTF8Encoding]::new($false)
        )
        Set-FileMode $temporary '600'
        [System.IO.File]::Move($temporary, $File, $true)
    }
    finally {
        if (Test-Path -LiteralPath $temporary) {
            Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue
        }
    }
}

function Upsert-EnvironmentVariable {
    param([string]$File, [string]$Key, [string]$Value)

    Ensure-SafeWriteFilePath 'env file' $File
    $directory = [System.IO.Path]::GetDirectoryName($File)
    $temporary = Join-Path $directory ('.env.tmp.' + [Guid]::NewGuid().ToString('N'))
    try {
        if (Test-Path -LiteralPath $File -PathType Leaf) {
            $content = [System.IO.File]::ReadAllText($File)
            $pattern = '(?m)^' + [regex]::Escape($Key) + '=.*$'
            if ([regex]::IsMatch($content, $pattern)) {
                $content = [regex]::Replace($content, $pattern, [System.Text.RegularExpressions.MatchEvaluator]{
                    param($match)
                    return "$Key=$Value"
                })
            }
            else {
                if ($content.Length -gt 0 -and -not $content.EndsWith("`n")) {
                    $content += "`n"
                }
                $content += "$Key=$Value`n"
            }
        }
        else {
            $content = "$Key=$Value`n"
        }

        [System.IO.File]::WriteAllText(
            $temporary,
            $content,
            [System.Text.UTF8Encoding]::new($false)
        )
        [System.IO.File]::Move($temporary, $File, $true)
        Set-FileMode $File '600'
    }
    finally {
        if (Test-Path -LiteralPath $temporary) {
            Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue
        }
    }
}

$scriptArguments = @($args)
$scriptDirectory = $PSScriptRoot
if ($env:OPENCLAW_REPO_PATH) {
    $REPO_PATH = $env:OPENCLAW_REPO_PATH
}
else {
    $REPO_PATH = [System.IO.Path]::GetFullPath((Join-Path $scriptDirectory '../..'))
}
$RUN_SCRIPT_SRC = Join-Path $REPO_PATH 'scripts/run-openclaw-podman.sh'
$QUADLET_TEMPLATE = Join-Path $REPO_PATH 'scripts/podman/openclaw.container.in'

if ($env:USER) {
    $OPENCLAW_USER = $env:USER
}
else {
    $OPENCLAW_USER = (& id -un).Trim()
    if ($global:LASTEXITCODE -ne 0) {
        Fail 'Unable to determine current user.'
    }
}
$OPENCLAW_HOME = $env:HOME
$OPENCLAW_CONFIG_DIR = $env:OPENCLAW_CONFIG_DIR
$OPENCLAW_WORKSPACE_DIR = $env:OPENCLAW_WORKSPACE_DIR
$OPENCLAW_IMAGE = if ($env:OPENCLAW_PODMAN_IMAGE) {
    $env:OPENCLAW_PODMAN_IMAGE
} elseif ($env:OPENCLAW_IMAGE) {
    $env:OPENCLAW_IMAGE
} else {
    'openclaw:local'
}
$OPENCLAW_CONTAINER_NAME = if ($env:OPENCLAW_PODMAN_CONTAINER) {
    $env:OPENCLAW_PODMAN_CONTAINER
} else {
    'openclaw'
}
if ($IsLinux) {
    $PLATFORM_NAME = 'Linux'
} elseif ($IsMacOS) {
    $PLATFORM_NAME = 'Darwin'
} else {
    $PLATFORM_NAME = 'Windows'
}
$HOST_GATEWAY_PORT = if ($env:OPENCLAW_PODMAN_GATEWAY_HOST_PORT) {
    $env:OPENCLAW_PODMAN_GATEWAY_HOST_PORT
} elseif ($env:OPENCLAW_GATEWAY_PORT) {
    $env:OPENCLAW_GATEWAY_PORT
} else {
    '18789'
}
$QUADLET_GATEWAY_PORT = '18789'

$INSTALL_QUADLET = $false
foreach ($argument in $scriptArguments) {
    if ($argument -ceq '--quadlet') {
        $INSTALL_QUADLET = $true
    }
    elseif ($argument -ceq '--container') {
        $INSTALL_QUADLET = $false
    }
}
if ($env:OPENCLAW_PODMAN_QUADLET) {
    switch ($env:OPENCLAW_PODMAN_QUADLET.ToLowerInvariant()) {
        { $_ -in @('1', 'yes', 'true') } { $INSTALL_QUADLET = $true; break }
        { $_ -in @('0', 'no', 'false') } { $INSTALL_QUADLET = $false; break }
    }
}
if ($INSTALL_QUADLET -and $PLATFORM_NAME -ne 'Linux') {
    Fail '--quadlet is only supported on Linux with systemd user services.'
}

$SEED_GATEWAY_PORT = $HOST_GATEWAY_PORT
if ($INSTALL_QUADLET) {
    $SEED_GATEWAY_PORT = $QUADLET_GATEWAY_PORT
}

Require-Command 'podman'
$currentUid = (& id -u).Trim()
if ($global:LASTEXITCODE -ne 0) {
    Fail 'Unable to determine current user ID.'
}
if ($currentUid -eq '0') {
    [Console]::Error.WriteLine('Run scripts/podman/setup.sh as your normal user so Podman stays rootless.')
    exit 1
}
if ($OPENCLAW_IMAGE -ceq 'openclaw:local' -and -not (Test-Path -LiteralPath (Join-Path $REPO_PATH 'Dockerfile') -PathType Leaf)) {
    [Console]::Error.WriteLine("Dockerfile not found at $REPO_PATH. Set OPENCLAW_REPO_PATH to the repo root.")
    exit 1
}
if (-not (Test-Path -LiteralPath $RUN_SCRIPT_SRC -PathType Leaf)) {
    [Console]::Error.WriteLine("Launch script not found at $RUN_SCRIPT_SRC.")
    exit 1
}

if (-not $OPENCLAW_HOME) {
    $OPENCLAW_HOME = Resolve-UserHome $OPENCLAW_USER
}
if (-not $OPENCLAW_HOME) {
    [Console]::Error.WriteLine("Unable to resolve HOME for user $OPENCLAW_USER.")
    exit 1
}
if (-not $OPENCLAW_CONFIG_DIR) {
    $OPENCLAW_CONFIG_DIR = Join-Path $OPENCLAW_HOME '.openclaw'
}
if (-not $OPENCLAW_WORKSPACE_DIR) {
    $OPENCLAW_WORKSPACE_DIR = Join-Path $OPENCLAW_CONFIG_DIR 'workspace'
}

Validate-AbsolutePath 'home directory' $OPENCLAW_HOME
Validate-MountSourcePath 'config directory' $OPENCLAW_CONFIG_DIR
Validate-MountSourcePath 'workspace directory' $OPENCLAW_WORKSPACE_DIR
Validate-ContainerName $OPENCLAW_CONTAINER_NAME
Validate-ImageName $OPENCLAW_IMAGE
Validate-Port 'gateway host port' $HOST_GATEWAY_PORT
Validate-Port 'seed gateway port' $SEED_GATEWAY_PORT

Invoke-CheckedNative 'install' @('-d', '-m', '700', '--', $OPENCLAW_CONFIG_DIR, $OPENCLAW_WORKSPACE_DIR)
Ensure-PrivateExistingDirectoryOwnedByUser 'config directory' $OPENCLAW_CONFIG_DIR
Ensure-PrivateExistingDirectoryOwnedByUser 'workspace directory' $OPENCLAW_WORKSPACE_DIR

$BUILD_ARGS = [System.Collections.Generic.List[string]]::new()
if ($env:OPENCLAW_DOCKER_APT_PACKAGES) {
    $BUILD_ARGS.Add('--build-arg')
    $BUILD_ARGS.Add("OPENCLAW_DOCKER_APT_PACKAGES=$env:OPENCLAW_DOCKER_APT_PACKAGES")
}
if ($env:OPENCLAW_EXTENSIONS) {
    $BUILD_ARGS.Add('--build-arg')
    $BUILD_ARGS.Add("OPENCLAW_EXTENSIONS=$env:OPENCLAW_EXTENSIONS")
}

if ($OPENCLAW_IMAGE -ceq 'openclaw:local') {
    Write-Output "Building image $OPENCLAW_IMAGE ..."
    $buildArguments = @('build', '-t', $OPENCLAW_IMAGE, '-f', (Join-Path $REPO_PATH 'Dockerfile')) + @($BUILD_ARGS.ToArray()) + @($REPO_PATH)
    Invoke-CheckedNative 'podman' $buildArguments
}
else {
    if (Test-NativeSuccess 'podman' @('image', 'exists', $OPENCLAW_IMAGE)) {
        Write-Output "Using existing image $OPENCLAW_IMAGE"
    }
    else {
        Write-Output "Pulling image $OPENCLAW_IMAGE ..."
        Invoke-CheckedNative 'podman' @('pull', $OPENCLAW_IMAGE)
    }
}

$ENV_FILE = Join-Path $OPENCLAW_CONFIG_DIR '.env'
if (-not (Test-Path -LiteralPath $ENV_FILE -PathType Leaf)) {
    $TOKEN = New-GatewayToken
    Write-FileAtomically $ENV_FILE '600' "OPENCLAW_GATEWAY_TOKEN=$TOKEN`n"
    Write-Output "Generated OPENCLAW_GATEWAY_TOKEN and wrote it to $ENV_FILE"
}
Upsert-EnvironmentVariable $ENV_FILE 'OPENCLAW_PODMAN_CONTAINER' $OPENCLAW_CONTAINER_NAME
Upsert-EnvironmentVariable $ENV_FILE 'OPENCLAW_PODMAN_IMAGE' $OPENCLAW_IMAGE

$CONFIG_JSON = Join-Path $OPENCLAW_CONFIG_DIR 'openclaw.json'
if (-not (Test-Path -LiteralPath $CONFIG_JSON -PathType Leaf)) {
    $initialConfig = @"
{
  "gateway": {
    "mode": "local",
        "controlUi": {
          "allowedOrigins": [
        "http://127.0.0.1:$SEED_GATEWAY_PORT",
        "http://localhost:$SEED_GATEWAY_PORT"
      ]
    }
  }
}
"@
    Write-FileAtomically $CONFIG_JSON '600' ($initialConfig + "`n")
    Write-Output "Wrote minimal config to $CONFIG_JSON"
}
Seed-LocalControlUiOrigins $CONFIG_JSON $SEED_GATEWAY_PORT

if ($INSTALL_QUADLET) {
    $QUADLET_DIR = Join-Path $OPENCLAW_HOME '.config/containers/systemd'
    $QUADLET_DST = Join-Path $QUADLET_DIR 'openclaw.container'
    Write-Output "Installing Quadlet to $QUADLET_DST ..."
    [System.IO.Directory]::CreateDirectory($QUADLET_DIR) | Out-Null
    Ensure-SafeExistingDirectory 'quadlet directory' $QUADLET_DIR

    if (-not (Test-Path -LiteralPath $QUADLET_TEMPLATE -PathType Leaf)) {
        Fail "Missing Quadlet template: $QUADLET_TEMPLATE"
    }
    $quadletContent = [System.IO.File]::ReadAllText($QUADLET_TEMPLATE)
    $quadletContent = $quadletContent.Replace('{{OPENCLAW_HOME}}', $OPENCLAW_HOME)
    $quadletContent = $quadletContent.Replace('{{OPENCLAW_CONFIG_DIR}}', $OPENCLAW_CONFIG_DIR)
    $quadletContent = $quadletContent.Replace('{{OPENCLAW_WORKSPACE_DIR}}', $OPENCLAW_WORKSPACE_DIR)
    $quadletContent = $quadletContent.Replace('{{IMAGE_NAME}}', $OPENCLAW_IMAGE)
    $quadletContent = $quadletContent.Replace('{{CONTAINER_NAME}}', $OPENCLAW_CONTAINER_NAME)
    Write-FileAtomically $QUADLET_DST '644' $quadletContent

    if (Get-Command systemctl -ErrorAction SilentlyContinue) {
        Write-Output 'Reloading and starting user service...'
        $reloadSucceeded = Test-NativeSuccess 'systemctl' @('--user', 'daemon-reload')
        $startSucceeded = $false
        if ($reloadSucceeded) {
            $startSucceeded = Test-NativeSuccess 'systemctl' @('--user', 'start', 'openclaw.service')
        }
        if ($reloadSucceeded -and $startSucceeded) {
            Write-Output 'Quadlet installed and service started.'
        }
        else {
            [Console]::Error.WriteLine('Quadlet installed, but automatic start failed.')
            [Console]::Error.WriteLine('Try: systemctl --user daemon-reload && systemctl --user start openclaw.service')
            if (Get-Command loginctl -ErrorAction SilentlyContinue) {
                [Console]::Error.WriteLine("For boot persistence on headless hosts, you may also need: sudo loginctl enable-linger $OPENCLAW_USER")
            }
        }
    }
    else {
        [Console]::Error.WriteLine('systemctl not found; Quadlet installed but not started.')
    }
}
else {
    Write-Output 'Container setup complete.'
}

Write-Output ''
Write-Output 'Next:'
Write-Output '  ./scripts/run-openclaw-podman.sh launch'
Write-Output '  ./scripts/run-openclaw-podman.sh launch setup'
Write-Output "  openclaw --container $OPENCLAW_CONTAINER_NAME dashboard --no-open"
