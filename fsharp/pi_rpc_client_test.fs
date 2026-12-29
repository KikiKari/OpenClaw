// abstraction-provenance: {"artifact_sha256": "1591bd7f9dc9931cf07d9289b4a3d493067a00041e285e0038a57d27b979f967", "source_sha256": "b41b7a771679a23287bf3404a971e1b9ac0e0f888f011d01eec96f5bcae75aab", "target_language": "fsharp"}
// pi_rpc_client_test.go — portiert nach fsharp
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/pi_rpc_client_test.go
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

module PiRpcClientTests

open System.Text
open Xunit
open PiRpcClient

[<Fact>]
let TestExtractTranslationResultIncludesStopReasonAndPreview () =
    let raw =
        Encoding.UTF8.GetBytes
            """{
        "type":"agent_end",
        "messages":[
            {
                "role":"assistant",
                "stopReason":"terminated",
                "content":[
                    {"type":"text","text":"provider disconnected while streaming the translation chunk"}
                ]
            }
        ]
    }"""

    let message =
        match extractTranslationResult raw with
        | Ok _ -> failwith "expected error"
        | Error message -> message

    for want in
        [ "pi error:"
          "stopReason=terminated"
          "assistant=provider disconnected while streaming the translation chunk" ] do
        if not (message.Contains want) then
            failwith $"expected \"%s{want}\" in error, got \"%s{message}\""

[<Fact>]
let TestPreviewPiAssistantTextTruncatesAndFlattensWhitespace () =
    let input = "line one\n\nline   two\tline three " + String.replicate 200 "x"
    let preview = previewPiAssistantText input
    if preview.Contains "\n" then
        failwith $"expected flattened whitespace, got \"%s{preview}\""
    if not (preview.StartsWith "line one line two line three ") then
        failwith $"unexpected preview prefix: \"%s{preview}\""
    if not (preview.EndsWith "...") then
        failwith $"expected truncation suffix, got \"%s{preview}\""

[<Fact>]
let TestExtractTranslationResultReturnsPiErrorBeforeDecodingStructuredErrorContent () =
    let raw =
        Encoding.UTF8.GetBytes
            """{
        "type":"agent_end",
        "messages":[
            {
                "role":"assistant",
                "stopReason":"terminated",
                "content":{"type":"error","message":"provider disconnected"}
            }
        ]
    }"""

    let message =
        match extractTranslationResult raw with
        | Ok _ -> failwith "expected error"
        | Error message -> message

    if not (message.Contains "pi error:") then
        failwith $"expected normalized pi error, got \"%s{message}\""
    if not (message.Contains "stopReason=terminated") then
        failwith $"expected stopReason in error, got \"%s{message}\""
    if message.Contains "cannot unmarshal" then
        failwith $"expected terminal pi error before decode failure, got \"%s{message}\""
