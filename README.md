# Gateway 1 — Script Abstractions

Modellgenerierte und syntaktisch geprüfte Portierungen aus den konfigurierten
OpenClaw-, Projects- und Onboarding-Quellen. Der Abstraction Manager führt den
Bestand alle sechs Stunden fort und veröffentlicht direkt in diesem Branch.

## Aktueller Arbeitsstand

Die Tabelle wird aus den versionierten Dateien automatisch aktualisiert. Details zu den Läufen stehen in [STATUS.md](STATUS.md).

| Sprache | Aktive Dateien | Verzeichnis |
| --- | ---: | --- |
| JavaScript | 2185 | `javascript/` |
| Perl 5 | 2356 | `perl5/` |
| PowerShell | 2309 | `powershell/` |
| Python | 2305 | `python/` |
| Shell | 1639 | `shell/` |
| Tcl | 2569 | `tcl/` |
| Raku | 208 | `perl6/` |
| Ruby | 714 | `ruby/` |
| Lua | 701 | `lua/` |
| Go | 447 | `go/` |
| Java | 441 | `java/` |
| C | 398 | `c/` |
| C++ | 354 | `cpp/` |
| PHP | 418 | `php/` |
| F# | 392 | `fsharp/` |
| CSS | 52 | `css/` |
| **Gesamt** | **17488** | |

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

## Abstraction Manager: Betrieb und Entwicklungsstand

Der Manager unterstützt 16 Zielsprachen: JavaScript, Perl 5, PowerShell, Python, Shell, Tcl, Raku, Ruby, Lua, Go, Java, C, C++, PHP, F# und CSS. Alle Projects-Branches dienen als Quellen; CSS berücksichtigt HTML mit vorhandenen Stilen.

