#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "8c41c3c9d0f39ee7778ed5917b6ab6c20b12a4b4af86783b58108467f370709d", "source_sha256": "01865e120d0e52b50fea21a5f976ac63af413e6829f861a5d31d7898bd4dbaf4", "target_language": "tcl"}
# optimize-media.mjs — portiert nach tcl
# Quelle: javascript, Onboarding@main:scripts/optimize-media.mjs
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

# Erzeugt WebP- und AVIF-Derivate aller PNG-Dateien in ../public/media/.

set scriptDir [file dirname [file normalize [info script]]]
set directory [file normalize [file join $scriptDir .. public media]]

# Konverter-Werkzeug ermitteln (ImageMagick 7 "magick" oder 6 "convert").
set magick ""
foreach candidate {magick convert} {
    if {[auto_execok $candidate] ne ""} {
        set magick $candidate
        break
    }
}
if {$magick eq ""} {
    puts stderr "ImageMagick (magick/convert) wurde nicht gefunden."
    exit 1
}

# Ein einzelnes Derivat erzeugen; Fehler werden gemeldet, aber nicht abgebrochen.
proc erzeugeDerivat {tool input output quality} {
    set cmd [list $tool $input -quality $quality $output]
    if {[catch {exec {*}$cmd 2>@1} err]} {
        puts stderr "Fehler bei $tool für $input: $err"
        return 0
    }
    return 1
}

set pngFiles [glob -nocomplain -directory $directory -types f *.png]
foreach source $pngFiles {
    set stem [file rootname [file tail $source]]
    set webp [file join $directory $stem.webp]
    set avif [file join $directory $stem.avif]
    erzeugeDerivat $magick $source $webp 84
    erzeugeDerivat $magick $source $avif 58
}
puts "WebP- und AVIF-Derivate erzeugt."
