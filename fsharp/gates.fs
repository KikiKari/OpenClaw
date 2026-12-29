// abstraction-provenance: {"artifact_sha256": "e15cc46a215e5ae873b1a2a9caeae4832bc037c7ed3f9971caf59dd659782905", "source_sha256": "2831a8a242630f9e502bf810a5eba7959a0a033472a3dd6c333bc3178d2227d2", "target_language": "fsharp"}
// gates.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/pr-lib/gates.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Diagnostics
open System.Text.RegularExpressions

module Shell =
    let run (cmd: string) (args: string list) =
        let psi = ProcessStartInfo(
            FileName = cmd,
            Arguments = String.Join(" ", args),
            UseShellExecute = false,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            CreateNoWindow = true
        )
        use p = Process.Start psi
        let stdout = p.StandardOutput.ReadToEnd()
        let stderr = p.StandardError.ReadToEnd()
        p.WaitForExit()
        if p.ExitCode <> 0 then
            failwithf "Command '%s %s' failed with exit code %d:\n%s\n%s" cmd (String.Join(" ", args)) p.ExitCode stderr stdout
        stdout.Trim()

    let runQuietLogged (name: string) (logPath: string) (cmd: string) (args: string list) =
        let stdout = run cmd args
        File.WriteAllText(logPath, stdout)
        stdout

    let runQuietLoggedWithEnv (name: string) (logPath: string) (env: (string * string) list) (cmd: string) (args: string list) =
        let psi = ProcessStartInfo(
            FileName = cmd,
            Arguments = String.Join(" ", args),
            UseShellExecute = false,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            CreateNoWindow = true
        )
        for (k, v) in env do
            psi.Environment.[k] <- v
        use p = Process.Start psi
        let stdout = p.StandardOutput.ReadToEnd()
        let stderr = p.StandardError.ReadToEnd()
        p.WaitForExit()
        if p.ExitCode <> 0 then
            File.WriteAllText(logPath, stderr)
            failwithf "Command '%s %s' failed with exit code %d:\n%s" cmd (String.Join(" ", args)) p.ExitCode stderr
        File.WriteAllText(logPath, stdout)
        stdout

    let runWithOutput (cmd: string) (args: string list) =
        let psi = ProcessStartInfo(
            FileName = cmd,
            Arguments = String.Join(" ", args),
            UseShellExecute = false,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            CreateNoWindow = true
        )
        use p = Process.Start psi
        let stdout = p.StandardOutput.ReadToEnd()
        let stderr = p.StandardError.ReadToEnd()
        p.WaitForExit()
        stdout.Trim(), stderr.Trim(), p.ExitCode

    let runWithOutputWithEnv (cmd: string) (args: string list) (env: (string * string) list) =
        let psi = ProcessStartInfo(
            FileName = cmd,
            Arguments = String.Join(" ", args),
            UseShellExecute = false,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            CreateNoWindow = true
        )
        for (k, v) in env do
            psi.Environment.[k] <- v
        use p = Process.Start psi
        let stdout = p.StandardOutput.ReadToEnd()
        let stderr = p.StandardError.ReadToEnd()
        p.WaitForExit()
        stdout.Trim(), stderr.Trim(), p.ExitCode

module Git =
    let diffNameOnly (baseRef: string) (headRef: string) =
        let stdout, _, _ = Shell.runWithOutput "git" ["diff"; "--name-only"; baseRef; headRef]
        if String.IsNullOrEmpty(stdout) then [] else stdout.Split('\n') |> Array.filter (fun s -> not (String.IsNullOrEmpty(s.Trim()))) |> Array.toList

    let mergeBaseIsAncestor (ancestorRef: string) (descendantRef: string) =
        let _, _, exitCode = Shell.runWithOutput "git" ["merge-base"; "--is-ancestor"; ancestorRef; descendantRef]
        exitCode = 0

    let revParse (ref: string) =
        let stdout, _, _ = Shell.runWithOutput "git" ["rev-parse"; ref]
        stdout

    let checkout (branch: string) =
        Shell.run "git" ["checkout"; branch]

    let resetHard (ref: string) =
        Shell.run "git" ["reset"; "--hard"; ref]

