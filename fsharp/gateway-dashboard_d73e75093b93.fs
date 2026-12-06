// abstraction-provenance: {"artifact_sha256": "fb2c79ac0f81f64d0d69e2053c28ad37f5b4822852ac03b8805f78e3879f8978", "source_sha256": "ea0eb33b2baa2fe609d171d70b4b6f712df52229f647c3ac02833fc01d629d35", "target_language": "fsharp"}
// gateway-dashboard.html — portiert nach fsharp
// Quelle: html, OpenClaw@main:examples/gateway-dashboard.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Text

type HtmlNode =
    | Element of tag: string * attrs: (string * string) list * children: HtmlNode list
    | Text of string
    | Raw of string

let el tag attrs children = Element(tag, attrs, children)
let text value = Text value
let raw value = Raw value

let voidTags = set [ "meta"; "link"; "br"; "img"; "input"; "hr" ]

let escape (s: string) =
    s.Replace("&", "&amp;").Replace("<", "&lt;").Replace(">", "&gt;").Replace("\"", "&quot;")

let renderAttrs (attrs: (string * string) list) =
    attrs
    |> List.map (fun (name, value) -> sprintf " %s=\"%s\"" name (escape value))
    |> String.concat ""

let rec renderNode (indent: int) (node: HtmlNode) : string =
    let pad = String(' ', indent * 2)
    match node with
    | Text value -> pad + escape value
    | Raw value ->
        value.Split('\n')
        |> Array.map (fun line -> if line = "" then "" else pad + line)
        |> String.concat "\n"
    | Element(tag, attrs, children) ->
        let renderedAttrs = renderAttrs attrs
        if Set.contains tag voidTags then
            sprintf "%s<%s%s>" pad tag renderedAttrs
        else
            match children with
            | [] -> sprintf "%s<%s%s></%s>" pad tag renderedAttrs tag
            | [ Text value ] -> sprintf "%s<%s%s>%s</%s>" pad tag renderedAttrs (escape value) tag
            | _ ->
                let inner =
                    children
                    |> List.map (renderNode (indent + 1))
                    |> String.concat "\n"
                sprintf "%s<%s%s>\n%s\n%s</%s>" pad tag renderedAttrs inner pad tag

let scriptJs = """const GATEWAY_URL = window.OPENCLAW_URL || "http://localhost:8080";

async function pollStatus() {
  try {
    const res = await fetch(`${GATEWAY_URL}/health`);
    const ok = res.ok;
    document.getElementById("cluster-status").textContent = ok ? "Online" : "Degraded";
    document.getElementById("cluster-status").className = `badge ${ok ? "ok" : "warn"}`;
    document.querySelectorAll(".status-dot").forEach(d => d.className = `status-dot ${ok ? "green" : "red"}`);
  } catch {
    document.getElementById("cluster-status").textContent = "Offline";
    document.getElementById("cluster-status").className = "badge error";
  }
}

pollStatus();
setInterval(pollStatus, 5000);"""

let document =
    el "html" [ "lang", "en" ] [
        el "head" [] [
            el "meta" [ "charset", "UTF-8" ] []
            el "meta" [ "name", "viewport"; "content", "width=device-width, initial-scale=1.0" ] []
            el "title" [] [ text "OpenClaw — Gateway Dashboard" ]
            el "link" [ "rel", "stylesheet"; "href", "gateway-styles.css" ] []
        ]
        el "body" [] [
            el "header" [] [
                el "h1" [] [ text "OpenClaw Cluster" ]
                el "span" [ "id", "cluster-status"; "class", "badge" ] [ text "Checking..." ]
            ]
            el "main" [] [
                el "section" [ "class", "grid" ] [
                    el "div" [ "class", "card"; "id", "gw1" ] [
                        el "h2" [] [ text "Gateway 1" ]
                        el "p" [ "class", "endpoint" ] [ text "gateway1.openclaw.internal" ]
                        el "div" [ "class", "status-dot" ] []
                    ]
                    el "div" [ "class", "card"; "id", "gw2" ] [
                        el "h2" [] [ text "Gateway 2" ]
                        el "p" [ "class", "endpoint" ] [ text "gateway2.openclaw.internal" ]
                        el "div" [ "class", "status-dot" ] []
                    ]
                ]
                el "section" [ "class", "metrics" ] [
                    el "h2" [] [ text "Node Metrics" ]
                    el "table" [] [
                        el "thead" [] [
                            el "tr" [] [
                                el "th" [] [ text "Node" ]
                                el "th" [] [ text "Latency" ]
                                el "th" [] [ text "Requests" ]
                                el "th" [] [ text "Status" ]
                            ]
                        ]
                        el "tbody" [ "id", "metrics-body" ] [
                            el "tr" [] [
                                el "td" [ "colspan", "4" ] [ text "Loading..." ]
                            ]
                        ]
                    ]
                ]
            ]
            el "script" [] [ raw scriptJs ]
        ]
    ]

[<EntryPoint>]
let main argv =
    if argv.Length < 1 then
        eprintfn "Usage: gateway-dashboard <output-file>"
        1
    else
        let path = argv.[0]
        let builder = StringBuilder()
        builder.AppendLine("<!DOCTYPE html>") |> ignore
        builder.AppendLine(renderNode 0 document) |> ignore
        File.WriteAllText(path, builder.ToString(), UTF8Encoding(false))
        0
