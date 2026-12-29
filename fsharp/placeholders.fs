// abstraction-provenance: {"artifact_sha256": "cedfae462c797565cef40e750ab354c8108796607c9f51c312697ae74fe130d6", "source_sha256": "29d2e21ac4534f07cf98551e0c0155ed77ed0feeff6865d1958ea81545634e11", "target_language": "fsharp"}
// placeholders.go — portiert nach fsharp
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/placeholders.go
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

module Placeholders

open System.Collections.Generic
open System.Text.RegularExpressions

let private placeholderRe = Regex(@"__OC_I18N_\d+__")

type PlaceholderState(text: string) =
    let used =
        HashSet<string>(
            placeholderRe.Matches(text)
            |> Seq.cast<Match>
            |> Seq.map (fun hit -> hit.Value)
        )

    let mutable counter = 900000

    member _.Next() =
        let rec findNext () =
            let candidate = sprintf "__OC_I18N_%d__" counter
            counter <- counter + 1

            if used.Add(candidate) then
                candidate
            else
                findNext ()

        findNext ()

let NewPlaceholderState(text: string) =
    PlaceholderState(text)
