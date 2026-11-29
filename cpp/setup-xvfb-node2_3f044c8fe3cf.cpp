// abstraction-provenance: {"artifact_sha256": "1751a90082d871fa472747159175283e13203a4b3626c753a047182e90b1438d", "source_sha256": "580708ba8136a21db9caeff52911141c9a4f2ed6daed6f9b9dacaaf4beae3f0b", "target_language": "cpp"}
// setup-xvfb-node2.sh — portiert nach cpp
// Quelle: shell, OpenClaw@gateway1:scripts/setup-xvfb-node2.sh
// auch in: OpenClaw@gateway2:scripts/setup-xvfb-node2.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <cstdlib>
#include <fstream>
#include <string>

int main() {
    try {
        std::cout << "=== Xvfb + Chromium Setup für Node 2 ===" << std::endl;

        // Update & Install
        int result = std::system("sudo apt-get update && "
                                 "sudo apt-get install -y "
                                 "xvfb "
                                 "chromium-browser "
                                 "chromium-chromedriver "
                                 "fonts-liberation "
                                 "libappindicator3-1 "
                                 "libasound2 "
                                 "libatk-bridge2.0-0 "
                                 "libatk1.0-0 "
                                 "libcups2 "
                                 "libgtk-3-0 "
                                 "libnspr4 "
                                 "libnss3 "
                                 "libxss1 "
                                 "xdg-utils");

        if (result != 0) {
            throw std::runtime_error("Fehler bei der Installation der Pakete.");
        }

        // Xvfb Systemd Service erstellen
        std::ofstream service_file("/etc/systemd/system/xvfb.service");
        if (!service_file) {
            throw std::runtime_error("Kann /etc/systemd/system/xvfb.service nicht erstellen. Berechtigungen?");
        }

        service_file << R"EOF([Unit]
Description=X Virtual Framebuffer
After=network.target

[Service]
Type=simple
User=openclaw
ExecStart=/usr/bin/Xvfb :99 -screen 0 1920x1080x24 -ac +extension GLX +render -noreset
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
)EOF";

        service_file.close();

        // Service aktivieren
        result = std::system("sudo systemctl daemon-reload && "
                             "sudo systemctl enable xvfb && "
                             "sudo systemctl start xvfb");

        if (result != 0) {
            throw std::runtime_error("Fehler beim Aktivieren des xvfb Service.");
        }

        std::cout << "=== Xvfb läuft auf DISPLAY :99 ===" << std::endl;
        std::cout << "Chromium Version:" << std::endl;
        result = std::system("chromium-browser --version || echo \"Chromium nicht gefunden\"");

        std::cout << "=== Setup abgeschlossen ===" << std::endl;
    }
    catch (const std::exception& e) {
        std::cerr << "Fehler: " << e.what() << std::endl;
        return 1;
    }

    return 0;
}
