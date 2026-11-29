# Abstraction Manager

[Technische Gesamtbeschreibung](ARCHITEKTUR-UND-BETRIEB.md)

Der Abstraction Manager erstellt Übersetzungen von Skriptquellen in 16 Zielsprachen und verwaltet Prüfung, Ablage und Veröffentlichung.

Die Gateway-Node-Auswahl benötigt mindestens 40 GiB freien Speicher auf dem Gateway-Workspace-Dateisystem und 1 GiB pro entferntem Node; fehlende oder veraltete gerätegebundene Statuswerte schließen den betreffenden Node aus. Host-Statuswerte ersetzen keine Prüfung des konkret betroffenen Container- oder Volume-Dateisystems. Der eigenständige Container ist davon nicht allgemein überwacht.

## Betrieb

Der Gateway-Manager liegt unter `skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py`. Der Wrapper `/home/openclaw/.openclaw/scripts/abstractions-manager-cron.sh` startet ihn im Sechs-Stunden-Takt. Fällige Übersetzungsaufträge werden über den gerätegebundenen Transport an erreichbare Worker oder Relays übergeben.

Der separate Container `abstractions-manager` arbeitet eigenständig ohne Gateway-Verbindung. Sein vorgesehener Turnus beträgt zwölf Stunden. Die GitHub-Workflow-Konfiguration ist davon getrennt. Node 5 ist für den Gateway-Transport vorgesehen. Seine Auswahl setzt eine aktuelle Speichermeldung des zugeordneten Windows-Hosts und die Verbindung beider Geräte voraus. Die bestehende Priorität für schwere Aufträge bleibt erhalten.

## Quellen und Zielsprachen

Im Gateway-Betrieb umfasst das Inventar die konfigurierten Repository-Quellen und geeignete Dateien im Workspace einschließlich seiner Unterverzeichnisse. Verzeichnisse `work` und `backups` sind auf allen Ebenen ausgeschlossen; hinzu kommen Ausschlüsse für Abhängigkeiten, Zustandsdaten, Ausgabe-Checkouts und geschützte Daten. Erkannte Zugangsdaten verhindern die Aufnahme einer Quelle. Inhaltsgleiche Quellen werden zusammengefasst. Dateien über 200.000 Bytes bleiben im Inventar sichtbar, werden jedoch nicht als Übersetzungsauftrag versendet.

Die Zielsprachen sind Python, Perl 5, Perl 6/Raku, JavaScript, Shell, PowerShell, Tcl, Ruby, Lua, Go, Java, C, C++, PHP, F# und CSS.

## Prüfung und Veröffentlichung

Ergebnisse werden auf Platzhalter und mit dem jeweiligen verfügbaren Sprachwerkzeug auf Syntax geprüft. Eine fehlgeschlagene oder nicht ausführbare Prüfung gilt nicht als Erfolg; Die Syntaxprüfung ist eine fachliche Prüfung der Programmiersprache; sie belegt für sich weder erfolgreiche Kompilierung noch korrektes Laufzeitverhalten. Gültige Ergebnisse werden im Ausgabe-Checkout `git/OpenClaw-gateway1-abstractions` abgelegt und nach `OpenClaw@gateway1-abstractions` veröffentlicht. Der Managerzustand liegt unter `db/abstractions_state.json`. Eine ausstehende Veröffentlichung kann mit `--nur-veroeffentlichen` erneut angestoßen werden.

## Bedienung

```bash
/home/openclaw/.openclaw/scripts/abstractions-manager-cron.sh --prioritaet high --anzahl 1 --probelauf
```

`--probelauf` erstellt das Inventar ohne Modellanfragen. Für einen Live-Lauf begrenzen `--prioritaet high|medium|low|alle` und `--anzahl N` den Umfang. Zugangsdaten werden über die Betriebsumgebung bereitgestellt und nicht ausgegeben.

Weitere Betriebsangaben stehen in [OPERATIONS.md](../docs/abstractions/OPERATIONS.md); der Skill liegt unter [script-abstractions-manager](../skills/script-abstractions-manager/SKILL.md).

## Zusammengeführter Katalog auf Vercel

