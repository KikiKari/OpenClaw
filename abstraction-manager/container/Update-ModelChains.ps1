# Run in an administrative PowerShell on the Windows Docker host.
# Patches both running containers and preserves their original files.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$revision = '4d85e9fac0339006424b90650e1456602f9e0211'
$expected = '4d1a1f89a66d1f36c5e0d71eab95538e07a80be8968a41325d65c0ae82cb14a0'
$directory = Join-Path $env:LOCALAPPDATA 'AbstractionManager\model-chains'
New-Item -ItemType Directory -Force $directory | Out-Null
$updater = Join-Path $directory 'update-model-chains.py'
Invoke-WebRequest -UseBasicParsing -Uri "https://raw.githubusercontent.com/KikiKari/OpenClaw/$revision/abstraction-manager/container/update-model-chains.py" -OutFile $updater
if ((Get-FileHash $updater -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expected) { throw 'Updater checksum mismatch.' }

function Invoke-Docker {
    param([string[]]$Arguments)
    $result = & docker @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Docker failed: $($Arguments[0]) $($Arguments[1])" }
    return $result
}

$targets = @('openclaw-node', 'abstractions-manager')
$containers = @{}
foreach ($name in $targets) {
    $info = (Invoke-Docker -Arguments @('inspect', $name) | ConvertFrom-Json)[0]
    if (-not $info.State.Running) { throw "$name is not running. Start the existing container and rerun." }
    $python = (& docker exec $name sh -c 'command -v python3 || command -v python')
    if ($LASTEXITCODE -ne 0 -or -not $python) { throw "No Python in $name; nothing has been changed." }
    $containers[$name] = @{ Info = $info; Python = ($python | Select-Object -First 1).Trim() }
    Invoke-Docker -Arguments @('cp', $updater, "${name}:/tmp/update-model-chains.py") | Out-Null
    # Validate both containers before changing either one.
    Invoke-Docker -Arguments @('exec', '--user', '0', $name, $containers[$name].Python, '/tmp/update-model-chains.py') | Out-Host
}

foreach ($name in $targets) {
    $info = $containers[$name].Info
    $python = $containers[$name].Python
    # Never interrupt an in-flight translation. This can wait for the current manager cycle.
    do {
        $status = & docker exec --user 0 $name $python /tmp/update-model-chains.py --idle
        $exit = $LASTEXITCODE
        if ($exit -eq 3) { Write-Host "${name}: waiting for the active translation cycle to finish..."; Start-Sleep -Seconds 15 }
        elseif ($exit -ne 0) { throw "Cannot check active work in $name." }
    } while ($exit -eq 3)
    Invoke-Docker -Arguments @('exec', '--user', '0', $name, $python, '/tmp/update-model-chains.py', '--apply') | Out-Host
    $reportPath = Join-Path $directory "$name-models.json"
    Invoke-Docker -Arguments @('cp', "${name}:/tmp/abstraction-model-update.json", $reportPath) | Out-Null
    $report = Get-Content -Raw $reportPath | ConvertFrom-Json
    $build = Join-Path $directory "$name-image"
    New-Item -ItemType Directory -Force $build | Out-Null
    $dockerfile = @("FROM $($info.Image)")
    $index = 0
    foreach ($file in $report) {
        if ($file.backup) {
            Invoke-Docker -Arguments @('cp', "${name}:$($file.backup)", (Join-Path $directory "$name-backup-$index.py")) | Out-Null
        }
        $mounted = @($info.Mounts | Where-Object { $file.path -eq $_.Destination -or $file.path.StartsWith($_.Destination.TrimEnd('/') + '/') }).Count -gt 0
        if (-not $mounted) {
            $localName = "model-$index.py"
            Invoke-Docker -Arguments @('cp', "${name}:$($file.path)", (Join-Path $build $localName)) | Out-Null
            $copyPaths = ConvertTo-Json -Compress -InputObject @($localName, $file.path)
            $dockerfile += "COPY --chown=$($file.uid):$($file.gid) --chmod=$($file.mode) $copyPaths"
        }
        $index++
    }
    if ($dockerfile.Count -gt 1) {
        $image = "local/${name}:model-chains-$($expected.Substring(0,12))"
        [IO.File]::WriteAllLines((Join-Path $build 'Dockerfile'), $dockerfile, [Text.UTF8Encoding]::new($false))
        Invoke-Docker -Arguments @('build', '--pull=false', '--tag', $image, $build) | Out-Host
        Write-Host "Image for future recreation: $image"
        Write-Host "Use this image in the existing Compose/start configuration; current volume contents and container files are already updated."
    }
    # Recheck before restart: a scheduler may have started work while the image was built.
    $null = & docker exec --user 0 $name $python /tmp/update-model-chains.py --idle
    if ($LASTEXITCODE -eq 0) {
        Invoke-Docker -Arguments @('restart', '--timeout', '30', $name) | Out-Host
    } elseif ($LASTEXITCODE -eq 3) {
        Write-Host "$name has active work; it will load the updated Python modules on its next worker/manager process. No restart performed."
    } else { throw "Could not recheck $name before restart." }
    Invoke-Docker -Arguments @('exec', '--user', '0', $name, $python, '/tmp/update-model-chains.py') | Out-Host
}
foreach ($name in $targets) {
    Invoke-Docker -Arguments @('exec', '--user', '0', $name, $containers[$name].Python, '/tmp/update-model-chains.py', '--smoke') | Out-Host
}
Write-Host "Reports and rollback files: $directory"
Write-Host 'No model weights were removed. The Windows Companion app was not modified.'