Die Übersetzung verwendet drei Modellphasen: eine externe Kette pro Node, einen hybriden Durchlauf und lokale Modelle für die verbleibende Zykluszeit, soweit der jeweilige Betriebsort lokale Modelle bereitstellt. Die Modellreihenfolgen und Node-Zuordnungen stehen in der [Abstraction Manager – Entwicklungsumgebung](https://app.notion.com/p/4168d8ad3db980e58e8ddf225d6d4aa0). `ABSTRACTIONS_MODELL` ersetzt bei Bedarf die Standardauswahl; Zugangsdaten stammen aus der Umgebung.

`OpenClaw@gateway1` enthält Gateway-Manager und Transport. `Projects@abstractions` ist zusätzliche Arbeits- und Veröffentlichungsfläche; fehlende Übersetzungsinhalte werden einseitig unter Erhalt von Varianten nach `OpenClaw@gateway1-abstractions` übernommen. Der eigenständige Container arbeitet im Zwölf-Stunden-Takt, der Gateway-Manager im Sechs-Stunden-Takt und der Observer-Cron im Drei-Stunden-Takt.

```mermaid
flowchart LR
  S[Projects Quellen] --> R[Runner Manager]
  R --> G[Gateway Koordination]
  G --> W[Worker Nodes]
  W --> G
  G -->|authentifizierte Ergebnisse| R
  R --> P[Projects abstractions]
  P --> O[Observer und Abgleich]
  O --> K[OpenClaw gateway1-abstractions]
  K --> V[Automatisches Deployment]
```

Der [Projects-Workflow auf main](https://github.com/KikiKari/Projects/blob/main/.github/workflows/abstraktionen.yml) verwendet den neuen Runner-Manager. Ein produktiver Gesamtlauf mit Node-Ausführung und authentifizierter Rückgabe ist noch nachzuweisen. Ein manueller Gateway-Observer-Lauf ist abgeschlossen und in der Datenbank erfasst.

Der [aktuelle Arbeitsstand](https://github.com/KikiKari/OpenClaw/tree/gateway1-abstractions#aktueller-arbeitsstand) zählt versionierte Dateien automatisch; [STATUS.md](https://github.com/KikiKari/OpenClaw/blob/gateway1-abstractions/STATUS.md) enthält Laufdetails. Bestehende Mermaid-Abläufe, Three.js-Ansicht, Grafiken und Generatoren bleiben erhalten.


## Quellenindex und Observer

Der Manager verarbeitet Quellen aus den konfigurierten Repositories einschließlich aller Projects-Branches für 16 Zielsprachen. Projects@abstractions ist eine zusätzliche Arbeits- und Veröffentlichungsfläche; OpenClaw@gateway1 enthält den Gateway-Manager und OpenClaw@gateway1-abstractions den veröffentlichten Katalog. Der einseitige Abgleich ergänzt fehlende Projects-Übersetzungen im OpenClaw-Ausgabezweig und erhält Varianten, Mermaid, Three.js, Ansichten, Grafiken und Generatoren.

Der Projects-Runner stellt einen commitgebundenen Quellenindex als Actions-Artefakt bereit. Der Observer aktualisiert seinen Index im Drei-Stunden-Takt und vergleicht Repository, Branch und Commit; abweichende Commits bleiben getrennt. Der Manager verwendet indizierte Checkouts mit 1.800 Sekunden Zeitlimit und bricht bei fehlgeschlagenem Spiegelabgleich ab.

Observer-Befunde aus Actions, Vercel und Anbieterantworten werden projektbezogenen Linear-Issues zugeordnet; kritische Befunde können Projektaktivitäten erzeugen. Issue-Benachrichtigungen an Slack sind belegt. Der produktive Projects-Lauf mit Node-Ausführung, authentifizierter Rückgabe und Indexabgleich wird gesondert nachgewiesen. Laufzeit-Secrets stammen aus bestehenden Umgebungen.


## Abstraction Manager: Entwicklungs- und Betriebsstand (24.11.2026)

Die Architektur verbindet die Spracherweiterung mit Projects, Gateway-Nodes und dem unabhängigen Observer. Der Runner erstellt einen commitgebundenen Quellenindex und Gateway-Auftrag; das Gateway verteilt Teilaufträge und der Runner prüft authentifizierte Ergebnisse. Die Modellphasen und Reihenfolgen richten sich nach der verlinkten Entwicklungsumgebung; `ABSTRACTIONS_MODELL` kann die Auswahl ersetzen.

Der Observer läuft über Cron und erfasst Lauf-, Node-, Dependabot- und Anbieterzustände einschließlich Transport-, Rate-, Nutzungs- und Billing-Grenzen. Befunde werden projektbezogen priorisiert und mit bestehenden Linear-Issues einschließlich abgeschlossener und duplizierter Einträge abgeglichen; die Observer-Entwicklung wird getrennt geführt. Projekt-Activity kann über bestehende Linear-Slack-Verknüpfungen weitergeleitet werden. Die konkrete Zustellung ist je Projekt zu belegen.

**Nachweisstand:** [Projects-Lauf 388](https://github.com/KikiKari/Projects/actions/runs/45316876792) erstellte beide Artefakte, erreichte aber keinen vollständig bestätigten Rücktransport. Der [nachfolgende Lauf](https://github.com/KikiKari/Projects/actions/runs/45367050896) verarbeitet Teilaufträge; ein Node-Auftrag meldete `provider_invalid_response`. Linear lehnte die neue Issue-Anlage wegen der kostenlosen Issue-Grenze ab. Ein vollständiger produktiver Durchlauf mit authentifizierter Rückgabe bleibt nachzuweisen.

[Vercel](https://vercel.com/openclaw-vercel-project): Das Projekt `abstractions` zeigt Produktions-Deployments von `gateway1-abstractions` und Preview-Deployments von `main` und `gateway1`; der aktuelle Zustand ist jeweils am Deployment zu prüfen. Weitere Einzelheiten stehen in der [Abstraction-Manager-Dokumentation](https://app.notion.com/p/4168d8ad3db981cd9ab4e7935df22343).

## Abstraction Manager – Betriebswege

[Projects@abstractions](https://github.com/KikiKari/Projects/tree/abstractions) ist Arbeits- und zusätzliche Veröffentlichungsfläche. [OpenClaw@gateway1](https://github.com/KikiKari/OpenClaw/tree/gateway1) enthält Gateway-Manager und Komponenten. [OpenClaw@gateway1-abstractions](https://github.com/KikiKari/OpenClaw/tree/gateway1-abstractions) ist Ausgabe- und Katalogpool. Der Observer übernimmt fehlende Projects-Übersetzungen einseitig in den Pool, dedupliziert identische Inhalte und erhält abweichende Varianten. Eine Rücksynchronisierung nach Projects findet nicht statt; Mermaid, Three.js, Ansichten, Grafiken und Generatoren in Projects bleiben erhalten.

Der Projects-Workflow auf main läuft alle sechs Stunden oder manuell. Er stellt Quellenindex und Gateway-Auftrag bereit; OpenClaw-Nodes bearbeiten zugewiesene Teilaufträge, deren authentifizierte Rückgabe vor Veröffentlichung geprüft wird. Der unabhängige lokale Docker-Container arbeitet in seinem eigenen Zwölf-Stunden-Takt. Die 16 Zielsprachen umfassen JavaScript, Perl 5, PowerShell, Python, Shell, Tcl, Raku, Ruby, Lua, Go, Java, C, C++, PHP, F# und CSS.

Der getrennte Observer wird alle drei Stunden aufgerufen und ordnet GitHub-Actions-, Vercel-, Index- und Batchzustände nach Lauf, Commit, Repository und Projekt zu. Er berücksichtigt Dependabot, API-Transport, Berechtigungen, Rate- und Nutzungslimits, Billing und einen erweiterbaren Fehlerkatalog. Linear-Issues werden projektbezogen dedupliziert und priorisiert; die Observer-Entwicklung wird getrennt geführt. Projektaktivitäten können über konfigurierte Linear-Slack-Verknüpfungen zugestellt werden. Der lokale Poolabgleich ist nach Erfolg für drei Stunden und nach Fehler für fünf Minuten vorgesehen; laufende Prozesse verwenden ihre geladene Fassung.

Checkout mit isoliertem Git-Index und exakten Dateinamen hat ein Limit von 3.000 Sekunden. Der aktuelle Workflow begrenzt den Ergebnisempfang anhand der verbleibenden Jobzeit und meldet seinen Wartestatus. Ein Abgleich ohne neue Inhalte erzeugt keinen neuen Commit. Lauf, Artefakte, Node-Ausführung, authentifizierte Rückgabe und Veröffentlichung werden getrennt nachgewiesen.

## Observer: Triage und Wiederaufnahme

Der Gateway-Observer bündelt die Befunde eines Laufs in einer dauerhaften Outbox und erstellt pro Lauf mit Befunden ein priorisiertes Linear-Triage-Issue. Offene Zusammenfassungen werden bei späteren Läufen erneut übertragen und anhand einer stabilen Kennung sowie bestätigter Rücklesung abgeglichen. Erst danach können identische, unveränderte Kopien ohne zusätzliche Bearbeitungsmetadaten automatisch archiviert werden. Abweichende und lediglich ähnliche Issues bleiben bestehen.

Qualitäts-, Sicherheits- und weitere Einzelbefunde werden zusätzlich wiederaufnehmbar und priorisiert bestehenden oder neuen Issues im zuständigen Projekt zugeordnet; wiederholte Workflow-Abbrüche bleiben in der Sammeltriage. Der Fehlerkatalog stellt Bewertungs- und Handlungsoptionen bereit. Bei nachgewiesenen Zugangsdaten in einer anhand von Commit und Hash bestätigten Quelle schließt die lokale Batch-Vorbereitung genau diese Quellfassung aus. Der Teilauftrag endet als fehlgeschlagen; andere Teilaufträge können weiterlaufen. Weitere automatische Korrekturen und Ausschlussarten sind dadurch noch nicht abgedeckt.

## Modellphasen: Gateway-Konfiguration

Die produktive Gateway-Datei `skills/script-abstractions-manager/scripts/model_phases.py` definiert derzeit diese Reihenfolge (Modellkennungen einschließlich Anbieterpräfix):

- Extern: `openai/gpt-6.1-terra` → `openrouter/qwen/qwen3-coder` → `openrouter/deepseek/deepseek-v3` → `openrouter/qwen/qwen3-235b-a22b-2507` → `openai/gpt-5.6-terra` → `openrouter/meta-llama/llama-4-maverick` → `openai/gpt-5.4-mini` → `openai/gpt-5.6-luna` → `openai/gpt-5.6-sol` → `openrouter/auto`.
- Hybrid: `openrouter/qwen/qwen3-235b-a22b-2507` → `openrouter/qwen/qwen3-coder` → `openrouter/deepseek/deepseek-v3` → `openai/gpt-6.1-terra` → `openai/gpt-5.6-terra` → `ollama/deepcoder:14b-preview-q4_K_M` → `ollama/gemma4:12b` → `ollama/ministral-3:14b` → `ollama/deepseek-r1:8b` → `ollama/ministral-3:8b` → `ollama/nemotron-3-nano:4b` → `openrouter/auto`.
- Lokal: `ollama/deepcoder:14b-preview-q4_K_M` → `ollama/gemma4:12b` → `ollama/ministral-3:14b` → `ollama/deepseek-r1:8b` → `ollama/ministral-3:8b` → `ollama/qwen3:8b` → `ollama/nemotron-3-nano:4b` → `ollama/gemma4:e4b` → `ollama/llama3.2:3b`.

**Node-Zuordnung:** Das Gateway (Node1) und Node2 stellen lokale Ollama-Modelle bereit. Node3, Node4, Node5-Abstractions und Node6 arbeiten als eigenständige Worker ohne eigenen Ollama-Dienst; sie verwenden für ihre Aufträge die geeigneten externen Modelle. Node5-Abstractions ist der zusätzliche pluginfähige Windows-Node-Host für `abstractions.translate.v1`; der native Windows-Companion ist davon getrennt. Die eigenständigen Windows-Docker-Container `abstractions-manager` und `openclaw-node` verwenden den Docker Model Runner mit `ai/`-Modellkennungen und einer eigenen, vom Gateway getrennten Modellsteuerung. `ABSTRACTIONS_MODELL` kann die Standardauswahl ersetzen; Modellliste, Versuchsanzahl und Timeout werden im Auftrag übergeben. Eine Syntaxprüfung ist eine fachliche Prüfung der jeweiligen Programmiersprache.
