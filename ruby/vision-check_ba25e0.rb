#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "e7cdac8415f1cfa65864534ee5acf7030162726d60fed70179f945150845bd9c", "source_sha256": "ba25e0062f053531eb81db51a723bac0eba81b1baba5991a6851f1aeb7114dd7", "target_language": "ruby"}
# vision-check.html — portiert nach ruby
# Quelle: html, Manager: vision-check.html
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

# Liest das HTML-Dokument neben diesem Generator und schreibt es in den
# über den ersten Parameter angegebenen Zielpfad.
require "fileutils"

unless ARGV.length == 1
  warn "Verwendung: #{$PROGRAM_NAME} ZIELDATEI"
  exit 1
end

source_path = File.join(__dir__, "vision-check.html")
unless File.file?(source_path)
  warn "Quelldatei nicht gefunden: #{source_path}"
  exit 1
end

output_path = File.expand_path(ARGV.fetch(0))
FileUtils.mkdir_p(File.dirname(output_path))
File.binwrite(output_path, File.binread(source_path))
