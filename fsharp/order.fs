// abstraction-provenance: {"artifact_sha256": "df12a9a412670ce96238e0c1b40eb1a63acd31981ec142f191ef1daecc68584a", "source_sha256": "35076a5fe68683dcad28e14e21a10a4541844cfd8db1b67abfe35c6d94bf126b", "target_language": "fsharp"}
// order.go — portiert nach fsharp
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/order.go
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO

let orderFiles (docsRoot: string) (files: string array) : Result<string array, exn> =
    try
        let entries =
            files
            |> Array.map (fun file ->
                let abs = Path.GetFullPath(file)

                let rel =
                    try
                        Path.GetRelativePath(docsRoot, abs)
                    with _ ->
                        abs

                (rel, file))

        if entries.Length = 0 then
            Ok Array.empty
        else
            Array.sortInPlaceWith
                (fun (rel1, _) (rel2, _) -> StringComparer.Ordinal.Compare(rel1, rel2))
                entries

            entries |> Array.map snd |> Ok
    with ex ->
        Error ex
