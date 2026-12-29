// abstraction-provenance: {"artifact_sha256": "1b17e51f4fafadec5c0bf3a03eaa370bfaf1ea32369055763bac40be91c83f2f", "source_sha256": "04efde297083102c20b5caf33f76d4e5638a8f6b50c3d7c5e9b15e889a91b227", "target_language": "fsharp"}
// html_translate.go — portiert nach fsharp
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/html_translate.go
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

module HtmlTranslate

open System
open System.Collections.Generic
open System.Text
open System.Threading
open Markdig
open Markdig.Syntax

type IDocsTranslator =
    abstract Translate: context: CancellationToken * text: string * srcLang: string * tgtLang: string -> Result<string, exn>

type private HtmlReplacement =
    {
        Start: int
        Stop: int
        Value: string
    }

type private HtmlTokenKind =
    | StartTag
    | EndTag
    | SelfClosingTag
    | Text
    | Other

type private HtmlToken =
    {
        Kind: HtmlTokenKind
        Raw: string
        TagName: string
    }

let private isSkipTag (tag: string) =
    match tag.ToLowerInvariant() with
    | "code"
    | "pre"
    | "script"
    | "style" -> true
    | _ -> false

let private shouldTranslateHTMLText skipDepth (text: string) =
    skipDepth = 0 && not (String.IsNullOrWhiteSpace text)

let private isTagNameCharacter c =
    not (Char.IsWhiteSpace c) && c <> '/' && c <> '>'

let private findTagEnd (htmlText: string) start =
    let mutable position = start
    let mutable quote = '\000'
    let mutable found = -1

    while position < htmlText.Length && found < 0 do
        let c = htmlText[position]

        if quote <> '\000' then
            if c = quote then
                quote <- '\000'
        elif c = '"' || c = '\'' then
            quote <- c
        elif c = '>' then
            found <- position

        position <- position + 1

    found

let private tryReadMarkup (htmlText: string) start =
    let length = htmlText.Length

    if start >= length || htmlText[start] <> '<' then
        None
    elif htmlText.AsSpan(start).StartsWith("<!--".AsSpan(), StringComparison.Ordinal) then
        let ending = htmlText.IndexOf("-->", start + 4, StringComparison.Ordinal)

        if ending < 0 then
            Some(length, Other, "")
        else
            Some(ending + 3, Other, "")
    elif start + 1 < length && (htmlText[start + 1] = '!' || htmlText[start + 1] = '?') then
        let ending = findTagEnd htmlText (start + 2)

        if ending < 0 then None else Some(ending + 1, Other, "")
    else
        let isEndTag = start + 1 < length && htmlText[start + 1] = '/'
        let nameStart = start + (if isEndTag then 2 else 1)

        if nameStart >= length || not (Char.IsLetter htmlText[nameStart]) then
            None
        else
            let mutable nameEnd = nameStart

            while nameEnd < length && isTagNameCharacter htmlText[nameEnd] do
                nameEnd <- nameEnd + 1

            let ending = findTagEnd htmlText nameEnd

            if ending < 0 then
                None
            else
                let tagName = htmlText.Substring(nameStart, nameEnd - nameStart).ToLowerInvariant()
                let mutable beforeEnd = ending - 1

                while beforeEnd >= nameEnd && Char.IsWhiteSpace htmlText[beforeEnd] do
                    beforeEnd <- beforeEnd - 1

                let kind =
                    if isEndTag then
                        EndTag
                    elif beforeEnd >= nameEnd && htmlText[beforeEnd] = '/' then
                        SelfClosingTag
                    else
                        StartTag

                Some(ending + 1, kind, tagName)

