# abstraction-provenance: {"artifact_sha256": "942780de0e591ce555e361bb5b65fec49ff654cd85f338413eee221cb64d4bbe", "source_sha256": "f01a1a7ac46054c631b27d8f3e127238ed7417a0fe38ecb59857573bd355603f", "target_language": "powershell"}
# guard-inventory-utils.mjs — portiert nach powershell
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/guard-inventory-utils.mjs
# Erzeugt: 2026-12-10 durch ABSTRACTIONS_MANAGER.py

# guard-inventory-utils.ps1

using namespace System.Collections.Generic

# PowerShell 7.0+ requires explicit module imports for some features
# Note: This script assumes TypeScript compiler (typescript) is available via npm or similar
# and that the TypeScript library is accessible via a Node.js host or similar mechanism.
# Since PowerShell cannot natively execute TypeScript compiler APIs directly,
# we simulate the behavior using a helper script or external process if needed.
# For this port, we assume a Node.js host is available to provide TypeScript services.

# Global cache for parsed TypeScript source files
$script:parsedTypeScriptSourceCache = @{}

# Helper: Normalize repository path (convert backslashes to forward slashes)
function Normalize-RepoPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [string]$FilePath
    )

    $relativePath = Resolve-Path -Path $FilePath -Relative -RelativeBasePath $RepoRoot
    # Remove leading ./
    if ($relativePath -like "./*") {
        $relativePath = $relativePath.Substring(2)
    }
    # Normalize separators to forward slashes
    return $relativePath -replace '\\', '/'
}

# Helper: Resolve repository specifier
function Resolve-RepoSpecifier {
    param(
        [Parameter(Mandatory = $true)]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [string]$Specifier,

        [Parameter(Mandatory = $true)]
        [string]$ImporterFile
    )

    if ($Specifier -like "./*" -or $Specifier -like "../*") {
        $resolvedPath = Join-Path -Path (Split-Path -Path $ImporterFile -Parent) -ChildPath $Specifier
        $resolvedPath = Resolve-Path -Path $resolvedPath -ErrorAction SilentlyContinue
        if ($null -eq $resolvedPath) {
            return $null
        }
        return Normalize-RepoPath -RepoRoot $RepoRoot -FilePath $resolvedPath.ProviderPath
    }
    elseif ($Specifier -like "/*") {
        return Normalize-RepoPath -RepoRoot $RepoRoot -FilePath $Specifier
    }
    else {
        return $null
    }
}

# Helper: Write line to stream
function Write-Line {
    param(
        [Parameter(Mandatory = $true)]
        $Stream,

        [Parameter(Mandatory = $true)]
        [string]$Text
    )

    $Stream.WriteLine("$Text")
}

# Helper: Diff inventory entries
function Diff-InventoryEntries {
    param(
        [Parameter(Mandatory = $true)]
        [array]$Expected,

        [Parameter(Mandatory = $true)]
        [array]$Actual,

        [Parameter(Mandatory = $true)]
        [scriptblock]$CompareEntries
    )

    $expectedKeys = @{}
    foreach ($entry in $Expected) {
        $key = $entry | ConvertTo-Json -Depth 100
        $expectedKeys[$key] = $true
    }

    $actualKeys = @{}
    foreach ($entry in $Actual) {
        $key = $entry | ConvertTo-Json -Depth 100
        $actualKeys[$key] = $true
    }

    $missing = @()
    foreach ($entry in $Expected) {
        $key = $entry | ConvertTo-Json -Depth 100
        if (-not $actualKeys.ContainsKey($key)) {
            $missing += $entry
        }
    }
    $missing = $missing | Sort-Object -Property { $_ } -Descending:$false -CaseSensitive:$false

    $unexpected = @()
    foreach ($entry in $Actual) {
        $key = $entry | ConvertTo-Json -Depth 100
        if (-not $expectedKeys.ContainsKey($key)) {
            $unexpected += $entry
        }
    }
    $unexpected = $unexpected | Sort-Object -Property { $_ } -Descending:$false -CaseSensitive:$false

    return @{
        missing    = $missing
        unexpected = $unexpected
    }
}

