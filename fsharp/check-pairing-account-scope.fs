// abstraction-provenance: {"artifact_sha256": "c65dd75c9b1a26e0f5a8603f6926ea62b689d39c61a1b725328d56c185c1bbd8", "source_sha256": "03602fb41765aad7878e52af85d1c4c5a8d1d8a752b53a46602deb38e8783f73", "target_language": "fsharp"}
// check-pairing-account-scope.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-pairing-account-scope.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Text.RegularExpressions
open FSharp.Compiler.Syntax
open FSharp.Compiler.SyntaxTrivia
open FSharp.Compiler.Text

type Violation = {
    Path: string
    Line: int
    Reason: string
}

let isUndefinedLikeExpression (node: SynExpr) =
    match node with
    | SynExpr.Ident ident when ident.idText = "undefined" -> true
    | SynExpr.Const (SynConst.Unit, _) -> true
    | _ -> false

let hasRequiredAccountIdProperty (node: SynExpr) =
    match node with
    | SynExpr.Record (copyInfo, fields, _, _) ->
        fields
        |> List.exists (fun (field: RecordField) ->
            match field.FieldId with
            | FieldId.FieldName fieldName ->
                fieldName.idText = "accountId" &&
                not (isUndefinedLikeExpression field.Expr)
            | _ -> false
        )
    | _ -> false

let rec findCallExpressions (node: SynExpr) acc =
    let acc = 
        match node with
        | SynExpr.App (_, _, SynExpr.Ident ident, args, _) ->
            match ident.idText with
            | "readChannelAllowFromStore" ->
                if List.length args < 3 || isUndefinedLikeExpression (List.item 2 args) then
                    ("readChannelAllowFromStore call must pass explicit accountId as 3rd arg") :: acc
                else
                    acc
            | "readLegacyChannelAllowFromStore" | "readLegacyChannelAllowFromStoreSync" ->
                ($"{ident.idText} is legacy-only; use account-scoped readChannelAllowFromStore* APIs") :: acc
            | "upsertChannelPairingRequest" ->
                match args with
                | firstArg :: _ ->
                    if not (hasRequiredAccountIdProperty firstArg) then
                        ("upsertChannelPairingRequest call must include accountId in params") :: acc
                    else
                        acc
                | [] ->
                    ("upsertChannelPairingRequest call must include accountId in params") :: acc
            | _ -> acc
        | _ -> acc
    
    // Recursively traverse child expressions
    match node with
    | SynExpr.Sequential (_, _, e1, e2, _) ->
        findCallExpressions e1 acc |> findCallExpressions e2
    | SynExpr.IfThenElse (e1, e2, e3, _, _, _, _) ->
        acc |> findCallExpressions e1 |> findCallExpressions e2 |> findCallExpressions e3
    | SynExpr.LetOrUse (_, bindings, e, _) ->
        let acc = bindings |> List.fold (fun acc binding ->
            match binding with
            | Binding.Binding (_, _, _, _, _, _, _, e, _, _, _, _) -> findCallExpressions e acc
        ) acc
        findCallExpressions e acc
    | SynExpr.App (_, _, f, args, _) ->
        acc |> findCallExpressions f |> List.fold (fun acc arg -> findCallExpressions arg acc) args
    | _ -> acc

let findViolations (content: string) (filePath: string) =
    let violations = ResizeArray<Violation>()
    
    try
        // This is a simplified approach since we don't have direct access to TypeScript AST in F#
        // We'll parse the file content and look for patterns
        
        let lines = content.Split('\n')
        
        for i = 0 to lines.Length - 1 do
            let line = lines.[i]
            
            // Check for readChannelAllowFromStore without accountId
            if line.Contains("readChannelAllowFromStore") && not (line.Contains("accountId")) then
                violations.Add({
                    Path = filePath
                    Line = i + 1
                    Reason = "readChannelAllowFromStore call must pass explicit accountId as 3rd arg"
                })
                
            // Check for legacy functions
            if line.Contains("readLegacyChannelAllowFromStore") then
                violations.Add({
                    Path = filePath
                    Line = i + 1
                    Reason = "readLegacyChannelAllowFromStore is legacy-only; use account-scoped readChannelAllowFromStore* APIs"
                })
                
            if line.Contains("readLegacyChannelAllowFromStoreSync") then
                violations.Add({
                    Path = filePath
                    Line = i + 1
                    Reason = "readLegacyChannelAllowFromStoreSync is legacy-only; use account-scoped readChannelAllowFromStore* APIs"
                })
                
            // Check for upsertChannelPairingRequest without accountId
            if line.Contains("upsertChannelPairingRequest") && not (line.Contains("accountId")) then
                violations.Add({
                    Path = filePath
                    Line = i + 1
                    Reason = "upsertChannelPairingRequest call must include accountId in params"
                })
    with
    | ex -> 
        Console.Error.WriteLine($"Error processing file {filePath}: {ex.Message}")
    
    violations |> Seq.toList

let collectFileViolations (sourceRoots: string list) (repoRoot: string) =
    async {
        let violations = ResizeArray<Violation>()
        
        for sourceRoot in sourceRoots do
            let fullPath = Path.Combine(repoRoot, sourceRoot)
            if Directory.Exists(fullPath) then
                let files = Directory.GetFiles(fullPath, "*.fs", SearchOption.AllDirectories)
                for file in files do
                    let content = File.ReadAllText(file)
                    let fileViolations = findViolations content file
                    violations.AddRange(fileViolations)
                    
        return violations |> Seq.toList
    }

let main () =
    async {
        // In a real implementation, you would need to properly set these paths
        let sourceRoots = ["src"]  // Placeholder - should be determined from context
        let repoRoot = Directory.GetCurrentDirectory()  // Placeholder - should be determined from context
        
        let! violations = collectFileViolations sourceRoots repoRoot
        
        if List.isEmpty violations then
            return 0
        else
            Console.Error.WriteLine("Found unscoped pairing-store calls:")
            for violation in violations do
                Console.Error.WriteLine($"- {violation.Path}:{violation.Line} ({violation.Reason})")
            return 1
    }

[<EntryPoint>]
let entryPoint argv =
    let result = main () |> Async.RunSynchronously
    Environment.ExitCode <- result
    result
