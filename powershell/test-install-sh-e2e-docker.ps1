# abstraction-provenance: {"artifact_sha256": "444c34ba56f6b3efef24c7ae56765c1b75112883d934e9a618a1066336205b13", "source_sha256": "1f77fc80808b4319820c203b7520ebcb8066832006aba1fc94e1ff34d765169d", "target_language": "powershell"}
# test-install-sh-e2e-docker.sh — portiert nach powershell
# Quelle: shell, Manager: test-install-sh-e2e-docker.sh
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

# powershell\test-install-sh-e2e-docker.ps1

```powershell
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$RootDir = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) '..'
$RootDir = [System.IO.Path]::GetFullPath($RootDir)

$ImageName = $env:OPENCLAW_INSTALL_E2E_IMAGE -or 'openclaw-install-e2e:local'
$InstallUrl = $env:OPENCLAW_INSTALL_URL -or 'https://openclaw.bot/install.sh'

$OpenAiApiKey = $env:OPENAI_API_KEY
$AnthropicApiKey = $env:ANTHROPIC_API_KEY
$AnthropicApiToken = $env:ANTHROPIC_API_TOKEN
$OpenClawE2eModels = $env:OPENCLAW_E2E_MODELS

Write-Output '==> Build image: $ImageName'
docker build `
  -t $ImageName `
  -f [System.IO.Path]::Combine($RootDir, 'scripts', 'docker', 'install-sh-e2e', 'Dockerfile') `
  $RootDir | Out-Null

Write-Output '==> Run E2E installer test'
docker run --rm `
  -e "OPENCLAW_INSTALL_URL=$InstallUrl" `
  -e "OPENCLAW_INSTALL_TAG=$env:OPENCLAW_INSTALL_TAG -or latest" `
  -e "OPENCLAW_E2E_MODELS=$OpenClawE2eModels" `
  -e "OPENCLAW_INSTALL_E2E_PREVIOUS=$env:OPENCLAW_INSTALL_E2E_PREVIOUS -or ''" `
  -e "OPENCLAW_INSTALL_E2E_SKIP_PREVIOUS=$env:OPENCLAW_INSTALL_E2E_SKIP_PREVIOUS -or 0" `
  -e OPENCLAW_NO_ONBOARD=1 `
  -e "OPENAI_API_KEY=$OpenAiApiKey" `
  -e "ANTHROPIC_API_KEY=$AnthropicApiKey" `
  -e "ANTHROPIC_API_TOKEN=$AnthropicApiToken" `
  $ImageName
```
