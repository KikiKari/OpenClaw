#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "e37093acf7ddd3d42bec09ef253f594e4d3d79adc62d57862d320053e07bc09e", "source_sha256": "e3bab1624f203b949716145357872ec8001a11d44b45121002215386ca7164b3", "target_language": "powershell"}
# style.css — portiert nach powershell
# Quelle: css, Manager: style.css
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

param(
    [Parameter(Mandatory=$true)]
    [string]$OutputPath
)

$cssContent = @"
#content > h1:first-of-type {
  display: none !important;
}

.nav-tabs {
  position: relative;
}

.nav-tabs-item > div {
  opacity: 0;
}

.nav-tabs-underline {
  position: absolute;
  left: 0;
  bottom: 0;
  height: 1.5px;
  width: var(--nav-tab-underline-width, 0);
  transform: translateX(var(--nav-tab-underline-x, 0));
  background-color: rgb(var(--primary));
  border-radius: 999px;
  pointer-events: none;
  opacity: 0;
  transition:
    transform 260ms ease-in-out,
    width 260ms ease-in-out,
    opacity 160ms ease-in-out;
  will-change: transform, width;
}

html.dark .nav-tabs-underline {
  background-color: rgb(var(--primary-light));
}

.nav-tabs-underline-ready .nav-tabs-underline {
  opacity: 1;
}
"@

# Schreibe den Inhalt in die angegebene Datei
$cssContent | Out-File -FilePath $OutputPath -Encoding UTF8

Write-Host "CSS-Inhalt erfolgreich nach '$OutputPath' geschrieben."
