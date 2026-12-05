#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "cae83630431bc29c0e29f4739a6d791e06267f109ecd28fec0f502643ee238db", "source_sha256": "735fe4b2c74b10f265f715cd4e85d574f46a7132d2e592703b5e712888470105", "target_language": "tcl"}
# index.html — portiert nach tcl
# Quelle: html, OpenClaw@main:index.html
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

# Generate an HTML file for OpenClaw project
# Usage: ./generate_html.tcl output_file.html

proc generate_html {} {
    set html {
<!DOCTYPE html>
<html lang="de">
  <head>
    <meta charset="utf-8" />
    <link rel="icon" href="/favicon.ico" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <meta name="theme-color" content="#0b1020" />
    <meta
      name="description"
      content="OpenClaw Startseite für Repository, Dokumentation und Frontend-Branch."
    />
    <link rel="apple-touch-icon" href="/logo192.png" />
    <!--
      manifest.json provides metadata used when your web app is installed on a
      user's mobile device or desktop. See https://developers.google.com/web/fundamentals/web-app-manifest/
    -->
    <link rel="manifest" href="/manifest.json" />
    <title>OpenClaw</title>
  </head>
  <body>
    <noscript>You need to enable JavaScript to run this app.</noscript>
    <div id="root"></div>
    <!--
      This HTML file is a template.
      If you open it directly in the browser, you will see an empty page.

      You can add webfonts, meta tags, or analytics to this file.
      The build step will place the bundled scripts into the <body> tag.

      To begin the development, run `npm start` or `yarn start`.
      To create a production bundle, use `npm run build` or `yarn build`.
    -->
  </body>
  <script type="module" src="/src/index.jsx"></script>
</html>
}
    return $html
}

# Main execution
if {$argc != 1} {
    puts stderr "Usage: $argv0 output_file.html"
    exit 1
}

set outputFile [lindex $argv 0]
set htmlContent [generate_html]

if {[catch {open $outputFile w} fid]} {
    puts stderr "Error opening file '$outputFile' for writing: $fid"
    exit 1
}

puts -nonewline $fid $htmlContent
close $fid
