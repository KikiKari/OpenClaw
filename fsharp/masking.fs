// abstraction-provenance: {"artifact_sha256": "b27540151ae91b0e91598510febc2fd9adc51d04c9bba26ec548e4914f8705df", "source_sha256": "e09a85e6da5a04e3b377a746b41fcbf0a45c9b42fd589fd7c1ae07b61eeb6a0e", "target_language": "fsharp"}
// masking.go — portiert nach fsharp
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/masking.go
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

module Masking

open System
open System.Text
open System.Text.RegularExpressions
open System.Collections.Generic

let inlineCodeRe = Regex("`[^`]+`")
let angleLinkRe = Regex(@"<https?://[^>]+>")
let linkURLRe = Regex(@"\[[^\]]*\]\(([^)]+)\)")
let placeholderRe = Regex(@"__OC_I18N_\d+__")

let maskMatches (text: string) (re: Regex) (nextPlaceholder: unit -> string) (placeholders: ResizeArray<string>) (mapping: Dictionary<string, string>) : string =
    let matches = re.Matches(text)
    if matches.Count = 0 then
        text
    else
        let out = StringBuilder()
        let mutable pos = 0
        for i in 0 .. matches.Count - 1 do
            let m = matches.[i]
            let start = m.Index
            let finish = m.Index + m.Length
            if start >= pos then
                out.Append(text.Substring(pos, start - pos)) |> ignore
                let placeholder = nextPlaceholder()
                mapping.[placeholder] <- text.Substring(start, finish - start)
                placeholders.Add(placeholder)
                out.Append(placeholder) |> ignore
                pos <- finish
        out.Append(text.Substring(pos)) |> ignore
        out.ToString()

let maskLinkURLs (text: string) (nextPlaceholder: unit -> string) (placeholders: ResizeArray<string>) (mapping: Dictionary<string, string>) : string =
    let matches = linkURLRe.Matches(text)
    if matches.Count = 0 then
        text
    else
        let out = StringBuilder()
        let mutable pos = 0
        for i in 0 .. matches.Count - 1 do
            let m = matches.[i]
            let fullStart = m.Index
            let group = m.Groups.[1]
            if group.Success then
                let urlStart = group.Index
                let urlEnd = group.Index + group.Length
                if urlStart >= 0 && urlEnd >= 0 && fullStart >= pos then
                    out.Append(text.Substring(pos, urlStart - pos)) |> ignore
                    let placeholder = nextPlaceholder()
                    mapping.[placeholder] <- text.Substring(urlStart, urlEnd - urlStart)
                    placeholders.Add(placeholder)
                    out.Append(placeholder) |> ignore
                    pos <- urlEnd
        out.Append(text.Substring(pos)) |> ignore
        out.ToString()

let maskMarkdown (text: string) (nextPlaceholder: unit -> string) (placeholders: ResizeArray<string>) (mapping: Dictionary<string, string>) : string =
    let masked = maskMatches text inlineCodeRe nextPlaceholder placeholders mapping
    let masked = maskMatches masked angleLinkRe nextPlaceholder placeholders mapping
    maskLinkURLs masked nextPlaceholder placeholders mapping

let unmaskMarkdown (text: string) (placeholders: seq<string>) (mapping: Dictionary<string, string>) : string =
    if isNull placeholders then
        text
    else
        let mutable out = text
        for placeholder in placeholders do
            let original =
                match mapping.TryGetValue(placeholder) with
                | true, value -> value
                | _ -> ""
            out <- out.Replace(placeholder, original)
        out

let validatePlaceholders (text: string) (placeholders: seq<string>) : Result<unit, string> =
    if isNull placeholders then
        Ok ()
    else
        match placeholders |> Seq.tryFind (fun placeholder -> not (text.Contains(placeholder))) with
        | Some placeholder -> Error (sprintf "placeholder missing: %s" placeholder)
        | None -> Ok ()
