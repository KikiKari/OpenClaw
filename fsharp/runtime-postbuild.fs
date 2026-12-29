// abstraction-provenance: {"artifact_sha256": "deb9b933b5d6aa0f821aa2fd40de04feb2fbf9a66856b341d7295eca80857e2d", "source_sha256": "fd0e09df4d2dcc4aafd9784f264f0b9e5a046c02335886978c614026a9f3648c", "target_language": "fsharp"}
// runtime-postbuild.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/runtime-postbuild.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

module RuntimePostbuild

open System
open System.IO
open System.Text.RegularExpressions

type StaticExtensionAsset =
    { Src: string
      Dest: string }

type DirectoryEntry =
    { Name: string
      IsFile: bool }

type IFileSystem =
    abstract ExistsSync: path: string -> bool
    abstract MkdirSyncRecursive: path: string -> unit
    abstract CopyFileSync: sourcePath: string * destinationPath: string -> unit
    abstract ReadDirectorySync: path: string -> DirectoryEntry list

type RuntimePostBuildParams =
    { RootDir: string option
      Assets: StaticExtensionAsset list option
      Fs: IFileSystem option
      Warn: (string -> unit) option }

type private SystemFileSystem() =
    interface IFileSystem with
        member _.ExistsSync(path) =
            File.Exists(path) || Directory.Exists(path)

        member _.MkdirSyncRecursive(path) =
            Directory.CreateDirectory(path) |> ignore

        member _.CopyFileSync(sourcePath, destinationPath) =
            File.Copy(sourcePath, destinationPath, true)

        member _.ReadDirectorySync(path) =
            Directory.GetFileSystemEntries(path)
            |> Array.map (fun entryPath ->
                let attributes = File.GetAttributes(entryPath)
                { Name = Path.GetFileName(entryPath)
                  IsFile =
                    (attributes &&& FileAttributes.Directory) = enum<FileAttributes> 0
                    && (attributes &&& FileAttributes.ReparsePoint) = enum<FileAttributes> 0 })
            |> Array.toList

let private root =
    Path.GetFullPath(Path.Combine(__SOURCE_DIRECTORY__, ".."))

let private defaultFileSystem = SystemFileSystem() :> IFileSystem

let private defaultParams =
    { RootDir = None
      Assets = None
      Fs = None
      Warn = None }

let private rootRuntimeAliasPattern =
    Regex(
        "^(?<base>.+\\.(?:runtime|contract))-[A-Za-z0-9_-]+\\.js$",
        RegexOptions.CultureInvariant
    )

(**
 * Copy static (non-transpiled) runtime assets that are referenced by their
 * source-relative path inside bundled extension code.
 *
 * Each entry: { src: repo-root-relative source, dest: dist-relative dest }
 *)
let STATIC_EXTENSION_ASSETS =
    [ { Src = "extensions/acpx/src/runtime-internals/mcp-proxy.mjs"
        Dest = "dist/extensions/acpx/mcp-proxy.mjs" }
      { Src = "extensions/diffs/assets/viewer-runtime.js"
        Dest = "dist/extensions/diffs/assets/viewer-runtime.js" } ]

let private resolveParams (parameters: RuntimePostBuildParams) =
    let parameters =
        { RootDir = parameters.RootDir
          Assets = parameters.Assets
          Fs = parameters.Fs
          Warn = parameters.Warn }

    let rootDir = defaultArg parameters.RootDir root
    let assets = defaultArg parameters.Assets STATIC_EXTENSION_ASSETS
    let fileSystem = defaultArg parameters.Fs defaultFileSystem
    let warn =
        defaultArg parameters.Warn (fun message -> Console.Error.WriteLine(message))

    rootDir, assets, fileSystem, warn

let listStaticExtensionAssetOutputs (parameters: RuntimePostBuildParams) =
    let _, assets, _, _ = resolveParams parameters

    assets
    |> List.map (fun asset -> asset.Dest.Replace('\\', '/'))
    |> List.sortWith (fun left right -> StringComparer.CurrentCulture.Compare(left, right))

let copyStaticExtensionAssets (parameters: RuntimePostBuildParams) =
    let rootDir, assets, fileSystem, warn = resolveParams parameters

    for asset in assets do
        let srcPath = Path.Combine(rootDir, asset.Src)
        let destPath = Path.Combine(rootDir, asset.Dest)

        if fileSystem.ExistsSync(srcPath) then
            fileSystem.MkdirSyncRecursive(Path.GetDirectoryName(destPath))
            fileSystem.CopyFileSync(srcPath, destPath)
        else
            warn $"[runtime-postbuild] static asset not found, skipping: {asset.Src}"

let writeStableRootRuntimeAliases (parameters: RuntimePostBuildParams) =
    let rootDir, _, fileSystem, _ = resolveParams parameters
    let distDir = Path.Combine(rootDir, "dist")

    let entries =
        try
            fileSystem.ReadDirectorySync(distDir)
        with _ ->
            []

    for entry in entries do
        if entry.IsFile then
            let matched = rootRuntimeAliasPattern.Match(entry.Name)

            if matched.Success then
                let baseName = matched.Groups["base"].Value
                let aliasPath = Path.Combine(distDir, $"{baseName}.js")
                RuntimePostbuildShared.writeTextFileIfChanged
                    aliasPath
                    $"export * from \"./{entry.Name}\";\n"

let runRuntimePostBuild (parameters: RuntimePostBuildParams) =
    CopyPluginSdkRootAlias.copyPluginSdkRootAlias parameters
    CopyBundledPluginMetadata.copyBundledPluginMetadata parameters
    WriteOfficialChannelCatalog.writeOfficialChannelCatalog parameters
    StageBundledPluginRuntimeDeps.stageBundledPluginRuntimeDeps parameters
    StageBundledPluginRuntime.stageBundledPluginRuntime parameters
    writeStableRootRuntimeAliases parameters
    copyStaticExtensionAssets parameters

[<EntryPoint>]
let main _ =
    runRuntimePostBuild defaultParams
    0
