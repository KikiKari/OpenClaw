// abstraction-provenance: {"artifact_sha256": "8fd0ed1e8f77911255681d71c6cff97cad284342a593464bfe8a708ed38be10d", "source_sha256": "fde26dcd603ac650a610d1fcacab8e1a0e329f4dc886be42c70dd72d735ee30e", "target_language": "fsharp"}
// push.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/pr-lib/push.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

module Push

open System
open System.Diagnostics
open System.IO
open System.Text
open System.Text.Json
open System.Threading.Tasks

type private CommandResult =
    { ExitCode: int
      Stdout: string
      Stderr: string }

let private runBytes (program: string) (arguments: string list) (input: byte[] option) =
    let startInfo = ProcessStartInfo(program)
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardOutput <- true
    startInfo.RedirectStandardError <- true
    startInfo.RedirectStandardInput <- input.IsSome

    for argument in arguments do
        startInfo.ArgumentList.Add(argument)

    use process = new Process()
    process.StartInfo <- startInfo

    if not (process.Start()) then
        failwithf "Unable to start command: %s" program

    let outputStream = new MemoryStream()
    let outputTask =
        Task.Run(fun () ->
            process.StandardOutput.BaseStream.CopyTo(outputStream))

    let errorTask = process.StandardError.ReadToEndAsync()

    match input with
    | Some bytes ->
        process.StandardInput.BaseStream.Write(bytes, 0, bytes.Length)
        process.StandardInput.Close()
    | None -> ()

    process.WaitForExit()
    outputTask.GetAwaiter().GetResult()
    let stderr = errorTask.GetAwaiter().GetResult()

    { ExitCode = process.ExitCode
      Stdout = Encoding.UTF8.GetString(outputStream.ToArray())
      Stderr = stderr }

let private runBytesRaw (program: string) (arguments: string list) =
    let startInfo = ProcessStartInfo(program)
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardOutput <- true
    startInfo.RedirectStandardError <- true

    for argument in arguments do
        startInfo.ArgumentList.Add(argument)

    use process = new Process()
    process.StartInfo <- startInfo

    if not (process.Start()) then
        failwithf "Unable to start command: %s" program

    use outputStream = new MemoryStream()
    let outputTask =
        Task.Run(fun () ->
            process.StandardOutput.BaseStream.CopyTo(outputStream))

    let errorTask = process.StandardError.ReadToEndAsync()

    process.WaitForExit()
    outputTask.GetAwaiter().GetResult()
    let stderr = errorTask.GetAwaiter().GetResult()

    { ExitCode = process.ExitCode
      Stdout = Encoding.UTF8.GetString(outputStream.ToArray())
      Stderr = stderr },
      outputStream.ToArray()

let private run (program: string) (arguments: string list) =
    runBytes program arguments None

let private runChecked (program: string) (arguments: string list) =
    let result = run program arguments

    if result.ExitCode <> 0 then
        failwithf "%s" (result.Stderr.TrimEnd())

    result.Stdout.TrimEnd([| '\r'; '\n' |])

let private report (message: string) =
    Console.WriteLine(message)

let private reportError (message: string) =
    Console.Error.WriteLine(message)

let private loadPrMetadata () =
    let script =
        "source .local/pr-meta.env; printf '%s\\0' \"${PR_HEAD_OWNER-}\" \"${PR_HEAD_REPO_NAME-}\" \"${PR_HEAD_REPO_URL-}\""

    let result = run "bash" [ "-c"; script ]

    let values =
        result.Stdout.Split([| '\000' |], StringSplitOptions.None)

    let valueAt index =
        if index < values.Length then values[index] else ""

    let owner = valueAt 0
    let repoName = valueAt 1
    let repoUrl = valueAt 2

    Environment.SetEnvironmentVariable("PR_HEAD_OWNER", owner)
    Environment.SetEnvironmentVariable("PR_HEAD_REPO_NAME", repoName)
    Environment.SetEnvironmentVariable("PR_HEAD_REPO_URL", repoUrl)

    owner, repoName, repoUrl

let private normalizePushUrl (owner: string) (repoName: string) (repoUrl: string) =
    if not (String.IsNullOrEmpty(owner)) && not (String.IsNullOrEmpty(repoName)) then
        Some(sprintf "https://github.com/%s/%s.git" owner repoName)
    elif not (String.IsNullOrEmpty(repoUrl)) && repoUrl <> "null" then
        Some(if repoUrl.EndsWith(".git", StringComparison.Ordinal) then repoUrl else repoUrl + ".git")
    else
        None

let resolve_head_push_url () =
    let owner, repoName, repoUrl = loadPrMetadata ()
    normalizePushUrl owner repoName repoUrl

