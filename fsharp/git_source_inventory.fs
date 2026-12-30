// abstraction-provenance: {"artifact_sha256": "96f17eff04eb1a2c82276696898c3e2ca4f3fe53856b585a8737a7f5c5fd74a8", "source_sha256": "de2f166b90ba8735efe4ea14c90f4513badc96718620a5ad0ba9a1a9fbc4c1bf", "target_language": "fsharp"}
// git_source_inventory.py — portiert nach fsharp
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/git_source_inventory.py
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

module GitSourceInventory

open System
open System.Collections.Generic
open System.Diagnostics
open System.Globalization
open System.IO
open System.Security.Cryptography
open System.Text
open System.Threading
open System.Threading.Tasks

type BranchSelection =
    | Alle
    | Ausgewaehlt of string list

type Quelle =
    { Repo: string
      Branches: BranchSelection }

type Manager =
    { QUELLEN_DIR: string
      QUELLEN: Quelle list
      GITHUB_BENUTZER: string
      QUELLSPRACHEN: Map<string, string>
      AUSSCHLUSS: string list
      MAX_BYTES: int64
      Git: string list -> string option -> int
      Prioritaet: string -> string -> string
      EnthaeltZugangsdaten: byte array -> bool }

type BranchIndex =
    { commit: string
      paths: string list }

type SnapshotIndex =
    { version: int
      run_id: string
      run_attempt: string
      workflow_sha: string
      repositories: Map<string, Map<string, BranchIndex>> }

type InventoryItem =
    { hash: string
      name: string
      stamm: string
      sprache: string
      bytes: int
      pfad: string
      herkunft: string list
      prioritaet: string
      css_only: bool
      source_blob: string
      source_repo: string
      source_commit: string
      source_path: string
      source_sha256: string }

type State =
    { auswahl_blob_cursor: Map<string, string> }

type private BlobCandidate =
    { blob: string
      repo: string
      commit: string
      path: string
      sprache: string
      herkunft: ResizeArray<string>
      prioritaet: string }

