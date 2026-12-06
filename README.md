# Gateway 1 — Script Abstractions

[Technische Gesamtbeschreibung des Abstraction Managers](abstraction-manager/ARCHITEKTUR-UND-BETRIEB.md)

Modellgenerierte Portierungen mit den jeweils konfigurierten Syntaxprüfungen aus den konfigurierten
OpenClaw-, Projects- und Onboarding-Quellen. Der Abstraction Manager führt den
Bestand alle sechs Stunden fort und veröffentlicht direkt in diesem Branch.

## Aktueller Arbeitsstand

Die Tabelle wird aus den versionierten Dateien automatisch aktualisiert. Details zu den Läufen stehen in [STATUS.md](STATUS.md).

| Sprache | Aktive Dateien | Verzeichnis |
| --- | ---: | --- |
| JavaScript | 2318 | `javascript/` |
| Perl 5 | 2543 | `perl5/` |
| PowerShell | 2457 | `powershell/` |
| Python | 2449 | `python/` |
| Shell | 1802 | `shell/` |
| Tcl | 2763 | `tcl/` |
| Raku | 285 | `perl6/` |
| Ruby | 901 | `ruby/` |
| Lua | 877 | `lua/` |
| Go | 578 | `go/` |
| Java | 631 | `java/` |
| C | 559 | `c/` |
| C++ | 526 | `cpp/` |
| PHP | 598 | `php/` |
| F# | 543 | `fsharp/` |
| CSS | 61 | `css/` |
| **Gesamt** | **19891** | |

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

Der Observer läuft getrennt im Drei-Stunden-Takt ohne Chat-Zustellung. Er erfasst Zustände von Aufträgen, Transport, Anbietern und Veröffentlichungen und ordnet sie anhand seines erweiterbaren Fehlerkatalogs ein. Ein Katalogeintrag löst für sich keine automatische Korrektur aus.

Die Gateway-Phasenkonfiguration und die Node-Zuordnung stehen im folgenden Abschnitt. Die Windows-Docker-Umgebung verwendet Docker Model Runner und eine eigene Modellsteuerung.

## Modellphasen: Gateway-Konfiguration

Die Reihenfolge der Modellketten stammt aus `model_phases.py`:

- **Extern:** `openrouter/deepseek/deepseek-v4.1-flash-1017` → `openrouter/z-ai/glm-5.3` → `openrouter/qwen/qwen3-coder-next` → `openrouter/nvidia/nemotron-3-ultra-550b-a55b:free` → `openai/gpt-6-luna` → `openrouter/auto`.
- **Hybrid:** `openrouter/z-ai/glm-5.3` → `openrouter/deepseek/deepseek-v4.1-flash-1017` → `openrouter/qwen/qwen3-coder-next` → `ollama/qwen3-coder:30b` → `ollama/gemma4:12b` → `ollama/ministral-3:14b` → `openrouter/nvidia/nemotron-3-ultra-550b-a55b:free` → `openai/gpt-6-luna` → `openrouter/auto`.
- **Lokal:** `ollama/qwen3-coder:30b` → `ollama/gemma4:12b` → `ollama/ministral-3:14b` → `ollama/qwen3:8b` → `ollama/ministral-3:8b` → `ollama/gemma4:e4b` → `ollama/nemotron-3-nano:4b`.

**Lokale Auftragsparameter:** Gateway und Node 2 verwenden Ollama; der eigenständige Docker Model Runner verwendet abweichende `ai/`-Kennungen.

| Ollama | Docker Model Runner |
| --- | --- |
| `ollama/qwen3-coder:30b` | `ai/qwen3-coder:30B` |
| `ollama/gemma4:12b` | `ai/gemma4:12b` |
| `ollama/ministral-3:14b` | `ai/ministral3:14B` |
| `ollama/qwen3:8b` | `ai/qwen3:8b` |
| `ollama/ministral-3:8b` | `ai/ministral3:8B` |
| `ollama/gemma4:e4b` | `ai/gemma4:e4b` |
| `ollama/nemotron-3-nano:4b` | `ai/nemotron-3-nano:4b` |

**Node-Zuordnung:** Das Gateway (Node1) und Node2 stellen lokale Ollama-Modelle bereit. Node3, Node4, Node5-Abstractions und Node6 arbeiten als eigenständige Worker ohne eigenen Ollama-Dienst; sie verwenden für ihre Aufträge die geeigneten externen Modelle. Node5-Abstractions ist der zusätzliche pluginfähige Windows-Node-Host für `abstractions.translate.v1`; der native Windows-Companion ist davon getrennt. Die eigenständigen Windows-Docker-Container `abstractions-manager` und `openclaw-node` verwenden den Docker Model Runner mit `ai/`-Modellkennungen und einer eigenen, vom Gateway getrennten Modellsteuerung. `ABSTRACTIONS_MODELL` kann die Standardauswahl ersetzen; Modellliste, Versuchsanzahl und Timeout werden im Auftrag übergeben. Eine bestandene Syntaxprüfung bestätigt weder funktionale Gleichwertigkeit noch vollständige Kompilierung oder Laufzeitverhalten.
