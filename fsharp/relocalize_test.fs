// abstraction-provenance: {"artifact_sha256": "9918cf7d14ca773aa0005e00dc628fa23795109d06d0e692adb753345a7dd38f", "source_sha256": "0ea8eb8a8b99710853b26300ab5929582995da3d28a8c027c201b8c2daca6811", "target_language": "fsharp"}
// relocalize_test.go — portiert nach fsharp
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/relocalize_test.go
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open Xunit

let private createTempDirectory () =
    let path = Path.Combine(Path.GetTempPath(), Guid.NewGuid().ToString("N"))
    Directory.CreateDirectory(path) |> ignore
    path

let private writeFile (path: string) (contents: string) =
    let directory = Path.GetDirectoryName(path)
    if not (String.IsNullOrEmpty(directory)) then
        Directory.CreateDirectory(directory) |> ignore
    File.WriteAllText(path, contents)

let private mustReadFile (path: string) =
    File.ReadAllText(path)

let private containsLine (text: string) (want: string) =
    text.Split('\n') |> Array.exists (fun line -> line = want)

let private stringsJoin (lines: string list) =
    String.Join("\n", lines)

let private assertPostprocessSucceeded docsRoot lang paths =
    match postprocessLocalizedDocs docsRoot lang paths with
    | Ok () -> ()
    | Error error -> failwithf "postprocessLocalizedDocs failed: %A" error

[<Fact>]
let ``PostprocessLocalizedDocs fixes stale links after later pages exist`` () =
    let docsRoot = createTempDirectory ()
    writeFile (Path.Combine(docsRoot, "docs.json")) """{"redirects":[]}"""
    writeFile (Path.Combine(docsRoot, "gateway", "index.md")) "# Gateway\n"
    writeFile (Path.Combine(docsRoot, "gateway", "troubleshooting.md")) "# Troubleshooting\n"
    let indexPath = Path.Combine(docsRoot, "zh-CN", "gateway", "index.md")
    let troubleshootingPath = Path.Combine(docsRoot, "zh-CN", "gateway", "troubleshooting.md")

    writeFile indexPath (stringsJoin [
        "---"
        "title: 网关"
        "x-i18n:"
        "  source_hash: test"
        "---"
        ""
        "See [Troubleshooting](/gateway/troubleshooting)."
    ])
    writeFile troubleshootingPath (stringsJoin [
        "---"
        "title: 故障排除"
        "x-i18n:"
        "  source_hash: test"
        "---"
        ""
        "# 故障排除"
    ])

    assertPostprocessSucceeded docsRoot "zh-CN" [ indexPath; troubleshootingPath ]

    let got = mustReadFile indexPath
    Assert.True(
        got.Contains("---\ntitle: 网关\nx-i18n:\n  source_hash: test\n---\n\n"),
        sprintf "front matter corrupted after rewrite:\n%s" got
    )
    let want = "See [Troubleshooting](/zh-CN/gateway/troubleshooting)."
    Assert.True(containsLine got want, sprintf "expected rewritten localized link %A in output:\n%s" want got)

