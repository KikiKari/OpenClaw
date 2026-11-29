// abstraction-provenance: {"artifact_sha256": "7486d44d2eb3e195c10f68d3773430b3192ec26c1fb4435e89977e02288e7d31", "source_sha256": "77eca70a7a8f9c0ff8dc240b14d8c37999854c241e031b8167e1fcd650cbd334", "target_language": "fsharp"}
// install_cron.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:skills/db-maintainer/scripts/install_cron.py
// auch in: OpenClaw@gateway2:skills/db-maintainer/scripts/install_cron.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

module InstallCron

/// <summary>
/// Installiert den DB-Maintainer als Cron-Job
/// </summary>

open System
open System.IO
open System.Text.Json

let CRON_JOB = """
# DB Maintainer - Alle 30 Minuten
*/30 * * * * cd /home/openclaw/.openclaw/workspace && python3 skills/db-maintainer/scripts/db_maintainer.py >> logs/db-maintainer/cron.log 2>&1
""".Trim()

type Job = {
    schedule: string
    command: string
    enabled: bool
}

type Jobs = Map<string, Job>

let install() =
    let workspace = Path.Combine("/home/openclaw/.openclaw/workspace")
    let cronFile = Path.Combine(workspace, "crons", "db-maintainer.cron")
    
    // Create directory if it doesn't exist
    Directory.CreateDirectory(Path.GetDirectoryName(cronFile)) |> ignore
    
    // Write cron job to file
    File.WriteAllText(cronFile, CRON_JOB)
    
    printfn $"✅ Cron-Job installiert: {cronFile}"
    printfn "   Füge zu crontab hinzu mit: crontab < crons/db-maintainer.cron"
    
    // Register in OpenClaw cron
    let jobsJson = Path.Combine(workspace, ".openclaw", "cron", "jobs.json")
    if File.Exists(jobsJson) then
        let jobsContent = File.ReadAllText(jobsJson)
        let options = JsonSerializerOptions(WriteIndented = true)
        let jobs = JsonSerializer.Deserialize<Jobs>(jobsContent, options)
        
        let newJob = {
            schedule = "*/30 * * * *"
            command = "python3 skills/db-maintainer/scripts/db_maintainer.py"
            enabled = true
        }
        
        let updatedJobs = jobs.Add("db-maintainer", newJob)
        let serializedJobs = JsonSerializer.Serialize(updatedJobs, options)
        File.WriteAllText(jobsJson, serializedJobs)
        
        printfn "✅ In OpenClaw cron registriert"

[<EntryPoint>]
let main _ =
    install()
    0
