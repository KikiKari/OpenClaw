#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "84d8588185285f776867f53686a5996e3a4fb3da8d974560ff944efe7f9a1fcf", "source_sha256": "0b3b4e977484499686a551fd17362105a07e941ccf1ee3c89f3678f47a91415e", "target_language": "powershell"}
# github_publisher.py — portiert nach powershell
# Quelle: python, Manager: github_publisher.py
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

$script:Languages = @(
    "perl5", "powershell", "perl6", "tcl", "javascript", "ruby", "python",
    "lua", "shell", "go", "java", "c", "cpp", "php", "fsharp", "css"
)
[Array]::Sort($script:Languages, [StringComparer]::Ordinal)

function Get-Sha256Hex {
    param([byte[]] $Data)

    $hash = [Security.Cryptography.SHA256]::HashData($Data)
    return [Convert]::ToHexString($hash).ToLowerInvariant()
}

function Get-ObjectProperty {
    param(
        [object] $Object,
        [string] $Name,
        [object] $Default = $null
    )

    if ($null -eq $Object) {
        return $Default
    }
    if ($Object -is [System.Collections.IDictionary]) {
        if ($Object.Contains($Name)) {
            return $Object[$Name]
        }
        return $Default
    }
    $property = $Object.PSObject.Properties[$Name]
    if ($null -ne $property) {
        return $property.Value
    }
    return $Default
}

function Set-StateDefault {
    param(
        [System.Collections.IDictionary] $State,
        [string] $Name,
        [object] $Value
    )

    if (-not $State.Contains($Name)) {
        $State[$Name] = $Value
    }
    return $State[$Name]
}

function Invoke-Save {
    param(
        [scriptblock] $Save,
        [object] $State
    )

    if ($null -ne $Save) {
        $null = & $Save $State
    }
}

function ConvertFrom-ApiResponse {
    param([object] $Response)

    if ($null -eq $Response) {
        return $null
    }
    if ($Response -is [System.Collections.IDictionary] -or
        $Response -is [System.Collections.IList]) {
        return $Response
    }
    if ($Response -is [string]) {
        return ConvertFrom-Json -InputObject $Response -AsHashtable
    }
    $contentProperty = $Response.PSObject.Properties["Content"]
    if ($null -ne $contentProperty -and $contentProperty.Value -is [string]) {
        return ConvertFrom-Json -InputObject $contentProperty.Value -AsHashtable
    }
    return $Response
}

function Invoke-GitHubRequest {
    param(
        [System.Collections.IDictionary] $Request,
        [int] $Timeout,
        [scriptblock] $Opener
    )

    if ($null -ne $Opener) {
        $response = & $Opener $Request $Timeout
        return ConvertFrom-ApiResponse $response
    }

    $parameters = @{
        Uri         = $Request.Uri
        Method      = $Request.Method
        Headers     = $Request.Headers
        TimeoutSec  = $Timeout
        ErrorAction = "Stop"
    }
    if ($Request.Contains("Body") -and $null -ne $Request.Body) {
        $parameters.Body = [byte[]] $Request.Body
        $parameters.ContentType = "application/json"
    }
    $response = Invoke-WebRequest @parameters
    return ConvertFrom-ApiResponse $response
}

function Get-PathItem {
    param([string] $Path)

    try {
        return Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    }
    catch {
        return $null
    }
}

function Test-PathSymlink {
    param([string] $Path)

    $item = Get-PathItem $Path
    return ($null -ne $item -and (
        $item.LinkType -or
        (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)
    ))
}

function Get-Base64Content {
    param([object] $Item)

    $content = Get-ObjectProperty $Item "content" ""
    return ,([Convert]::FromBase64String([string] $content))
}

function Get-EncodedRemotePath {
    param([string] $Path)

    $segments = $Path.Split("/")
    $escaped = foreach ($segment in $segments) {
        [Uri]::EscapeDataString($segment)
    }
    return ($escaped -join "/")
}

