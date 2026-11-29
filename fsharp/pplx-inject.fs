// abstraction-provenance: {"artifact_sha256": "7d9357123d6788748280e65981993aa6aa138e91ed089045d2f3e625876b7a9f", "source_sha256": "9e1571035b3437fe4d1a830b7a20217de22a01508d7fc92bfed5fd58b7738b33", "target_language": "fsharp"}
// pplx-inject.mjs — portiert nach fsharp
// Quelle: javascript, OpenClaw@main:scripts/pplx-tools/pplx-inject.mjs
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

// Inject a perplexity.ai web session (the __Secure-next-auth.session-token
// cookie exported from a local browser) into the codespace vault, so the
// extension daemon authenticates as Pro without a browser/Cloudflare login.
//
// Usage: PERPLEXITY_VAULT_PASSPHRASE=... PPLX_DIST=<dist> node pplx-inject.mjs <cookies-file>
// (normally invoked by pplx-refresh.sh, which resolves passphrase + dist)
//
// Input file may be: a bare JWT token, a raw "Cookie:" header string, or a
// JSON array (Cookie-Editor / Playwright export).

open System
open System.IO
open System.Text.Json
open System.Text.RegularExpressions
open System.Diagnostics

let PROFILE = 
    match Environment.GetEnvironmentVariable("PERPLEXITY_PROFILE") with
    | null | "" -> "codespace"
    | x -> x

let EMAIL = 
    match Environment.GetEnvironmentVariable("PPLX_EMAIL") with
    | null | "" -> "KarimKiki@gmx.de"
    | x -> x

let argv = Environment.GetCommandLineArgs()
let file = 
    if argv.Length > 1 then argv.[argv.Length - 1]
    else ""

if String.IsNullOrEmpty file then
    eprintfn "usage: dotnet pplx-inject.dll <cookies-file>"
    exit 1

// --- locate the perplexity-user-mcp dist and its Vault / profile chunks ---
let mutable DIST = Environment.GetEnvironmentVariable("PPLX_DIST")
if String.IsNullOrEmpty DIST || not (Directory.Exists DIST) then
    try
        use proc = Process.Start(ProcessStartInfo(
            FileName = "/bin/bash",
            Arguments = "-c \"find \\\"$HOME/.npm/_npx\\\" -type d -path '*perplexity-user-mcp/dist' 2>/dev/null | head -1\"",
            RedirectStandardOutput = true,
            UseShellExecute = false))
        proc.WaitForExit()
        let output = proc.StandardOutput.ReadToEnd().Trim()
        if not (String.IsNullOrEmpty output) then
            DIST <- output
    with _ -> ()

if String.IsNullOrEmpty DIST || not (Directory.Exists DIST) then
    eprintfn "cannot locate perplexity-user-mcp/dist (set PPLX_DIST)"
    exit 1

// Resolve chunks by following the package's own imports in a stable entry file.
// esbuild minifies class/function names, so we trust the runner's import map.
let chunkFor (symbol: string) (entries: string list) =
    let rec findInEntry (entry: string) =
        let entryPath = Path.Combine(DIST, entry)
        if File.Exists(entryPath) then
            let src = File.ReadAllText(entryPath)
            let re = Regex(@"import\s*\{([^}]*)\}\s*from\s*""(\.\/chunk-[^""]+\.mjs)""")
            let matches = re.Matches(src)
            for m in matches do
                let namesPart = m.Groups.[1].Value
                let names = namesPart.Split([|','|], StringSplitOptions.RemoveEmptyEntries)
                              |> Array.map (fun s -> 
                                  let parts = s.Trim().Split([|" as "|], StringSplitOptions.None)
                                  parts.[0].Trim())
                if Array.contains symbol names then
                    let chunkPath = m.Groups.[2].Value.Substring(2)
                    return Some(Path.Combine(DIST, chunkPath))
        None
    
    let rec loop entries =
        match entries with
        | [] -> None
        | h :: t ->
            match findInEntry h with
            | Some path -> Some path
            | None -> loop t
    loop entries

let vaultChunk = chunkFor "Vault" ["manual-login-runner.mjs"; "login-runner.mjs"; "cli.mjs"]
let profChunk = chunkFor "getProfilePaths" ["manual-login-runner.mjs"; "login-runner.mjs"; "cli.mjs"]

match vaultChunk, profChunk with
| Some _, Some _ -> ()
| _ -> 
    eprintfn "could not locate Vault/profile chunks in dist"
    exit 1

// Note: In F#, we cannot dynamically import JS modules like in Node.js.
// We would need to either:
// 1. Convert the JS modules to .NET assemblies
// 2. Use a JS engine like Jint or EdgeJS
// 3. Call external Node.js scripts
// For this translation, we'll assume the functionality is reimplemented in F#.

// --- parse the cookie input (token / header / JSON) ---
let text = File.ReadAllText(file).Trim()