let resolve_head_push_url_https () =
    let owner, repoName, repoUrl = loadPrMetadata ()
    normalizePushUrl owner repoName repoUrl

let private git (arguments: string list) =
    run "git" arguments

let private gitChecked (arguments: string list) =
    runChecked "git" arguments

let private readLines (value: string) =
    value.Split([| '\n' |], StringSplitOptions.RemoveEmptyEntries)
    |> Array.map (fun line -> line.TrimEnd('\r'))
    |> Array.toList

let private jsonString (value: string) =
    JsonSerializer.Serialize(value)

let graphql_push_to_fork (repo_nwo: string) (branch: string) (expected_oid: string) =
    let maxBlobBytes = 5L * 1024L * 1024L

    let addedFiles =
        gitChecked
            [ "diff"
              "--no-renames"
              "--name-only"
              "--diff-filter=AM"
              expected_oid
              "HEAD" ]
        |> readLines

    let additions =
        addedFiles
        |> List.map (fun fpath ->
            let treeEntry = gitChecked [ "ls-tree"; "HEAD"; "--"; fpath ]

            if String.IsNullOrEmpty(treeEntry) then
                failwithf "GraphQL push could not resolve path in HEAD tree: %s" fpath

            let fields =
                treeEntry.Split([| ' '; '\t' |], StringSplitOptions.RemoveEmptyEntries)

            if fields.Length < 3 then
                failwithf "GraphQL push could not resolve path in HEAD tree: %s" fpath

            let fileMode = fields[0]
            let fileType = fields[1]
            let fileOid = fields[2]

            if fileType <> "blob" || fileMode = "160000" then
                failwithf
                    "GraphQL push only supports blob files; refusing %s (mode=%s type=%s)"
                    fpath
                    fileMode
                    fileType

            let sizeText = gitChecked [ "cat-file"; "-s"; fileOid ]
            let blobSize = Int64.Parse(sizeText)

            if blobSize > maxBlobBytes then
                failwithf
                    "GraphQL push refused large file %s (%d bytes > %d)"
                    fpath
                    blobSize
                    maxBlobBytes

            let _, blobBytes = runBytesRaw "git" [ "cat-file"; "-p"; fileOid ]
            let base64Contents = Convert.ToBase64String(blobBytes)

            sprintf
                "{\"path\":%s,\"contents\":%s}"
                (jsonString fpath)
                (jsonString base64Contents))
        |> String.concat ","
        |> fun entries -> "[" + entries + "]"

    let deletedFiles =
        gitChecked
            [ "diff"
              "--no-renames"
              "--name-only"
              "--diff-filter=D"
              expected_oid
              "HEAD" ]
        |> readLines

    let deletions =
        deletedFiles
        |> List.map (fun fpath -> sprintf "{\"path\":%s}" (jsonString fpath))
        |> String.concat ","
        |> fun entries -> "[" + entries + "]"

    let commitHeadline = gitChecked [ "log"; "-1"; "--format=%s"; "HEAD" ]

    let query =
        """mutation($input: CreateCommitOnBranchInput!) {
  createCommitOnBranch(input: $input) {
    commit { oid url }
  }
}"""

    let variables =
        JsonSerializer.Serialize(
            {| input =
                   {| branch =
                          {| repositoryNameWithOwner = repo_nwo
                             branchName = branch |}
                      message = {| headline = commitHeadline |}
                      fileChanges =
                          {| additions = JsonDocument.Parse(additions).RootElement
                             deletions = JsonDocument.Parse(deletions).RootElement |}
                      expectedHeadOid = expected_oid |} |}
        )

    let result =
        runBytes
            "gh"
            [ "api"; "graphql"; "-f"; "query=" + query; "--input"; "-" ]
            (Some(Encoding.UTF8.GetBytes(variables)))

    if result.ExitCode <> 0 then
        let output = (result.Stdout + result.Stderr).TrimEnd()
        reportError (sprintf "GraphQL push failed: %s" output)
        failwith "GraphQL push failed"

    let newOid =
        try
            use document = JsonDocument.Parse(result.Stdout)
            let mutable dataElement = Unchecked.defaultof<JsonElement>
            let mutable commitElement = Unchecked.defaultof<JsonElement>
            let mutable oidElement = Unchecked.defaultof<JsonElement>

            if document.RootElement.TryGetProperty("data", &dataElement)
               && dataElement.TryGetProperty("createCommitOnBranch", &commitElement)
               && commitElement.TryGetProperty("commit", &commitElement)
               && commitElement.TryGetProperty("oid", &oidElement) then
                oidElement.GetString()
            else
                null
        with _ ->
            null

    if String.IsNullOrEmpty(newOid) then
        reportError (sprintf "GraphQL push returned no commit OID: %s" (result.Stdout.TrimEnd()))
        failwith "GraphQL push returned no commit OID"

    reportError (sprintf "GraphQL push succeeded: %s" newOid)
    newOid

