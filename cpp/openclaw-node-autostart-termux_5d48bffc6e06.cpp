// abstraction-provenance: {"artifact_sha256": "bea981ca782ccdb0d25f2b07dfb39bf8a0e98b02a8051169c37c31909bf4d791", "source_sha256": "dd115a5287b5db772bd4af098a6620a66b294c0e327633048101753a48a3976b", "target_language": "cpp"}
// openclaw-node-autostart-termux.sh — portiert nach cpp
// Quelle: shell, OpenClaw@gateway1:scripts/openclaw-node-autostart-termux.sh
// auch in: OpenClaw@gateway2:scripts/openclaw-node-autostart-termux.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <string>
#include <filesystem>
#include <cstdlib>
#include <ctime>
#include <thread>
#include <chrono>
#include <sstream>

// OpenClaw Node Mode Autostart für Termux (Node 5 - Redmi Note 11)
// Installiert nach: ~/.termux/boot/openclaw-node.sh
// Getestet mit: Termux + Android + OpenClaw

const std::string SESSION = "openclaw-node";
std::string LOGFILE;
std::string GATEWAY = "10.10.0.1";
std::string PORT = "18789";

void log_message(const std::string& message) {
    std::ofstream logfile(LOGFILE, std::ios_base::app);
    if (logfile.is_open()) {
        std::time_t now = std::time(nullptr);
        char buffer[100];
        std::strftime(buffer, sizeof(buffer), "[%Y-%m-%d %H:%M:%S]", std::localtime(&now));
        logfile << buffer << " " << message << std::endl;
    }
}

bool session_exists() {
    std::string command = "tmux has-session -t " + SESSION + " 2>/dev/null";
    return std::system(command.c_str()) == 0;
}

bool ping_gateway(const std::string& gateway) {
    std::string command = "ping -c 1 -W 3 " + gateway + " >/dev/null 2>&1";
    return std::system(command.c_str()) == 0;
}

void create_tmux_session() {
    std::string command = "tmux new-session -d -s " + SESSION + " -n node";
    std::system(command.c_str());
}

int main(int argc, char* argv[]) {
    // Setze Logfile-Pfad
    std::string home_dir = std::getenv("HOME");
    LOGFILE = home_dir + "/.openclaw/node.log";
    
    // Log-Verzeichnis erstellen
    std::filesystem::create_directories(home_dir + "/.openclaw");
    
    // Prüfen ob tmux Session bereits läuft
    if (session_exists()) {
        log_message("OpenClaw Node läuft bereits in tmux Session '" + SESSION + "'");
        return 0;
    }
    
    // Neue tmux Session erstellen
    create_tmux_session();
    
    // Hauptloop zum Starten von OpenClaw
    while (true) {
        log_message("Starting OpenClaw Node Mode...");
        
        // Prüfe WireGuard Verbindung
        if (!ping_gateway(GATEWAY)) {
            log_message("FEHLER: WireGuard Gateway " + GATEWAY + " nicht erreichbar!");
            log_message("Warte 10 Sekunden...");
            std::this_thread::sleep_for(std::chrono::seconds(10));
            continue;
        }
        
        // OpenClaw Node Mode starten
        std::string openclaw_cmd = "openclaw node run --host " + GATEWAY + " --port " + PORT + " 2>&1 | tee -a " + LOGFILE;
        std::system(openclaw_cmd.c_str());
        
        // Wenn der Prozess endet, warte und neustarten
        log_message("OpenClaw beendet. Neustart in 5 Sekunden...");
        std::this_thread::sleep_for(std::chrono::seconds(5));
    }
    
    log_message("OpenClaw Node Autostart aktiviert (tmux Session: " + SESSION + ")");
    
    // Optional: tmux attach Hinweis falls interaktiv gestartet
    if (isatty(STDOUT_FILENO)) {
        std::cout << "OpenClaw Node Mode gestartet in tmux Session '" << SESSION << "'" << std::endl;
        std::cout << "Zum Anschauen: tmux attach -t " << SESSION << std::endl;
        std::cout << "Log-Datei: " << LOGFILE << std::endl;
    }
    
    return 0;
}
