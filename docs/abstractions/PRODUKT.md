# Abstraction Manager – Betriebs- und Entwicklungsreferenz

## Aufgaben und Quellen

Der Abstraction Manager erfasst geeignete Quellen aus OpenClaw, allen Projects-Branches und weiteren konfigurierten Repositories sowie im Gateway-Betrieb rekursiv aus dem Workspace. Für CSS werden HTML-Dateien mit vorhandenen Stilinformationen berücksichtigt; ohne Stile wird kein CSS erzeugt. Abhängigkeiten, Zustandsdaten und geschützte Daten bleiben ausgeschlossen.

## Zielsprachen und Modelle

Der Manager unterstützt JavaScript, Perl 5, PowerShell, Python, Shell, Tcl, Raku, Ruby, Lua, Go, Java, C, C++, PHP, F# und CSS. Für die sechs ergänzten Sprachen werden Tree-sitter-Grammatiken zur Syntaxprüfung eingesetzt. Syntaxprüfung und funktionale Prüfung sind unterschiedliche Schritte.

Die Modellketten folgen drei Phasen: zunächst ein externer Durchlauf pro Node, danach ein hybrider Durchlauf und für die verbleibende Zykluszeit lokale Ollama-Ausführungen. Gateway und Node 2 verwenden die lokalen Modelle über node_inference. Die eigenständige Windows-Docker-Umgebung verwendet den Docker Model Runner mit eigenen Modellkennungen; ihre Modellsteuerung ist von der Gateway-Node-Steuerung getrennt. `ABSTRACTIONS_MODELL` ersetzt die Auswahl; Modellliste, Versuchsanzahl und Timeout werden im Auftrag übergeben. `OPENROUTER_API_KEY`, `OPENAI_API_KEY` und `OLLAMA_API_KEY` stammen aus der Umgebung des ausführenden Systems.

## Ausführungslogik & Modellketten-Verteilung

Die Modellketten enthalten verfügbare Verwendungssets, die den jeweiligen Ressourcen entsprechend innerhalb der Bearbeitungsfenster (6- bzw. 12-Stunden-Turnus) einmal oder mehrfach pro Zyklus ausgeführt werden:

1. **Phase 1 – Externer Durchlauf (Maximale Qualität & Geschwindigkeit):** Zuerst wird die externe Modellkette pro Node einmal angewendet.
2. **Phase 2 – Hybridlauf:** Danach folgt ein gemischter Durchlauf aus externen und lokalen Modellen.
3. **Phase 3 – Lokaler Dauerbetrieb:** Für die Restlaufzeit des Zyklus erfolgen ausschließlich lokale Ollama-Ausführungen.

**Auftrags-Parameter**

- `ABSTRACTIONS_MODELL` ersetzt die Standardauswahl durch die jeweils angegebene Kennung.
    - `gpt-6.1-terra`
    - `qwen/qwen3-coder`
    - `deepseek/deepseek-v3`
    - `qwen/qwen3-235b-a22b-2507`
    - `gpt-5.6-terra`
    - `ollama/deepcoder:14b-preview-q4_K_M`
    - `ollama/gemma4:12b`
    - `ollama/ministral-3:14b`
    - `ollama/deepseek-r1:8b`
    - `ollama/ministral-3:8b`
    - `ollama/nemotron-3-nano:4b`
    - `ollama/qwen3:8b`
    - `ollama/gemma4:e4b`
    - `ollama/embeddinggemma-2:270m`
    - `openrouter`
- Modellliste, Versuchsanzahl und Timeout werden direkt im Auftrag übergeben.

## Lokale Bereitstellungen & Node-Zuordnung

