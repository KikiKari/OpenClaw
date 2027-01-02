# Gateway 1 — Script Abstractions

[Technische Gesamtbeschreibung des Abstraction Managers](abstraction-manager/ARCHITEKTUR-UND-BETRIEB.md)

Modellgenerierte Portierungen mit den jeweils konfigurierten Syntaxprüfungen aus den konfigurierten
OpenClaw-, Projects- und Onboarding-Quellen. Der Abstraction Manager führt den
Bestand alle sechs Stunden fort und veröffentlicht direkt in diesem Branch.

## Aktueller Arbeitsstand

Die Tabelle wird aus den versionierten Dateien automatisch aktualisiert. Details zu den Läufen stehen in [STATUS.md](STATUS.md).

| Sprache | Aktive Dateien | Verzeichnis |
| --- | ---: | --- |
| JavaScript | 2675 | `javascript/` |
| Perl 5 | 3073 | `perl5/` |
| PowerShell | 3029 | `powershell/` |
| Python | 3082 | `python/` |
| Shell | 2388 | `shell/` |
| Tcl | 3277 | `tcl/` |
| Raku | 826 | `perl6/` |
| Ruby | 1572 | `ruby/` |
| Lua | 1519 | `lua/` |
| Go | 809 | `go/` |
| Java | 1182 | `java/` |
| C | 1076 | `c/` |
| C++ | 1189 | `cpp/` |
| PHP | 1215 | `php/` |
| F# | 1104 | `fsharp/` |
| CSS | 74 | `css/` |
| **Gesamt** | **28090** | |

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

## Modellphasen des Gateway-Managers

Node 5 (`openclaw-node5-abstractions`) läuft als nativer Windows-Worker. Node 6 (`openclaw-node6`) läuft auf demselben Host im Docker-Container `openclaw-node`. Beide verwenden Docker Model Runner. Der Windows-Companion und der eigenständige Container `abstractions-manager` sind separate Komponenten.

Gateway und Node 2 verwenden Ollama. Node 3 und Node 4 verwenden externe Modelle.

### Grundreihenfolge

- **Extern:** `openrouter/deepseek/deepseek-v4.1-flash-1017` → `openrouter/z-ai/glm-5.3` → `openrouter/qwen/qwen3-coder-next` → `openai/gpt-6-luna`.
- **Hybrid:** `ollama/gemma4:12b` → `ollama/qwen3.5:9b` → `openai/gpt-6-luna` → `openrouter/auto-code`.
- **Lokal:** `ollama/mimo-v2.6:9b` → `ollama/qwen3.5:9b` → `ollama/gemma4:12b` → `ollama/qwen3.5:4b` → `ollama/gemma4:e4b`.

### Modellphasen auf Node 5 und Node 6

Beide Worker überspringen `ollama/gemma4:12b` und verwenden für MiMo das Q4_K_M-Distillat. Ohne Modellvorgabe gelten nach der Filterung und Namensauflösung folgende Reihenfolgen.

- **Extern für beide Worker** `openrouter/deepseek/deepseek-v4.1-flash-1017` → `openrouter/z-ai/glm-5.3` → `openrouter/qwen/qwen3-coder-next` → `openai/gpt-6-luna`
- **Hybrid auf Node 5** `ai/qwen3.5:9b` → `openai/gpt-6-luna` → `openrouter/auto-code`
- **Lokal auf Node 5** `hf.co/bartowski/MiMo-V2.6-Distill-Qwen-9B-GGUF:Q4_K_M` → `ai/qwen3.5:9b` → `ai/qwen3.5:4b` → `ai/gemma4:e4b`
- **Hybrid auf Node 6** `docker.io/ai/qwen3.5:9b` → `openai/gpt-6-luna` → `openrouter/auto-code`
- **Lokal auf Node 6** `hf.co/bartowski/MiMo-V2.6-Distill-Qwen-9B-GGUF:Q4_K_M` → `docker.io/ai/qwen3.5:9b` → `docker.io/ai/qwen3.5:4b` → `docker.io/ai/gemma4:e4b`

[Modellphasen und Node-Zuordnung](https://app.notion.com/p/4288d8ad3db98125a962e3f774c3f4c5)
