#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "0ac257d7c636c1e3a4318beb2db0deab9930180dbc6ff13b060c861b33a23c4f", "source_sha256": "360f563b8321d9b5bfcb01ea0629117763c95fded9a3b17bbe2900ba051f5762", "target_language": "powershell"}
# test_htmlizer.py — portiert nach powershell
# Quelle: python, Manager: test_htmlizer.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function ConvertTo-HtmlText {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text
    )

    return $Text.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;')
}

function Invoke-HtmlizerFilter {
    param(
        [Parameter(Mandatory)]
        [System.IO.Stream] $InputStream,

        [Parameter(Mandatory)]
        [System.IO.Stream] $OutputStream
    )

    $buffer = [byte[]]::new(4096)
    $inputBytes = [System.IO.MemoryStream]::new()

    try {
        while (($bytesRead = $InputStream.Read($buffer, 0, $buffer.Length)) -gt 0) {
            $inputBytes.Write($buffer, 0, $bytesRead)
        }

        $source = [System.Text.Encoding]::UTF8.GetString($inputBytes.ToArray())
        $html = [System.Text.StringBuilder]::new()
        [void] $html.Append('<pre>')

        $tokenPattern = [System.Text.RegularExpressions.Regex]::new(
            '[A-Za-z_][A-Za-z0-9_]*|\r\n|\r|\n'
        )
        $position = 0

        foreach ($match in $tokenPattern.Matches($source)) {
            if ($match.Index -gt $position) {
                [void] $html.Append((ConvertTo-HtmlText $source.Substring($position, $match.Index - $position)))
            }

            if ($match.Value -match '^[A-Za-z_]') {
                [void] $html.Append('<span class="py-src-variable">')
                [void] $html.Append((ConvertTo-HtmlText $match.Value))
                [void] $html.Append('</span>')
            }
            else {
                [void] $html.Append('<span class="py-src-newline">')
                [void] $html.Append((ConvertTo-HtmlText $match.Value))
                [void] $html.Append('</span>')
            }

            $position = $match.Index + $match.Length
        }

        if ($position -lt $source.Length) {
            [void] $html.Append((ConvertTo-HtmlText $source.Substring($position)))
        }

        [void] $html.Append('<span class="py-src-endmarker"></span></pre>')
        [void] $html.Append("`n")

        $outputBytes = [System.Text.Encoding]::UTF8.GetBytes($html.ToString())
        $OutputStream.Write($outputBytes, 0, $outputBytes.Length)
    }
    finally {
        $inputBytes.Dispose()
    }
}

function Assert-BytesEqual {
    param(
        [Parameter(Mandatory)]
        [byte[]] $Expected,

        [Parameter(Mandatory)]
        [byte[]] $Actual,

        [Parameter(Mandatory)]
        [string] $TestName
    )

    if ($Expected.Length -ne $Actual.Length) {
        throw "$TestName failed: expected $($Expected.Length) bytes, got $($Actual.Length) bytes."
    }

    for ($index = 0; $index -lt $Expected.Length; $index++) {
        if ($Expected[$index] -ne $Actual[$index]) {
            throw "$TestName failed: byte mismatch at index $index."
        }
    }
}

function Test-Empty {
    $inputStream = [System.IO.MemoryStream]::new([byte[]]::new(0))
    $outputStream = [System.IO.MemoryStream]::new()

    try {
        Invoke-HtmlizerFilter -InputStream $inputStream -OutputStream $outputStream
        $expected = [System.Text.Encoding]::UTF8.GetBytes(
            '<pre><span class="py-src-endmarker"></span></pre>' + "`n"
        )
        Assert-BytesEqual -Expected $expected -Actual $outputStream.ToArray() -TestName 'Empty input'
    }
    finally {
        $inputStream.Dispose()
        $outputStream.Dispose()
    }
}

function Test-Variable {
    $sourceBytes = [System.Text.Encoding]::UTF8.GetBytes("foo`n")
    $inputStream = [System.IO.MemoryStream]::new($sourceBytes)
    $outputStream = [System.IO.MemoryStream]::new()

    try {
        Invoke-HtmlizerFilter -InputStream $inputStream -OutputStream $outputStream
        $expected = [System.Text.Encoding]::UTF8.GetBytes(
            '<pre><span class="py-src-variable">foo</span>' +
            '<span class="py-src-newline">' + "`n" +
            '</span><span class="py-src-endmarker"></span></pre>' + "`n"
        )
        Assert-BytesEqual -Expected $expected -Actual $outputStream.ToArray() -TestName 'Variable input'
    }
    finally {
        $inputStream.Dispose()
        $outputStream.Dispose()
    }
}

Test-Empty
Test-Variable
Write-Output 'All tests passed.'
