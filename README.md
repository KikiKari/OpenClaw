# Gateway 1 — Script Abstractions

[Technische Gesamtbeschreibung des Abstraction Managers](abstraction-manager/ARCHITEKTUR-UND-BETRIEB.md)

Modellgenerierte und syntaktisch geprüfte Portierungen aus den konfigurierten
OpenClaw-, Projects- und Onboarding-Quellen. Der Abstraction Manager führt den
Bestand alle sechs Stunden fort und veröffentlicht direkt in diesem Branch.

## Aktueller Arbeitsstand

Die Tabelle wird aus den versionierten Dateien automatisch aktualisiert. Details zu den Läufen stehen in [STATUS.md](STATUS.md).

| Sprache | Aktive Dateien | Verzeichnis |
| --- | ---: | --- |
| JavaScript | 2213 | `javascript/` |
| Perl 5 | 2398 | `perl5/` |
| PowerShell | 2344 | `powershell/` |
| Python | 2340 | `python/` |
| Shell | 1656 | `shell/` |
| Tcl | 2603 | `tcl/` |
| Raku | 209 | `perl6/` |
| Ruby | 750 | `ruby/` |
| Lua | 738 | `lua/` |
| Go | 447 | `go/` |
| Java | 481 | `java/` |
| C | 430 | `c/` |
| C++ | 379 | `cpp/` |
| PHP | 450 | `php/` |
| F# | 421 | `fsharp/` |
| CSS | 52 | `css/` |
| **Gesamt** | **17911** | |

## Vercel-Preview

Die [Gateway-1-Preview](https://openclaw-git-gateway1-abstractions-openclaw-vercel-project.vercel.app) zeigt den aktiven Bestand mit Sprachfilter, Dateisuche und Quelltextansicht. Die Dateien werden als Text angezeigt und nicht ausgeführt. Das historische Verzeichnis ist vom Katalog ausgeschlossen.

Der Build erfasst die vorhandenen Sprachverzeichnisse und erzeugt `dist/catalog.json.gz`. Neue Dateien erscheinen nach dem nächsten erfolgreichen Build. Der Katalog enthält den vollständigen Quelltext und wird beim Öffnen der Preview geladen; seine Größe kann die Ladezeit beeinflussen.

Lokaler Build mit installiertem Node.js und npm:

```sh
npm ci
npm run build
```

Das Ergebnis liegt in `dist/`. Die Versionen der npm-Abhängigkeiten sind in `package-lock.json` festgehalten.

## Veröffentlichung

Der Manager legt angenommene Ergebnisse in den Sprachverzeichnissen ab. Der Publisher veröffentlicht vorgemerkte Ergebnisse nach `gateway1-abstractions`. `STATUS.md` beschreibt den zuletzt dokumentierten Lauf; die Tabelle oben zählt versionierte Dateien und wird unabhängig davon aktualisiert.

## Repositories und Architektur

- [OpenClaw `gateway1`](https://github.com/KikiKari/OpenClaw/tree/gateway1): Gateway, Manager und Entwicklungsstand.
- [OpenClaw `gateway1-abstractions`](https://github.com/KikiKari/OpenClaw/tree/gateway1-abstractions): versionierter Ausgabepool und Quelle des [Katalogs](https://abstractions-two.vercel.app/).
- [Projects `abstractions`](https://github.com/KikiKari/Projects/tree/abstractions): zusätzliche Arbeits- und Veröffentlichungsfläche; ihre Übersetzungen werden zusätzlich im OpenClaw-Pool konsolidiert.

Die [interaktive 3D-Architektur](https://abstractions-two.vercel.app/3d.html), die [Mermaid-Abläufe](https://github.com/KikiKari/Projects/tree/abstractions#abläufe), das [Architektur-GIF](https://github.com/KikiKari/Projects/raw/refs/heads/abstractions/docs/assets/architektur-rotation.gif) und die [isometrische Grafik](https://github.com/KikiKari/Projects/raw/refs/heads/abstractions/docs/assets/architektur-iso.png) gehören zur Dokumentation.

## Abstraction Manager und Observer

Der Gateway-Manager verarbeitet die konfigurierten Quellen in einem Sechs-Stunden-Zyklus und verteilt Übersetzungsaufträge an die OpenClaw-Nodes. Der eigenständige Windows-Docker-Manager arbeitet in einem eigenen Zwölf-Stunden-Zyklus. Übersetzungen werden für die konfigurierten Zielsprachen erstellt und auf Syntax geprüft.

Der Observer läuft getrennt im 15-Minuten-Takt ohne Chat-Zustellung. Er erfasst Zustände von Aufträgen, Transport, Anbietern und Veröffentlichungen und ordnet sie anhand seines erweiterbaren Fehlerkatalogs ein. Ein Katalogeintrag löst für sich keine automatische Korrektur aus.

Die Gateway-Phasenkonfiguration und die Node-Zuordnung stehen im folgenden Abschnitt. Die Windows-Docker-Umgebung verwendet Docker Model Runner und eine eigene Modellsteuerung.

## Modellphasen: Gateway-Konfiguration

Die produktive Gateway-Datei `skills/script-abstractions-manager/scripts/model_phases.py` definiert derzeit diese Reihenfolge (Modellkennungen einschließlich Anbieterpräfix):

- Extern: `openai/gpt-6.1-terra` → `openrouter/qwen/qwen3-coder` → `openrouter/deepseek/deepseek-v3` → `openrouter/qwen/qwen3-235b-a22b-2507` → `openai/gpt-5.6-terra` → `openrouter/meta-llama/llama-4-maverick` → `openai/gpt-5.4-mini` → `openai/gpt-5.6-luna` → `openai/gpt-5.6-sol` → `openrouter/auto`.
- Hybrid: `openrouter/qwen/qwen3-235b-a22b-2507` → `openrouter/qwen/qwen3-coder` → `openrouter/deepseek/deepseek-v3` → `openai/gpt-6.1-terra` → `openai/gpt-5.6-terra` → `ollama/deepcoder:14b-preview-q4_K_M` → `ollama/gemma4:12b` → `ollama/ministral-3:14b` → `ollama/deepseek-r1:8b` → `ollama/ministral-3:8b` → `ollama/nemotron-3-nano:4b` → `openrouter/auto`.
- Lokal: `ollama/deepcoder:14b-preview-q4_K_M` → `ollama/gemma4:12b` → `ollama/ministral-3:14b` → `ollama/deepseek-r1:8b` → `ollama/ministral-3:8b` → `ollama/qwen3:8b` → `ollama/nemotron-3-nano:4b` → `ollama/gemma4:e4b` → `ollama/llama3.2:3b`.

**Node-Zuordnung:** Das Gateway (Node1) und Node2 stellen lokale Ollama-Modelle bereit. Node3, Node4, Node5-Abstractions und Node6 arbeiten als eigenständige Worker ohne eigenen Ollama-Dienst; sie verwenden für ihre Aufträge die geeigneten externen Modelle. Node5-Abstractions ist der zusätzliche pluginfähige Windows-Node-Host für `abstractions.translate.v1`; der native Windows-Companion ist davon getrennt. Die eigenständigen Windows-Docker-Container `abstractions-manager` und `openclaw-node` verwenden den Docker Model Runner mit `ai/`-Modellkennungen und einer eigenen, vom Gateway getrennten Modellsteuerung. `ABSTRACTIONS_MODELL` kann die Standardauswahl ersetzen; Modellliste, Versuchsanzahl und Timeout werden im Auftrag übergeben. Eine Syntaxprüfung ist eine fachliche Prüfung der jeweiligen Programmiersprache.