let verify_pr_head_branch_matches_expected (pr: string) (expected_head: string) =
    let currentHead =
        runChecked
            "gh"
            [ "pr"
              "view"
              pr
              "--json"
              "headRefName"
              "--jq"
              ".headRefName" ]

    if currentHead <> expected_head then
        report (sprintf "PR head branch changed from %s to %s. Re-run prepare-init." expected_head currentHead)
        failwith "PR head branch changed"

let setup_prhead_remote () =
    match resolve_head_push_url () with
    | None ->
        report "Unable to resolve PR head repo push URL."
        failwith "Unable to resolve PR head repo push URL."
    | Some pushUrl ->
        git [ "remote"; "remove"; "prhead" ] |> ignore
        let addResult = git [ "remote"; "add"; "prhead"; pushUrl ]

        if addResult.ExitCode <> 0 then
            failwithf "%s" (addResult.Stderr.TrimEnd())

let resolve_prhead_remote_sha (pr_head: string) =
    let readRemoteSha () =
        let result =
            run
                "git"
                [ "ls-remote"; "prhead"; "refs/heads/" + pr_head ]

        if result.ExitCode <> 0 then
            ""
        else
            result.Stdout
            |> readLines
            |> List.tryHead
            |> Option.map (fun line ->
                line.Split([| ' '; '\t' |], StringSplitOptions.RemoveEmptyEntries)
                |> Array.tryHead
                |> Option.defaultValue "")
            |> Option.defaultValue ""

    let mutable remoteSha = readRemoteSha ()

    if String.IsNullOrEmpty(remoteSha) then
        let httpsUrl = resolve_head_push_url_https () |> Option.defaultValue ""
        let currentPushUrl =
            let result = run "git" [ "remote"; "get-url"; "prhead" ]
            if result.ExitCode = 0 then result.Stdout.TrimEnd() else ""

        if not (String.IsNullOrEmpty(httpsUrl)) && httpsUrl <> currentPushUrl then
            reportError "SSH remote failed; falling back to HTTPS..."
            gitChecked [ "remote"; "set-url"; "prhead"; httpsUrl ] |> ignore
            gitChecked [ "remote"; "set-url"; "--push"; "prhead"; httpsUrl ] |> ignore
            remoteSha <- readRemoteSha ()

        if String.IsNullOrEmpty(remoteSha) then
            reportError (sprintf "Remote branch refs/heads/%s not found on prhead" pr_head)
            failwith "Remote branch not found"

    remoteSha

let wait_for_pr_head_sha (pr: string) (expectedSha: string) (attempts: int) (delaySeconds: int) =
    let mutable found = false
    let mutable attempt = 0

    while not found && attempt < attempts do
        let result =
            run
                "gh"
                [ "pr"
                  "view"
                  pr
                  "--json"
                  "headRefOid"
                  "--jq"
                  ".headRefOid" ]

        if result.ExitCode = 0 && result.Stdout.TrimEnd() = expectedSha then
            found <- true
        else
            attempt <- attempt + 1

            if attempt < attempts then
                System.Threading.Thread.Sleep(delaySeconds * 1000)

    found

let mutable run_prepare_push_retry_gates: (bool -> unit) =
    fun _ ->
        invalidOp "run_prepare_push_retry_gates must be supplied by the caller."

let private shellEscape (value: string) =
    "'" + value.Replace("'", "'\\''") + "'"