# Helper: Collect TypeScript inventory
function Collect-TypeScriptInventory {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Params
    )

    $inventory = @()
    $scriptKind = if ($Params.ContainsKey("scriptKind")) { $Params.scriptKind } else { 1 } # ScriptKind.TS = 1

    foreach ($filePath in $Params.files) {
        $cacheKey = "$scriptKind`:$filePath"
        if ($script:parsedTypeScriptSourceCache.ContainsKey($cacheKey)) {
            $sourceFile = $script:parsedTypeScriptSourceCache[$cacheKey]
        }
        else {
            $source = Get-Content -Path $filePath -Raw -Encoding UTF8
            if ($Params.ContainsKey("shouldParseSource") -and -not (& $Params.shouldParseSource $source $filePath)) {
                continue
            }

            # Simulate TypeScript parsing via Node.js (since PowerShell cannot parse TS natively)
            # We assume a helper script `ts-parse-wrapper.ps1` exists that returns parsed AST as JSON
            # For production, you'd use a Node.js host or embed Node.js via PowerShell.
            # Here we simulate with a placeholder — replace with real TS parsing logic if available.
            $sourceFile = & {
                # Placeholder: In real implementation, call Node.js to parse and return AST
                # For now, return a minimal object to allow pipeline to continue
                [PSCustomObject]@{
                    fileName = $filePath
                    text     = $source
                }
            }

            $script:parsedTypeScriptSourceCache[$cacheKey] = $sourceFile
        }

        # Call collectEntries callback
        $entries = & $Params.collectEntries $sourceFile $filePath
        $inventory += $entries
    }

    # Sort inventory using compareEntries
    if ($Params.ContainsKey("compareEntries")) {
        $inventory = $inventory | Sort-Object -Property { $_ } -Descending:$false -CaseSensitive:$false -Unique:$false
    }

    return $inventory
}

# Helper: Run baseline inventory check
function Run-BaselineInventoryCheck {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Params
    )

    $streams = if ($Params.ContainsKey("io")) { $Params.io } else {
        @{
            stdout = [System.Console]::Out
            stderr = [System.Console]::Error
        }
    }

    $json = $Params.argv -contains "--json"
    $actual = & $Params.collectActual
    $expected = & $Params.readExpected

    $diff = Diff-InventoryEntries -Expected $expected -Actual $actual -CompareEntries $Params.compareEntries
    $missing = $diff.missing
    $unexpected = $diff.unexpected
    $matchesBaseline = ($missing.Count -eq 0) -and ($unexpected.Count -eq 0)

    if ($json) {
        Write-Line -Stream $streams.stdout -Text ($actual | ConvertTo-Json -Depth 100)
    }
    else {
        Write-Line -Stream $streams.stdout -Text (& $Params.formatInventoryHuman $actual)
        if ($matchesBaseline) {
            Write-Line -Stream $streams.stdout -Text "Baseline matches ($($actual.Count) entries)."
        }
        else {
            Write-Line -Stream $streams.stdout -Text "Baseline mismatch ($($unexpected.Count) unexpected, $($missing.Count) missing)."
            if ($unexpected.Count -gt 0) {
                Write-Line -Stream $streams.stderr -Text "Unexpected entries:"
                foreach ($entry in $unexpected) {
                    Write-Line -Stream $streams.stderr -Text "- $((& $Params.formatEntry $entry))"
                }
            }
            if ($missing.Count -gt 0) {
                Write-Line -Stream $streams.stderr -Text "Missing baseline entries:"
                foreach ($entry in $missing) {
                    Write-Line -Stream $streams.stderr -Text "- $((& $Params.formatEntry $entry))"
                }
            }
        }
    }

    return if ($matchesBaseline) { 0 } else { 1 }
}

# Export functions (PowerShell module style)
Export-ModuleMember -Function Normalize-RepoPath, Resolve-RepoSpecifier, Write-Line, Diff-InventoryEntries, Collect-TypeScriptInventory, Run-BaselineInventoryCheck