[<Theory>]
[<InlineData("zh-CN", "网关", "/zh-CN")>]
[<InlineData("ja-JP", "ゲートウェイ", "/ja-JP")>]
let ``PostprocessLocalizedDocs rewrites published page links for each locale`` lang title wantPrefix =
    let docsRoot = createTempDirectory ()
    writeFile (Path.Combine(docsRoot, "docs.json")) """{"redirects":[]}"""
    writeFile (Path.Combine(docsRoot, "gateway", "index.md")) "# Gateway\n"
    writeFile (Path.Combine(docsRoot, "gateway", "troubleshooting.md")) "# Troubleshooting\n"
    writeFile (Path.Combine(docsRoot, "providers", "example-provider.md")) "# Example provider\n"
    writeFile (Path.Combine(docsRoot, lang, "gateway", "troubleshooting.md")) "# Localized troubleshooting\n"
    writeFile (Path.Combine(docsRoot, lang, "providers", "example-provider.md")) "# Localized example provider\n"

    let pagePath = Path.Combine(docsRoot, lang, "gateway", "index.md")
    writeFile pagePath (stringsJoin [
        "---"
        "title: " + title
        "x-i18n:"
        "  source_hash: test"
        "---"
        ""
        "See [Troubleshooting](/gateway/troubleshooting)."
        ""
        "See [Example provider](/providers/example-provider)."
        ""
        """<Card href="/gateway/troubleshooting" title="Troubleshooting" />"""
        "<Card href=\"" + wantPrefix + "/providers/example-provider\" title=\"Example provider\" />"
    ])

    assertPostprocessSucceeded docsRoot lang [ pagePath ]

    let got = mustReadFile pagePath
    let expectedLinks = [
        "See [Troubleshooting](" + wantPrefix + "/gateway/troubleshooting)."
        "See [Example provider](" + wantPrefix + "/providers/example-provider)."
        "<Card href=\"" + wantPrefix + "/gateway/troubleshooting\" title=\"Troubleshooting\" />"
        "<Card href=\"" + wantPrefix + "/providers/example-provider\" title=\"Example provider\" />"
    ]

    for want in expectedLinks do
        Assert.True(containsLine got want, sprintf "expected rewritten link %A in output:\n%s" want got)

[<Fact>]
let ``PostprocessLocalizedDocs only touches scoped files`` () =
    let docsRoot = createTempDirectory ()
    writeFile (Path.Combine(docsRoot, "docs.json")) """{"redirects":[]}"""
    writeFile (Path.Combine(docsRoot, "gateway", "troubleshooting.md")) "# Troubleshooting\n"
    writeFile (Path.Combine(docsRoot, "zh-CN", "gateway", "troubleshooting.md")) "# 故障排除\n"

    let scopedPath = Path.Combine(docsRoot, "zh-CN", "gateway", "index.md")
    let unscopedPath = Path.Combine(docsRoot, "zh-CN", "help", "index.md")

    writeFile scopedPath (stringsJoin [
        "---"
        "title: 网关"
        "---"
        ""
        "See [Troubleshooting](/gateway/troubleshooting)."
    ])
    writeFile unscopedPath (stringsJoin [
        "---"
        "title: 帮助"
        "---"
        ""
        "See [Troubleshooting](/gateway/troubleshooting)."
    ])

    let beforeUnscoped = mustReadFile unscopedPath
    assertPostprocessSucceeded docsRoot "zh-CN" [ scopedPath ]

    let gotScoped = mustReadFile scopedPath
    Assert.True(
        containsLine gotScoped "See [Troubleshooting](/zh-CN/gateway/troubleshooting).",
        sprintf "expected scoped file rewrite, got:\n%s" gotScoped
    )

    let afterUnscoped = mustReadFile unscopedPath
    Assert.Equal(beforeUnscoped, afterUnscoped)

[<Fact>]
let ``PostprocessLocalizedDocs continues after unchanged file`` () =
    let docsRoot = createTempDirectory ()
    writeFile (Path.Combine(docsRoot, "docs.json")) """{"redirects":[]}"""
    writeFile (Path.Combine(docsRoot, "gateway", "troubleshooting.md")) "# Troubleshooting\n"
    writeFile (Path.Combine(docsRoot, "zh-CN", "gateway", "troubleshooting.md")) "# 故障排除\n"

    let unchangedPath = Path.Combine(docsRoot, "zh-CN", "gateway", "already-localized.md")
    let needsRewritePath = Path.Combine(docsRoot, "zh-CN", "gateway", "index.md")

    writeFile unchangedPath (stringsJoin [
        "---"
        "title: 已本地化"
        "---"
        ""
        "See [Troubleshooting](/zh-CN/gateway/troubleshooting)."
    ])
    writeFile needsRewritePath (stringsJoin [
        "---"
        "title: 网关"
        "---"
        ""
        "See [Troubleshooting](/gateway/troubleshooting)."
    ])

    assertPostprocessSucceeded docsRoot "zh-CN" [ unchangedPath; needsRewritePath ]

    let got = mustReadFile needsRewritePath
    Assert.True(
        containsLine got "See [Troubleshooting](/zh-CN/gateway/troubleshooting).",
        sprintf "expected later file rewrite after unchanged file, got:\n%s" got
    )