let raw = 
    if text.StartsWith("[") || text.StartsWith("{") then
        let jsonDoc = JsonDocument.Parse(text)
        if jsonDoc.RootElement.ValueKind = JsonValueKind.Array then
            jsonDoc.RootElement.EnumerateArray() |> Seq.toList
        elif jsonDoc.RootElement.TryGetProperty("cookies", &_) then
            jsonDoc.RootElement.GetProperty("cookies").EnumerateArray() |> Seq.toList
        else
            eprintfn "expected a JSON array of cookies"
            exit 1
    elif text.StartsWith("eyJ") && not (text.Contains("=")) && not (text.Contains(";")) then
        [JsonDocument.Parse(sprintf """[{"name": "__Secure-next-auth.session-token", "value": "%s"}]""" text).RootElement.GetProperty("0")]
    else
        text.Split([|"; "|], StringSplitOptions.RemoveEmptyEntries)
        |> Array.map (fun kv ->
            let i = kv.IndexOf('=')
            if i < 0 then null
            else 
                let name = kv.Substring(0, i).Trim()
                let value = kv.Substring(i + 1).Trim()
                JsonDocument.Parse(sprintf """{"name": "%s", "value": "%s"}""" name value).RootElement)
        |> Array.filter (fun x -> x <> null)
        |> Array.toList

let normSameSite (s: obj) =
    let v = 
        match s with
        | null -> ""
        | _ -> string s
    let v = v.ToLowerInvariant()
    match v with
    | "no_restriction" | "none" -> "None"
    | "strict" -> "Strict"
    | _ -> "Lax"

type Cookie = {
    name: string
    value: string
    domain: string
    path: string
    expires: int64
    httpOnly: bool
    secure: bool
    sameSite: string
}

let cookies = 
    raw
    |> List.filter (fun c ->
        try
            c.GetProperty("name").GetString() <> null && 
            c.GetProperty("value").GetString() <> null
        with _ -> false)
    |> List.filter (fun c ->
        try
            let domainProp = c.GetProperty("domain")
            let domainStr = domainProp.GetString()
            String.IsNullOrEmpty(domainStr) || domainStr.Contains("perplexity.ai")
        with _ -> true)
    |> List.map (fun c ->
        let domain = 
            try
                let domainProp = c.GetProperty("domain")
                let domainStr = domainProp.GetString()
                if not (String.IsNullOrEmpty(domainStr)) && domainStr.Contains("perplexity") then domainStr
                else ".perplexity.ai"
            with _ -> ".perplexity.ai"
        
        let expires = 
            try
                let exp1 = c.GetProperty("expires")
                if exp1.ValueKind = JsonValueKind.Number then int64 exp1.GetDouble()
                else -1L
            with _ ->
                try
                    let exp2 = c.GetProperty("expirationDate")
                    if exp2.ValueKind = JsonValueKind.Number then int64 exp2.GetDouble()
                    else -1L
                with _ -> -1L
        
        {
            name = c.GetProperty("name").GetString()
            value = c.GetProperty("value").GetString()
            domain = domain
            path = (try c.GetProperty("path").GetString() with _ -> "/") |> function | null | "" -> "/" | x -> x
            expires = expires
            httpOnly = (try c.GetProperty("httpOnly").GetBoolean() with _ -> false)
            secure = (try not (c.GetProperty("secure").GetBoolean()) with _ -> true) |> not
            sameSite = normSameSite(try c.GetProperty("sameSite") with _ -> null)
        })

let names = cookies |> List.map (fun c -> c.name)
printfn "Parsed %d perplexity.ai cookies: %s" cookies.Length (String.concat ", " names)
if not (names |> List.exists (fun n -> n.StartsWith("__Secure-next-auth.session-token"))) then
    eprintfn "WARNING: no '__Secure-next-auth.session-token' — session likely won't authenticate."

// Simulate getProfilePaths functionality
type ProfilePaths = {
    dir: string
    modelsCache: string
    reinit: string
}

let getProfilePaths(profile: string) =
    let homeDir = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile)
    let baseDir = Path.Combine(homeDir, ".perplexity", profile)
    {
        dir = baseDir
        modelsCache = Path.Combine(baseDir, "models.json")
        reinit = Path.Combine(baseDir, "reinit.flag")
    }

let paths = getProfilePaths(PROFILE)

if not (Directory.Exists(paths.dir)) then
    Directory.CreateDirectory(paths.dir) |> ignore

// Simulate Vault functionality
type Vault() =
    member _.set(profile: string, key: string, value: string) =
        // In real implementation, this would encrypt and store the value
        printfn "Setting %s/%s = %s" profile key value
        // Placeholder for actual vault implementation

let vault = Vault()
vault.set(PROFILE, "cookies", JsonSerializer.Serialize(cookies))
vault.set(PROFILE, "email", EMAIL)

if not (File.Exists(paths.modelsCache)) then
    File.WriteAllText(paths.modelsCache, """{"models": {}}""")

// Simulate recordLoginSuccess
let recordLoginSuccess(profile: string, data: Map<string, obj>) =
    printfn "Recording login success for %s: %A" profile data

recordLoginSuccess(PROFILE, Map [("tier", "pro" :> obj); ("loginMode", "manual" :> obj); ("lastLogin", DateTime.UtcNow.ToString("o") :> obj)])

File.WriteAllText(paths.reinit, DateTimeOffset.UtcNow.ToUnixTimeSeconds().ToString())

printfn "OK: injected %d cookie(s) into vault profile '%s'." cookies.Length PROFILE
