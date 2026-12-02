#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "37861c04971edaae859a8698b7f2c2c6a378adc363c4fcad832f60a89aab35f0", "source_sha256": "b57d840ae8f4e93873b629fba6fcf02bb0383bc628d421377cbb58e477d44a7e", "target_language": "tcl"}
# build.mjs — portiert nach tcl
# Quelle: javascript, OpenClaw@gateway1:.web/build.mjs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Tcl does not have built-in async/await or Promises,
# so we use synchronous file operations instead.

# Read the README.md file
if {[catch {open "README.md" r} fd]} {
    error "Could not open README.md: $fd"
}
set readme [read $fd]
close $fd

# Escape function to convert special characters to HTML entities
proc escape {text} {
    set text [string map {& &amp;} $text]
    set text [string map {< &lt;} $text]
    set text [string map {> &gt;} $text]
    set text [string map {" &quot;} $text]
    set text [string map {' &#39;} $text]
    return $text
}

# Generate the HTML content
set html "<!doctype html>
<html lang=\"de\">
<head>
  <meta charset=\"utf-8\">
  <meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">
  <title>OpenClaw · Gateway 1</title>
  <style>
    body{font:16px/1.6 system-ui,sans-serif;background:#0b1422;color:#e9eef7;margin:0}
    main{max-width:1000px;margin:auto;padding:2rem}
    nav{display:flex;gap:1rem;flex-wrap:wrap}
    a{color:#8ee6da}
    pre{white-space:pre-wrap;overflow-wrap:anywhere;font:inherit;background:#142238;border:1px solid #304158;border-radius:8px;padding:1.5rem}
  </style>
</head>
<body><main>
  <h1>OpenClaw · Gateway 1</h1>
  <nav aria-label=\"Branches\">
    <a href=\"https://github.com/KikiKari/OpenClaw/tree/main\">main</a>
    <a href=\"https://github.com/KikiKari/OpenClaw/tree/gateway1\">gateway1</a>
    <a href=\"https://github.com/KikiKari/OpenClaw/tree/gateway1-abstractions\">gateway1-abstractions</a>
  </nav>
  <h2>README</h2><pre>[escape $readme]</pre>
</main></body></html>"

# Create dist directory if it doesn't exist
file mkdir "dist"

# Write the HTML content to dist/index.html
if {[catch {open "dist/index.html" w} fd]} {
    error "Could not create dist/index.html: $fd"
}
puts -nonewline $fd $html
close $fd
