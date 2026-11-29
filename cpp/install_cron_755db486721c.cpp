// abstraction-provenance: {"artifact_sha256": "c96f137246ec77c81150245897266197b919a588ea955b3f780db543c5b2434d", "source_sha256": "77eca70a7a8f9c0ff8dc240b14d8c37999854c241e031b8167e1fcd650cbd334", "target_language": "cpp"}
// install_cron.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:skills/db-maintainer/scripts/install_cron.py
// auch in: OpenClaw@gateway2:skills/db-maintainer/scripts/install_cron.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <filesystem>
#include <nlohmann/json.hpp>

using json = nlohmann::json;
namespace fs = std::filesystem;

const std::string CRON_JOB = 
R"(# DB Maintainer - Alle 30 Minuten
*/30 * * * * cd /home/openclaw/.openclaw/workspace && python3 skills/db-maintainer/scripts/db_maintainer.py >> logs/db-maintainer/cron.log 2>&1)";

void install() {
    fs::path workspace = "/home/openclaw/.openclaw/workspace";
    fs::path cron_file = workspace / "crons" / "db-maintainer.cron";
    
    fs::create_directories(cron_file.parent_path());
    
    std::ofstream file(cron_file);
    file << CRON_JOB;
    file.close();
    
    std::cout << "✅ Cron-Job installiert: " << cron_file << std::endl;
    std::cout << "   Füge zu crontab hinzu mit: crontab < crons/db-maintainer.cron" << std::endl;
    
    // Auch in OpenClaw cron registrieren
    fs::path jobs_json = workspace / ".openclaw" / "cron" / "jobs.json";
    if (fs::exists(jobs_json)) {
        std::ifstream ifs(jobs_json);
        json jobs;
        ifs >> jobs;
        ifs.close();
        
        json job_entry = {
            {"schedule", "*/30 * * * *"},
            {"command", "python3 skills/db-maintainer/scripts/db_maintainer.py"},
            {"enabled", true}
        };
        jobs["db-maintainer"] = job_entry;
        
        std::ofstream ofs(jobs_json);
        ofs << std::setw(2) << jobs << std::endl;
        ofs.close();
        
        std::cout << "✅ In OpenClaw cron registriert" << std::endl;
    }
}

int main() {
    install();
    return 0;
}
