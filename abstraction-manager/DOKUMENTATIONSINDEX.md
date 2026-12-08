# Abstraction Manager: Dokumentationsindex

Dieser Index ordnet die technischen Beschreibungen den implementierten Komponenten im Gateway-Workspace zu. Die vollständige Referenz ist [Architektur und Betrieb](ARCHITEKTUR-UND-BETRIEB.md). Konkrete Prüfresultate, Bestandsabweichungen, Laufbefunde und Verlauf stehen in Linear.

## Aktive Dokumentation

| Dokument | Zuständigkeit |
| --- | --- |
| [README](README.md) | Einstieg in Produkt-, Betriebs- und technische Referenzen |
| [Produkt](../docs/abstractions/PRODUKT.md) | Unterstützte Funktionen, Voraussetzungen, Bedienung und Katalog |
| [Betrieb](../docs/abstractions/OPERATIONS.md) | Einstiegspfade, Datenhaltung, Wiederaufnahme und Prüfkommandos |
| [Architektur](ARCHITEKTUR-UND-BETRIEB.md) | Vollständiger Zusammenhang von Manager, Provider, Worker, Observer, Actions und Pool |
| [Modellphasen](MODELLMIGRATION.md) | Modellketten, lokale Resolvernamen, Node-Gewichtung und Phasenwechsel |
| [Fehlerkatalog](OBSERVER-FEHLERKATALOG.md) | Regel, Priorität, Aktion, Providerdiagnose und Sprachprüfung |
| [Transport](../plugins/abstractions-transport/README.md) | Gerätebindung, dauerhafte Versuche und Diagnosevertrag |
| [Observer](../work/abstractions-observer/README.md) | Review-Zählregeln, Syntaxgruppen, Schutz und gesicherte Quellbereinigung |
| [Skill](../skills/script-abstractions-manager/SKILL.md) | Einstieg des aktiven Workspace-Skills |
| [Katalog-README](https://github.com/KikiKari/OpenClaw/blob/gateway1-abstractions/README.md) | Veröffentlichter Ausgabepool und Katalogbedienung |

Die begleitenden Abstraction-Manager-Abschnitte in Workspace-README, Netzwerk-, Slack-, Agenten-, Cron- und Synchronisationsdokumenten verweisen auf diese Referenzen. Ihre übrigen Inhalte behalten den jeweiligen Zuständigkeitsbereich.

## Implementierung und Datenverträge

| Bereich | Dateien / Verzeichnis | Dokumentierter Vertrag |
| --- | --- | --- |
| Manager | `skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py` | Inventar, 16 Sprachen, Node-Auswahl, Phasen, Prüfung, Zustand |
| Quellen | `git_source_inventory.py`, `source_index.py`, `runner_source_index.py`, `source_contract.py` | Repository, Branch, Commit, Pfad, SHA-256 und Abgleich |
| Modelle | `model_phases.py`, `model_provider.py` | Extern/hybrid/lokal, Override, lokale und externe Provider |
| Gateway/Worker | `plugins/abstractions-transport/`, `gateway_transport.py` | Gerätebindung, persistente Versuche, Status, Freigabe und Diagnosefelder |
| Batch | `batch_*.py`, `actions_batch_service.py`, `github_actions_inbox.py` | Claims, Teilaufträge, sichere Wiederaufnahme, Umverteilung nur unbeanspruchter Arbeit |
| Sichere Rückgabe | `secure_result_channel.py`, `github_result_outbox.py`, `runner_result_client.py`, `runner_apply.py` | Signatur, Verschlüsselung, Anfrage- und Laufbindung |
| Aktueller Actions-Runner | `Projects@main:abstractions/runtime/runner_direct.py` und Workflow `abstraktionen.yml` | Direkte Modellanfragen, Prüfung, Caches und Ausgabecommit |
| Observer | `abstractions_observer.py`, `observation_queue.py`, `run-observer.sh` | Drei-Stunden-Start, Locks, SQLite-Zustand, komponentenweise Ergebnisse |
| Fristen/Wakeup | `actions_deadline_watchdog.py`, `actions_batch_wakeup.py`, zugehörige Shell-Einstiege | Workflowalter, Queuezeit, längere Schritte und Wiederaufnahme |
| Provider/Diagnosen | `provider_catalog.py`, `manager_validation_monitor.py`, `syntax_diagnostics.py`, `openrouter_credit_monitor.py` | Katalog, sichere Anbieterfehler, Syntaxdiagnose und getrennte Zugangsbewertung |
| GitHub/Vercel | `dependabot_monitor.py`, `vercel_runtime.py` | API-/Retentionslücken getrennt von leeren erfolgreichen Ergebnissen |
| Linear | `linear_worker.py`, `linear_review.py`, `syntax_review.py` | Outboxes, Rücklesung, Zählung, Sicherung, Lösch-/Archivierungsbelege und Schutz |
| Kompatibilität | `linear_run_triage.py` | Lesender alter Einstieg ohne automatische Einzelissue-Umwandlung oder Duplikatarchivierung |
| Veröffentlichung | `github_publisher.py`, `projects_pool_sync.py` | Wiederaufnahme, einseitiger Pool, Deduplizierung und Varianten |
| Hilfseinstiege/Rezepte | `abstraction-manager/gateway_actions.py`, `container/`, `runner-setup/` | Separate HTTP-Annahme, Containerloop und administrativer Runnerinstaller |

Observermodule ohne weiteren Präfix liegen unter `work/abstractions-observer/`. Manager-Hilfsmodule liegen im Skriptverzeichnis des Skills; Providerresolver existieren auch im Transportpaket. Tests liegen jeweils bei den zugehörigen Komponenten. Unterschiedliche Betriebsfassungen werden nicht allein wegen gleicher Dateinamen gleichgesetzt.

## Notion-Zuordnung

- [Development Ops](https://app.notion.com/p/37d8d8ad3db980e191ceca98e7d5b74d): interne Entwicklungs- und Lieferregeln.
- [OpenClaw Cluster](https://app.notion.com/p/3328d8ad3db980f5856fc10c5fbee359): Komponenten und Topologie.
- [Produktdokumentation](https://app.notion.com/p/4168d8ad3db981cd9ab4e7935df22343): Nutzung und Produktfunktionen.
- [Entwicklungsumgebung](https://app.notion.com/p/4168d8ad3db980e58e8ddf225d6d4aa0): interne Umgebung und Betriebseinstiege.
- [Referenzen und Quellen](https://app.notion.com/p/4168d8ad3db98048a7a3de6a8b2e03b7): technische Quellenzuordnung.

Die drei lokalen Dateien unter `abstraction-manager/notion/` spiegeln die zugehörigen bestehenden Notion-Seiten. Technische Architektur, Fehlerkatalog und Modellfolgen werden in den vorhandenen privaten Unterseiten weitergeführt. Öffentliche Unterseiten erläutern Produktaufbau, Modelle und Fehlerzustände. Bestehende Unterseiten, Abbildungen und unabhängige Inhalte bleiben erhalten. Befunde und Testergebnisse werden in Linear geführt, dauerhafte Regeln in `AGENTS.md`.
