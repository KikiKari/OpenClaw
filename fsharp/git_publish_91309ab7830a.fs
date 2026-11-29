// abstraction-provenance: {"artifact_sha256": "805d510bc437df31e1b14f05124e9fbb98d862cfae4619432f6f33ce0832c93f", "source_sha256": "4c10c6b6fd911cb95da119f761f402073d1a836cab6b40a9f3b989536d5df5ec", "target_language": "fsharp"}
// git_publish.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:skills/git-publish-agent/scripts/git_publish.py
// auch in: OpenClaw@gateway2:skills/git-publish-agent/scripts/git_publish.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

namespace GitPublishAgent

open System
open System.Diagnostics
open System.IO
open System.Text
open System.Threading
open Argu

/// <summary>
/// Git Publish Agent - Automatisierte Skill-Veröffentlichung
/// </summary>

type Arguments =
    | [<AltCommandLine("-s")>] Skill of string
    | [<AltCommandLine("-a")>] All
    | No_Publish
    | Message of string
with
    interface IArgParserTemplate with
        member this.Usage =
            match this with
            | Skill _ -> "Single skill to publish"
            | All -> "Publish all changed"
            | No_Publish -> "Commit only"
            | Message _ -> "Custom commit message"

module Program =
    let SKILLS_DIR = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".openclaw", "workspace", "skills")

    /// <summary>
    /// Commit skill changes.
    /// </summary>
    let gitCommit (skillPath: string) (message: string option) =
        let message = 
            match message with
            | Some m -> m
            | None -> $"[skill] Auto-update {Path.GetFileName(skillPath)} - {DateTime.Now:O}"

        let startInfoAdd = ProcessStartInfo(
            FileName = "git",
            Arguments = $"add \"{skillPath}\"",
            WorkingDirectory = Path.GetDirectoryName(SKILLS_DIR),
            UseShellExecute = false,
            RedirectStandardOutput = true,
            RedirectStandardError = true
        )

        use procAdd = new Process(StartInfo = startInfoAdd)
        procAdd.Start() |> ignore
        procAdd.WaitForExit()

        let startInfoCommit = ProcessStartInfo(
            FileName = "git",
            Arguments = $"commit -m \"{message}\"",
            WorkingDirectory = Path.GetDirectoryName(SKILLS_DIR),
            UseShellExecute = false,
            RedirectStandardOutput = true,
            RedirectStandardError = true
        )

        use procCommit = new Process(StartInfo = startInfoCommit)
        procCommit.Start() |> ignore
        procCommit.WaitForExit()
        
        procCommit.ExitCode = 0

    /// <summary>
    /// Publish to ClawHub.
    /// </summary>
    let clawhubPublish (skillName: string) =
        let skillPath = Path.Combine(SKILLS_DIR, skillName)
        let startInfo = ProcessStartInfo(
            FileName = "clawhub",
            Arguments = $"publish \"{skillPath}\" --slug {skillName} --version 1.0.0",
            UseShellExecute = false,
            RedirectStandardOutput = true,
            RedirectStandardError = true
        )

        use proc = new Process(StartInfo = startInfo)
        proc.Start() |> ignore
        let output = proc.StandardOutput.ReadToEnd()
        proc.WaitForExit()
        
        (proc.ExitCode = 0, output)

    /// <summary>
    /// Publish all changed skills with rate limiting.
    /// </summary>
    let batchPublish () =
        let startInfo = ProcessStartInfo(
            FileName = "git",
            Arguments = $"status --short \"{SKILLS_DIR}\"",
            UseShellExecute = false,
            RedirectStandardOutput = true,
            RedirectStandardError = true
        )

        use proc = new Process(StartInfo = startInfo)
        proc.Start() |> ignore
        let output = proc.StandardOutput.ReadToEnd()
        proc.WaitForExit()

        let changed = 
            output.Split('\n')
            |> Array.filter (fun line -> line.Trim().Length > 0 && line.Contains("skills/"))
            |> Array.map (fun line -> 
                let parts = line.Split("skills/")
                if parts.Length > 1 then
                    parts.[1].Split('/').[0]
                else
                    "")
            |> Array.distinct
            |> Array.take 5 // Max 5 per batch

        printfn $"Changed skills: [{String.Join("; ", changed)}]"

        // Publish with delay
        for i = 0 to changed.Length - 1 do
            let skill = changed.[i]
            if i > 0 then
                printfn "Waiting 15min for rate limit..."
                // In real: Thread.Sleep(900000)
            
            printfn $"Publishing {skill}..."
            let commitOk = gitCommit (Path.Combine(SKILLS_DIR, skill)) None
            if commitOk then
                let pubOk, output = clawhubPublish skill
                printfn $"  {(if pubOk then "✓" else "✗")} {output}"

    let main argv =
        let parser = ArgumentParser.Create<Arguments>(programName = "git_publish")
        try
            let results = parser.Parse(argv)
            
            match results.TryGetResult(Skill), results.Contains(All) with
            | Some skillName, _ ->
                let skillPath = Path.Combine(SKILLS_DIR, skillName)
                if results.Contains(No_Publish) then
                    gitCommit skillPath (results.TryGetResult(Message)) |> ignore
                else
                    gitCommit skillPath (results.TryGetResult(Message)) |> ignore
                    clawhubPublish skillName |> ignore
            | None, true ->
                batchPublish()
            | _ ->
                printfn "Use --skill <name> or --all"
        with
        | :? ArguParseException as e -> 
            printfn "%s" e.Message
            1
        | ex -> 
            printfn "Error: %s" ex.Message
            1

    [<EntryPoint>]
    let entryPoint args =
        main args
        0
