#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "d5bebb2a6a9f236591f88e1c27fbead5e0291581cd5649210dd70fcb6ba92094", "source_sha256": "2740e97cee85e0083e80c70f1e4156341b17fda711b7f6f6ed7d93c5e6c2beab", "target_language": "powershell"}
# template.html — portiert nach powershell
# Quelle: html, Manager: template.html
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

param(
    [Parameter(Mandatory = $true)]
    [string]$OutputPath
)

$script:Html = [System.Text.StringBuilder]::new()

function Add-Line {
    param(
        [int]$Indent = 0,
        [string]$Text = ''
    )

    [void]$script:Html.Append((' ' * $Indent))
    [void]$script:Html.AppendLine($Text)
}

function Add-RawLine {
    param([string]$Text)

    [void]$script:Html.AppendLine($Text)
}

function Escape-Attribute {
    param([string]$Value)

    return $Value.Replace('&', '&amp;').Replace('"', '&quot;').Replace('<', '&lt;').Replace('>', '&gt;')
}

function Add-OpenTag {
    param(
        [string]$Name,
        [System.Collections.IDictionary]$Attributes = [ordered]@{},
        [int]$Indent = 0
    )

    $tag = "<$Name"
    foreach ($key in $Attributes.Keys) {
        $tag += ' ' + $key + '="' + (Escape-Attribute ([string]$Attributes[$key])) + '"'
    }
    Add-Line -Indent $Indent -Text ($tag + '>')
}

function Add-VoidTag {
    param(
        [string]$Name,
        [System.Collections.IDictionary]$Attributes = [ordered]@{},
        [int]$Indent = 0
    )

    $tag = "<$Name"
    foreach ($key in $Attributes.Keys) {
        $tag += ' ' + $key + '="' + (Escape-Attribute ([string]$Attributes[$key])) + '"'
    }
    Add-Line -Indent $Indent -Text ($tag + ' />')
}

function Add-CloseTag {
    param(
        [string]$Name,
        [int]$Indent = 0
    )

    Add-Line -Indent $Indent -Text "</$Name>"
}

Add-Line -Text '<!doctype html>'
Add-OpenTag -Name 'html' -Attributes ([ordered]@{ lang = 'en' }) -Indent 0
Add-OpenTag -Name 'head' -Indent 2
Add-VoidTag -Name 'meta' -Attributes ([ordered]@{ charset = 'UTF-8' }) -Indent 4
Add-VoidTag -Name 'meta' -Attributes ([ordered]@{ name = 'viewport'; content = 'width=device-width, initial-scale=1.0' }) -Indent 4
Add-OpenTag -Name 'title' -Indent 4
Add-Line -Indent 6 -Text 'Session Export'
Add-CloseTag -Name 'title' -Indent 4
Add-OpenTag -Name 'style' -Indent 4
Add-Line -Indent 6 -Text '{{CSS}}'
Add-CloseTag -Name 'style' -Indent 4
Add-CloseTag -Name 'head' -Indent 2
Add-OpenTag -Name 'body' -Indent 2

Add-OpenTag -Name 'button' -Attributes ([ordered]@{ id = 'hamburger'; title = 'Open sidebar' }) -Indent 4
Add-OpenTag -Name 'svg' -Attributes ([ordered]@{ width = '14'; height = '14'; viewBox = '0 0 24 24'; fill = 'currentColor'; stroke = 'none' }) -Indent 6
Add-VoidTag -Name 'circle' -Attributes ([ordered]@{ cx = '6'; cy = '6'; r = '2.5' }) -Indent 8
Add-VoidTag -Name 'circle' -Attributes ([ordered]@{ cx = '6'; cy = '18'; r = '2.5' }) -Indent 8
Add-VoidTag -Name 'circle' -Attributes ([ordered]@{ cx = '18'; cy = '12'; r = '2.5' }) -Indent 8
Add-VoidTag -Name 'rect' -Attributes ([ordered]@{ x = '5'; y = '6'; width = '2'; height = '12' }) -Indent 8
Add-VoidTag -Name 'path' -Attributes ([ordered]@{ d = 'M6 12h10c1 0 2 0 2-2V8' }) -Indent 8
Add-CloseTag -Name 'svg' -Indent 6
Add-CloseTag -Name 'button' -Indent 4

Add-OpenTag -Name 'div' -Attributes ([ordered]@{ id = 'sidebar-overlay' }) -Indent 4
Add-CloseTag -Name 'div' -Indent 4
Add-OpenTag -Name 'div' -Attributes ([ordered]@{ id = 'app' }) -Indent 4

Add-OpenTag -Name 'aside' -Attributes ([ordered]@{ id = 'sidebar' }) -Indent 6
Add-OpenTag -Name 'div' -Attributes ([ordered]@{ class = 'sidebar-header' }) -Indent 8
Add-OpenTag -Name 'div' -Attributes ([ordered]@{ class = 'sidebar-controls' }) -Indent 10
Add-VoidTag -Name 'input' -Attributes ([ordered]@{ type = 'text'; class = 'sidebar-search'; id = 'tree-search'; placeholder = 'Search...' }) -Indent 12
Add-CloseTag -Name 'div' -Indent 10
Add-OpenTag -Name 'div' -Attributes ([ordered]@{ class = 'sidebar-filters' }) -Indent 10

