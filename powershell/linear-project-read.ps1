# abstraction-provenance: {"artifact_sha256": "ec87cff7720975b82eb677029693658ea0e3e477251e3ff8984e0254a9126695", "source_sha256": "c68129cb81421b5e40a7a2af667b4af2f8238b64a02c9336097587d0be4d9bf6", "target_language": "powershell"}
# linear-project-read.py — portiert nach powershell
# Quelle: python, Manager: linear-project-read.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

#linear-project-read.ps1
#Requires -Version 7

<#
.SYNOPSIS
    Reads AMD Gateway project issues using an existing Linear personal API key.
.DESCRIPTION
    Queries the Linear GraphQL API for the project with slugId 'd6a29bedb6a1',
    paginates through its issues, and writes the result as JSON to stdout.
    Exits with an error message if the API key is missing, the project is not
    found, or the API returns errors.
.EXAMPLE
    .\linear-project-read.ps1
    Reads the project issues and prints JSON to stdout.
#>

$ErrorActionPreference = 'Stop'

$script:apiKey = $env:LINEAR_API
if (-not $script:apiKey) {
    Write-Error "LINEAR_API is not set in this shell."
    exit 1
}

$script:apiUrl = 'https://api.linear.app/graphql'
$script:timeout = 30
$script:projectSlugId = 'd6a29bedb6a1'

function Invoke-LinearQuery {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Document,

        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$Variables
    )

    $payload = @{
        query    = $Document
        variables = $Variables
    }

    $body = $payload | ConvertTo-Json -Depth 3
    $headers = @{
        Authorization = $script:apiKey
        'Content-Type' = 'application/json'
    }

    $request = [System.Net.HttpWebRequest]::Create($script:apiUrl)
    $request.Method = 'POST'
    $request.ContentType = 'application/json'
    $request.Headers['Authorization'] = $script:apiKey
    $request.Timeout = $script:timeout * 60
    $request.ContentLength = $body.Length

    $bodyBytes = [System.Text.Encoding]::UTF8.GetBytes($body)
    $request.GetRequestStream().Write($bodyBytes, 0, $bodyBytes.Length)

    try {
        $response = $request.GetResponse()
        $stream = $response.GetResponseStream()
        $reader = New-Object System.IO.StreamReader($stream, [System.Text.UTF8Encoding]::new($false))
        $result = $reader.ReadToEnd()
        $reader.Close()
        $stream.Close()
    }
    catch {
        throw "Failed to query Linear API: $_"
    }

    $json = $result | ConvertFromJson
    if ($json.errors) {
        $errors = $json.errors | ConvertTo-Json -Depth 3 -Encoding UTF8
        throw $errors
    }

    return $json.data
}

function Get-Json {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Json
    )

    $json = $Json | ConvertFromJson
    return $json
}

function Get-Project {
    [CmdletBinding()]
    param()

    $projectQuery = @'
query($after: String) { projects(first: 100, after: $after) {
  nodes { id name slugId url } pageInfo { hasNextPage endCursor }
} }
'@

    $cursor = $null
    $project = $null

    do {
        $page = Get-Json (Invoke-LinearQuery -Document $projectQuery -Variables @{ after = $cursor })
        $projects = $page.projects
        $project = $null
        foreach ($node in $projects.nodes) {
            if ($node.slugId -eq $script:projectSlugId) {
                $project = $node
                break
            }
        }
    } while (-not $project -and $page.pageInfo.hasNextPage)

    if (-not $project) {
        throw "Project $script:projectSlugId not found or inaccessible."
    }

    return $project
}

function Get-Issues {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [object]$Project
    )

    $issuesQuery = @'
query($id: String!, $after: String) { project(id: $id) {
  issues(first: 100, after: $after) {
    nodes { identifier title description url state { name type } }
    pageInfo { hasNextPage endCursor }
  }
} }
'@

    $cursor = $null
    $issues = @()

    do {
        $page = Get-Json (Invoke-LinearQuery -Document $issuesQuery -Variables @{
            id = $Project.id
            after = $cursor
        })

        $issues += $page.project.issues.nodes
    } while ($page.project.issues.pageInfo.hasNextPage)

    return $issues
}

try {
    $project = Get-Project
    $issues = Get-Issues -Project $project

    $output = @{
        project = $project
        issues = $issues
    }

    $outputJson = $output | ConvertTo-Json -Depth 3 -Encoding UTF8 -Compress
    Write-Output $outputJson
}
catch {
    Write-Error $_
    exit 1
}
