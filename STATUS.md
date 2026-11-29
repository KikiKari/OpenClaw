# Script Abstractions — Status

**Letzter Lauf:** 2026-11-29 16:33 UTC

Quelldateien werden in die jeweils geeigneten Zielsprachen portiert.
Es werden vollstaendige Uebersetzungen abgelegt; Erzeugnisse ohne gueltige
Syntax oder mit Platzhaltern werden verworfen.

## Bestand

GitHub-Stand: `2ac8d898bf8d78c6093be8f3b88ec7728d857e23`

| Zielsprache | Dateien |
|---|---:|
| c | 398 |
| cpp | 354 |
| css | 52 |
| fsharp | 392 |
| go | 447 |
| java | 441 |
| javascript | 2185 |
| lua | 701 |
| perl5 | 2356 |
| perl6 | 208 |
| php | 418 |
| powershell | 2309 |
| python | 2305 |
| ruby | 714 |
| shell | 1639 |
| tcl | 2569 |
| **gesamt** | **17488** |

## Geladene Quellen

| Prioritaet | Quelldateien | Bedeutung |
|---|---:|---|
| high | 314 | Betriebsscripte aus scripts-Verzeichnissen |
| medium | 119 | uebriger ausfuehrbarer Code |
| low | 92 | Markup und Stilvorlagen |
| **gesamt** | **525** | nach Inhalt dedupliziert |

Offene Sprachpaare in den geladenen Quellen: **5002**

## Letzter Lauf

- bearbeitete Quelldateien: 0
- erzeugte Uebersetzungen: 0
- verworfen: 41

## Herkunft

- `KikiKari/OpenClaw` — main, gateway1, gateway2
- `KikiKari/Projects` — alle Branches
- `KikiKari/Onboarding` — main

Erzeugt von `abstractions/ABSTRACTIONS_MANAGER.py`.

## Modellphasen: Gateway-Konfiguration

Die produktive Gateway-Datei `skills/script-abstractions-manager/scripts/model_phases.py` definiert derzeit diese Reihenfolge (Modellkennungen einschließlich Anbieterpräfix):

- Extern: `openai/gpt-6.1-terra` → `openrouter/qwen/qwen3-coder` → `openrouter/deepseek/deepseek-v3` → `openrouter/qwen/qwen3-235b-a22b-2507` → `openai/gpt-5.6-terra` → `openrouter/meta-llama/llama-4-maverick` → `openai/gpt-5.4-mini` → `openai/gpt-5.6-luna` → `openai/gpt-5.6-sol` → `openrouter/auto`.
- Hybrid: `openrouter/qwen/qwen3-235b-a22b-2507` → `openrouter/qwen/qwen3-coder` → `openrouter/deepseek/deepseek-v3` → `openai/gpt-6.1-terra` → `openai/gpt-5.6-terra` → `ollama/deepcoder:14b-preview-q4_K_M` → `ollama/gemma4:12b` → `ollama/ministral-3:14b` → `ollama/deepseek-r1:8b` → `ollama/ministral-3:8b` → `ollama/nemotron-3-nano:4b` → `openrouter/auto`.
- Lokal: `ollama/deepcoder:14b-preview-q4_K_M` → `ollama/gemma4:12b` → `ollama/ministral-3:14b` → `ollama/deepseek-r1:8b` → `ollama/ministral-3:8b` → `ollama/qwen3:8b` → `ollama/nemotron-3-nano:4b` → `ollama/gemma4:e4b` → `ollama/llama3.2:3b`.

**Node-Zuordnung:** Das Gateway (Node1) und Node2 stellen lokale Ollama-Modelle bereit. Node3, Node4, Node5-Abstractions und Node6 arbeiten als eigenständige Worker ohne eigenen Ollama-Dienst; sie verwenden für ihre Aufträge die geeigneten externen Modelle. Node5-Abstractions ist der zusätzliche pluginfähige Windows-Node-Host für `abstractions.translate.v1`; der native Windows-Companion ist davon getrennt. Die eigenständigen Windows-Docker-Container `abstractions-manager` und `openclaw-node` verwenden den Docker Model Runner mit `ai/`-Modellkennungen und einer eigenen, vom Gateway getrennten Modellsteuerung. `ABSTRACTIONS_MODELL` kann die Standardauswahl ersetzen; Modellliste, Versuchsanzahl und Timeout werden im Auftrag übergeben. Eine Syntaxprüfung ist eine fachliche Prüfung der jeweiligen Programmiersprache.