function Flush-ObserverOutbox {
    param(
        [System.Collections.IDictionary] $State,
        [scriptblock] $Save
    )

    $pending = Set-StateDefault $State "observer_commit_outbox" @()
    if ($pending -isnot [System.Collections.IList]) {
        throw [System.ArgumentException]::new("invalid observer outbox")
    }
    if ($pending.Count -eq 0) {
        return $true
    }

    try {
        $scriptPath = $PSCommandPath
        $parent = Get-Item -LiteralPath $scriptPath
        for ($i = 0; $i -lt 3; $i++) {
            $parent = $parent.Directory
        }
        $modulePath = Join-Path $parent.FullName "work/abstractions-observer/observation_queue.py"
        if (-not (Test-Path -LiteralPath $modulePath -PathType Leaf)) {
            return $false
        }

        while ($pending.Count -gt 0) {
            $sha = [string] $pending[0]
            $pythonCode = "import importlib.util,sys; p=sys.argv[1]; s=importlib.util.spec_from_file_location('abstractions_observation_queue',p); m=importlib.util.module_from_spec(s); s.loader.exec_module(m); m.enqueue('KikiKari/OpenClaw',sys.argv[2],'gateway1-abstractions')"
            $null = & python -c $pythonCode $modulePath $sha 2>$null
            if ($LASTEXITCODE -ne 0) {
                return $false
            }
            $pending.RemoveAt(0)
            Invoke-Save $Save $State
        }
        return $true
    }
    catch {
        return $false
    }
}

function Remember-Publication {
    param(
        [object] $Response,
        [System.Collections.IDictionary] $State,
        [scriptblock] $Save
    )

    $commit = Get-ObjectProperty $Response "commit"
    $sha = Get-ObjectProperty $commit "sha"
    if ($sha -isnot [string] -or $sha -cnotmatch '^[0-9a-f]{40}$') {
        throw [System.ArgumentException]::new("missing publication commit")
    }

    $pending = Set-StateDefault $State "observer_commit_outbox" @()
    if ($pending -isnot [System.Collections.IList]) {
        throw [System.ArgumentException]::new("invalid observer outbox")
    }
    if (-not $pending.Contains($sha)) {
        $pending.Add($sha)
        Invoke-Save $Save $State
    }
    return Flush-ObserverOutbox $State $Save
}

function Reconcile-Uncertain {
    param(
        [System.Collections.IDictionary] $State,
        [scriptblock] $Save,
        [System.Collections.IDictionary] $Headers,
        [scriptblock] $Opener
    )

    $pending = Set-StateDefault $State "observer_uncertain_publications" @{}
    if ($pending -isnot [System.Collections.IDictionary]) {
        throw [System.ArgumentException]::new("invalid uncertain publications")
    }

    $base = "https://api.github.com/repos/KikiKari/OpenClaw/"
    foreach ($name in @($pending.Keys)) {
        $digest = $pending[$name]
        try {
            $query = "sha=gateway1-abstractions&path=$([Uri]::EscapeDataString([string] $name))&per_page=1"
            $request = @{
                Uri     = $base + "commits?" + $query
                Method  = "GET"
                Headers = $Headers
            }
            $commits = Invoke-GitHubRequest $request 60 $Opener
            if (-not $commits -or $commits.Count -eq 0) {
                # Der Schreibvorgang hat GitHub möglicherweise nicht erreicht. Den Beleg für einen späteren Versuch behalten.
                continue
            }

            $sha = Get-ObjectProperty $commits[0] "sha" ""
            if ($sha -isnot [string] -or $sha -cnotmatch '^[0-9a-f]{40}$') {
                continue
            }

            $encodedName = Get-EncodedRemotePath ([string] $name)
            $url = $base + "contents/" + $encodedName + "?ref=" + $sha
            $item = Invoke-GitHubRequest @{
                Uri     = $url
                Method  = "GET"
                Headers = $Headers
            } 60 $Opener

            if ((Get-ObjectProperty $item "encoding") -cne "base64") {
                continue
            }
            $data = Get-Base64Content $item
            if ((Get-Sha256Hex $data) -cne [string] $digest) {
                continue
            }

            $null = Remember-Publication @{
                commit = @{ sha = $sha }
            } $State $Save
            $pending.Remove([string] $name)
            Invoke-Save $Save $State
        }
        catch {
            continue
        }
    }
}

