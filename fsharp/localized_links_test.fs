// abstraction-provenance: {"artifact_sha256": "e5c3e61cae575a43340d8cd1c07dea2af0af418ba08619163129018319e38764", "source_sha256": "b20b41ec3fc5863c89ad9e4e31bd038e66fa9cec0e82e23b3fde17f0d60e8109", "target_language": "fsharp"}
// localized_links_test.go — portiert nach fsharp
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/localized_links_test.go
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

module LocalizedLinksTest

open System
open System.IO
open Xunit
open LocalizedLinks

let private tempDir () =
    let path =
        Path.Combine(
            Path.GetTempPath(),
            "localized-links-test-" + Guid.NewGuid().ToString("N")
        )

    Directory.CreateDirectory(path) |> ignore
    path

let private writeFile (path: string) (content: string) =
    let dir = Path.GetDirectoryName(path)

    if not (String.IsNullOrEmpty(dir)) then
        Directory.CreateDirectory(dir) |> ignore

    File.WriteAllText(path, content)

let private setupDocsTree () =
    let root = tempDir ()

    writeFile
        (Path.Combine(root, "docs.json"))
        """{
  "redirects": [
    { "source": "/sandboxing", "destination": "/gateway/sandboxing" }
  ]
}"""

    let files =
        [
            ("index.md", "# Home\n")
            ("channels/troubleshooting.md", "# Troubleshooting\n")
            ("gateway/configuration.md", "# Config\n")
            ("gateway/sandboxing.md", "# Sandboxing\n")
            ("security/formal-verification.md", "---\npermalink: /security/formal-verification/\n---\n\n# Formal verification\n")
            ("help/faq.md", "# FAQ\n")
            ("zh-CN/index.md", "# Home\n")
            ("zh-CN/channels/troubleshooting.md", "# Troubleshooting\n")
            ("zh-CN/gateway/configuration.md", "# Config\n")
            ("zh-CN/gateway/sandboxing.md", "# Sandboxing\n")
            ("zh-CN/security/formal-verification.md", "---\npermalink: /security/formal-verification/\n---\n\n# Formal verification\n")
            ("ja-JP/index.md", "# Home\n")
        ]

    for (relPath, content) in files do
        writeFile (Path.Combine(root, relPath)) content

    root

[<Fact>]
let TestLocalizeBodyLinks () =
    let root = setupDocsTree ()

    try
        let routes =
            match loadRouteIndex root "zh-CN" with
            | Ok routes -> routes
            | Error err -> failwithf "loadRouteIndex failed: %A" err

        let tests =
            [
                { Name = "markdown link"
                  Input = "See [Config](/gateway/configuration)."
                  Want = "See [Config](/zh-CN/gateway/configuration)." }

                { Name = "href attribute"
                  Input = """<Card href="/gateway/configuration" title="Config" />"""
                  Want = """<Card href="/zh-CN/gateway/configuration" title="Config" />""" }

                { Name = "redirect source resolves to canonical localized page"
                  Input = "See [Sandbox](/sandboxing)."
                  Want = "See [Sandbox](/zh-CN/gateway/sandboxing)." }

                { Name = "fragment is preserved"
                  Input = "See [Hooks](/gateway/configuration#hooks)."
                  Want = "See [Hooks](/zh-CN/gateway/configuration#hooks)." }

                { Name = "images stay unchanged"
                  Input = "![Diagram](/images/diagram.svg)"
                  Want = "![Diagram](/images/diagram.svg)" }

                { Name = "already localized stays unchanged"
                  Input = "See [Config](/zh-CN/gateway/configuration)."
                  Want = "See [Config](/zh-CN/gateway/configuration)." }

                { Name = "missing localized page stays unchanged"
                  Input = "See [FAQ](/help/faq)."
                  Want = "See [FAQ](/help/faq)." }

                { Name = "permalink route localizes"
                  Input = "See [Formal verification](/security/formal-verification)."
                  Want = "See [Formal verification](/zh-CN/security/formal-verification)." }

                { Name = "inline code stays unchanged"
                  Input =
                    "Use `[Config](/gateway/configuration)` in examples.\n\n"
                    + "See [Config](/gateway/configuration)."
                  Want =
                    "Use `[Config](/gateway/configuration)` in examples.\n\n"
                    + "See [Config](/zh-CN/gateway/configuration)." }

                { Name = "fenced code block stays unchanged"
                  Input =
                    "```md\n[Config](/gateway/configuration)\n```\n\n"
                    + "See [Config](/gateway/configuration)."
                  Want =
                    "```md\n[Config](/gateway/configuration)\n```\n\n"
                    + "See [Config](/zh-CN/gateway/configuration)." }

                { Name = "inline code does not swallow later paragraphs"
                  Input =
                    String.concat
                        "\n"
                        [
                            "Use `channels.matrix.accounts` and `name`."
                            ""
                            "See [Config](/gateway/configuration)."
                            ""
                            "Then review [Troubleshooting](/channels/troubleshooting)."
                        ]
                  Want =
                    String.concat
                        "\n"
                        [
                            "Use `channels.matrix.accounts` and `name`."
                            ""
                            "See [Config](/zh-CN/gateway/configuration)."
                            ""
                            "Then review [Troubleshooting](/zh-CN/channels/troubleshooting)."
                        ] }

                { Name = "indented fenced code block does not swallow later paragraphs"
                  Input =
                    String.concat
                        "\n"
                        [
                            "1. Setup:"
                            ""
                            "   ```bash"
                            "   echo hi"
                            "   ```"
                            ""
                            "Use `channels.matrix.accounts` and `name`."
                            ""
                            "For triage: [/channels/troubleshooting](/channels/troubleshooting)."
                            "See [Config](/gateway/configuration)."
                        ]
                  Want =
                    String.concat
                        "\n"
                        [
                            "1. Setup:"
                            ""
                            "   ```bash"
                            "   echo hi"
                            "   ```"
                            ""
                            "Use `channels.matrix.accounts` and `name`."
                            ""
                            "For triage: [/channels/troubleshooting](/zh-CN/channels/troubleshooting)."
                            "See [Config](/zh-CN/gateway/configuration)."
                        ] }
            ]

        for tt in tests do
            let got = routes.LocalizeBodyLinks tt.Input

            if got <> tt.Want then
                failwithf "unexpected rewrite\nwant: %A\ngot:  %A" tt.Want got
    finally
        try
            Directory.Delete(root, true)
        with
        | _ -> ()
