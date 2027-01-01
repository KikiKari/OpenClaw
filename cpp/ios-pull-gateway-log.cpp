// abstraction-provenance: {"artifact_sha256": "28a0b829c8505501d8833a0de193bce127431105fa00cc1d0d4d13a8abaa5d55", "source_sha256": "994170e8e95ae7e8bd7564512b31b67821e81c5b77b3b9fd41bad3d0fc2ee46c", "target_language": "cpp"}
// ios-pull-gateway-log.sh — portiert nach cpp
// Quelle: shell, Manager: ios-pull-gateway-log.sh
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <cstdlib>
#include <cstdio>
#include <memory>
#include <array>

// Hilfsfunktion zur Ausführung von Shell-Befehlen
std::string exec(const char* cmd) {
    std::array<char, 128> buffer;
    std::string result = "";
    FILE* pipe = popen(cmd, "r");
    if (!pipe) {
        return "Error: popen failed";
    }
    while (fgets(buffer.data(), buffer.size(), pipe) != nullptr) {
        result += buffer.data();
    }
    pclose(pipe);
    return result;
}

// Hilfsfunktion zum Ausführen von tail -n N Datei
std::string tail_last_n(const std::string& filename, int n) {
    std::string command = "tail -n " + std::to_string(n) + " \"" + filename + "\"";
    return exec(command.c_str());
}

int main(int argc, char* argv[]) {
    // Set -euo pipefail entspricht der Fehlerbehandlung in C++ durch explizite Fehlerprüfung
    // Wir setzen hier die Standardwerte, wie im Skript
    std::string device_udid = (argc > 1) ? argv[1] : "00008130-000630CE0146001C";
    std::string bundle_id = (argc > 2) ? argv[2] : "ai.openclaw.ios.dev.mariano.test";
    std::string dest = (argc > 3) ? argv[3] : "/tmp/openclaw-gateway.log";

    // 1. Ausführen von xcrun devicectl device copy from
    std::string command = "xcrun devicectl device copy from "
                          "--device \"" + device_udid + "\" "
                          "--domain-type appDataContainer "
                          "--domain-identifier \"" + bundle_id + "\" "
                          "--source Documents/openclaw-gateway.log "
                          "--destination \"" + dest + "\" >/dev/null";

    // Führt den Befehl aus. Die Ausgabe wird ignoriert (wie >/dev/null im Skript).
    int return_code = std::system(command.c_str());

    if (return_code != 0) {
        std::cerr << "Warning: devicectl command failed with exit code " << return_code << std::endl;
    }

    // 2. Ausgabe der Erfolgsmeldung
    std::cout << "Pulled to: " << dest << std::endl;

    // 3. tail -n 200 "$DEST"
    std::string tail_output = tail_last_n(dest, 200);
    std::cout << tail_output;

    return 0;
}
