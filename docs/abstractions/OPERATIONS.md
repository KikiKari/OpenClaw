# Abstraction Manager: Betrieb

Die vollständige [Architektur und Betriebsreferenz](../../abstraction-manager/ARCHITEKTUR-UND-BETRIEB.md) enthält Komponenten, Zustandsverträge, Fristen, Provider, Slack und die dreistufige Linear-Koordination. Die [Produktbeschreibung](PRODUKT.md) beschreibt Funktionen und Bedienung; [Modellphasen](../../abstraction-manager/MODELLMIGRATION.md) und [Fehlerkatalog](../../abstraction-manager/OBSERVER-FEHLERKATALOG.md) sind die ergänzenden technischen Referenzen.

## Einstieg und Zustand

| Aufgabe | Pfad / Einstieg |
| --- | --- |
| Gateway-Manager, sechs Stunden | `/home/openclaw/.openclaw/scripts/abstractions-manager-cron.sh` |
| Implementierung | `skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py` |
| Ausgabecheckout | `git/OpenClaw-gateway1-abstractions` |
| Managerzustand | `db/abstractions_state.json` |
| Managerprotokoll | `logs/abstractions-manager/manager.log` |
| Observer, drei Stunden | `work/abstractions-observer/run-observer.sh` |
| Observerdatenbank und Prozesslock | `db/abstractions_observer.sqlite3`, `db/abstractions-observer.lock` |
| Node-Versuche | `ABSTRACTIONS_TRANSPORT_STATE_DIR` oder `~/.openclaw/abstractions-transport/<node>/` auf dem ausführenden Host |

Der separate Docker-Manager besitzt einen eigenen Zwölf-Stunden-Zyklus. Der aktuelle Projects-Workflow führt Modellanfragen direkt im Actions-Runner aus; die lokale Gateway-Batchvorlage ist ein getrennter Ausführungsweg. Keine Scheduler-Datenbank direkt editieren. Die installierte CLI-Hilfe und [OpenClaw-Automationen](https://docs.openclaw.ai/automation/cron-jobs) bestimmen die passenden Betriebsbefehle.

## Bedienung

```bash
/home/openclaw/.openclaw/scripts/abstractions-manager-cron.sh --prioritaet high --anzahl 1 --probelauf
openclaw skills info script-abstractions-manager
openclaw skills check
```

Der Probelauf inventarisiert ohne Modellanfragen. Für einen beauftragten Live-Lauf `--probelauf` weglassen; `--nur-veroeffentlichen` verarbeitet ausstehende Publikation. Zugangsdaten werden aus der bestehenden Umgebung gelesen und nicht ausgegeben.

Vor Node-Auswahl verlangt der aktuelle Manager 40 GiB am Gateway-Workspace und 1 GiB je entferntem Node, anhand höchstens fünf Minuten alter gerätegebundener Messungen. Allgemeine Betriebsregeln und konkrete Codeparameter getrennt abgleichen. Hostmessungen ersetzen keine Reserveprüfung des konkret betroffenen Containers oder Volumes. Unbekannte Versuche anhand ihrer ursprünglichen Kennung abfragen; nicht blind erneut senden.

## Review-Vorschau und Wiederaufnahme

Aus `work/abstractions-observer/`, mit der vorhandenen Linear-Umgebung:

```bash
python3 linear_review.py
python3 linear_review.py --apply --force
```

Der erste Aufruf ist eine Vorschau ohne Linear-Mutationen und ohne Tabelleninitialisierung. Der zweite führt die autorisierte Koordination aus. Beide verwenden den regulären Prozesslock. Sammeltriagen werden erst nach gesicherter und bestätigter Übernahme gelöscht. Die beiden Syntaxkategorien werden mit Diagnosegruppen und Wiederholungen übernommen und erst nach Bestätigung archiviert. Ohne Archivfunktion bleibt die Quelle bestehen. Die geschützten drei Sonderfälle und andere Einzelissues bleiben unverändert. Die Tabellenstruktur und Zählregeln stehen im [Observer-README](../../work/abstractions-observer/README.md).

Datenbank und Outboxes gemeinsam sichern: `observer_review_*` und `observer_syntax_*` enthalten Vollsicherungen, Zählgrundlagen und Belege für verlorene API-Antworten. Keine Zustandszeilen löschen, um einen erneuten Versand zu erzwingen. Wiederholte Läufe ohne neue Befunde sollen keine zusätzlichen Linear-Mutationen erzeugen.

## Reproduzierbare Prüfungen

Die fokussierte Observer-Suite wird aus `work/abstractions-observer/` ausgeführt:

```bash
python3 -W ignore::ResourceWarning -m unittest test_syntax_review test_linear_review test_summary_recovery test_linear_run_triage test_linear_routing test_linear_issue_index test_log_availability test_vercel_runtime -q
```

Sie prüft Übernahme und Rücklesung, Markdown-Spalten und Zählungen, Archiv-/Löschwiederaufnahme, Schutzfälle, Routing und fehlende Logs. Ergebnis, Zeitpunkt, konkrete Codefassung und Befunde gehören in Linear.
