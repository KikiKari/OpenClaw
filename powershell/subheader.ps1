#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "e82c5fb11e4f56c5bec326191573747dac0a34033822e035c6271815ceb3d83f", "source_sha256": "28e9954117e8b0ac93cba76490e01c873744ca34e7151376aca39e3734475a00", "target_language": "powershell"}
# subheader.html — portiert nach powershell
# Quelle: html, Manager: subheader.html
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

param(
    [Parameter(Position = 0)]
    [string]$OutputPath = 'subheader.html'
)

function ConvertTo-HtmlAttributes {
    param(
        [System.Collections.IDictionary]$Attributes
    )

    $parts = foreach ($name in $Attributes.Keys) {
        ' {0}="{1}"' -f $name, [string]$Attributes[$name]
    }

    return (@($parts) -join '')
}

function New-HtmlElement {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Tag,

        [System.Collections.IDictionary]$Attributes = [ordered]@{},

        [string[]]$Children = @(),

        [string]$Text,

        [string]$Indent = '',

        [switch]$Inline
    )

    $attributeText = ConvertTo-HtmlAttributes -Attributes $Attributes

    if ($Inline) {
        return "$Indent<$Tag$attributeText></$Tag>"
    }

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("$Indent<$Tag$attributeText>")

    if ($PSBoundParameters.ContainsKey('Text')) {
        $lines.Add("$Indent  $Text")
    }

    foreach ($child in $Children) {
        $lines.Add($child)
    }

    $lines.Add("$Indent</$Tag>")

    return $lines.ToArray()
}

$currentDocsLink = New-HtmlElement `
    -Tag 'a' `
    -Attributes ([ordered]@{ id = 'current-docs-link' }) `
    -Text 'Go to the latest version of this document.' `
    -Indent '    '

$innerContainer = New-HtmlElement `
    -Tag 'div' `
    -Attributes ([ordered]@{ class = 'col-sm-12' }) `
    -Children @($currentDocsLink) `
    -Indent '  '

$stableLinkScript = New-HtmlElement `
    -Tag 'script' `
    -Attributes ([ordered]@{ src = 'stable-link.js'; type = 'text/javascript' }) `
    -Indent '  ' `
    -Inline

$outerContainer = New-HtmlElement `
    -Tag 'div' `
    -Attributes ([ordered]@{ style = 'display: none'; id = 'current-docs-container'; class = 'container' }) `
    -Children @($innerContainer + '' + $stableLinkScript) `
    -Indent ''

$html = ($outerContainer -join "`n") + "`n"

$resolvedOutputPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
[System.IO.File]::WriteAllText($resolvedOutputPath, $html, [System.Text.UTF8Encoding]::new($false))
