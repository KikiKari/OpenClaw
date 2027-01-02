# abstraction-provenance: {"artifact_sha256": "7b1bec479190f006868c5d01367a0673b3b1218c96889f08b6be8673df873274", "source_sha256": "f7a76c5c3640a654941302a74483ed8a4f96f262c1a99d2bcf71a750adf4df23", "target_language": "powershell"}
# import-supplied-alternates.py — portiert nach powershell
# Quelle: python, Manager: import-supplied-alternates.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

# -*- mode: powershell -*-
$filePath = "/home/openclaw/.openclaw/workspace/media/inbound/openclaw-staged-4a0f3da0-ea5e-41ad-8527-5aa869e3cd3c/input-pasted-text-1794659088476---c114e4ae-c1fe-4fd6-af63-306d179bafb7.txt"
$text = Get-Content -Path $filePath -Raw

$patterns = @{
    'ELEVENLABS_CODEX_API_KEY' = '(?m)^\ufür codex:\s*(sk_[A-Za-z0-9]+)\s*$'
    'GH_CODEX_FINE_GRAINED_PAT' = '(?m)^Codex=(github_pat_[A-Za-z0-9_]+)\s*$'
    'BANANA_TOKEN_ALT' = '(?m)^\ALT BANANA_TOKEN="([^"\n]+)"'
    'CLAUDE_SECRET_VAULT' = '(?m)^claude secret-vault\s*\n([^\s]+)'
    'LINEAR_API_ATTACHMENT' = '(?m)^(lin_api_[A-Za-z0-9]+)\s*$'
    'LINEAR_API_ALT' = '(?m)^Linear_API="([^"\n]+)"'
}

$values = @{}

foreach ($name in $patterns.Keys) {
    $pattern = $patterns[$name]
    $matches = [regex]::Matches($text, $pattern)
    
    if ($matches.Count -ne 1) {
        Write-Error "Unable to uniquely identify $name; no import performed."
        exit 1
    }
    
    $value = $matches[0].Value
    $values[$name] = $value
}

$payload = ''
foreach ($entry in $values.GetEnumerator()) {
    $key = $entry.Key
    $val = $entry.Value
    $jsonVal = $val | ConvertFrom-Json | ConvertTo-Json -Depth 10
    $payload += "$key=$jsonVal`n"
}

$result = & openclaw secrets store import --from - --kind secret --yes -Input $payload

if ($LASTEXITCODE) {
    Write-Error "Import failed; values withheld."
    exit 1
}

$sortedKeys = $values.Keys | Sort-Object
Write-Output "Imported: $($sortedKeys -join ', ')"