let private nextToken (htmlText: string) position rawTextTag =
    let length = htmlText.Length

    match rawTextTag with
    | Some tag ->
        let closingTag = "</" + tag
        let closingPosition = htmlText.IndexOf(closingTag, position, StringComparison.OrdinalIgnoreCase)

        if closingPosition < 0 then
            {
                Kind = Text
                Raw = htmlText.Substring(position)
                TagName = ""
            }, length
        elif closingPosition > position then
            {
                Kind = Text
                Raw = htmlText.Substring(position, closingPosition - position)
                TagName = ""
            }, closingPosition
        else
            match tryReadMarkup htmlText position with
            | Some(ending, kind, tagName) ->
                {
                    Kind = kind
                    Raw = htmlText.Substring(position, ending - position)
                    TagName = tagName
                }, ending
            | None ->
                {
                    Kind = Text
                    Raw = htmlText.Substring(position, 1)
                    TagName = ""
                }, position + 1
    | None ->
        if position >= length then
            {
                Kind = Text
                Raw = ""
                TagName = ""
            }, position
        elif htmlText[position] = '<' then
            match tryReadMarkup htmlText position with
            | Some(ending, kind, tagName) ->
                {
                    Kind = kind
                    Raw = htmlText.Substring(position, ending - position)
                    TagName = tagName
                }, ending
            | None ->
                let mutable nextPosition = position + 1

                while nextPosition < length
                      && htmlText[nextPosition] <> '<' do
                    nextPosition <- nextPosition + 1

                {
                    Kind = Text
                    Raw = htmlText.Substring(position, nextPosition - position)
                    TagName = ""
                }, nextPosition
        else
            let nextPosition = htmlText.IndexOf('<', position)

            let ending = if nextPosition < 0 then length else nextPosition

            {
                Kind = Text
                Raw = htmlText.Substring(position, ending - position)
                TagName = ""
            }, ending

let private translateHTMLBlock
    (context: CancellationToken)
    (translator: IDocsTranslator)
    (htmlText: string)
    (srcLang: string)
    (tgtLang: string)
    =
    let output = StringBuilder()
    let mutable position = 0
    let mutable skipDepth = 0
    let mutable rawTextTag: string option = None
    let mutable failure: exn option = None

    while position < htmlText.Length && failure.IsNone do
        let token, nextPosition = nextToken htmlText position rawTextTag
        position <- nextPosition

        match token.Kind with
        | StartTag ->
            output.Append(token.Raw) |> ignore

            if isSkipTag token.TagName then
                skipDepth <- skipDepth + 1

            if token.TagName = "script" || token.TagName = "style" then
                rawTextTag <- Some token.TagName
        | EndTag ->
            output.Append(token.Raw) |> ignore

            if isSkipTag token.TagName && skipDepth > 0 then
                skipDepth <- skipDepth - 1

            match rawTextTag with
            | Some tag when tag = token.TagName -> rawTextTag <- None
            | _ -> ()
        | Text ->
            if shouldTranslateHTMLText skipDepth token.Raw then
                match translator.Translate(context, token.Raw, srcLang, tgtLang) with
                | Ok translated -> output.Append(translated) |> ignore
                | Error error -> failure <- Some error
            else
                output.Append(token.Raw) |> ignore
        | SelfClosingTag
        | Other ->
            output.Append(token.Raw) |> ignore

    match failure with
    | Some error -> Error error
    | None -> Ok(output.ToString())

let private applyHTMLReplacements (body: string) (replacements: HtmlReplacement list) =
    if List.isEmpty replacements then
        body
    else
        let output = StringBuilder()
        let mutable last = 0

        for replacement in replacements |> List.sortBy (fun item -> item.Start) do
            if replacement.Start >= last then
                output.Append(body, last, replacement.Start - last) |> ignore
                output.Append(replacement.Value) |> ignore
                last <- replacement.Stop

        output.Append(body, last, body.Length - last) |> ignore
        output.ToString()

let translateHTMLBlocks
    (context: CancellationToken)
    (translator: IDocsTranslator)
    (body: string)
    (srcLang: string)
    (tgtLang: string)
    =
    let document = Markdown.Parse(body)
    let replacements = ResizeArray<HtmlReplacement>()
    let mutable failure: exn option = None

    let rec walk (block: Block) =
        if failure.IsNone then
            match block with
            | :? HtmlBlock as htmlBlock ->
                let span = htmlBlock.Span
                let start = span.Start
                let stop = span.End + 1

                if start >= 0 && stop > start && stop <= body.Length then
                    let htmlText = body.Substring(start, stop - start)

                    match translateHTMLBlock context translator htmlText srcLang tgtLang with
                    | Ok translated ->
                        replacements.Add(
                            {
                                Start = start
                                Stop = stop
                                Value = translated
                            }
                        )
                    | Error error -> failure <- Some error
            | :? ContainerBlock as container ->
                for child in container do
                    walk child
            | _ -> ()

    for block in document do
        walk block

    match failure with
    | Some error -> Error error
    | None ->
        if replacements.Count = 0 then
            Ok body
        else
            Ok(applyHTMLReplacements body (List.ofSeq replacements))
