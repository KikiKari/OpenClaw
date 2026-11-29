// abstraction-provenance: {"artifact_sha256": "c100d5fc36b9c95635ace3d4106c15e264bf681ed8945aee109d770eae7466c5", "source_sha256": "a01dcf18c06d5aeb081cedf0088a13b316c08622615e4de86febe2deaee2596d", "target_language": "fsharp"}
// check-no-register-http-handler.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-register-http-handler.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

module CheckNoRegisterHttpHandler

open System
open System.IO
open System.Collections.Generic
open FSharp.Compiler.Syntax
open FSharp.Compiler.Text
open FSharp.Compiler.CodeAnalysis

let sourceRoots = ["src"; "extensions"]

let isDeprecatedRegisterHttpHandlerCall (expression: SynExpr) =
    match expression with
    | SynExpr.App (_, _, SynExpr.LongIdent (_, longIdent, _, _), _, _) ->
        match List.tryLast longIdent with
        | Some ident -> ident.idText = "registerHttpHandler"
        | None -> false
    | SynExpr.Ident ident -> ident.idText = "registerHttpHandler"
    | _ -> false

let findDeprecatedRegisterHttpHandlerLines (content: string) (fileName: string) =
    let source = SourceText.ofString content
    let options = FSharpParsingOptions.Default
    let parseResult = FSharpChecker.ParseFile(fileName, source, options)
    
    let rec collectLines expr acc =
        match expr with
        | SynExpr.App (_, _, callee, _, _) when isDeprecatedRegisterHttpHandlerCall callee ->
            let line = callee.Range.StartLine
            if List.contains line acc then acc else line :: acc
        | SynExpr.Sequential (_, _, e1, e2, _) ->
            collectLines e1 acc |> fun acc' -> collectLines e2 acc'
        | SynExpr.IfThenElse (e1, e2, elifBranches, _, _, _, _) ->
            let acc' = collectLines e1 acc
            let acc'' = collectLines e2 acc'
            match elifBranches with
            | None -> acc''
            | Some branches ->
                branches |> List.fold (fun acc (elifExpr, elifBody, _) ->
                    collectLines elifExpr acc |> fun acc' -> collectLines elifBody acc'
                ) acc''
        | SynExpr.TryWith (e, _, clauses, _, _, _, _) ->
            let acc' = collectLines e acc
            clauses |> List.fold (fun acc (_, _, catchExpr, _, _, _, _) ->
                collectLines catchExpr acc
            ) acc'
        | SynExpr.TryFinally (e, finallyExpr, _, _, _) ->
            collectLines e acc |> fun acc' -> collectLines finallyExpr acc'
        | SynExpr.LetOrUse (_, bindings, body, _) ->
            let acc' = bindings |> List.fold (fun acc binding ->
                match binding with
                | SynBinding.Binding (_, _, _, _, _, _, _, _, SynPat.Const _, _, expr, _, _) -> 
                    collectLines expr acc
                | SynBinding.Binding (_, _, _, _, _, _, _, _, _, _, expr, _, _) -> 
                    collectLines expr acc
            ) acc
            collectLines body acc'
        | SynExpr.Lambda (_, _, _, expr, _) ->
            collectLines expr acc
        | SynExpr.Match (_, _, clauses, _, _, _) ->
            clauses |> List.fold (fun acc clause ->
                match clause with
                | SynMatchClause.Clause (_, _, expr, _, _) -> collectLines expr acc
            ) acc
        | SynExpr.For (_, _, _, _, _, expr, _) ->
            collectLines expr acc
        | SynExpr.While (_, _, expr, _) ->
            collectLines expr acc
        | SynExpr.Do expr ->
            collectLines expr acc
        | _ -> acc
    
    match parseResult.ParseTree with
    | Some tree ->
        let lines = collectLines tree []
        lines |> List.rev
    | None -> []

let main () =
    CallsiteGuard.runCallsiteGuard {
        importMetaUrl = "file://" + System.Reflection.Assembly.GetExecutingAssembly().Location
        sourceRoots = sourceRoots
        findCallLines = findDeprecatedRegisterHttpHandlerLines
        header = "Found deprecated plugin API call registerHttpHandler(...):"
        footer = "Use registerHttpRoute({ path, auth, match, handler }) and registerPluginHttpRoute for dynamic webhook paths."
    }

[<EntryPoint>]
let entryPoint argv =
    main ()
    0
