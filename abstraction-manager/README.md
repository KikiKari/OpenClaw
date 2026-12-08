# Abstraction Manager

Der Manager inventarisiert geeignete Quellen und erzeugt Implementierungen mit Syntaxprüfung in 16 Zielsprachen. Gateway-Manager, eigenständiger Docker-Manager, Projects-Actions und Observer sind getrennte Betriebswege.

| Referenz | Inhalt |
| --- | --- |
| [Architektur und Betrieb](ARCHITEKTUR-UND-BETRIEB.md) | Vollständige technische Beschreibung: Quellen, Worker, Phasen, Provider, Actions, Cron, Indizierung, Zustand, Slack, Ausgabe- und Katalogpool |
| [Produkt](../docs/abstractions/PRODUKT.md) | Funktionen, Voraussetzungen, Bedienung und Katalog |
| [Betrieb](../docs/abstractions/OPERATIONS.md) | Einstiege, Datenpfade, Wiederaufnahme und reproduzierbare Prüfungen |
| [Modellphasen](MODELLMIGRATION.md) | Modellketten, Providerauflösung und Node-Prioritäten |
| [Fehlerkatalog](OBSERVER-FEHLERKATALOG.md) | Regel, Priorität, Aktion und technische Einordnung |
| [Observer](../work/abstractions-observer/README.md) | Review-Zählregeln, Syntaxgruppen und sichere Quellbereinigung |
| [Dokumentationsindex](DOKUMENTATIONSINDEX.md) | Zuordnung des Workspace-Bestands und der Notion-Referenzen |

Der Gateway-Manager läuft alle sechs Stunden, der eigenständige Docker-Manager in seinem Zwölf-Stunden-Zyklus und der Observer über OpenClaw alle drei Stunden. Projects führt die aktuellen Übersetzungsanfragen direkt im GitHub-Runner aus. Der separate Gateway-Batchcode beschreibt einen weiteren implementierten Betriebsweg.

Konkrete Befunde, Entscheidungen, Tests und Verlauf stehen in Linear. Development Ops enthält interne technische Referenzen; die öffentliche Produktdokumentation beschreibt Nutzung und Funktionen. Historische Dateien im Entwicklungsarchiv und commitgebundene Quellen behalten ihre Herkunft.