let push_prep_head_to_pr_branch
    (pr: string)
    (pr_head: string)
    (prep_head_sha: string)
    (initial_lease_sha: string)
    (rerun_gates_on_lease_retry: string)
    (docs_only: string)
    (result_env_path: string)
    =
    setup_prhead_remote ()

    let remoteSha = resolve_prhead_remote_sha pr_head
    let mutable leaseSha = initial_lease_sha
    let mutable prepHeadSha = prep_head_sha
    let mutable pushedFromSha = remoteSha

    if remoteSha = prepHeadSha then
        report "Remote branch already at local prep HEAD; skipping push."
    else
        if remoteSha <> leaseSha then
            report (
                sprintf
                    "Remote SHA %s differs from PR head SHA %s. Refreshing lease SHA from remote."
                    remoteSha
                    leaseSha
            )

            leaseSha <- remoteSha

        pushedFromSha <- leaseSha

        let pushArguments () =
            [ "push"
              "--force-with-lease=refs/heads/" + pr_head + ":" + leaseSha
              "prhead"
              "HEAD:" + pr_head ]

        let firstPush = git (pushArguments ())

        if firstPush.ExitCode <> 0 then
            let pushOutput = (firstPush.Stdout + firstPush.Stderr).TrimEnd()
            report (sprintf "Push failed: %s" pushOutput)

            if
                System.Text.RegularExpressions.Regex.IsMatch(
                    pushOutput,
                    "(permission|denied|403|forbidden)",
                    System.Text.RegularExpressions.RegexOptions.IgnoreCase
                )
            then
                report "Permission denied on git push; trying GraphQL createCommitOnBranch fallback..."

                let owner = Environment.GetEnvironmentVariable("PR_HEAD_OWNER") |> Option.ofObj |> Option.defaultValue ""
                let repoName = Environment.GetEnvironmentVariable("PR_HEAD_REPO_NAME") |> Option.ofObj |> Option.defaultValue ""

                if not (String.IsNullOrEmpty(owner)) && not (String.IsNullOrEmpty(repoName)) then
                    prepHeadSha <- graphql_push_to_fork (owner + "/" + repoName) pr_head leaseSha
                else
                    report "Git push permission denied and no fork owner/repo info for GraphQL fallback."
                    failwith "No fork owner/repo info for GraphQL fallback"
            else
                report "Lease push failed, retrying once with fresh PR head..."

                leaseSha <-
                    runChecked
                        "gh"
                        [ "pr"
                          "view"
                          pr
                          "--json"
                          "headRefOid"
                          "--jq"
                          ".headRefOid" ]

                pushedFromSha <- leaseSha

                if rerun_gates_on_lease_retry = "true" then
                    gitChecked
                        [ "fetch"
                          "origin"
                          sprintf "pull/%s/head:pr-%s-latest" pr pr
                          "--force" ]
                    |> ignore

                    gitChecked [ "rebase"; sprintf "pr-%s-latest" pr ] |> ignore
                    prepHeadSha <- gitChecked [ "rev-parse"; "HEAD" ]
                    run_prepare_push_retry_gates (docs_only = "true")

                let retryPush = git (pushArguments ())

                if retryPush.ExitCode <> 0 then
                    let retryOutput = (retryPush.Stdout + retryPush.Stderr).TrimEnd()
                    report (sprintf "Retry push failed: %s" retryOutput)

                    let owner = Environment.GetEnvironmentVariable("PR_HEAD_OWNER") |> Option.ofObj |> Option.defaultValue ""
                    let repoName = Environment.GetEnvironmentVariable("PR_HEAD_REPO_NAME") |> Option.ofObj |> Option.defaultValue ""

                    if not (String.IsNullOrEmpty(owner)) && not (String.IsNullOrEmpty(repoName)) then
                        report "Retry failed; trying GraphQL createCommitOnBranch fallback..."
                        prepHeadSha <- graphql_push_to_fork (owner + "/" + repoName) pr_head leaseSha
                    else
                        report "Git push failed and no fork owner/repo info for GraphQL fallback."
                        failwith "No fork owner/repo info for GraphQL fallback"

    if not (wait_for_pr_head_sha pr prepHeadSha 8 3) then
        let observedSha =
            runChecked
                "gh"
                [ "pr"
                  "view"
                  pr
                  "--json"
                  "headRefOid"
                  "--jq"
                  ".headRefOid" ]

        report (
            sprintf
                "Pushed head SHA propagation timed out. expected=%s observed=%s"
                prepHeadSha
                observedSha
        )

        failwith "Pushed head SHA propagation timed out"

    let prHeadShaAfter =
        runChecked
            "gh"
            [ "pr"
              "view"
              pr
              "--json"
              "headRefOid"
              "--jq"
              ".headRefOid" ]

    gitChecked [ "fetch"; "origin"; "main" ] |> ignore

    gitChecked
        [ "fetch"
          "origin"
          sprintf "pull/%s/head:pr-%s-verify" pr pr
          "--force" ]
    |> ignore

    let ancestorCheck = git [ "merge-base"; "--is-ancestor"; "origin/main"; sprintf "pr-%s-verify" pr ]

    if ancestorCheck.ExitCode <> 0 then
        report "PR branch is behind main after push."
        failwith "PR branch is behind main after push"

    git [ "branch"; "-D"; sprintf "pr-%s-verify" pr ] |> ignore

    let result =
        sprintf
            "PUSH_PREP_HEAD_SHA=%s\nPUSHED_FROM_SHA=%s\nPR_HEAD_SHA_AFTER_PUSH=%s\n"
            (shellEscape prepHeadSha)
            (shellEscape pushedFromSha)
            (shellEscape prHeadShaAfter)

    File.WriteAllText(result_env_path, result, Encoding.UTF8)
