// abstraction-provenance: {"artifact_sha256": "352edf27fda36e126dca96e2b2129c86511d883bd995ad63842b8d89f40af0c2", "source_sha256": "77eca70a7a8f9c0ff8dc240b14d8c37999854c241e031b8167e1fcd650cbd334", "target_language": "java"}
// install_cron.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/db-maintainer/scripts/install_cron.py
// auch in: OpenClaw@gateway2:skills/db-maintainer/scripts/install_cron.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardOpenOption;
import java.util.HashMap;
import java.util.Map;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;

/**
 * Installiert den DB-Maintainer als Cron-Job
 */
public class InstallCron {
    
    private static final String CRON_JOB = """
# DB Maintainer - Alle 30 Minuten
*/30 * * * * cd /home/openclaw/.openclaw/workspace && python3 skills/db-maintainer/scripts/db_maintainer.py >> logs/db-maintainer/cron.log 2>&1
""";
    
    public static void install() throws IOException {
        Path workspace = Path.of("/home/openclaw/.openclaw/workspace");
        Path cronFile = workspace.resolve("crons").resolve("db-maintainer.cron");
        
        Files.createDirectories(cronFile.getParent());
        
        Files.writeString(cronFile, CRON_JOB, StandardOpenOption.CREATE, StandardOpenOption.TRUNCATE_EXISTING);
        
        System.out.println("✅ Cron-Job installiert: " + cronFile);
        System.out.println("   Füge zu crontab hinzu mit: crontab < crons/db-maintainer.cron");
        
        // Auch in OpenClaw cron registrieren
        Path jobsJson = workspace.resolve(".openclaw").resolve("cron").resolve("jobs.json");
        if (Files.exists(jobsJson)) {
            ObjectMapper mapper = new ObjectMapper();
            Map<String, Object> jobs = mapper.readValue(jobsJson.toFile(), Map.class);
            
            Map<String, Object> dbMaintainerJob = new HashMap<>();
            dbMaintainerJob.put("schedule", "*/30 * * * *");
            dbMaintainerJob.put("command", "python3 skills/db-maintainer/scripts/db_maintainer.py");
            dbMaintainerJob.put("enabled", true);
            
            jobs.put("db-maintainer", dbMaintainerJob);
            
            mapper.writerWithDefaultPrettyPrinter().writeValue(jobsJson.toFile(), jobs);
            
            System.out.println("✅ In OpenClaw cron registriert");
        }
    }
    
    public static void main(String[] args) {
        try {
            install();
        } catch (IOException e) {
            System.err.println("Fehler bei der Installation des Cron-Jobs: " + e.getMessage());
            e.printStackTrace();
        }
    }
}