- **Gateway & ARM-Node (`openclaw-node2`):** Auf dem OpenClaw Gateway sowie dem ARM-Node sind die lokalen Ollama-Modelle nativ bereitgestellt und werden über `node_inference` direkt per interner Kommunikation vom Gateway und zwischen dem gepairten Node verwendet.
- **Windows-Docker (`openclaw-node6`):** Läuft im 12-Stunden-Turnus in der lokalen Windows-Docker-Umgebung. Die lokale Installation hat Zugriff auf dieselben Cloud-Modelle wie das Gateway und bindet zusätzlich die gleichen lokalen Modelle über die OpenAI-kompatible API des Docker Model Runners (`http://docker.internal` bzw. `http://localhost:12434/engines/v1`) ein. Innerhalb der Windows-Docker-Umgebung werden zur internen Verwendung folgende abweichende Modellkennungen genutzt:
    
    #### **Auftrags-Parameter**
    
    - `ABSTRACTIONS_MODELL` ersetzt die Standardauswahl durch die jeweils angegebene Kennung.
        - `openai/gpt-6.1-terra`
        - `qwen/qwen3-coder`
        - `deepseek/deepseek-v3`
        - `qwen/qwen3-235b-a22b-2507`
        - `openai/gpt-5.6-terra`
        - `ai/deepcoder-preview:14B-Q4_K_M`
        - `ai/gemma4:12b`
        - `ai/ministral3:14B`
        - `ai/deepseek-r1-distill-llama:8B-Q4_K_M`
        - `ai/ministral3:8B`
        - `ai/nemotron-3.5-bolt`
        - `ai/qwen3:8b`
        - `ai/gemma4:e4b`
        - `ai/nemotron-3-nano:4b`
        - `ai/embeddinggemma-2`
        - `openrouter/auto`
    - Modellliste, Versuchsanzahl und Timeout werden direkt im Auftrag übergeben.

## Modellketten & Phasenzuordnungen

Maximale Qualität & Geschwindigkeit – externe Modellkette: **(Phase 1)**

```
    "model": {
      "primary": "openai/gpt-6.1-terra",
      "fallbacks": [
        "openrouter/qwen/qwen3-coder",
        "openrouter/deepseek/deepseek-v3",
        "openrouter/qwen/qwen3-235b-a22b-2507",
        "openai/gpt-5.6-terra",
        "openrouter/meta-llama/llama-4-maverick",
        "openai/gpt-5.4-mini",
        "openai/gpt-5.6-luna",
        "openai/gpt-5.6-sol",
        "openrouter/auto"
      ]
    }
```

Hybrid – Cloud + Lokal mit allen neuen Modellen: **(Phase 2)**

```
    "model": {
      "primary": "openrouter/qwen/qwen3-235b-a22b-2507",
      "fallbacks": [
        "openrouter/qwen/qwen3-coder",
        "openrouter/deepseek/deepseek-v3",
        "openai/gpt-6.1-terra",
        "openai/gpt-5.6-terra",
        "ollama/deepcoder:14b-preview-q4_K_M",
        "ollama/gemma4:12b",
        "ollama/ministral-3:14b",
        "ollama/deepseek-r1:8b",
        "ollama/ministral-3:8b",
        "ollama/nemotron-3-nano:4b",
        "openrouter/auto"
      ]
    }
```

Ollama – lokal gehostete Modellkette: **(Phase 3)**

```
    "model": {
      "primary": "ollama/deepcoder:14b-preview-q4_K_M",
      "fallbacks": [
        "ollama/gemma4:12b",
        "ollama/ministral-3:14b",
        "ollama/deepseek-r1:8b",
        "ollama/ministral-3:8b",
        "ollama/qwen3:8b",
        "ollama/nemotron-3-nano:4b",
        "ollama/gemma4:e4b",
        "ollama/llama3.2:3b"
      ]
    }
```

## Ausführung und Veröffentlichung

`OpenClaw@gateway1` enthält Gateway-Manager und Transport. `Projects@abstractions` ist zusätzliche Arbeits- und Veröffentlichungsfläche. `OpenClaw@gateway1-abstractions` enthält den veröffentlichten Katalog. Der einseitige Observer-Abgleich ergänzt dort fehlende Projects-Übersetzungsinhalte, erhält Varianten und überträgt keine OpenClaw-exklusiven Inhalte zurück nach Projects. Mermaid, Three.js, Ansichten, Grafiken und Generatoren bleiben erhalten.