Der veröffentlichte Katalog verwendet den Ausgabezweig `OpenClaw@gateway1-abstractions`. Der einseitige Observer-Abgleich übernimmt Sprachinhalte aus `Projects@abstractions`, dedupliziert identische Inhalte und erhält abweichende Varianten. Die Katalogstruktur beschreibt das [Katalog-README](https://github.com/KikiKari/OpenClaw/blob/gateway1-abstractions/README.md).

Die Umstellung belegt weder einen neuen Managerlauf noch die fachliche Prüfung aller Übersetzungen. Die automatische Domainzuweisung ist aktiviert; die Vercel-Projekteinstellung weist `KikiKari/OpenClaw` und `gateway1-abstractions` als Git-Quelle und Produktionsbranch aus.

## Aktuelle Produkt- und Betriebsreferenz

Der aktuelle Stand zu 16 Sprachen, dreiphasigen Modellketten, Projects, Gateway, Observer und Ausgabezweigen steht in [PRODUKT.md](../docs/abstractions/PRODUKT.md).

## Quellenindex und Observer

Der Runner erstellt einen commitgebundenen Index für alle konfigurierten Repository-Branches und stellt ihn als Actions-Artefakt bereit. Der Observer kann seinen Gateway-Index bei seinem Drei-Stunden-Lauf aktualisieren und vergleicht die Artefaktdaten anhand von Repository, Branch und Commit; verschiedene Commits bleiben getrennt. Der Gateway-Manager und der eigenständige Container verwenden ihre jeweiligen Bearbeitungsfenster; die geprüften Jobs Projects: Abstraktionen und OpenClaw: Update abstraction counts haben jeweils ein Limit von 300 Minuten. Bei fehlgeschlagener Aktualisierung wird kein veralteter Spiegel als aktuell behandelt.

Der Observer ordnet Actions-, Vercel- und API-Befunde den jeweiligen Linear-Projekten und Issues zu. Die Observer-Entwicklung und Laufmeldungen werden getrennt geführt. Konfigurierte Linear-Projektaktivitäten können an Slack weitergeleitet werden. Limits, Timeouts und unklare Anbieterantworten werden als eigene Zustände behandelt; Zugangsdaten stammen aus der Laufzeitumgebung.

Die 16 Zielsprachen und die dreiphasige Modellketten-Ausarbeitung gelten für Manager und Runner. Der Projects-Workflow lädt den aktuellen Manager von OpenClaw@gateway1; der Runner führt die Übersetzungsanfragen direkt beim Provider aus und prüft die Ergebnisse. Aktuelle Laufzustände und zugehörige Befunde werden in den jeweiligen Linear-Issues geführt.

Referenz: [Projects-Index](https://github.com/KikiKari/Projects/commit/b93936eae3b9f5426191d1d2ff68273bbaa2fc38).

Technische Gesamtübersicht: [Architektur und Betrieb](ARCHITEKTUR-UND-BETRIEB.md).

## Dauerhafte Auftragszustände und Fehlerzuordnung

Gateway, Node2 und Node3 speichern neue Versuchsidentitäten und -zustände dauerhaft im OpenClaw-Zustandsverzeichnis. Ein bei Prozessneustart laufender Versuch wird als unbekannt wiederhergestellt und nicht blind erneut gestartet. Bestätigte Kapazitäts- oder Verfügbarkeitsablehnungen werden vor einem Workerstart festgehalten. Bei nicht verfügbarem Modell versucht die Modellkette das nächste geeignete Modell der aktuellen Phase. Modellkennung, Anbieter, Fehlerklasse und HTTP-Status können ohne Anbieterantworttext erfasst werden. Der Observer unterscheidet diese Zustände; ein Katalogeintrag allein führt keine automatische Korrektur aus. Vor der Aktivierung verlorene historische Zustände werden nicht rückwirkend wiederhergestellt. Nachgewiesene Testketten: Gateway: fehlendes Modell → HTTP 404 und DeepCoder-Antwort; Node2: fehlendes Modell → HTTP 404 und nemotron-3-nano:4b-Antwort; Node3: fehlendes OpenRouter-Modell → HTTP 400 und qwen/qwen3-coder-Antwort. Bei allen drei Tests stimmte die Auftragsidentität und der Versuch wurde freigegeben. Node4, Node5 und Node6 arbeiten als reine Worker ohne eigene lokale Modelle. Die eigenständige Windows-Docker-Modellsteuerung ist getrennt zu prüfen. Die unabhängige Windows-Docker-Umgebung besitzt eine eigene Modellsteuerung.

## Betriebszustand und Diagnose

Der Gateway-Lauf vom 29. November endete mit 0 erzeugten Ergebnissen und 41 gemeldeten Verwürfen. Die 41 umfassten 33 wiederholte Zählungen derselben übergroßen Quelle, sieben ungeklärte Versuche und eine unvollständige Node-Phase; sie waren keine 41 unterschiedlichen verworfenen Ergebnisse. Die Mehrfachzählung wurde im Manager korrigiert. Ungeklärte Versuche werden anhand ihrer bestehenden Identität abgefragt und nicht blind erneut versendet.

Die Erkennung des Quellenabschnitts in STATUS.md wurde im Publisher korrigiert. Ein anschließender Veröffentlichungslauf meldete Erfolg; die Warteschlange war danach leer. Ein regulärer Managerlauf mit der Zählkorrektur ist noch nachzuweisen.

## Windows-Docker: Stand der Modellsteuerung

Der eigenständige Manager und openclaw-node befinden sich im Docker-Netz abstractions-manager_default. Der separate Container abstractions-model-coordinator ist für beide auf TCP-Port 18793 erreichbar; seine Datei stimmt per SHA-256 mit der lokal getesteten Fassung überein. Beide Provider-Resolver ergeben nach Laden der jeweiligen .env die Koordinatoradresse für ai/-Modelle. Beide OpenAI-Schlüsseleinträge stimmen per Fingerabdruck mit dem Gateway-Eintrag überein; die API-Gültigkeit wurde nicht geprüft. Ein Modellwechsel bei parallelem Zugriff beider Container ist noch nicht produktiv nachgewiesen.
