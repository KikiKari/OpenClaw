// abstraction-provenance: {"artifact_sha256": "4bc0bbc7311590e91d7868cdacf4615636b24e06dfd036ce284cf958a595ecdc", "source_sha256": "580708ba8136a21db9caeff52911141c9a4f2ed6daed6f9b9dacaaf4beae3f0b", "target_language": "c"}
// setup-xvfb-node2.sh — portiert nach c
// Quelle: shell, OpenClaw@gateway1:scripts/setup-xvfb-node2.sh
// auch in: OpenClaw@gateway2:scripts/setup-xvfb-node2.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

int main() {
    // Xvfb Setup für Node 2 (Netcup VPS)
    // Erstellt: 2026-04-09

    printf("=== Xvfb + Chromium Setup für Node 2 ===\n");

    // Update & Install
    if (system("sudo apt-get update") != 0) {
        fprintf(stderr, "Fehler beim Aktualisieren der Paketquellen.\n");
        return 1;
    }

    if (system("sudo apt-get install -y xvfb chromium-browser chromium-chromedriver fonts-liberation libappindicator3-1 libasound2 libatk-bridge2.0-0 libatk1.0-0 libcups2 libgtk-3-0 libnspr4 libnss3 libxss1 xdg-utils") != 0) {
        fprintf(stderr, "Fehler beim Installieren der Pakete.\n");
        return 1;
    }

    // Xvfb Systemd Service erstellen
    FILE *service_file = fopen("/etc/systemd/system/xvfb.service", "w");
    if (service_file == NULL) {
        fprintf(stderr, "Kann /etc/systemd/system/xvfb.service nicht erstellen. Berechtigungen fehlen?\n");
        return 1;
    }

    fprintf(service_file,
            "[Unit]\n"
            "Description=X Virtual Framebuffer\n"
            "After=network.target\n"
            "\n"
            "[Service]\n"
            "Type=simple\n"
            "User=openclaw\n"
            "ExecStart=/usr/bin/Xvfb :99 -screen 0 1920x1080x24 -ac +extension GLX +render -noreset\n"
            "Restart=always\n"
            "RestartSec=5\n"
            "\n"
            "[Install]\n"
            "WantedBy=multi-user.target\n"
    );

    fclose(service_file);

    // Service aktivieren
    if (system("sudo systemctl daemon-reload") != 0) {
        fprintf(stderr, "Fehler beim Neuladen der Systemd-Konfiguration.\n");
        return 1;
    }

    if (system("sudo systemctl enable xvfb") != 0) {
        fprintf(stderr, "Fehler beim Aktivieren des xvfb-Service.\n");
        return 1;
    }

    if (system("sudo systemctl start xvfb") != 0) {
        fprintf(stderr, "Fehler beim Starten des xvfb-Service.\n");
        return 1;
    }

    printf("=== Xvfb läuft auf DISPLAY :99 ===\n");
    printf("Chromium Version:\n");
    int chromeres = system("chromium-browser --version");
    if (chromeres != 0) {
        printf("Chromium nicht gefunden\n");
    }

    printf("=== Setup abgeschlossen ===\n");

    return 0;
}