Der Gateway-Manager verwendet seinen Sechs-Stunden-Takt; der eigenständige Container arbeitet mit eigenem Zwölf-Stunden-Takt. Der Observer läuft als OpenClaw-Cron über `main` alle drei Stunden und nutzt OpenRouter Auto unabhängig von der Modellkette des Übersetzungsmanagers.

```mermaid
flowchart LR
  S[Projects Quellen] --> R[Runner Manager]
  R --> G[Gateway Koordination]
  G --> W[Worker Nodes]
  W --> G
  G -->|authentifizierte Ergebnisse| R
  R --> P[Projects abstractions]
  P --> O[Observer und einseitiger Abgleich]
  O --> K[OpenClaw gateway1-abstractions]
  K --> V[Automatisches Deployment]
```

## Entwicklungsstand und Nachweise

Der Projects-Workflow auf `main` verwendet GitHub-gehostetes `ubuntu-latest` und einen Sechs-Stunden-Takt. Er bereitet Aufträge mit dem Manager vor und führt Übersetzungsanfragen direkt beim Provider aus. Der Gateway-Manager nutzt einen separaten Node-Transport.

Der Observer wird unabhängig vom Dispatcher im konfigurierten Drei-Stunden-Takt gestartet. Er verarbeitet Index, Actions, Vercel, Fehlerkatalog und den einseitigen Poolabgleich. Konkrete Laufzustände und Befunde stehen in den jeweiligen Linear-Issues.

Technische Nachweise und der Status einzelner Läufe sind getrennt zu betrachten.

## Linear-Zuordnung für Observer-Befunde

Der Observer liest die jeweiligen Projektinformationen und ordnet Befunde vorhandenen oder neuen Issues zu. Die Suche berücksichtigt auch archivierte Issues und Status wie Backlog, Todo, In Progress, Review, Done, Canceled und Duplicate. Bestehende abgeschlossene Issues werden nicht automatisch wieder geöffnet. Das Entwicklungsissue des Observers ist kein Sammelziel für Laufmeldungen. npm- und Gitlink-Befunde werden anhand ihrer Katalogregel und Projektzuordnung erfasst.

Kritische Befunde erzeugen ein dedupliziertes Activity-Update im zugehörigen Projekt. Die Slack-Weitergabe des Observer-Testupdates ist in #amd-gateway und #workspace nachgewiesen; sie hängt von der Linear-Projektintegration und den Benachrichtigungseinstellungen ab. Die Vercel-SHA-Abfrage berücksichtigt teamweit zugeordnete Projekte und die tatsächliche GitHub-Repository-Identität.

## Quellenindex und Observer

Der Runner erstellt einen commitgebundenen Index für alle konfigurierten Repository-Branches und stellt ihn als Actions-Artefakt bereit. Der Observer kann seinen Gateway-Index bei seinem Drei-Stunden-Lauf aktualisieren und vergleicht die Artefaktdaten anhand von Repository, Branch und Commit; verschiedene Commits bleiben getrennt. Der Gateway-Manager und der eigenständige Container verwenden ihre jeweiligen Bearbeitungsfenster; das GitHub-Actions-Joblimit beträgt 60 Minuten. Bei fehlgeschlagener Aktualisierung wird kein veralteter Spiegel als aktuell behandelt.

Der Observer ordnet Actions-, Vercel- und API-Befunde den jeweiligen Linear-Projekten und Issues zu. Die Observer-Entwicklung und Laufmeldungen werden getrennt geführt. Konfigurierte Linear-Projektaktivitäten können an Slack weitergeleitet werden. Limits, Timeouts und unklare Anbieterantworten werden als eigene Zustände behandelt; Zugangsdaten stammen aus der Laufzeitumgebung.