function Mark-Uncertain {
    param(
        [string] $Name,
        [string] $Digest,
        [System.Collections.IDictionary] $State,
        [scriptblock] $Save
    )

    $markers = Set-StateDefault $State "observer_uncertain_publications" @{}
    if ($markers.Contains($Name) -and $markers[$Name] -cne $Digest) {
        throw [System.ArgumentException]::new("previous publication result remains unknown")
    }
    $markers[$Name] = $Digest
    Invoke-Save $Save $State
}

function Clear-Uncertain {
    param(
        [string] $Name,
        [System.Collections.IDictionary] $State,
        [scriptblock] $Save
    )

    $markers = Set-StateDefault $State "observer_uncertain_publications" @{}
    if ($markers -is [System.Collections.IDictionary]) {
        $markers.Remove($Name)
    }
    Invoke-Save $Save $State
}

function Synchronize-Checkout {
    param(
        [Parameter(Mandatory = $true)][string] $Root,
        [string] $Remote = "https://github.com/KikiKari/OpenClaw.git",
        [string] $Branch = "gateway1-abstractions"
    )

    $resolvedRoot = (Resolve-Path -LiteralPath $Root -ErrorAction Stop).ProviderPath
    $temporaryDirectory = Join-Path ([IO.Path]::GetTempPath()) ("abstractions-snapshot-" + [Guid]::NewGuid().ToString("N"))
    $snapshot = Join-Path $temporaryDirectory "repo"

    try {
        $null = New-Item -ItemType Directory -Path $temporaryDirectory -Force
        $null = & git clone --quiet --depth=1 --single-branch --branch $Branch -- $Remote $snapshot 2>$null
        if ($LASTEXITCODE -ne 0) {
            throw [System.InvalidOperationException]::new("git clone failed")
        }

        $revision = (& git -C $snapshot rev-parse HEAD 2>$null | Out-String).Trim()
        if ($LASTEXITCODE -ne 0) {
            throw [System.InvalidOperationException]::new("git rev-parse failed")
        }

        $counts = @{}
        foreach ($language in $script:Languages) {
            $source = Join-Path $snapshot $language
            $target = Join-Path $resolvedRoot $language

            if ((Test-PathSymlink $source) -or (Test-PathSymlink $target)) {
                throw [System.ArgumentException]::new("language directory is a symlink")
            }

            $sourceExists = Test-Path -LiteralPath $source
            if ($sourceExists -and -not (Test-Path -LiteralPath $source -PathType Container)) {
                throw [System.ArgumentException]::new("invalid remote language directory")
            }

            if (-not (Test-Path -LiteralPath $target)) {
                $null = New-Item -ItemType Directory -Path $target -Force
            }

            $known = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            foreach ($localItem in Get-ChildItem -LiteralPath $target -Force) {
                if ($localItem.PSIsContainer -or (Test-PathSymlink $localItem.FullName)) {
                    continue
                }
                $known.Add((Get-Sha256Hex ([IO.File]::ReadAllBytes($localItem.FullName)))) | Out-Null
            }

            $files = @()
            if ($sourceExists) {
                $files = @(Get-ChildItem -LiteralPath $source -Force | Sort-Object -Property Name)
            }
            foreach ($item in $files) {
                if ((Test-PathSymlink $item.FullName) -or $item.PSIsContainer) {
                    throw [System.ArgumentException]::new("invalid remote abstraction")
                }
            }

            $counts[$language] = $files.Count
            foreach ($item in $files) {
                $data = [IO.File]::ReadAllBytes($item.FullName)
                $digest = Get-Sha256Hex $data
                if ($known.Contains($digest)) {
                    continue
                }

                $destination = Join-Path $target $item.Name
                if ((Test-Path -LiteralPath $destination) -or (Test-PathSymlink $destination)) {
                    $stem = [IO.Path]::GetFileNameWithoutExtension($item.Name)
                    $extension = [IO.Path]::GetExtension($item.Name)
                    $destination = Join-Path $target ($stem + "__pool_" + $digest + $extension)
                }

                try {
                    $stream = [IO.File]::Open($destination, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
                    try {
                        $stream.Write($data, 0, $data.Length)
                    }
                    finally {
                        $stream.Dispose()
                    }
                }
                catch [IO.IOException] {
                    if ((Test-PathSymlink $destination) -or
                        -not (Test-Path -LiteralPath $destination -PathType Leaf) -or
                        -not [Linq.Enumerable]::SequenceEqual(
                            [byte[]]([IO.File]::ReadAllBytes($destination)),
                            [byte[]]$data
                        )) {
                        throw [System.ArgumentException]::new("local abstraction conflict")
                    }
                }
                $known.Add($digest) | Out-Null
            }
        }

        return [pscustomobject]@{
            Revision = $revision
            Counts   = $counts
        }
    }
    finally {
        if (Test-Path -LiteralPath $temporaryDirectory) {
            Remove-Item -LiteralPath $temporaryDirectory -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

function Update-StatusCounts {
    param(
        [Parameter(Mandatory = $true)][string] $Path,
        [string] $Revision,
        [System.Collections.IDictionary] $Counts
    )

    $text = [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8)
    $rows = [System.Collections.Generic.List[string]]::new()
    $rows.Add("## Bestand")
    $rows.Add("")
    $rows.Add("GitHub-Stand: ``$Revision``")
    $rows.Add("")
    $rows.Add("| Zielsprache | Dateien |")
    $rows.Add("|---|---:|")

    $total = 0
    foreach ($language in $script:Languages) {
        $count = [int] $Counts[$language]
        $rows.Add("| $language | $count |")
        $total += $count
    }
    $rows.Add("| **gesamt** | **$total** |")
    $rows.Add("")
    $rows.Add("")

    $pattern = '(?ms)^## Bestand\n.*?(?=^## (?:Geladene )?Quellen\n)'
    $replacement = $rows -join "`n"
    $regex = [regex]::new($pattern)
    $match = $regex.Match($text)
    if (-not $match.Success) {
        throw [System.ArgumentException]::new("status inventory section missing")
    }

    $updated = $regex.Replace($text, [System.Text.RegularExpressions.MatchEvaluator]{
        param($m)
        return $replacement
    }, 1)
    [IO.File]::WriteAllText($Path, $updated, [Text.UTF8Encoding]::new($false))
}

function Preserve-StatusModelSection {
    param(
        [byte[]] $LocalData,
        [byte[]] $RemoteData
    )

    $utf8 = [Text.UTF8Encoding]::new($false, $true)
    $local = $utf8.GetString($LocalData)
    $remote = $utf8.GetString($RemoteData)
    $pattern = '(?ms)^## Modellphasen und Node-Zuordnung\s*\n.*?(?=^## |\z)'
    $section = [regex]::Match($remote, $pattern)
    if (-not $section.Success) {
        return ,$LocalData
    }

    $localMatch = [regex]::Match($local, $pattern)
    if ($localMatch.Success) {
        $updated = [regex]::Replace($local, $pattern, [System.Text.RegularExpressions.MatchEvaluator]{
            param($m)
            return $section.Value
        }, 1)
    }
    else {
        $updated = $local.TrimEnd() + "`n`n" + $section.Value
    }
    return ,([Text.UTF8Encoding]::new($false).GetBytes($updated))
}

function Queue-Artifact {
    param(
        [System.Collections.IDictionary] $State,
        [string] $Root,
        [string] $Path
    )

    $resolvedRoot = (Resolve-Path -LiteralPath $Root -ErrorAction Stop).ProviderPath
    if (Test-PathSymlink $Path) {
        throw [System.ArgumentException]::new("artifact must not be a symlink")
    }

    $resolvedPath = (Resolve-Path -LiteralPath $Path -ErrorAction Stop).ProviderPath
    $relative = [IO.Path]::GetRelativePath($resolvedRoot, $resolvedPath).Replace("\", "/")
    if ($relative -eq ".." -or $relative.StartsWith("../", [StringComparison]::Ordinal) -or
        [IO.Path]::IsPathRooted($relative)) {
        throw [System.ArgumentException]::new("artifact is outside a language directory")
    }

    if ($relative -cne "STATUS.md") {
        $parts = $relative.Split("/")
        if ($parts.Count -eq 0 -or $script:Languages -cnotcontains $parts[0]) {
            throw [System.ArgumentException]::new("artifact is outside a language directory")
        }
    }

    $queue = Set-StateDefault $State "ausstehende_veroeffentlichungen" @{}
    $queue[$relative] = Get-Sha256Hex ([IO.File]::ReadAllBytes($resolvedPath))
}

function Publish-Pending {
    param(
        [Parameter(Mandatory = $true)][string] $Root,
        [System.Collections.IDictionary] $State,
        [scriptblock] $Save,
        [AllowNull()][string] $Token,
        [scriptblock] $Opener,
        [scriptblock] $Sync
    )

    $null = Flush-ObserverOutbox $State $Save
    $pending = Get-ObjectProperty $State "ausstehende_veroeffentlichungen" @{}
    if ($pending -isnot [System.Collections.IDictionary]) {
        throw [System.ArgumentException]::new("invalid publication queue")
    }

    $uncertain = Get-ObjectProperty $State "observer_uncertain_publications" @{}
    if ($pending.Count -eq 0 -and $null -eq $Sync -and
        (-not $uncertain -or $uncertain.Count -eq 0)) {
        return $true
    }
    if ([string]::IsNullOrWhiteSpace($Token)) {
        return $false
    }

    $resolvedRoot = (Resolve-Path -LiteralPath $Root -ErrorAction Stop).ProviderPath
    $headers = @{
        Authorization          = "Bearer " + $Token.Trim()
        Accept                 = "application/vnd.github+json"
        "X-GitHub-Api-Version" = "2022-11-28"
        "User-Agent"           = "abstractions-manager"
    }

    Reconcile-Uncertain $State $Save $headers $Opener
    $success = $true
    $entries = @(
        $pending.Keys | Sort-Object -Property @{
            Expression = { if ($_ -ceq "STATUS.md") { 1 } else { 0 } }
        }, @{
            Expression = { $_ }
        }
    )
    $synced = $false
    $base = "https://api.github.com/repos/KikiKari/OpenClaw/"

    foreach ($name in $entries) {
        $expected = [string] $pending[$name]
        try {
            $path = Join-Path $resolvedRoot ([string] $name)
            if ((Test-PathSymlink $path) -or -not (Test-Path -LiteralPath $path -PathType Leaf)) {
                throw [System.ArgumentException]::new("invalid queued path")
            }
            $resolvedPath = (Resolve-Path -LiteralPath $path -ErrorAction Stop).ProviderPath
            $relative = [IO.Path]::GetRelativePath($resolvedRoot, $resolvedPath).Replace("\", "/")
            if ($relative -cne [string] $name) {
                throw [System.ArgumentException]::new("invalid queued path")
            }

            $data = [IO.File]::ReadAllBytes($resolvedPath)
            if ((Get-Sha256Hex $data) -cne $expected) {
                throw [System.ArgumentException]::new("queued artifact changed")
            }

            if ($name -ceq "STATUS.md" -and $null -ne $Sync) {
                if (-not $success) {
                    throw [System.ArgumentException]::new("artifact publication incomplete")
                }
                $syncResult = & $Sync $resolvedRoot
                $synced = $true
                Update-StatusCounts $path ([string] $syncResult.Revision) $syncResult.Counts
                $data = [IO.File]::ReadAllBytes($path)
                $expected = Get-Sha256Hex $data
                $pending[$name] = $expected
                Invoke-Save $Save $State
            }

            $lookup = {
                param([string] $RemoteName)

                $encodedName = Get-EncodedRemotePath $RemoteName
                $endpoint = $base + "contents/" + $encodedName
                $request = @{
                    Uri     = $endpoint + "?ref=gateway1-abstractions"
                    Method  = "GET"
                    Headers = $headers
                }
                try {
                    $item = Invoke-GitHubRequest $request 60 $Opener
                    return [pscustomobject]@{ Endpoint = $endpoint; Item = $item }
                }
                catch {
                    $statusCode = $null
                    if ($null -ne $_.Exception.Response) {
                        try {
                            $statusCode = [int] $_.Exception.Response.StatusCode
                        }
                        catch {
                            $statusCode = $null
                        }
                    }
                    if ($statusCode -eq 404) {
                        return [pscustomobject]@{ Endpoint = $endpoint; Item = $null }
                    }
                    throw
                }
            }

            $same = {
                param([object] $Existing)

                if ($Existing -isnot [System.Collections.IDictionary] -or
                    (Get-ObjectProperty $Existing "encoding") -cne "base64") {
                    return $false
                }
                try {
                    $existingData = Get-Base64Content $Existing
                    return [Linq.Enumerable]::SequenceEqual(
                        [byte[]] $existingData,
                        [byte[]] $data
                    )
                }
                catch {
                    return $false
                }
            }

            $lookupResult = & $lookup ([string] $name)
            $endpoint = $lookupResult.Endpoint
            $existing = $lookupResult.Item

            if ($name -ceq "STATUS.md" -and
                $existing -is [System.Collections.IDictionary] -and
                (Get-ObjectProperty $existing "encoding") -ceq "base64") {
                $remoteData = Get-Base64Content $existing
                $merged = Preserve-StatusModelSection $data $remoteData
                if (-not [Linq.Enumerable]::SequenceEqual([byte[]] $merged, [byte[]] $data)) {
                    [IO.File]::WriteAllBytes($path, $merged)
                    $data = $merged
                    $expected = Get-Sha256Hex $data
                    $pending[$name] = $expected
                    Invoke-Save $Save $State
                }
            }

            if ($name -ceq "STATUS.md" -and $null -ne $existing -and -not (& $same $existing)) {
                $sha = Get-ObjectProperty $existing "sha"
                if ($sha -isnot [string] -or [string]::IsNullOrEmpty($sha)) {
                    throw [System.ArgumentException]::new("missing remote status version")
                }

                $bodyObject = @{
                    message = "Update abstraction status"
                    branch  = "gateway1-abstractions"
                    content = [Convert]::ToBase64String($data)
                    sha     = $sha
                }
                $body = [Text.UTF8Encoding]::new($false).GetBytes(
                    (ConvertTo-Json -InputObject $bodyObject -Compress -Depth 100)
                )
                $request = @{
                    Uri     = $endpoint
                    Method  = "PUT"
                    Headers = $headers
                    Body    = $body
                }

                Mark-Uncertain ([string] $name) $expected $State $Save
                $receipt = Invoke-GitHubRequest $request 60 $Opener
                $null = Remember-Publication $receipt $State $Save
                Clear-Uncertain ([string] $name) $State $Save
            }
            elseif ($null -ne $existing -and -not (& $same $existing)) {
                # Unabhängige Manager können für dieselbe Quelle unterschiedliche Ergebnisse ableiten. Beide bewahren, ohne die Remote-Datei zu überschreiben.
                $candidate = [IO.Path]::GetFileNameWithoutExtension([string] $name) +
                    "_" + $expected.Substring(0, 12) +
                    [IO.Path]::GetExtension([string] $name)
                $parent = [IO.Path]::GetDirectoryName([string] $name)
                if (-not [string]::IsNullOrEmpty($parent)) {
                    $alternate = $parent.Replace("\", "/") + "/" + $candidate
                }
                else {
                    $alternate = $candidate
                }

                $lookupResult = & $lookup $alternate
                $endpoint = $lookupResult.Endpoint
                $existing = $lookupResult.Item
                if ($null -ne $existing -and -not (& $same $existing)) {
                    throw [System.ArgumentException]::new("remote artifact conflict")
                }
            }

            if ($null -eq $existing) {
                $encodedPart = $endpoint.Substring($endpoint.IndexOf("/contents/", [StringComparison]::Ordinal) + 10)
                $publishedName = [Uri]::UnescapeDataString($encodedPart)
                $bodyObject = @{
                    message = "Publish script abstraction"
                    branch  = "gateway1-abstractions"
                    content = [Convert]::ToBase64String($data)
                }
                $body = [Text.UTF8Encoding]::new($false).GetBytes(
                    (ConvertTo-Json -InputObject $bodyObject -Compress -Depth 100)
                )
                $request = @{
                    Uri     = $endpoint
                    Method  = "PUT"
                    Headers = $headers
                    Body    = $body
                }

                Mark-Uncertain $publishedName $expected $State $Save
                $receipt = Invoke-GitHubRequest $request 60 $Opener
                $null = Remember-Publication $receipt $State $Save
                Clear-Uncertain $publishedName $State $Save
            }

            $pending.Remove([string] $name)
            Invoke-Save $Save $State
        }
        catch {
            Write-Warning ("Publication failed for {0} ({1})" -f $name, $_.Exception.GetType().Name)
            $success = $false
        }
    }

    if ($null -ne $Sync -and -not $synced) {
        try {
            $null = & $Sync $resolvedRoot
        }
        catch {
            $success = $false
        }
    }
    return $success
}
