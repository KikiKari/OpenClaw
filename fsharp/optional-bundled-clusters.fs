// abstraction-provenance: {"artifact_sha256": "72a4450dc6ea01f74c3fd5a0039434c080289083a25a657a5e783a6fdfb461c9", "source_sha256": "1b90e1d479c2d5fb3d2b435b4a12791fdfbff655a7a4622a62acf9d90fac6a41", "target_language": "fsharp"}
// optional-bundled-clusters.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/optional-bundled-clusters.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

module OptionalBundledClusters

let optionalBundledClusters = 
    [| "acpx"; "diagnostics-otel"; "diffs"; "googlechat"; "matrix"; 
       "memory-lancedb"; "msteams"; "nostr"; "tlon"; "twitch"; 
       "ui"; "whatsapp"; "zalouser" |]

let optionalBundledClusterSet = set optionalBundledClusters

let OPTIONAL_BUNDLED_BUILD_ENV = "OPENCLAW_INCLUDE_OPTIONAL_BUNDLED"

let isOptionalBundledCluster cluster = 
    optionalBundledClusterSet.Contains cluster

let shouldIncludeOptionalBundledClusters (?env: System.Collections.IDictionary) =
    let env = defaultArg env System.Environment.GetEnvironmentVariables()
    match env.[OPTIONAL_BUNDLED_BUILD_ENV] with
    | null -> true
    | value -> (value :?> string) <> "0"

type NpmInstallSpec = { npmSpec: string option }
type OpenClawInstall = { install: NpmInstallSpec option }
type OpenClawConfig = { openclaw: OpenClawInstall option }
type PackageJson = OpenClawConfig option

let hasReleasedBundledInstall (packageJson: PackageJson) =
    match packageJson with
    | Some { openclaw = Some { install = Some { npmSpec = Some spec } } } when spec.Trim().Length > 0 -> true
    | _ -> false

type BuildOptions = { packageJson: PackageJson }

let shouldBuildBundledCluster (cluster: string) (?env: System.Collections.IDictionary) (?options: BuildOptions) =
    let options = defaultArg options { packageJson = None }
    if hasReleasedBundledInstall options.packageJson then
        true
    else
        shouldIncludeOptionalBundledClusters env || not (isOptionalBundledCluster cluster)
