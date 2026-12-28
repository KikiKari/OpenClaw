// abstraction-provenance: {"artifact_sha256": "ed26fb388eeafbabc2994694792025cf9ed811ea3d2516a5c643250267675d38", "source_sha256": "93e1e350c08c71489b328814af093df5f792feb11f06aa197f388bdf9cdc333a", "target_language": "fsharp"}
// record-shared.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/record-shared.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

module RecordShared

let rec private isFSharpFunctionType (t: System.Type) =
    if isNull t then
        false
    elif t.IsGenericType && t.GetGenericTypeDefinition() = typedefof<Microsoft.FSharp.Core.FSharpFunc<_, _>> then
        true
    else
        isFSharpFunctionType t.BaseType

let private isFSharpFunction (value: obj) =
    isFSharpFunctionType (value.GetType())

let isRecord (value: obj) : bool =
    not (isNull value)
    && not (value :? System.Array)
    && not (value :? System.Delegate)
    && not (value :? string)
    && not (value.GetType().IsValueType)
    && not (isFSharpFunction value)

let trimString (value: obj) : string =
    match value with
    | :? string as s -> s.Trim()
    | _ -> ""