Add-OpenTag -Name 'button' -Attributes ([ordered]@{ class = 'filter-btn active'; 'data-filter' = 'default'; title = 'Hide settings entries' }) -Indent 12
Add-Line -Indent 14 -Text 'Default'
Add-CloseTag -Name 'button' -Indent 12
Add-OpenTag -Name 'button' -Attributes ([ordered]@{ class = 'filter-btn'; 'data-filter' = 'no-tools'; title = 'Default minus tool results' }) -Indent 12
Add-Line -Indent 14 -Text 'No-tools'
Add-CloseTag -Name 'button' -Indent 12
Add-OpenTag -Name 'button' -Attributes ([ordered]@{ class = 'filter-btn'; 'data-filter' = 'user-only'; title = 'Only user messages' }) -Indent 12
Add-Line -Indent 14 -Text 'User'
Add-CloseTag -Name 'button' -Indent 12
Add-OpenTag -Name 'button' -Attributes ([ordered]@{ class = 'filter-btn'; 'data-filter' = 'labeled-only'; title = 'Only labeled entries' }) -Indent 12
Add-Line -Indent 14 -Text 'Labeled'
Add-CloseTag -Name 'button' -Indent 12
Add-OpenTag -Name 'button' -Attributes ([ordered]@{ class = 'filter-btn'; 'data-filter' = 'all'; title = 'Show everything' }) -Indent 12
Add-Line -Indent 14 -Text 'All'
Add-CloseTag -Name 'button' -Indent 12
Add-OpenTag -Name 'button' -Attributes ([ordered]@{ class = 'sidebar-close'; id = 'sidebar-close'; title = 'Close' }) -Indent 12
Add-Line -Indent 14 -Text '✕'
Add-CloseTag -Name 'button' -Indent 12

Add-CloseTag -Name 'div' -Indent 10
Add-CloseTag -Name 'div' -Indent 8
Add-OpenTag -Name 'div' -Attributes ([ordered]@{ class = 'tree-container'; id = 'tree-container' }) -Indent 8
Add-CloseTag -Name 'div' -Indent 8
Add-OpenTag -Name 'div' -Attributes ([ordered]@{ class = 'tree-status'; id = 'tree-status' }) -Indent 8
Add-CloseTag -Name 'div' -Indent 8
Add-CloseTag -Name 'aside' -Indent 6

Add-OpenTag -Name 'main' -Attributes ([ordered]@{ id = 'content' }) -Indent 6
Add-OpenTag -Name 'div' -Attributes ([ordered]@{ id = 'header-container' }) -Indent 8
Add-CloseTag -Name 'div' -Indent 8
Add-OpenTag -Name 'div' -Attributes ([ordered]@{ id = 'messages' }) -Indent 8
Add-CloseTag -Name 'div' -Indent 8
Add-CloseTag -Name 'main' -Indent 6

Add-OpenTag -Name 'div' -Attributes ([ordered]@{ id = 'image-modal'; class = 'image-modal' }) -Indent 6
Add-VoidTag -Name 'img' -Attributes ([ordered]@{ id = 'modal-image'; src = ''; alt = '' }) -Indent 8
Add-CloseTag -Name 'div' -Indent 6

Add-CloseTag -Name 'div' -Indent 4

Add-Line -Indent 4
Add-OpenTag -Name 'script' -Attributes ([ordered]@{ id = 'session-data'; type = 'application/json' }) -Indent 4
Add-Line -Indent 6 -Text '{{SESSION_DATA}}'
Add-CloseTag -Name 'script' -Indent 4

Add-Line -Indent 4
Add-Line -Indent 4 -Text '<!-- Vendored libraries -->'
Add-OpenTag -Name 'script' -Indent 4
Add-RawLine -Text '      {'
Add-RawLine -Text '        {'
Add-RawLine -Text '          MARKED_JS;'
Add-RawLine -Text '        }'
Add-RawLine -Text '      }'
Add-CloseTag -Name 'script' -Indent 4

Add-Line -Indent 4
Add-Line -Indent 4 -Text '<!-- highlight.js -->'
Add-OpenTag -Name 'script' -Indent 4
Add-RawLine -Text '      {'
Add-RawLine -Text '        {'
Add-RawLine -Text '          HIGHLIGHT_JS;'
Add-RawLine -Text '        }'
Add-RawLine -Text '      }'
Add-CloseTag -Name 'script' -Indent 4

Add-Line -Indent 4
Add-Line -Indent 4 -Text '<!-- Main application code -->'
Add-OpenTag -Name 'script' -Indent 4
Add-RawLine -Text '      {'
Add-RawLine -Text '        {'
Add-RawLine -Text '          JS;'
Add-RawLine -Text '        }'
Add-RawLine -Text '      }'
Add-CloseTag -Name 'script' -Indent 4

Add-CloseTag -Name 'body' -Indent 2
Add-CloseTag -Name 'html' -Indent 0

$encoding = [System.Text.UTF8Encoding]::new($false)
[System.IO.File]::WriteAllText($OutputPath, $script:Html.ToString(), $encoding)
