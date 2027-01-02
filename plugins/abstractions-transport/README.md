# Abstractions Transport

Das Plugin überträgt Aufträge mit eingebetteter Quelle oder SSH-Referenz über die Gateway-authentifizierte Route `/plugins/abstractions-transport` und den Duplexkanal an gepaarte Nodes. Geräte-IDs binden Auftrag, Versuch, Anfragehash und Ergebnis an den konkreten Worker. Zugangsdaten bleiben in dessen Laufzeitumgebung.

Jeder ausführende Host benötigt das Plugin, Python und den Worker. `ABSTRACTIONS_NODE`, `ABSTRACTIONS_PYTHON` und `ABSTRACTIONS_WORKER` bestimmen die lokale Ausführung. Die Plugin-Konfiguration `nodes` ordnet logische Namen den gepaarten Geräte-IDs zu. Der Manager verwendet `gateway_transport.py`.

`node-command.mjs` speichert Versuche atomar unter `ABSTRACTIONS_TRANSPORT_STATE_DIR` oder `~/.openclaw/abstractions-transport/<node>/`. Nach Wiederanlauf wird ein zuvor laufender Versuch als `unknown` mit `node_process_restarted` wiederhergestellt. Er wird anhand derselben Identität abgefragt und nicht blind erneut gestartet. Terminales Ergebnis, Übernahme und Freigabe bleiben getrennte Zustände. Ein freier Ausführungsplatz bestätigt keinen abgeschlossenen unbekannten Versuch.

Der Worker meldet sichere Providerdiagnosen mit Modellkennung, Anbieter, Fehlerklasse und HTTP-Status. Der Diagnosevertrag trägt die Kennung `provider-errors-v2`. Fehlende oder abweichende Kennungen erzeugen eigene Observer-Befunde.

[Architektur und Betrieb](../../abstraction-manager/ARCHITEKTUR-UND-BETRIEB.md) beschreibt Node-Auswahl, Phasen, Fristen, Wiederaufnahme und die getrennte Docker-Modellsteuerung. Reproduzierbare Einstiege stehen in [OPERATIONS.md](../../docs/abstractions/OPERATIONS.md); konkrete Prüfresultate und Betriebsbefunde in Linear.

### Große Quellen über SSH

Die Quellgrenze beträgt 100.000.000 Byte vor Kompression. Überschreitet die serialisierte Worker-Anfrage einschließlich Metadaten 2.000.000 Byte, überträgt der Manager die UTF-8-Quelle mit gzip über SSH. Die Steuerung übermittelt nur die Referenz mit Versuch, Ziel und SHA-256. Der Empfänger prüft Ziel, Größe und Hash. Der Worker prüft die Quelle erneut, wendet ausschließlich die zulässige BOM-Korrektur an und entfernt das übernommene Paket.

Jeder Manager nutzt einen eigenen Schlüssel und eine feste Zuordnung von Geräte-ID, SSH-Alias und geprüftem Hostschlüssel. Nur der Empfangsbefehl ist freigegeben. Bei `source_transfer_failed` Gerätezuordnung, Hostschlüssel, Empfangsberechtigung, Speicher und Prüfsumme abgleichen. Vor einem neuen Versuch den Auftragsstatus prüfen. Bei ausbleibender Worker-Übernahme können Pakete im Eingang verbleiben.

Die Grenze gilt für den Quelltransport. Modellkontext, Ausgabekapazität und Antwortgrenze von 4.000.000 Byte bleiben eigenständig. Der eigenständige Docker-Manager nutzt bei direkter Inferenz keinen Worker-Transport. Der Veröffentlichungstakt beträgt drei Stunden für den Gateway und vier Stunden für Docker.
