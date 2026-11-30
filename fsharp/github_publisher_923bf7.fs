// abstraction-provenance: {"artifact_sha256": "795abe7bb97cd548bbe7c808b5c33ad0a934f55f3de710e03dbca56381b0067a", "source_sha256": "923bf738b8c9f14c94d67aa34e68042fd1e5d1a5fac0b6c318ef83a0b6dbeb0d", "target_language": "fsharp"}
// github_publisher.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/github_publisher.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

namespace Abstractions

open System
open System.Collections.Generic
open System.IO
open System.Net
open System.Security.Cryptography
open System.Text
open System.Text.Json
open System.Text.RegularExpressions

module GithubPublisher =
    let private languages = set ["perl5"; "powershell"; "perl6"; "tcl"; "javascript"; "ruby"; "python"; "lua"; "shell"; "go"; "java"; "c"; "cpp"; "php"; "fsharp"; "css"]

    type State = Dictionary<string, obj>
    
    let private flushObserverOutbox (state: State) (save: State -> unit) : bool =
        let pendingKey = "observer_commit_outbox"
        if not (state.ContainsKey(pendingKey)) then
            state.[pendingKey] <- List<obj>()
        let pending = state.[pendingKey] :?> List<obj>
        if pending.Count = 0 then true
        else
            try
                // In F#, we would need to load the Python module differently
                // This is a placeholder for the actual implementation
                false
            with
            | _ -> false

    let private rememberPublication (response: JsonElement option) (state: State) (save: State -> unit) : bool =
        let sha = 
            match response with
            | Some r ->
                match r.GetProperty("commit") with
                | commit when commit.ValueKind = JsonValueKind.Object ->
                    match commit.GetProperty("sha") with
                    | shaProp when shaProp.ValueKind = JsonValueKind.String ->
                        let s = shaProp.GetString()
                        if Regex.IsMatch(s, @"^[0-9a-f]{40}$") then Some s else None
                    | _ -> None
                | _ -> None
            | None -> None
        
        match sha with
        | Some s ->
            let pendingKey = "observer_commit_outbox"
            if not (state.ContainsKey(pendingKey)) then
                state.[pendingKey] <- List<obj>()
            let pending = state.[pendingKey] :?> List<obj>
            if not (pending.Contains(s)) then
                pending.Add(s)
                save(state)
            flushObserverOutbox state save
        | None -> failwith "missing publication commit"

    let private reconcileUncertain (state: State) (save: State -> unit) (headers: Map<string, string>) (opener: HttpWebRequest -> Stream) : unit =
        let pendingKey = "observer_uncertain_publications"
        if not (state.ContainsKey(pendingKey)) then
            state.[pendingKey] <- Dictionary<string, string>()
        let pending = state.[pendingKey] :?> Dictionary<string, string>
        
        let baseUrl = "https://api.github.com/repos/KikiKari/OpenClaw/"
        let pendingList = pending |> Seq.toList
        
        for KeyValue(name, digest) in pending do
            try
                let query = sprintf "sha=gateway1-abstractions&path=%s&per_page=1" (Uri.EscapeDataString(name))
                let url = baseUrl + "commits?" + query
                let request = WebRequest.Create(url) :?> HttpWebRequest
                headers |> Seq.iter (fun (KeyValue(k, v)) -> 
                    match k.ToLower() with
                    | "authorization" -> request.Headers.[HttpRequestHeader.Authorization] <- v
                    | "accept" -> request.Accept <- v
                    | "user-agent" -> request.UserAgent <- v
                    | _ -> request.Headers.[k] <- v)
                
                use response = opener(request)
                use reader = new StreamReader(response)
                let content = reader.ReadToEnd()
                let commits = JsonSerializer.Deserialize<JsonElement[]>(content)
                
                if Array.length commits > 0 then
                    let sha = 
                        match commits.[0].TryGetProperty("sha") with
                        | true, shaProp -> shaProp.GetString()
                        | false, _ -> ""
                    
                    if Regex.IsMatch(sha, @"^[0-9a-f]{40}$") then
                        let encodedName = Uri.EscapeDataString(name)
                        let url = sprintf "%scontents/%s?ref=%s" baseUrl encodedName sha
                        let request2 = WebRequest.Create(url) :?> HttpWebRequest
                        headers |> Seq.iter (fun (KeyValue(k, v)) -> 
                            match k.ToLower() with
                            | "authorization" -> request2.Headers.[HttpRequestHeader.Authorization] <- v
                            | "accept" -> request2.Accept <- v
                            | "user-agent" -> request2.UserAgent <- v
                            | _ -> request2.Headers.[k] <- v)
                        
                        use response2 = opener(request2)
                        use reader2 = new StreamReader(response2)
                        let content2 = reader2.ReadToEnd()
                        let item = JsonSerializer.Deserialize<JsonElement>(content2)
                        
                        match item.TryGetProperty("encoding") with
                        | true, enc when enc.GetString() = "base64" ->
                            match item.TryGetProperty("content") with
                            | true, contentProp ->
                                let data = Convert.FromBase64String(contentProp.GetString())
                                use sha256 = SHA256.Create()
                                let computedHash = sha256.ComputeHash(data) |> BitConverter.ToString |> fun s -> s.Replace("-", "").ToLower()
                                if computedHash = digest then
                                    rememberPublication (Some item) state save |> ignore
                                    pending.Remove(name) |> ignore
                                    save(state)
                            | false, _ -> ()
                        | _ -> ()
            with
            | _ -> ()

    let private markUncertain (name: string) (digest: string) (state: State) (save: State -> unit) : unit =
        let markersKey = "observer_uncertain_publications"
        if not (state.ContainsKey(markersKey)) then
            state.[markersKey] <- Dictionary<string, string>()
        let markers = state.[markersKey] :?> Dictionary<string, string>
        if markers.ContainsKey(name) && markers.[name] <> digest then
            failwith "previous publication result remains unknown"
        markers.[name] <- digest
        save(state)

    let private clearUncertain (name: string) (state: State) (save: State -> unit) : unit =
        let markersKey = "observer_uncertain_publications"
        if state.ContainsKey(markersKey) then
            let markers = state.[markersKey] :?> Dictionary<string, string>
            markers.Remove(name) |> ignore
            save(state)

    let synchronizeCheckout (root: string) (?remote: string, ?branch: string) : string * Map<string, int> =
        let remote = defaultArg remote "https://github.com/KikiKari/OpenClaw.git"
        let branch = defaultArg branch "gateway1-abstractions"
        
        let rootPath = Path.GetFullPath(root)
        use tempDir = new TemporaryDirectory()
        let tmp = tempDir.Path
        let snapshot = Path.Combine(tmp, "repo")
        
        // Clone repository
        let psi = Diagnostics.ProcessStartInfo("git")
        psi.ArgumentList.AddRange(["clone"; "--quiet"; "--depth=1"; "--single-branch";
                                  "--branch"; branch; "--"; remote; snapshot])
        psi.UseShellExecute <- false
        psi.RedirectStandardOutput <- true
        psi.RedirectStandardError <- true
        use proc = Diagnostics.Process.Start(psi)
        if not (proc.WaitForExit(300000)) || proc.ExitCode <> 0 then
            failwith "Git clone failed"
        
        // Get revision
        let psi2 = Diagnostics.ProcessStartInfo("git")
        psi2.WorkingDirectory <- snapshot
        psi2.ArgumentList.AddRange(["-C"; snapshot; "rev-parse"; "HEAD"])
        psi2.UseShellExecute <- false
        psi2.RedirectStandardOutput <- true
        use proc2 = Diagnostics.Process.Start(psi2)
        let revision = proc2.StandardOutput.ReadToEnd().Trim()
        if not (proc2.WaitForExit(30000)) || proc2.ExitCode <> 0 then
            failwith "Git rev-parse failed"
        
        let counts = Dictionary<string, int>()
        
        for language in Set.toArray languages |> Array.sort do
            let source = Path.Combine(snapshot, language)
            let target = Path.Combine(rootPath, language)
            
            if Directory.Exists(source) && File.GetAttributes(source).HasFlag(FileAttributes.ReparsePoint) then
                failwith "language directory is a symlink"
            if Directory.Exists(target) && File.GetAttributes(target).HasFlag(FileAttributes.ReparsePoint) then
                failwith "language directory is a symlink"
            
            if Directory.Exists(source) && not (Directory.Exists(source)) then
                failwith "invalid remote language directory"
            
            Directory.CreateDirectory(target) |> ignore
            
            let known = HashSet<string>()
            if Directory.Exists(target) then
                for file in Directory.GetFiles(target) do
                    if not (File.GetAttributes(file).HasFlag(FileAttributes.ReparsePoint)) then
                        use fs = File.OpenRead(file)
                        use sha256 = SHA256.Create()
                        let hash = sha256.ComputeHash(fs) |> BitConverter.ToString |> fun s -> s.Replace("-", "").ToLower()
                        known.Add(hash) |> ignore
            
            let files = 
                if Directory.Exists(source) then Directory.GetFiles(source) |> Array.toList
                else []
            
            for file in files do
                if File.GetAttributes(file).HasFlag(FileAttributes.ReparsePoint) || not (File.Exists(file)) then
                    failwith "invalid remote abstraction"
            
            counts.[language] <- List.length files
            
            for item in files do
                let data = File.ReadAllBytes(item)
                use sha256 = SHA256.Create()
                let digest = sha256.ComputeHash(data) |> BitConverter.ToString |> fun s -> s.Replace("-", "").ToLower()
                
                if not (known.Contains(digest)) then
                    let itemName = Path.GetFileName(item)
                    let destination = Path.Combine(target, itemName)
                    let destinationPath = 
                        if File.Exists(destination) || (File.GetAttributes(destination).HasFlag(FileAttributes.ReparsePoint)) then
                            let stem = Path.GetFileNameWithoutExtension(item)
                            let ext = Path.GetExtension(item)
                            Path.Combine(target, sprintf "%s__pool_%s%s" stem digest ext)
                        else
                            destination
                    
                    try
                        if not (File.Exists(destinationPath)) then
                            File.WriteAllBytes(destinationPath, data)
                        else
                            if File.GetAttributes(destinationPath).HasFlag(FileAttributes.ReparsePoint) ||
                               not (File.Exists(destinationPath)) ||
                               File.ReadAllBytes(destinationPath) <> data then
                                failwith "local abstraction conflict"
                        known.Add(digest) |> ignore
                    with
                    | :? IOException -> 
                        if File.GetAttributes(destinationPath).HasFlag(FileAttributes.ReparsePoint) ||
                           not (File.Exists(destinationPath)) ||
                           File.ReadAllBytes(destinationPath) <> data then
                            failwith "local abstraction conflict"
                        known.Add(digest) |> ignore
        
        revision, Map counts

    let updateStatusCounts (path: string) (revision: string) (counts: Map<string, int>) : unit =
        let text = File.ReadAllText(path, Encoding.UTF8)
        let rows = [
            "## Bestand"
            ""
            sprintf "GitHub-Stand: `%s`" revision
            ""
            "| Zielsprache | Dateien |"
            "|---|---:|"
        ] @ [for lang in Set.toArray languages |> Array.sort -> sprintf "| %s | %d |" lang counts.[lang]] @ [
            sprintf "| **gesamt** | **%d** |" (counts |> Map.fold (fun acc _ v -> acc + v) 0)
            ""
            ""
        ]
        
        let pattern = @"(?ms)^## Bestand\n.*?(?=^## (?:Geladene )?Quellen\n)"
        let replacement = String.Join("\n", rows)
        let updated = Regex.Replace(text, pattern, fun _ -> replacement, RegexOptions.Multiline)
        if updated = text then
            failwith "status inventory section missing"
        File.WriteAllText(path, updated, Encoding.UTF8)

    let queueArtifact (state: State) (root: string) (path: string) : unit =
        let rootPath = Path.GetFullPath(root)
        let fullPath = Path.GetFullPath(path)
        
        if File.GetAttributes(fullPath).HasFlag(FileAttributes.ReparsePoint) then
            failwith "artifact must not be a symlink"
        
        let relative = fullPath.Substring(rootPath.Length + 1).Replace("\\", "/")
        let parts = relative.Split('/')
        
        if relative <> "STATUS.md" && (Array.length parts = 0 || not (Set.contains parts.[0] languages)) then
            failwith "artifact is outside a language directory"
        
        let pendingKey = "ausstehende_veroeffentlichungen"
        if not (state.ContainsKey(pendingKey)) then
            state.[pendingKey] <- Dictionary<string, string>()
        let pending = state.[pendingKey] :?> Dictionary<string, string>
        
        use fs = File.OpenRead(fullPath)
        use sha256 = SHA256.Create()
        let hash = sha256.ComputeHash(fs) |> BitConverter.ToString |> fun s -> s.Replace("-", "").ToLower()
        pending.[relative] <- hash

    let publishPending (root: string) (state: State) (save: State -> unit) (token: string) (?opener: HttpWebRequest -> Stream, ?sync: string -> string * Map<string, int>) : bool =
        let opener = defaultArg opener (fun req -> 
            let response = req.GetResponse() :?> HttpWebResponse
            response.GetResponseStream())
        let sync = defaultArg sync None
        
        flushObserverOutbox state save |> ignore
        
        let pendingKey = "ausstehende_veroeffentlichungen"
        let pending = 
            if state.ContainsKey(pendingKey) then state.[pendingKey] :?> Dictionary<string, string>
            else Dictionary<string, string>()
        
        if pending.Count = 0 && sync.IsNone && 
           (not (state.ContainsKey("observer_uncertain_publications")) || 
            (state.["observer_uncertain_publications"] :?> Dictionary<string, string>).Count = 0) then
            true
        elif String.IsNullOrWhiteSpace(token) then
            false
        else
            let rootPath = Path.GetFullPath(root)
            let headers = Map [
                "Authorization", "Bearer " + token.Trim()
                "Accept", "application/vnd.github+json"
                "X-GitHub-Api-Version", "2022-11-28"
                "User-Agent", "abstractions-manager"
            ]
            
            reconcileUncertain state save headers opener
            
            let mutable success = true
            let entries = pending |> Seq.toList |> List.sortBy (fun kvp -> if kvp.Key = "STATUS.md" then 0 else 1)
            let mutable synced = false
            
            for KeyValue(name, expected) in entries do
                try
                    let path = Path.Combine(rootPath, name.Replace("/", Path.DirectorySeparatorChar.ToString()))
                    let fullPath = Path.GetFullPath(path)
                    
                    if File.GetAttributes(fullPath).HasFlag(FileAttributes.ReparsePoint) ||
                       fullPath.Substring(rootPath.Length + 1).Replace("\\", "/") <> name then
                        failwith "invalid queued path"
                    
                    let data = File.ReadAllBytes(fullPath)
                    use sha256 = SHA256.Create()
                    let computedHash = sha256.ComputeHash(data) |> BitConverter.ToString |> fun s -> s.Replace("-", "").ToLower()
                    
                    if computedHash <> expected then
                        failwith "queued artifact changed"
                    
                    if name = "STATUS.md" && sync.IsSome then
                        if not success then
                            failwith "artifact publication incomplete"
                        let (revision, counts) = sync.Value(rootPath)
                        synced <- true
                        // updateStatusCounts would go here but needs path parameter
                        let newData = File.ReadAllBytes(path)
                        use sha256_2 = SHA256.Create()
                        let newExpected = sha256_2.ComputeHash(newData) |> BitConverter.ToString |> fun s -> s.Replace("-", "").ToLower()
                        pending.[name] <- newExpected
                        save(state)
                    
                    let lookup (remoteName: string) =
                        let encodedName = Uri.EscapeDataString(remoteName)
                        let endpoint = sprintf "https://api.github.com/repos/KikiKari/OpenClaw/contents/%s" encodedName
                        let url = sprintf "%s?ref=gateway1-abstractions" endpoint
                        let request = WebRequest.Create(url) :?> HttpWebRequest
                        headers |> Seq.iter (fun (KeyValue(k, v)) -> 
                            match k.ToLower() with
                            | "authorization" -> request.Headers.[HttpRequestHeader.Authorization] <- v
                            | "accept" -> request.Accept <- v
                            | "user-agent" -> request.UserAgent <- v
                            | _ -> request.Headers.[k] <- v)
                        try
                            use response = opener(request)
                            use reader = new StreamReader(response)
                            let content = reader.ReadToEnd()
                            let json = JsonSerializer.Deserialize<JsonElement>(content)
                            endpoint, Some json
                        with
                        | :? WebException as ex ->
                            match ex.Response with
                            | null -> endpoint, None
                            | resp when (resp :?> HttpWebResponse).StatusCode = HttpStatusCode.NotFound -> 
                                resp.Close()
                                endpoint, None
                            | resp -> 
                                resp.Close()
                                raise ex
                    
                    let same (existing: JsonElement option) =
                        match existing with
                        | Some e ->
                            match e.TryGetProperty("encoding") with
                            | true, enc when enc.GetString() = "base64" ->
                                match e.TryGetProperty("content") with
                                | true, contentProp ->
                                    let existingData = Convert.FromBase64String(contentProp.GetString())
                                    existingData = data
                                | false, _ -> false
                            | _ -> false
                        | None -> false
                    
                    let (endpoint, existing) = lookup(name)
                    
                    if name = "STATUS.md" && existing.IsSome && not (same existing) then
                        match existing.Value.TryGetProperty("sha") with
                        | true, shaProp ->
                            let sha = shaProp.GetString()
                            if not (String.IsNullOrEmpty(sha)) then
                                let content = Convert.ToBase64String(data)
                                let body = sprintf """{"message":"Update abstraction status","branch":"gateway1-abstractions","content":"%s","sha":"%s"}""" content sha
                                let request = WebRequest.Create(endpoint) :?> HttpWebRequest
                                request.Method <- "PUT"
                                headers |> Seq.iter (fun (KeyValue(k, v)) -> 
                                    match k.ToLower() with
                                    | "authorization" -> request.Headers.[HttpRequestHeader.Authorization] <- v
                                    | "accept" -> request.Accept <- v
                                    | "user-agent" -> request.UserAgent <- v
                                    | _ -> request.Headers.[k] <- v)
                                request.ContentType <- "application/json"
                                
                                use writer = new StreamWriter(request.GetRequestStream())
                                writer.Write(body)
                                
                                markUncertain name expected state save
                                
                                use response = opener(request)
                                use reader = new StreamReader(response)
                                let content = reader.ReadToEnd()
                                let receipt = JsonSerializer.Deserialize<JsonElement>(content)
                                
                                rememberPublication (Some receipt) state save |> ignore
                                clearUncertain name state save
                        | false, _ -> ()
                    elif existing.IsSome && not (same existing) then
                        let candidate = Path.GetFileName(name)
                        let stem = Path.GetFileNameWithoutExtension(candidate)
                        let ext = Path.GetExtension(candidate)
                        let alternate = sprintf "%s/%s_%s%s" (Path.GetDirectoryName(name).Replace("\\", "/")) stem (expected.Substring(0, 12)) ext
                        let (_, existing2) = lookup(alternate)
                        if existing2.IsSome && not (same existing2) then
                            failwith "remote artifact conflict"
                    
                    if existing.IsNone then
                        let publishedName = Uri.UnescapeDataString(endpoint.Split('/').[6])
                        let content = Convert.ToBase64String(data)
                        let body = sprintf """{"message":"Publish script abstraction","branch":"gateway1-abstractions","content":"%s"}""" content
                        let request = WebRequest.Create(endpoint) :?> HttpWebRequest
                        request.Method <- "PUT"
                        headers |> Seq.iter (fun (KeyValue(k, v)) -> 
                            match k.ToLower() with
                            | "authorization" -> request.Headers.[HttpRequestHeader.Authorization] <- v
                            | "accept" -> request.Accept <- v
                            | "user-agent" -> request.UserAgent <- v
                            | _ -> request.Headers.[k] <- v)
                        request.ContentType <- "application/json"
                        
                        use writer = new StreamWriter(request.GetRequestStream())
                        writer.Write(body)
                        
                        markUncertain publishedName expected state save
                        
                        use response = opener(request)
                        use reader = new StreamReader(response)
                        let content = reader.ReadToEnd()
                        let receipt = JsonSerializer.Deserialize<JsonElement>(content)
                        
                        rememberPublication (Some receipt) state save |> ignore
                        clearUncertain publishedName state save
                    
                    pending.Remove(name) |> ignore
                    save(state)
                with
                | _ -> success <- false
            
            if sync.IsSome && not synced then
                try
                    sync.Value(rootPath) |> ignore
                with
                | _ -> success <- false
            
            success

    and private TemporaryDirectory() =
        let tempPath = Path.Combine(Path.GetTempPath(), Path.GetRandomFileName())
        do Directory.CreateDirectory(tempPath) |> ignore
        member _.Path = tempPath
        interface IDisposable with
            member _.Dispose() = 
                if Directory.Exists(tempPath) then
                    Directory.Delete(tempPath, true)
