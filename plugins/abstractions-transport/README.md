# Abstractions Transport

Das Plugin überträgt vollständige Übersetzungsaufträge über die Gateway-authentifizierte Route `/plugins/abstractions-transport` und den Duplexkanal an gepaarte Nodes. Geräte-IDs binden Auftrag, Versuch, Anfragehash und Ergebnis an den konkreten Worker. Zugangsdaten bleiben in dessen Laufzeitumgebung.

Jeder ausführende Host benötigt das Plugin, Python und den Worker. `ABSTRACTIONS_NODE`, `ABSTRACTIONS_PYTHON` und `ABSTRACTIONS_WORKER` bestimmen die lokale Ausführung. Die Plugin-Konfiguration `nodes` ordnet logische Namen den gepaarten Geräte-IDs zu. Der Manager verwendet `gateway_transport.py`.

`node-command.mjs` speichert Versuche atomar unter `ABSTRACTIONS_TRANSPORT_STATE_DIR` oder `~/.openclaw/abstractions-transport/<node>/`. Nach Wiederanlauf wird ein zuvor laufender Versuch als `unknown` mit `node_process_restarted` wiederhergestellt. Er wird anhand derselben Identität abgefragt und nicht blind erneut gestartet. Terminales Ergebnis, Übernahme und Freigabe bleiben getrennte Zustände. Ein freier Ausführungsplatz bestätigt keinen abgeschlossenen unbekannten Versuch.

Der Worker meldet sichere Providerdiagnosen mit Modellkennung, Anbieter, Fehlerklasse und HTTP-Status. Der Diagnosevertrag trägt die Kennung `provider-errors-v2`. Fehlende oder abweichende Kennungen erzeugen eigene Observer-Befunde.

[Architektur und Betrieb](../../abstraction-manager/ARCHITEKTUR-UND-BETRIEB.md) beschreibt Node-Auswahl, Phasen, Fristen, Wiederaufnahme und die getrennte Docker-Modellsteuerung. Reproduzierbare Einstiege stehen in [OPERATIONS.md](../../docs/abstractions/OPERATIONS.md); konkrete Prüfresultate und Betriebsbefunde in Linear.
