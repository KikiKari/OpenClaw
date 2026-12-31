# abstraction-provenance: {"artifact_sha256": "3e4e3061a358bfd41f1e906dd1c106fe16623d0d0d19fdb6d01aad28532a6953", "source_sha256": "95615daf15acdd0cdb8f7ee4c511a1482058ef3793d285e75dace6c512c7b768", "target_language": "powershell"}
# docker-setup.sh — portiert nach powershell
# Quelle: shell, Manager: docker-setup.sh
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

# powershell-docker-setup.ps1

```powershell
<#
.SYNOPSIS
    Wrapper for the Docker setup script.
.DESCRIPTION
    Resolves the directory containing this script, locates the setup script
    under "scripts/docker/setup.sh" and executes it with the original
    arguments.
    If the setup script is missing, the error message and exit code are
    preserved.
.NOTES
    Exit codes are forwarded from the setup script.
#>

$ErrorActionPreference = 'Stop'

$RootDir = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) (Split-Path -Parent $MyInvocation.MyCommand.Path)

$ScriptPath = Join-Path $RootDir 'scripts\docker\setup.sh'

if (-not (Test-Path $ScriptPath -PathType File)) {
    Write-Error "Docker setup script not found at $ScriptPath"
    exit 1
}

& $ScriptPath $args
```