let private parallelMap maxWorkers (items: 'a list) (f: 'a -> 'b) : 'b list =
    let gate = new SemaphoreSlim(maxWorkers, maxWorkers)

    let jobs =
        items
        |> List.map (fun item ->
            task {
                do! gate.WaitAsync()
                try
                    return f item
                finally
                    gate.Release() |> ignore
            })

    Task.WhenAll(jobs).GetAwaiter().GetResult() |> Array.toList

let private runGit (mirror: string) (args: string list) (input: byte array option) =
    use process = new Process()
    let startInfo = ProcessStartInfo()
    startInfo.FileName <- "git"
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardOutput <- true
    startInfo.RedirectStandardError <- true
    startInfo.RedirectStandardInput <- input.IsSome
    startInfo.WorkingDirectory <- Environment.CurrentDirectory
    startInfo.ArgumentList.Add("-C")
    startInfo.ArgumentList.Add(mirror)

    for arg in args do
        startInfo.ArgumentList.Add(arg)

    process.StartInfo <- startInfo

    if not (process.Start()) then
        raise (InvalidOperationException("could not start git"))

    use output = new MemoryStream()
    use errorOutput = new MemoryStream()

    let outputCopy = process.StandardOutput.BaseStream.CopyToAsync(output)
    let errorCopy = process.StandardError.BaseStream.CopyToAsync(errorOutput)

    match input with
    | Some data ->
        process.StandardInput.BaseStream.Write(data, 0, data.Length)
        process.StandardInput.BaseStream.Flush()
        process.StandardInput.Close()
    | None -> ()

    use cancellation = new CancellationTokenSource(TimeSpan.FromSeconds(1800.0))

    try
        process.WaitForExitAsync(cancellation.Token).GetAwaiter().GetResult()
    with :? OperationCanceledException ->
        try
            process.Kill(true)
        with _ ->
            ()
        raise (TimeoutException("git command timed out"))

    Task.WhenAll(outputCopy, errorCopy).GetAwaiter().GetResult()

    if process.ExitCode <> 0 then
        let message = Encoding.UTF8.GetString(errorOutput.ToArray())
        raise (InvalidOperationException("git command failed: " + message))

    output.ToArray()

let private splitBytes (separator: byte) (data: byte array) =
    let result = ResizeArray<byte array>()
    let mutable start = 0

    for i in 0 .. data.Length - 1 do
        if data[i] = separator then
            result.Add(data[start .. i - 1])
            start <- i + 1

    result.Add(data[start ..])
    result.ToArray()

let private splitOnce (separator: byte) (data: byte array) =
    let index = Array.IndexOf(data, separator)

    if index < 0 then
        raise (FormatException("separator not found"))

    data[0 .. index - 1], data[index + 1 ..]

let private decodeFileSystem (data: byte array) =
    Encoding.UTF8.GetString(data)

let private pythonName (path: string) =
    let index = path.LastIndexOf('/')
    if index < 0 then path else path.Substring(index + 1)

let private pythonSuffix (path: string) =
    let name = pythonName path
    let index = name.LastIndexOf('.')

    if index <= 0 || index = name.Length - 1 then
        ""
    else
        name.Substring(index)

let private pythonStem (path: string) =
    let name = pythonName path
    let suffix = pythonSuffix path
    if suffix = "" then name else name.Substring(0, name.Length - suffix.Length)

let private makeGit (mirror: string) args =
    runGit mirror args None

let snapshot (manager: Manager) (runId: string) (runAttempt: string) (workflowSha: string) =
    let repositoryIndex (source: Quelle) =
        let name = source.Repo
        let mirror = Path.Combine(manager.QUELLEN_DIR, name + ".git")

        let git args = makeGit mirror args

        let refs =
            git [ "for-each-ref"; "--format=%(refname:strip=2)%00%(objectname)"; "refs/heads" ]

        let selected =
            splitBytes 10uy refs
            |> Array.choose (fun line ->
                if line.Length = 0 then
                    None
                else
                    let branchBytes, commitBytes = splitOnce 0uy line
                    let branch = decodeFileSystem branchBytes

                    let included =
                        match source.Branches with
                        | Alle -> true
                        | Ausgewaehlt branches -> List.contains branch branches

                    if included then
                        Some(branch, Encoding.ASCII.GetString(commitBytes))
                    else
                        None)
            |> Array.toList

        let branchIndex (branch, commit) =
            let tree = git [ "ls-tree"; "-r"; "-z"; "--full-tree"; commit ]

            let paths =
                splitBytes 0uy tree
                |> Array.choose (fun entry ->
                    if entry.Length = 0 then
                        None
                    else
                        let metadata, rawPath = splitOnce 9uy entry
                        let fields = metadata |> Encoding.UTF8.GetString |> fun text -> text.Split(' ')

                        if fields.Length < 2 || fields[1] <> "blob" then
                            None
                        else
                            let path = decodeFileSystem rawPath
                            let suffix = pythonSuffix path |> fun value -> value.ToLowerInvariant()

                            if pythonName path <> "test-skill-contract.py"
                               && Map.containsKey suffix manager.QUELLSPRACHEN then
                                Some path
                            else
                                None)
                |> Array.toList

            branch, { commit = commit; paths = paths }

        let branches = parallelMap 2 selected branchIndex |> Map.ofList

        let expectedComplete =
            match source.Branches with
            | Alle -> not (Map.isEmpty branches)
            | Ausgewaehlt expected ->
                not (Map.isEmpty branches)
                && Set.ofList (Map.toList branches |> List.map fst) = Set.ofList expected

        if not expectedComplete then
            raise (ValueError("incomplete source branches"))

        name, branches

    let repositories =
        parallelMap 3 manager.QUELLEN repositoryIndex
        |> Map.ofList

    { version = 1
      run_id = runId
      run_attempt = runAttempt
      workflow_sha = workflowSha
      repositories = repositories }

and private ValueError(message: string) =
    inherit Exception(message)

let private createPrivateDirectory (path: string) =
    let existed = Directory.Exists(path)
    Directory.CreateDirectory(path) |> ignore

    if not existed && not OperatingSystem.IsWindows() then
        File.SetUnixFileMode(
            path,
            UnixFileMode.UserRead
            ||| UnixFileMode.UserWrite
            ||| UnixFileMode.UserExecute
        )

let private writePrivate (path: string) (data: byte array) =
    let options = FileStreamOptions()
    options.Mode <- FileMode.CreateNew
    options.Access <- FileAccess.Write
    options.Share <- FileShare.None
    options.BufferSize <- 4096

    if not OperatingSystem.IsWindows() then
        options.UnixCreateMode <- UnixFileMode.UserRead ||| UnixFileMode.UserWrite

    use file = new FileStream(path, options)
    file.Write(data, 0, data.Length)

let private isPythonBytesWhitespace value =
    value = 9uy || value = 10uy || value = 11uy || value = 12uy || value = 13uy || value = 32uy

let private hasNonWhitespace (data: byte array) =
    data |> Array.exists (isPythonBytesWhitespace >> not)

let private readLineBytes (stream: Stream) =
    let buffer = ResizeArray<byte>()
    let mutable value = stream.ReadByte()

    while value <> -1 && value <> 10 do
        buffer.Add(byte value)
        value <- stream.ReadByte()

    if value = -1 && buffer.Count = 0 then
        None
    else
        Some(buffer.ToArray())

let private ascii (bytes: byte array) =
    Encoding.ASCII.GetString(bytes)

let private pythonSlice (items: 'a list) (count: int) =
    let length = items.Length
    let endIndex = if count < 0 then max 0 (length + count) else min count length
    items |> List.truncate endIndex

let prepare_git_sources
    (manager: Manager)
    (directory: string)
    (state: State)
    (priority: string)
    (count: int)
    (runId: string)
    (runAttempt: string)
    (workflowSha: string)
    =
    createPrivateDirectory manager.QUELLEN_DIR

    let update (source: Quelle) =
        let repo = source.Repo
        let mirror = Path.Combine(manager.QUELLEN_DIR, repo + ".git")

        let returnCode =
            if Directory.Exists(mirror) || File.Exists(mirror) then
                manager.Git [ "remote"; "update"; "--prune" ] (Some mirror)
            else
                let url = sprintf "https://github.com/%s/%s.git" manager.GITHUB_BENUTZER repo
                manager.Git [ "clone"; "--mirror"; "--filter=blob:none"; url; mirror ] None

        if returnCode <> 0 then
            raise (InvalidOperationException(repo + ": Quellspiegel nicht verfuegbar"))

    parallelMap 3 manager.QUELLEN update |> ignore

    let index = snapshot manager runId runAttempt workflowSha
    let sources = ResizeArray<string * string * string * string * string * string>()

    let listBranch (repo, branch, commit) =
        let mirror = Path.Combine(manager.QUELLEN_DIR, repo + ".git")
        let tree = makeGit mirror [ "ls-tree"; "-r"; "-z"; "--full-tree"; commit ]

        splitBytes 0uy tree
        |> Array.choose (fun entry ->
            if entry.Length = 0 then
                None
            else
                let metadata, rawPath = splitOnce 9uy entry
                let fields = metadata |> Encoding.UTF8.GetString |> fun text -> text.Split(' ')

                if fields.Length <> 3 then
                    None
                else
                    let mode, kind, oid = fields[0], fields[1], fields[2]

                    if kind <> "blob" || (mode <> "100644" && mode <> "100755") then
                        None
                    else
                        let path = decodeFileSystem rawPath |> fun value -> value.Replace("\\\\", "/")
                        let suffix = pythonSuffix path |> fun value -> value.ToLowerInvariant()
                        let language = Map.tryFind suffix manager.QUELLSPRACHEN

                        if pythonName path = "test-skill-contract.py"
                           || language.IsNone
                           || manager.AUSSCHLUSS
                              |> List.exists (fun pattern -> ("/" + path).Contains(pattern, StringComparison.Ordinal)) then
                            None
                        else
                            if not (System.Text.RegularExpressions.Regex.IsMatch(oid, "^[0-9a-f]{40}$")) then
                                raise (ValueError("invalid Git blob identity"))

                            Some(repo, branch, commit, path, language.Value, oid))
        |> Array.toList

    let branches =
        [ for KeyValue(repo, branchDetails) in index.repositories do
              for KeyValue(branch, branchData) in branchDetails do
                  yield repo, branch, branchData.commit ]

    parallelMap 6 branches listBranch
    |> List.iter (fun records -> records |> List.iter sources.Add)

    let grouped = Dictionary<string, BlobCandidate>(StringComparer.Ordinal)

    for repo, branch, commit, path, language, oid in sources do
        let origin = sprintf "%s@%s:%s" repo branch path

        match grouped.TryGetValue(oid) with
        | true, item ->
            item.herkunft.Add(origin)
        | false, _ ->
            let item =
                { blob = oid
                  repo = repo
                  commit = commit
                  path = path
                  sprache = language
                  herkunft = ResizeArray([ origin ])
                  prioritaet = manager.Prioritaet path language }

            grouped.Add(oid, item)

    let rank =
        function
        | "high" -> 0
        | "medium" -> 1
        | "low" -> 2
        | _ -> 3

    let candidates =
        grouped.Values
        |> Seq.filter (fun item -> priority = "alle" || item.prioritaet = priority)
        |> Seq.mapi (fun i item -> i, item)
        |> Seq.sortBy (fun (i, item) -> rank item.prioritaet, pythonName item.path, i)
        |> Seq.map snd
        |> Seq.toList

    let cursor = Map.tryFind priority state.auswahl_blob_cursor |> Option.defaultValue ""

    let candidates =
        if String.IsNullOrEmpty(cursor) then
            candidates
        else
            match candidates |> List.tryFindIndex (fun item -> item.blob = cursor) with
            | None -> candidates
            | Some position ->
                let throughCursor = candidates |> List.take (position + 1)
                let afterCursor = candidates |> List.skip (position + 1)
                afterCursor @ throughCursor

    let selected = pythonSlice candidates count
    let byRepo = Dictionary<string, ResizeArray<BlobCandidate>>(StringComparer.Ordinal)

    for item in selected do
        match byRepo.TryGetValue(item.repo) with
        | true, items -> items.Add(item)
        | false, _ ->
            let items = ResizeArray<BlobCandidate>()
            items.Add(item)
            byRepo.Add(item.repo, items)

    let readBlobs (repo: string, items: ResizeArray<BlobCandidate>) =
        let mirror = Path.Combine(manager.QUELLEN_DIR, repo + ".git")

        let requested =
            items
            |> Seq.map (fun item -> Encoding.ASCII.GetBytes(item.blob + "\n"))
            |> Seq.collect id
            |> Seq.toArray

        let checks =
            runGit mirror [ "cat-file"; "--batch-check=%(objectname) %(objecttype) %(objectsize)" ] (Some requested)
            |> splitBytes 10uy
            |> Array.filter (fun line -> line.Length > 0)

        if checks.Length <> items.Count then
            raise (ValueError("incomplete Git blob metadata"))

        let eligible = ResizeArray<BlobCandidate * int>()

        for i in 0 .. items.Count - 1 do
            let fields = checks[i] |> Encoding.UTF8.GetString |> fun text -> text.Split(' ', StringSplitOptions.RemoveEmptyEntries)

            if fields.Length <> 3 || fields[0] <> items[i].blob || fields[1] <> "blob" then
                raise (ValueError("invalid Git blob metadata"))

            let size = Int32.Parse(fields[2], CultureInfo.InvariantCulture)

            if int64 size <= manager.MAX_BYTES then
                eligible.Add(items[i], size)

        if eligible.Count = 0 then
            []
        else
            let wanted =
                eligible
                |> Seq.map (fun (item, _) -> Encoding.ASCII.GetBytes(item.blob + "\n"))
                |> Seq.collect id
                |> Seq.toArray

            let output =
                runGit mirror [ "cat-file"; "--batch" ] (Some wanted)
                |> fun bytes -> new MemoryStream(bytes)

            use output = output

            [ for item, size in eligible do
                  let header =
                      match readLineBytes output with
                      | Some bytes -> bytes |> Encoding.UTF8.GetString |> fun text -> text.Split(' ', StringSplitOptions.RemoveEmptyEntries)
                      | None -> raise (ValueError("invalid Git blob response"))

                  if header.Length <> 3
                     || header[0] <> item.blob
                     || header[1] <> "blob"
                     || Int32.Parse(header[2], CultureInfo.InvariantCulture) <> size then
                      raise (ValueError("invalid Git blob response"))

                  let raw = Array.zeroCreate<byte> size
                  let mutable offset = 0

                  while offset < size do
                      let read = output.Read(raw, offset, size - offset)
                      if read = 0 then
                          raise (ValueError("incomplete Git blob response"))
                      offset <- offset + read

                  if output.ReadByte() <> 10 then
                      raise (ValueError("incomplete Git blob response"))

                  yield item, raw ]

    let loaded = Dictionary<string, byte array>(StringComparer.Ordinal)

    let blobResults =
        byRepo
        |> Seq.map (fun pair -> pair.Key, pair.Value)
        |> Seq.toList
        |> parallelMap 3 readBlobs

    for result in blobResults do
        for item, raw in result do
            loaded[item.blob] <- raw

    let sourceDirectory = Path.Combine(directory, "sources")
    createPrivateDirectory sourceDirectory

    let inventory = ResizeArray<InventoryItem>()

    for item in selected do
        match loaded.TryGetValue(item.blob) with
        | false, _ -> ()
        | true, raw ->
            if hasNonWhitespace raw && not (manager.EnthaeltZugangsdaten raw) then
                let digest = Convert.ToHexString(SHA256.HashData(raw)).ToLowerInvariant()
                let target = Path.Combine(sourceDirectory, digest)

                if not (File.Exists(target)) then
                    writePrivate target raw

                inventory.Add(
                    { hash = digest.Substring(0, 16)
                      name = pythonName item.path
                      stamm = pythonStem item.path
                      sprache = item.sprache
                      bytes = raw.Length
                      pfad = target
                      herkunft = item.herkunft |> Seq.toList
                      prioritaet = item.prioritaet
                      css_only = false
                      source_blob = item.blob
                      source_repo = item.repo
                      source_commit = item.commit
                      source_path = item.path
                      source_sha256 = digest }
                )

    let lastSelected =
        selected
        |> List.tryLast
        |> Option.map (fun item -> item.blob)

    index, inventory |> Seq.toList, lastSelected