module PathUtils =
    let isDocsish (path: string) =
        let lower = path.ToLowerInvariant()
        lower.StartsWith("docs/") || lower = "README.md" || lower = "CONTRIBUTING.md" || lower = "LICENSE.md"

    let fileIsDocsishOnly (files: string list) =
        files |> List.forall isDocsish

module Changelog =
    let changelogRequiredForChangedFiles (files: string list) =
        // Simplified: assume changelog required if any non-docs file changed
        files |> List.exists (fun f -> not (isDocsish f))

    let normalizePrChangelogEntries (pr: string) =
        // Placeholder: actual implementation would normalize entries
        ()

    let validateChangelogMergeHygiene () =
        // Placeholder: actual implementation would validate merge hygiene
        ()

    let validateChangelogEntryForPr (pr: string) (contributor: string) =
        // Placeholder: actual implementation would validate entry
        ()

module Gates =
    let runPreparePushRetryGates (docsOnly: bool) =
        // bootstrap_deps_if_needed
        // Placeholder: actual implementation would bootstrap dependencies
        ()
        Shell.runQuietLogged "pnpm build (lease-retry)" ".local/lease-retry-build.log" "pnpm" ["build"]
        Shell.runQuietLogged "pnpm check (lease-retry)" ".local/lease-retry-check.log" "pnpm" ["check"]
        if not docsOnly then
            Shell.runQuietLogged "pnpm test (lease-retry)" ".local/lease-retry-test.log" "pnpm" ["test"]

    let prepareGates (pr: string) =
        // enter_worktree "$pr" false
        // Placeholder: actual implementation would enter worktree
        ()

        // checkout_prep_branch "$pr"
        // Placeholder: actual implementation would checkout prep branch
        ()

        // bootstrap_deps_if_needed
        // Placeholder: actual implementation would bootstrap dependencies
        ()

        // require_artifact .local/pr-meta.env
        if not (File.Exists ".local/pr-meta.env") then
            failwith ".local/pr-meta.env not found"
        // source .local/pr-meta.env
        let prMetaLines = File.ReadAllLines ".local/pr-meta.env"
        let mutable prAuthor = ""
        for line in prMetaLines do
            if line.StartsWith("PR_AUTHOR=") then
                prAuthor <- line.Substring("PR_AUTHOR=".Length).Trim('"', '\'')

        // changed_files=$(git diff --name-only origin/main...HEAD)
        let changedFiles = Git.diffNameOnly "origin/main" "HEAD"

        // non_docs=$(printf '%s\n' "$changed_files" | while IFS= read -r path; do ...)
        let nonDocs =
            changedFiles
            |> List.filter (fun path -> not (isDocsish path))

        let docsOnly = not (List.isEmpty changedFiles) && List.isEmpty nonDocs

        // changelog_required_for_changed_files
        let changelogRequired = Changelog.changelogRequiredForChangedFiles changedFiles

        // has_changelog_update
        let hasChangelogUpdate = changedFiles |> List.exists (fun f -> f = "CHANGELOG.md")

        // unsupported_changelog_fragments
        let unsupportedChangelogFragments =
            changedFiles
            |> List.filter (fun f -> f.StartsWith("changelog/fragments/"))
        if not (List.isEmpty unsupportedChangelogFragments) then
            printfn "Unsupported changelog fragment files detected:"
            unsupportedChangelogFragments |> List.iter (printfn "%s")
            printfn "Move changelog fragment content into CHANGELOG.md and remove changelog/fragments files."
            exit 1

        if changelogRequired && not hasChangelogUpdate then
            printfn "Missing changelog update. Add CHANGELOG.md changes."
            exit 1

        if hasChangelogUpdate then
            Changelog.normalizePrChangelogEntries pr

        if changelogRequired then
            let contrib = prAuthor
            Changelog.validateChangelogMergeHygiene()
            Changelog.validateChangelogEntryForPr pr contrib
        else
            printfn "Changelog not required for this changed-file set."

        // current_head
        let currentHead = Git.revParse "HEAD"

        // previous_last_verified_head, previous_full_gates_head
        let mutable previousLastVerifiedHead = ""
        let mutable previousFullGatesHead = ""
        if File.Exists ".local/gates.env" && File.ReadAllText ".local/gates.env" |> String.IsNullOrEmpty |> not then
            let gatesLines = File.ReadAllLines ".local/gates.env"
            for line in gatesLines do
                if line.StartsWith("LAST_VERIFIED_HEAD_SHA=") then
                    previousLastVerifiedHead <- line.Substring("LAST_VERIFIED_HEAD_SHA=".Length).Trim('"', '\'')
                if line.StartsWith("FULL_GATES_HEAD_SHA=") then
                    previousFullGatesHead <- line.Substring("FULL_GATES_HEAD_SHA=".Length).Trim('"', '\'')

        // reuse_gates logic
        let mutable reuseGates = false
        let mutable gatesMode = "full"
        if docsOnly && not (String.IsNullOrEmpty previousLastVerifiedHead) then
            let isAncestor = Git.mergeBaseIsAncestor previousLastVerifiedHead "HEAD"
            if isAncestor then
                let deltaSinceVerified = Git.diffNameOnly previousLastVerifiedHead "HEAD"
                if List.isEmpty deltaSinceVerified || PathUtils.fileIsDocsishOnly deltaSinceVerified then
                    reuseGates <- true

        if reuseGates then
            gatesMode <- "reused_docs_only"
            printfn "Docs/changelog-only delta since last verified head %s; reusing prior gates." previousLastVerifiedHead
        else
            Shell.runQuietLogged "pnpm build" ".local/gates-build.log" "pnpm" ["build"]
            Shell.runQuietLogged "pnpm check" ".local/gates-check.log" "pnpm" ["check"]

            if docsOnly then
                gatesMode <- "docs_only"
                printfn "Docs-only change detected with high confidence; skipping pnpm test."
            else
                gatesMode <- "full"
                printfn "Running pnpm test with OPENCLAW_VITEST_MAX_WORKERS=%s." (Environment.GetEnvironmentVariable("OPENCLAW_VITEST_MAX_WORKERS") ?? "4")
                let envVars = 
                    if String.IsNullOrEmpty (Environment.GetEnvironmentVariable("OPENCLAW_VITEST_MAX_WORKERS")) then
                        [ ("OPENCLAW_VITEST_MAX_WORKERS", "4") ]
                    else
                        [ ("OPENCLAW_VITEST_MAX_WORKERS", Environment.GetEnvironmentVariable("OPENCLAW_VITEST_MAX_WORKERS")) ]
                Shell.runQuietLoggedWithEnv "pnpm test" ".local/gates-test.log" envVars "pnpm" ["test"]
                previousFullGatesHead <- currentHead

        // Write gates.env
        let gatesEnv =
            [
                "PR_NUMBER", pr
                "DOCS_ONLY", if docsOnly then "true" else "false"
                "CHANGELOG_REQUIRED", if changelogRequired then "true" else "false"
                "GATES_MODE", gatesMode
                "LAST_VERIFIED_HEAD_SHA", currentHead
                "FULL_GATES_HEAD_SHA", previousFullGatesHead
                "GATES_PASSED_AT", DateTime.UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'")
            ]
            |> List.map (fun (k, v) -> sprintf "%s=%q" k v)
            |> String.Join("\n")
        Directory.CreateDirectory ".local" |> ignore
        File.WriteAllText(".local/gates.env", gatesEnv)

        printfn "docs_only=%b" docsOnly
        printfn "changelog_required=%b" changelogRequired
        printfn "gates_mode=%s" gatesMode
        printfn "wrote=.local/gates.env"