Die 16 Zielsprachen und die dreiphasige Modellketten-Ausarbeitung gelten für Manager und Runner. Der Projects-Workflow lädt den aktuellen Manager von OpenClaw@gateway1; der Runner führt die Übersetzungsanfragen direkt beim Provider aus und prüft die Ergebnisse. Aktuelle Laufzustände und zugehörige Befunde werden in den jeweiligen Linear-Issues geführt.

Referenz: [Projects-Index](https://github.com/KikiKari/Projects/commit/b93936eae3b9f5426191d1d2ff68273bbaa2fc38).

Technische Gesamtübersicht: [Architektur und Betrieb](../../abstraction-manager/ARCHITEKTUR-UND-BETRIEB.md).

## Linear-Triage und Bündelung

Der Observer liest Triage-Issues des OpenClaw-Teams seitenweise und speichert eine begrenzte Übersicht nach Projekt und Kategorie in `observer_triage_snapshot`. Fehlgeschlagene Triage-Abfragen ergeben `linear_triage_monitor` und keinen leeren Erfolgszustand.

Der Reporter sammelt die Befunde eines Observer-Laufs dauerhaft in `observer_triage_events` und `observer_triage_outbox`. Er erstellt pro Lauf mit Befunden ein Sammel-Issue im Projekt Abstraction-Manager im Status Triage; jeder Eintrag enthält Quelle, Zuordnung, Regel, Priorität und Katalogaktion. Frühere `pending`-Läufe werden bei einem späteren Lauf erneut verarbeitet. Eine stabile Laufkennung und ein deterministischer Issue-Identifier erlauben nach einem verlorenen API-Ergebnis die erneute Suche; erst nach bestätigter Rücklesung wird die Zustellung als `sent` markiert. Bei API- oder Nutzungslimits bleiben die Daten für die Wiederaufnahme erhalten (`linear_triage_summary`, `linear_usage_limit`).

Automatisch archiviert werden ausschließlich bestätigte Kopien derselben Sammeltriage mit identischem Titel und Inhalt, gleicher Priorität und Status Triage, ohne Zuweisung, Kommentare, Labels, Anhänge, Teilaufgaben, Beziehungen, Termin, Schätzung, Zyklus oder übergeordnetes Issue. Bei abweichenden oder unvollständigen Daten bleibt das Issue bestehen. Andere bestehende Einzelbefunde werden nicht allein wegen ähnlicher Titel archiviert. Qualitäts-, Sicherheits- und sonstige Einzelbefunde werden zusätzlich über `observer_issue_outbox` wiederaufnehmbar dem jeweils zuständigen Projekt zugeordnet und mit Priorität und Status Triage angelegt oder anhand stabiler Kennung einem bestehenden Issue zugeordnet. Wiederholte Workflow-Abbrüche verbleiben in der Sammeltriage. Offene Einzelmeldungen bleiben bei API-Fehlern ausstehend; Bearbeitung und Lösung erfolgen anhand des jeweiligen Issues. Der Fehlerkatalog enthält alternative Entscheidungen für ausstehende Zustellung und Archivierung, Inhaltsabweichungen und fehlende Triage-Konfiguration. Die Indexeinträge sind erweiterbar; die tatsächliche produktive Zustellung ist anhand des jeweiligen Laufzustands zu prüfen.

Im aktiven Sammelmodus werden Workflow-Abbrüche zusammen mit anderen Laufbefunden in der Sammeltriage des jeweiligen Observer-Laufs aufgeführt. Repository, Workflow- und Laufkennungen sowie Ereigniszeit bleiben je Befund erhalten; Abbrüche erhalten vorläufig mittlere Priorität. Für diese Abbrüche legt die Einzel-Issue-Outbox keine zusätzlichen Issues an. Die ältere Drei-Stunden-Zuordnung ist nur im Einzelreporter ohne aktiven Sammelmodus vorhanden.
