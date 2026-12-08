# Gateway 1 — OpenClaw Workspace

Workspace des ersten OpenClaw AI Gateways im Clusterverbund.
Dieser Branch wird automatisch 2× täglich synchronisiert (`auto: gateway-sync`).

## Worker- und Relay-Nodes

Gateway 1 kann folgende Nodes als Worker/Relay verwenden — je nach
Verfügbarkeit, Erreichbarkeit und Priorität (Tailscale VPN / Fallback WireGuard):

| Node | Umgebung | Verwendung |
| --- | --- | --- |
| node2 | ARM64-Server | Vorrang für schwere Aufträge, lokale Ollama-Modelle |
| node3 | Linux-Server | Externe Modellanfragen |
| node4 | Redmi Note 11S | Externe Modellanfragen |
| node5-abstractions | Windows | Separater Abstraction-Worker |
| node6 | Windows-Docker | Docker Model Runner |

## Workspace-Inhalte

| Verzeichnis / Datei | Beschreibung |
| --- | --- |
| `scripts/` | Ausführbare Scripts des Gateways |
| `skills/` | ClawHub Skills (veröffentlichte Abstraktionen) |
| `abstraction-manager/` | Abstraction-Manager-Konfiguration |
| `cron/` | Geplante Aufgaben (Heartbeat, Sync, …) |
| `logs/` | Gateway-Logs |
| `docs/` | Lokale Dokumentation |
| `MEMORY.md` | Persistentes Gateway-Gedächtnis |
| `SOUL.md` | Gateway-Identität und Verhalten |
| `AGENTS.md` | Konfigurierte Sub-Agents |
| `TOOLS.md` | Verfügbare Tools |
| `SYNC-SYSTEM.md` | Beschreibung der Sync-Mechanik |

## Verfügbare Skills

`cluster-gateway` · `cluster-management` · `coding-agent` · `db-maintainer` ·
`doc-scraper` · `documentation` · `git-publish-agent` · `json-utils` ·
`log-collector` · `mcp-tool-utils` · `model-usage` · `multi-nodes-utils` ·
`relay-node` · `reports-creator` · `resource-manager` ·
`script-abstractions-manager` · `scripting-utils` · `server-maintenance` ·
`sherpa-onnx-tts` · `spotify-player` · `sub-agents-utils` · `tiktok-live-mon` ·
`web-scraper` · `worker-node` · `workspace-db`

## Script-Abstraktionen

→ Branch [`gateway1-abstractions`](../../tree/gateway1-abstractions)

## Repositories und Architektur

- [OpenClaw `gateway1`](https://github.com/KikiKari/OpenClaw/tree/gateway1): Gateway, Manager und Entwicklungsstand.
- [OpenClaw `gateway1-abstractions`](https://github.com/KikiKari/OpenClaw/tree/gateway1-abstractions): versionierter Ausgabepool und Quelle des [Katalogs](https://abstractions-two.vercel.app/).
- [Projects `abstractions`](https://github.com/KikiKari/Projects/tree/abstractions): zusätzliche Arbeits- und Veröffentlichungsfläche; ihre Übersetzungen werden zusätzlich im OpenClaw-Pool konsolidiert.

Die [interaktive 3D-Architektur](https://abstractions-two.vercel.app/3d.html), die [Mermaid-Abläufe](https://github.com/KikiKari/Projects/tree/abstractions#abläufe), das [Architektur-GIF](https://github.com/KikiKari/Projects/raw/refs/heads/abstractions/docs/assets/architektur-rotation.gif) und die [isometrische Grafik](https://github.com/KikiKari/Projects/raw/refs/heads/abstractions/docs/assets/architektur-iso.png) gehören zur Dokumentation.

## Aktueller Arbeitsstand

Die [Sprachtabelle](https://github.com/KikiKari/OpenClaw/tree/gateway1-abstractions#aktueller-arbeitsstand) zählt versionierte Dateien automatisch. Details zu Läufen: [STATUS.md](https://github.com/KikiKari/OpenClaw/blob/gateway1-abstractions/STATUS.md).

## Abstraction Manager und Observer

Der Gateway-Manager verarbeitet die konfigurierten Quellen in einem Sechs-Stunden-Zyklus und verteilt Übersetzungsaufträge an die OpenClaw-Nodes. Der eigenständige Windows-Docker-Manager arbeitet in einem eigenen Zwölf-Stunden-Zyklus. Übersetzungen werden für die konfigurierten Zielsprachen erstellt und auf Syntax geprüft.

Der Observer läuft getrennt im Drei-Stunden-Takt ohne Chat-Zustellung. Er erfasst Zustände von Aufträgen, Transport, Anbietern und Veröffentlichungen und ordnet sie anhand seines erweiterbaren Fehlerkatalogs ein. Ein Katalogeintrag löst für sich keine automatische Korrektur aus.

Die Gateway-Phasenkonfiguration und die Node-Zuordnung stehen im folgenden Abschnitt. Die Windows-Docker-Umgebung verwendet Docker Model Runner und eine eigene Modellsteuerung.

## Modellphasen: Gateway-Konfiguration

Die Reihenfolge der Modellketten stammt aus `model_phases.py`:

- **Extern:** `openrouter/deepseek/deepseek-v4.1-flash-1017` → `openrouter/z-ai/glm-5.3` → `openrouter/qwen/qwen3-coder-next` → `openrouter/nvidia/nemotron-3-ultra-550b-a55b:free` → `openai/gpt-6-luna` → `openrouter/auto`.
- **Hybrid:** `openrouter/z-ai/glm-5.3` → `openrouter/deepseek/deepseek-v4.1-flash-1017` → `openrouter/qwen/qwen3-coder-next` → `ollama/ministral-3:14b` → `ollama/gemma4:12b` → `openrouter/nvidia/nemotron-3-ultra-550b-a55b:free` → `openai/gpt-6-luna` → `openrouter/auto`.
- **Lokal:** `ollama/ministral-3:14b` → `ollama/gemma4:12b` → `ollama/qwen3:8b` → `ollama/ministral-3:8b`.



**Lokale Auftragsparameter:** Gateway und Node 2 verwenden Ollama; der eigenständige Docker Model Runner verwendet abweichende `ai/`-Kennungen.

| Ollama | Docker Model Runner |
| --- | --- |
| `ollama/gemma4:12b` | `ai/gemma4:12b` |
| `ollama/ministral-3:14b` | `ai/ministral3:14B` |
| `ollama/qwen3:8b` | `ai/qwen3:8b` |
| `ollama/ministral-3:8b` | `ai/ministral3:8B` |

**Node-Zuordnung:** Gateway und ARM64-Node 2 stellen lokale Ollama-Modelle bereit. Node 2 hat Vorrang für schwere Übersetzungsaufträge. Node 3 und Node 4 verwenden externe Modelle. Die Windows-Docker-Container `openclaw-node` und `abstractions-manager` verwenden Docker Model Runner; der native Windows-Companion ist davon getrennt. `ABSTRACTIONS_MODELL` kann die Standardauswahl ersetzen; Modellliste, Versuchsanzahl und Timeout werden im Auftrag übergeben.

[Produktdokumentation](https://app.notion.com/p/4168d8ad3db981cd9ab4e7935df22343) · [Modellphasen und Node-Zuordnung](https://app.notion.com/p/4288d8ad3db98125a962e3f774c3f4c5)
