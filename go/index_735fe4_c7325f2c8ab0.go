// abstraction-provenance: {"artifact_sha256": "2ad62c1052c7969d921f67d90be1a7e6465cab013804327f6971259fa1ae6b67", "source_sha256": "735fe4b2c74b10f265f715cd4e85d574f46a7132d2e592703b5e712888470105", "target_language": "go"}
// index.html — portiert nach go
// Quelle: html, OpenClaw@main:index.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

//usr/bin/env go run "$0" "$@"; exit $?
package main

import (
	"html/template"
	"log"
	"os"
)

const indexHTML = `<!DOCTYPE html>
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

      To begin the development, run ` + "`npm start`" + ` or ` + "`yarn start`" + `.
      To create a production bundle, use ` + "`npm run build`" + ` or ` + "`yarn build`" + `.
    -->
  </body>
  <script type="module" src="/src/index.jsx"></script>
</html>
`

func main() {
	if len(os.Args) != 2 {
		log.Fatalf("Usage: %s <output-file>", os.Args[0])
	}
	outPath := os.Args[1]

	tmpl, err := template.New("index").Parse(indexHTML)
	if err != nil {
		log.Fatalf("parse template: %v", err)
	}

	f, err := os.Create(outPath)
	if err != nil {
		log.Fatalf("create output file: %v", err)
	}
	defer f.Close()

	if err := tmpl.Execute(f, nil); err != nil {
		log.Fatalf("execute template: %v", err)
	}
}
