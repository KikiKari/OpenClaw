# abstraction-provenance: {"artifact_sha256": "161cf3b3d46fd292041e59a1fbcc99b48bfd5fffb7aec703226c5892b216ce48", "source_sha256": "35076a5fe68683dcad28e14e21a10a4541844cfd8db1b67abfe35c6d94bf126b", "target_language": "powershell"}
# order.go — portiert nach powershell
# Quelle: go, Manager: order.go
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

#Requires -Modules PowerShellGet
#Requires -Version 7.0

<#
.SYNOPSIS
    Sortiert eine Liste von Dateipfaden basierend auf ihrem relativen Pfad zu einem angegebenen Wurzelverzeichnis.
.DESCRIPTION
    Die Funktion `Order-Files` nimmt ein Wurzelverzeichnis und eine Liste von Dateipfaden entgegen.
    Sie berechnet den absoluten Pfad für jede Datei, bestimmt den relativen Pfad zum Wurzelverzeichnis
    und sortiert die Dateien alphabetisch nach diesem relativen Pfad.
    Das Ergebnis ist eine Liste der ursprünglichen Dateipfade in der sortierten Reihenfolge.
.PARAMETER DocsRoot
    Der Pfad zur Wurzel des Dokumentenverzeichnisses. Dient als Referenzpunkt für die Berechnung relativer Pfade.
.PARAMETER Files
    Eine Liste von Dateipfaden (Strings), die sortiert werden sollen.
.EXAMPLE
    $files = @("C:\Docs\B\2.txt", "C:\Docs\A\1.txt", "C:\Docs\A\10.txt")
    $sorted = Order-Files -DocsRoot "C:\Docs" -Files $files
    # Ergebnis: "C:\Docs\A\1.txt", "C:\Docs\A\10.txt", "C:\Docs\B\2.txt"
#>

function Order-Files {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$DocsRoot,

        [Parameter(Mandatory = $true)]
        [string[]]$Files
    )

    # Liste zur Zwischenspeicherung von Pfad und relativer Darstellung
    $entries = @()

    foreach ($file in $Files) {
        try {
            # Berechnung des absoluten Pfades
            $abs = [System.IO.Path]::GetFullPath($file)
            
            # Berechnung des relativen Pfades zur Wurzel
            $rel = [System.IO.Path]::GetRelativePath($DocsRoot, $abs)
            
            # Falls die Berechnung des relativen Pfades fehlschlägt (z.B. wenn der Pfad nicht unter der Wurzel liegt),
            # verwenden wir den absoluten Pfad als Fallback, wie im Originalcode implizit durch die Fehlerbehandlung.
            if ([string]::IsNullOrEmpty($rel)) {
                $rel = $abs
            }

            $entries += [PSCustomObject]@{
                Path = $file
                Rel  = $rel
            }
        }
        catch {
            # Im Originalcode wird bei Fehlern der absolute Pfad zurückgegeben.
            # Da wir hier eine Liste zurückgeben wollen und nicht den Fehler sofort abbrechen,
            # fügen wir den Pfad mit einem Fehlerhinweis oder dem absoluten Pfad hinzu.
            # Um das Verhalten "return nil, err" zu simulieren, werfen wir hier einen Fehler,
            # da PowerShell-Funktionen bei Fehlern standardmäßig abbrechen, es sei denn, wir fangen sie ab.
            # Um die Signatur (Liste + Fehler) zu erhalten, werfen wir eine Exception.
            throw "Error resolving path: $($_.Exception.Message)"
        }
    }

    if ($entries.Count -eq 0) {
        return $null
    }

    # Sortierung nach dem relativen Pfad (Eigenschaft 'Rel')
    $entries | Sort-Object -Property Rel

    # Extraktion der sortierten Dateipfade
    $ordered = $entries | Select-Object -ExpandProperty Path

    return $ordered
}
