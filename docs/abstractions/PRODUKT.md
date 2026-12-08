# Abstraction Manager

Der Abstraction Manager überträgt geeignete Skriptquellen in 16 Zielsprachen. Er inventarisiert Quellen, fasst identische Inhalte zusammen, erzeugt Implementierungen mit konfigurierten Modellen und veröffentlicht akzeptierte Ergebnisse im durchsuchbaren Katalog.

## Zielsprachen

Python, JavaScript, Perl 5, Raku / Perl 6, PowerShell, Shell, Tcl, Ruby, Lua, Go, Java, C, C++, PHP, F# und CSS. Die Sprachverzeichnisse heißen `python`, `javascript`, `perl5`, `perl6`, `powershell`, `shell`, `tcl`, `ruby`, `lua`, `go`, `java`, `c`, `cpp`, `php`, `fsharp` und `css`. CSS wird aus HTML-Quellen mit vorhandenen Stilinformationen abgeleitet.

## Quellen und Verarbeitung

Konfigurierte Repository-Branches und im Gateway-Betrieb geeignete Workspace-Dateien bilden den Quellenbestand. Abhängigkeiten, vertrauliche Daten, Zustandsdateien und Ausgabepools sind ausgeschlossen; `work` und `backups` werden auf allen Ebenen ausgelassen. Identische Inhalte werden dedupliziert. Quellen über 200.000 Bytes bleiben im Inventar sichtbar und werden nicht an Modelle gesendet. Zugangsdatenfunde verhindern die Verarbeitung der betroffenen Quellfassung.

Jeder Auftrag bindet Quelle und Zielsprache an die konkrete Quellfassung. Der Gateway-Manager verteilt geeignete Aufträge an verfügbare Worker und verwendet externe, hybride und lokale Modellphasen. Eine Modellvorgabe kann die Auswahl ersetzen. Die lokale Standardkette lautet Ministral 14B → Gemma4 12B → Qwen3 8B → Ministral 8B. In der Hybridkette steht Ministral 14B vor Gemma4 12B; die externen Einträge behalten ihre Reihenfolge. Ein bereits akzeptiertes Quell-Ziel-Paar wird im selben Zyklus nicht erneut übersetzt. Nach einem Verbindungsverlust wird ein unklarer Versuch anhand seiner vorhandenen Identität geklärt.

Der Gateway-Manager arbeitet im Sechs-Stunden-Zyklus. Ein eigenständiger Docker-Manager verwendet einen eigenen Zwölf-Stunden-Zyklus. Die Projects-Automation verarbeitet Quellen im GitHub-Runner und veröffentlicht zusätzliche Ergebnisse. Der Observer prüft im Drei-Stunden-Takt den zugehörigen Ablauf und führt den Ausgabepool zusammen.

## Prüfung und Ergebnisqualität

Die Verarbeitung weist Platzhalter und unvollständige Antworten zurück und führt die konfigurierte Syntaxprüfung der Zielsprache aus. Java, C, C++, PHP, F# und CSS verwenden Sprachgrammatiken; andere Sprachen verwenden die konfigurierten Interpreter oder Prüfwerkzeuge. Eine fehlende Abhängigkeit, ein nicht verfügbarer Prüfer oder eine fehlgeschlagene Prüfung zählt nicht als Erfolg.

## Bedienung im eingerichteten Gateway

Voraussetzungen sind ein vorhandener OpenClaw-Gateway-Workspace, der Skill `script-abstractions-manager`, Python, die Sprachprüfer beziehungsweise Grammatiken, konfigurierte Quellen und Ausgaberepositories sowie Modellzugänge in der Laufzeitumgebung. Die Einrichtung des Gateways beschreibt die [OpenClaw-Dokumentation](https://docs.openclaw.ai). Schlüsselwerte gehören in die dafür vorgesehene Umgebung.

Inventar ohne Modellanfragen prüfen:

```bash
/home/openclaw/.openclaw/scripts/abstractions-manager-cron.sh --prioritaet high --anzahl 1 --probelauf
```

Für einen begrenzten Verarbeitungslauf wird `--probelauf` weggelassen. `--prioritaet high|medium|low|alle` wählt den Umfang, `--anzahl N` begrenzt die Quelldateien. `--nur-veroeffentlichen` setzt eine ausstehende Veröffentlichung fort. Die Betriebsumgebung bestimmt die tatsächlichen Pfade; das Beispiel verwendet den eingerichteten Gateway.

## Katalog und Ausgabepool

Der [Katalog](https://abstractions-two.vercel.app/) bietet Sprachfilter, Dateisuche und Quelltextansicht. Die [3D-Architektur](https://abstractions-two.vercel.app/3d.html) ergänzt die Darstellung der Komponenten. Der versionierte Ausgabezweig ist [OpenClaw: gateway1-abstractions](https://github.com/KikiKari/OpenClaw/tree/gateway1-abstractions); sein [README](https://github.com/KikiKari/OpenClaw/blob/gateway1-abstractions/README.md) beschreibt den Bestand, `STATUS.md` den erzeugten Lauf- und Quellenstatus.

Der Pool übernimmt zusätzlich Sprachinhalte aus [Projects: abstractions](https://github.com/KikiKari/Projects/tree/abstractions). Gleiche Inhalte werden zusammengefasst, unterschiedliche Varianten bei Pfadkollision erhalten. Der Abgleich arbeitet einseitig in Richtung OpenClaw-Katalog. Veröffentlichung und Katalogbereitstellung folgen der jeweiligen Repository- und Deploymentkonfiguration.

<image source="notion-file-block://41a8d8ad-3db9-8122-84e4-fdee54ea8e17/46425122-42d6-449f-9e21-7563e36e6366?space_id=88e8d8ad-3db9-812e-abb7-0003106dfb17&name=abstraktionskatalog.png">
Katalogansicht mit Sprachfilter, Suche und Dateiliste; Bildschirmaufnahme des Produktionsstands
</image>

[Fehlerkatalog](https://app.notion.com/p/4288d8ad3db9810891bbf9d4152f844d)

[Modellphasen und Node-Zuordnung](https://app.notion.com/p/4288d8ad3db981769a59f8ff63e6819a)

[Abstraction Manager – Architektur und Betrieb](https://app.notion.com/p/4288d8ad3db98104bd5af304234e2d90)
