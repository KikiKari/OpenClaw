# Abstraktionslauf auf gateway1

- Manager: `skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py`
- Wrapper: `/home/openclaw/.openclaw/scripts/abstractions-manager-cron.sh`
- Ausgabe: `git/OpenClaw-gateway1-abstractions`
- Zustand: `db/abstractions_state.json`
- Protokoll: `logs/abstractions-manager/manager.log`
- Zeitplan: alle sechs Stunden

Der Manager verarbeitet Quellen aus `KikiKari/OpenClaw`, `KikiKari/Projects` und `KikiKari/Onboarding` sowie geeignete Quelltexte rekursiv aus dem lokalen Workspace. Verzeichnisse `work` und `backups` sind auf allen Ebenen ausgeschlossen. Weitere Ausschlüsse betreffen Abhängigkeiten, Zustands- und vertrauliche Daten, Ausgabe-Checkouts sowie separat erfasste Repository-Arbeitsbäume. Inhaltsgleiche Quellen werden zusammengefasst. Dateien über 200.000 Bytes erscheinen im Inventar, werden aber nicht zur Übersetzung versendet.

Er unterstützt Perl 5, PowerShell, Perl 6/Raku, Tcl, JavaScript, Ruby, Python, Lua, Shell, Go, Java, C, C++, PHP, F# und CSS. Modellanfragen erfolgen über OpenRouter und werden im Gateway-Betrieb über den Transport an verfügbare Nodes verteilt. Zustand und Ausgaben werden im Workspace abgelegt. Eine fehlgeschlagene oder nicht ausführbare Syntaxprüfung gilt nicht als Erfolg.

Bei der Auswahl prüft der Gateway-Manager mindestens 40 GiB freien Speicher für Node 1 auf dem Workspace-Dateisystem und 4 GiB je entferntem Node anhand aktueller, an die Geräte-ID gebundener Node-Statuswerte. Genau der Grenzwert ist zulässig. Fehlende oder über fünf Minuten alte Werte schließen den betreffenden Node von der Neuauswahl aus; ein verbundener Node ohne Speichertelemetrie ist deshalb nicht automatisch auswählbar. Die Node-Statuswerte sind Host-Messwerte und belegen nicht den freien Platz jedes Container- oder Volume-Dateisystems. Vor Installationen und Builds das konkret betroffene Dateisystem prüfen. Die Grenzprüfung findet bei der Gateway-Node-Auswahl statt und ist keine allgemeine Speicherüberwachung des Standalone-Containers.

Der Transport ordnet Aufträge über die konfigurierte Geräteidentität zu. Nach einem Verbindungsverlust wird der Status desselben Versuchs abgefragt; ein ungeklärter Ausgang wird nicht automatisch neu versendet. Node 5 ist nach dem Windows-Kompatibilitätsnachweis vom 17.11.2026 entsprechend der bestehenden Priorität für schwere Aufträge einbezogen.

Der separate Container `abstractions-manager` arbeitet eigenständig ohne Gateway-Verbindung; sein vorgesehener Turnus beträgt zwölf Stunden. Der Gateway-Zeitplan beträgt sechs Stunden. Für ausstehende Veröffentlichungen unterstützt der Manager `--nur-veroeffentlichen`.

```bash
/home/openclaw/.openclaw/scripts/abstractions-manager-cron.sh --prioritaet high --anzahl 1 --probelauf
```

## Weitere Komponenten und historische Migration

Der Manager verwendet den Workspace unter `ABSTRACTIONS_WORKSPACE`; der Wrapper ruft das Script im Skill-Verzeichnis auf. Der Ausgabe-Checkout liegt unter `git/OpenClaw-gateway1-abstractions`.

Der aktive `scripts/db_manager.py` verwaltet `docs.db` und `tree.db` mit SQLite-Kontextmanagern. Für `docs.db` sind CSV-/JSON-Exporte mit Tabellen-Allowlist definiert, für `tree.db` ein CSV-Export. Die geprüfte `skills/sub-agents-utils/scripts/spawn_agent.py` gibt Konfigurationen und Aufrufvorschläge aus; sie startet oder verteilt nicht selbst Sub-Agenten. Ihre Modelloptionen stammen aus der vorhandenen Konfiguration.

Im lokalen Ausgabe-Checkout exportiert `javascript/json_processor.js` unter anderem `repairJsonString`, `parseJson`, `parseAndValidate`, `validateToolCall`, `safeJsonLoads` und `extractJsonFromText`. `node --check` bestand; `zod` ist eine erforderliche, `jsonrepair` eine optionale Abhängigkeit. Die frühere Liste mit atomarem Dateischreiben und `getNestedValue` ist für diese konkrete Datei nicht belegt; eine funktionale Prüfung der Exporte wurde nicht durchgeführt.

## Zusammengeführter Katalog auf Vercel

Der veröffentlichte Katalog verwendet den Ausgabezweig `OpenClaw@gateway1-abstractions`. Der einseitige Observer-Abgleich übernimmt Sprachinhalte aus `Projects@abstractions`, dedupliziert identische Inhalte und erhält abweichende Varianten. Die Katalogstruktur beschreibt das [Katalog-README](https://github.com/KikiKari/OpenClaw/blob/gateway1-abstractions/README.md).

Die Umstellung belegt weder einen neuen Managerlauf noch die fachliche Prüfung aller Übersetzungen. Die automatische Domainzuweisung ist aktiviert; die Vercel-Projekteinstellung weist `KikiKari/OpenClaw` und `gateway1-abstractions` als Git-Quelle und Produktionsbranch aus.

## Aktuelle Produkt- und Betriebsreferenz

Der aktuelle Stand zu 16 Sprachen, dreiphasigen Modellketten, Projects, Gateway, Observer und Ausgabezweigen steht in [PRODUKT.md](PRODUKT.md).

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

## Dauerhafte Auftragszustände und Fehlerzuordnung

Gateway und Node2 speichern neue Versuchsidentitäten und -zustände dauerhaft im OpenClaw-Zustandsverzeichnis. Ein bei Prozessneustart laufender Versuch wird als unbekannt wiederhergestellt und nicht blind erneut gestartet. Bestätigte Kapazitäts- oder Verfügbarkeitsablehnungen werden vor einem Workerstart festgehalten. Bei nicht verfügbarem Modell versucht die Modellkette das nächste geeignete Modell der aktuellen Phase. Modellkennung, Anbieter, Fehlerklasse und HTTP-Status können ohne Anbieterantworttext erfasst werden. Der Observer unterscheidet diese Zustände; ein Katalogeintrag allein führt keine automatische Korrektur aus. Vor der Aktivierung verlorene historische Zustände werden nicht rückwirkend wiederhergestellt. Ein Gateway-Testauftrag bestätigte den Fallback von einem nicht verfügbaren Modell auf DeepCoder; weitere Nodes und Modelle sind gesondert nachzuweisen. Die unabhängige Windows-Docker-Umgebung besitzt eine eigene Modellsteuerung.
