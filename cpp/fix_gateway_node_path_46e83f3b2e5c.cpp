// abstraction-provenance: {"artifact_sha256": "9297295fee27cda00f572f8bba21558d14695dc9949c3fac320eafeed37bb0f9", "source_sha256": "04518825207cd6ef771c2d840daf0a025f3144f4e384f1d13b46e016570f59df", "target_language": "cpp"}
// fix_gateway_node_path.sh — portiert nach cpp
// Quelle: shell, OpenClaw@gateway1:scripts/fix_gateway_node_path.sh
// auch in: OpenClaw@gateway2:scripts/fix_gateway_node_path.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <string>
#include <sstream>
#include <filesystem>
#include <ctime>
#include <iomanip>
#include <cstdlib>

namespace fs = std::filesystem;

int main() {
    try {
        // Backup der originalen Service-Datei
        std::string service_file = "/etc/systemd/system/openclaw-gateway.service";
        
        // Aktuelles Datum und Zeit für Backup-Name
        auto now = std::time(nullptr);
        auto timeinfo = *std::localtime(&now);
        std::ostringstream timestamp;
        timestamp << std::put_time(&timeinfo, "%Y%m%d_%H%M%S");
        
        std::string backup_file = "/etc/systemd/system/openclaw-gateway.service.backup-" + timestamp.str();
        
        // Kopieren der Datei
        fs::copy_file(service_file, backup_file);
        std::cout << "Backup erstellt: " << backup_file << std::endl;
        
        // Lesen der Service-Datei
        std::ifstream infile(service_file);
        std::stringstream buffer;
        buffer << infile.rdbuf();
        std::string content = buffer.str();
        infile.close();
        
        // Ersetzen des Node.js Pfads
        std::string old_path = "/home/openclaw/.nvm/versions/node/v22.22.2/bin/node";
        std::string new_path = "/usr/bin/node";
        
        size_t pos = 0;
        while ((pos = content.find(old_path, pos)) != std::string::npos) {
            content.replace(pos, old_path.length(), new_path);
            pos += new_path.length();
        }
        
        // Schreiben der aktualisierten Datei
        std::ofstream outfile(service_file);
        outfile << content;
        outfile.close();
        std::cout << "Pfad korrigiert in: " << service_file << std::endl;
        
        // Service neu laden und neu starten
        std::cout << "Lade Systemd neu..." << std::endl;
        int result = std::system("systemctl daemon-reload");
        if (result != 0) {
            std::cerr << "Fehler beim Neuladen von systemd" << std::endl;
            return 1;
        }
        
        std::cout << "Starte openclaw-gateway neu..." << std::endl;
        result = std::system("systemctl restart openclaw-gateway");
        if (result != 0) {
            std::cerr << "Fehler beim Neustarten des Services" << std::endl;
            return 1;
        }
        
        // Status prüfen
        std::cout << "Service-Status:" << std::endl;
        std::system("systemctl status openclaw-gateway --no-pager");
        
    } catch (const std::exception& e) {
        std::cerr << "Fehler: " << e.what() << std::endl;
        return 1;
    }
    
    return 0;
}
