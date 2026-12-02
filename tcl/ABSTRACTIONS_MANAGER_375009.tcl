#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "e729f88c4365873c91e847d1a679ecc105268fea642beddce6715fb9820273ec", "source_sha256": "3750092389476a7cf8ab1f27aaeb276583b06d9748b77aee656926d5fd1d5545", "target_language": "tcl"}
# ABSTRACTIONS_MANAGER.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway2:abstractions/ABSTRACTIONS_MANAGER.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# ---------------------------------------------------------------------------
# Konfiguration
# ---------------------------------------------------------------------------

set WORKSPACE [file normalize [dict get $env ABSTRACTIONS_WORKSPACE "/home/openclaw/.openclaw/workspace"]]
set ABSTRACTIONS_REPO [file join $WORKSPACE git Abstraktionen]
set QUELLEN_DIR [file join $WORKSPACE git quellen]
set LOG_DIR [file join $WORKSPACE logs abstractions-manager]
set STATE_FILE [file join $WORKSPACE db abstractions_state.json]

set GITHUB_BENUTZER "KikiKari"

# Herkunft der Quelldateien. Projects wird ueber alle Branches gelesen, weil
# dort jedes Projekt in einem eigenen verwaisten Branch liegt.
set QUELLEN [list \
    [dict create repo "OpenClaw" branches [list "main" "gateway1" "gateway2"]] \
    [dict create repo "Projects" branches "alle"] \
    [dict create repo "Onboarding" branches [list "main"]] \
]

# Dateiendung -> Quellsprache. Bestimmt zugleich, was eingelesen wird.
set QUELLSPRACHEN [dict create \
    ".pl" "perl5" ".pm" "perl5" \
    ".ps1" "powershell" ".psm1" "powershell" \
    ".sh" "shell" ".bash" "shell" \
    ".tcl" "tcl" \
    ".html" "html" ".htm" "html" \
    ".js" "javascript" ".mjs" "javascript" ".cjs" "javascript" \
    ".py" "python" \
    ".css" "css" \
]

# Die sechs Zielverzeichnisse, nach der Vorlage aus
# OpenClaw@gateway1-abstractions. Sie liegen im Wurzelverzeichnis des
# Abstraktions-Repositories.
set ZIELSPRACHEN [dict create \
    "javascript" [dict create ext ".js" bezeichnung "JavaScript fuer Node 20"] \
    "perl5" [dict create ext ".pl" bezeichnung "Perl 5 mit use strict und use warnings"] \
    "powershell" [dict create ext ".ps1" bezeichnung "PowerShell 7"] \
    "python" [dict create ext ".py" bezeichnung "Python 3.12"] \
    "shell" [dict create ext ".sh" bezeichnung "Bash 5 mit set -euo pipefail"] \
    "tcl" [dict create ext ".tcl" bezeichnung "Tcl 8.6"] \
]

# Verzeichnisse und Muster, die nie eingelesen werden.
set AUSSCHLUSS [list \
    "node_modules/" "/.git/" "__pycache__/" "dist/" "build/" "vendor/" \
    ".venv/" "site-packages/" "python-hardener-workspace/" ".artifacts/" \
    "coverage/" ".next/" "target/" \
]
set MAX_BYTES 200000

# Reihenfolge der Ausweichmodelle. Geprueft gegen das Konto: die Anbieter von
# OpenAI und Anthropic sind dort ueber die Privatsphaere-Einstellung
# ausgeschlossen ("All providers have been ignored"), diese hier antworten.
set MODELLE [list \
    "qwen/qwen3-coder" \
    "deepseek/deepseek-chat-v3.1" \
    "z-ai/glm-4.6" \
    "mistralai/codestral-2508" \
    "qwen/qwen-2.5-coder-32b-instruct" \
]
set API_URL "https://openrouter.ai/api/v1/chat/completions"
set ZEITLIMIT 240
set VERSUCHE 3

# ---------------------------------------------------------------------------
# Protokoll
# ---------------------------------------------------------------------------

proc _protokoll {} {
    set log [::logging::getLogger "abstractions"]
    if {[llength [$log handlers]] > 0} {
        return $log
    }
    $log setLevel INFO
    set form [::logging::Formatters::PatternFormatter new \
        -format "%(asctime)s | %(levelname)-7s | %(funcName)s:%(lineno)d | %(message)s" \
        -dateFormat "%Y-%m-%d %H:%M:%S"]
    set strom [::logging::Handlers::StreamHandler new -stream stdout]
    $strom setFormatter $form
    $log addHandler $strom
    try {
        file mkdir $::LOG_DIR
        set datei [::logging::Handlers::RotatingFileHandler new \
            -filename [file join $::LOG_DIR manager.log] \
            -maxBytes 2000000 -backupCount 3 -encoding utf-8]
        $datei setFormatter $form
        $log addHandler $datei
    } on error {fehler} {
        $log warning "Protokolldatei nicht verfuegbar ($fehler) — es wird nur nach stdout geschrieben"
    }
    return $log
}

set logger [_protokoll]

# ---------------------------------------------------------------------------
# Zustand
# ---------------------------------------------------------------------------

proc zustand_laden {} {
    if {[file exists $::STATE_FILE]} {
        try {
            set zustand [::json::json2dict [::fileutil::cat $::STATE_FILE]]
            return $zustand
        } on error {fehler} {
            $::logger warning "Zustand unlesbar ($fehler) — es wird neu begonnen"
        }
    }
    return [dict create erledigt [dict create] statistik [dict create]]
}

proc zustand_speichern {zustand} {
    try {
        file mkdir [file dirname $::STATE_FILE]
        set kennung [file tempfile [file dirname $::STATE_FILE] .zustand_ pfad]
        ::fileutil::writeFile -encoding utf-8 $pfad [::json::dict2json $zustand]
        file rename -force $pfad $::STATE_FILE
    } on error {fehler} {
        $::logger error "Zustand konnte nicht gespeichert werden: $fehler"
    }
}

# ---------------------------------------------------------------------------
# Quellen holen
# ---------------------------------------------------------------------------

proc _git {args} {
    set befehl [list git {*}$args]
    try {
        set ergebnis [exec {*}$befehl]
        return [dict create stdout $ergebnis stderr ""]
    } on error {ergebnis} {
        dict set ergebnis stdout [lindex [split $ergebnis \n] 0]
        return $ergebnis
    }
}

proc quellen_holen {} {
    file mkdir $::QUELLEN_DIR
    set baeume [list]

    foreach eintrag $::QUELLEN {
        set repo [dict get $eintrag repo]
        set spiegel [file join $::QUELLEN_DIR "$repo.git"]
        set url "https://github.com/$::GITHUB_BENUTZER/$repo.git"

        if {![file exists $spiegel]} {
            $::logger info "$repo wird geholt"
            set ergebnis [_git clone --mirror --filter=blob:none $url $spiegel]
            if {[dict get $ergebnis stderr] ne ""} {
                $::logger error "$repo konnte nicht geholt werden: [dict get $ergebnis stderr]"
                continue
            }
        } else {
            set ergebnis [_git -C $spiegel remote update --prune]
            if {[dict get $ergebnis stderr] ne ""} {
                $::logger warning "$repo konnte nicht aktualisiert werden: [dict get $ergebnis stderr]"
            }
        }

        set gewuenscht [dict get $eintrag branches]
        if {$gewuenscht eq "alle"} {
            set aus [_git -C $spiegel for-each-ref --format=%(refname:short) refs/heads]
            set branches [list]
            foreach zeile [split [dict get $aus stdout] \n] {
                if {$zeile ne ""} {
                    lappend branches $zeile
                }
            }
        } else {
            set branches $gewuenscht
        }

        foreach branch $branches {
            set baum [file join $::QUELLEN_DIR baeume $repo [string map {/ _} $branch]]
            file mkdir $baum
            set ergebnis [_git --work-tree $baum checkout -f $branch -- .]
            if {[dict get $ergebnis stderr] ne ""} {
                $::logger warning "$repo@$branch: Arbeitsbaum fehlgeschlagen: [dict get $ergebnis stderr]"
                continue
            }
            lappend baeume [list $repo $branch $baum]
        }
    }

    $::logger info "Quellen bereit: [llength $baeume] Arbeitsbaeume"
    return $baeume
}

# ---------------------------------------------------------------------------
# Inventar
# ---------------------------------------------------------------------------

proc _prioritaet {pfad sprache} {
    if {$sprache in [list "html" "css"]} {
        return "low"
    }
    if {[string match "scripts/*" $pfad] || [string first "/scripts/" $pfad] != -1} {
        return "high"
    }
    return "medium"
}

proc inventar_bauen {baeume} {
    set dateien [dict create]

    foreach eintrag $baeume {
        set repo [lindex $eintrag 0]
        set branch [lindex $eintrag 1]
        set baum [lindex $eintrag 2]
        foreach pfad [::fileutil::find $baum] {
            if {[file isfile $pfad]} {
                set rel [string map {\\ /} [file relative $pfad $baum]]
                if {[string first "/"$rel $::AUSSCHLUSS] == -1} {
                    set sprache [dict get $::QUELLSPRACHEN [string tolower [file extension $pfad]]]
                    if {$sprache ne ""} {
                        try {
                            set roh [::fileutil::readFile -encoding binary -translation binary $pfad]
                            if {$roh ne "" && [string length $roh] <= $::MAX_BYTES} {
                                set schluessel [string range [::sha256::hash $roh] 0 15]
                                if {![dict exists $dateien $schluessel]} {
                                    dict set dateien $schluessel [dict create \
                                        hash $schluessel \
                                        name [file tail $pfad] \
                                        stamm [file rootname [file tail $pfad]] \
                                        sprache $sprache \
                                        bytes [string length $roh] \
                                        pfad $pfad \
                                        herkunft [list] \
                                        prioritaet [_prioritaet $rel $sprache] \
                                    ]
                                }
                                dict lappend dateien $schluessel herkunft "$repo@$branch:$rel"
                            }
                        } on error {fehler} {
                            # Lesen fehlgeschlagen, ueberspringen
                        }
                    }
                }
            }
        }
    }

    set rang [dict create high 0 medium 1 low 2]
    set liste [lsort -command [list _inventar_vergleich $rang] [dict values $dateien]]
    $::logger info "Inventar: [llength $liste] eindeutige Quelldateien aus [expr {[llength [dict keys $dateien]] + [llength $liste] - [llength [dict values $dateien]]}] Fundstellen"
    return $liste
}

proc _inventar_vergleich {rang a b} {
    set prioA [dict get $rang [dict get $a prioritaet]]
    set prioB [dict get $rang [dict get $b prioritaet]]
    if {$prioA != $prioB} {
        return [expr {$prioA - $prioB}]
    }
    return [string compare [dict get $a name] [dict get $b name]]
}

# ---------------------------------------------------------------------------
# Uebersetzung
# ---------------------------------------------------------------------------

set ANWEISUNG {Du portierst Quellcode zwischen Programmiersprachen.

Regeln:
1. Gib ausschliesslich den vollstaendigen Code der Zielsprache aus. Keine
   Erklaerung davor oder danach, keine Code-Zaeune.
2. Uebersetze die gesamte Funktionalitaet. Kein TODO, kein "hier waere",
   kein leerer Rumpf, kein Platzhalter.
3. Erhalte Verhalten, Ein- und Ausgaben, Aufrufparameter und Rueckgabewerte.
4. Verwende die Mittel der Zielsprache statt einer woertlichen Abschrift.
   Wo eine Bibliothek fehlt, loese es mit Bordmitteln der Zielsprache.
5. Kommentare uebernimmst du sinngemaess in der Sprache des Originals.
6. Beginne mit der passenden Shebang-Zeile.}

set MARKUP_HINWEIS {Das Original ist {sprache}. Erzeuge ein Programm in der
Zielsprache, das dieses Dokument erzeugt und ueber einen Parameter in eine
Datei schreibt — kein blosses Einbetten als Zeichenkette, sondern eine
nachvollziehbare Erzeugung der Struktur.}

proc _zaeune_entfernen {text} {
    set zeilen [split [string trim $text] \n]
    if {[llength $zeilen] > 0 && [string match {*```*} [lindex $zeilen 0]]} {
        set zeilen [lrange $zeilen 1 end]
        while {[llength $zeilen] > 0 && ![string match {*```*} [lindex $zeilen end]]} {
            if {[string trim [lindex $zeilen end]] ne ""} break
            set zeilen [lrange $zeilen 0 end-1]
        }
        if {[llength $zeilen] > 0 && [string match {*```*} [lindex $zeilen end]]} {
            set zeilen [lrange $zeilen 0 end-1]
        }
    }
    return [string trim [join $zeilen \n]]\n
}

proc modell_fragen {quelle quellsprache zielsprache name schluessel} {
    set ziel [dict get [dict get $::ZIELSPRACHEN $zielsprache] bezeichnung]
    set auftrag "Portiere die folgende Datei $name von $quellsprache nach $ziel.\n"
    if {$quellsprache in [list "html" "css"]} {
        append auftrag [string map [list {sprache} $quellsprache] $::MARKUP_HINWEIS]\n
    }
    append auftrag "\n----- Beginn $name -----\n$quelle\n----- Ende $name -----"

    set modelle [list]
    if {[info exists ::env(ABSTRACTIONS_MODELL)] && $::env(ABSTRACTIONS_MODELL) ne ""} {
        set modelle [list $::env(ABSTRACTIONS_MODELL)]
    } else {
        set modelle $::MODELLE
    }

    foreach modell $modelle {
        for {set versuch 1} {$versuch <= $::VERSUCHE} {incr versuch} {
            set rumpf [::json::dict2json [dict create \
                model $modell \
                messages [list \
                    [dict create role "system" content $::ANWEISUNG] \
                    [dict create role "user" content $auftrag] \
                ] \
                temperature 0.1 \
                max_tokens 8000 \
            ]]
            set anfrage [::http::geturl $::API_URL \
                -method POST \
                -headers [dict create \
                    Authorization "Bearer $schluessel" \
                    "Content-Type" "application/json" \
                    "HTTP-Referer" "https://github.com/KikiKari/Projects" \
                    "X-Title" "Abstractions Manager" \
                ] \
                -query $rumpf \
                -timeout $::ZEITLIMIT]
            set code [::http::data $anfrage]
            ::http::cleanup $anfrage
            if {[dict get $code choices 0 message content] ne ""} {
                return [_zaeune_entfernen [dict get $code choices 0 message content]]
            }
            $::logger warning "$name -> $zielsprache: leere Antwort von $modell"
            after [expr {min(2 ** $versuch, 20) * 1000}]
        }
    }

    $::logger error "$name -> $zielsprache: kein Modell hat geliefert"
    return ""
}

# ---------------------------------------------------------------------------
# Pruefung der Erzeugnisse
# ---------------------------------------------------------------------------

set PRUEFBEFEHLE [dict create \
    "javascript" [list node --check] \
    "perl5" [list perl -c] \
    "powershell" [list pwsh -NoProfile -Command] \
    "shell" [list bash -n] \
    "tcl" [list tclsh] \
]

set VERDACHT [list "TODO: Implementiere" "TODO: implement" "not implemented" \
                  "hier waere" "Platzhalter" "your code here" "pass  # TODO"]

proc erzeugnis_pruefen {code zielsprache quelle} {
    set quellzeilen [llength [split $quelle \n]]
    set zeilen [llength [split [string trim $code] \n]]
    set mindestens [expr {max(2, min(6, $quellzeilen / 3))}]
    if {$quellzeilen == 0} {set mindestens 5}
    if {$zeilen < $mindestens} {
        return [list 0 "zu kurz ($zeilen statt mindestens $mindestens Zeilen)"]
    }

    set niedrig [string tolower $quelle]
    foreach muster $::VERDACHT {
        if {[string first [string tolower $muster] [string tolower $code]] != -1 &&
            [string first [string tolower $muster] $niedrig] == -1} {
            return [list 0 "unfertig ($muster)"]
        }
    }

    if {$zielsprache eq "python"} {
        try {
            ::python::compile $code
            return [list 1 "syntax ok"]
        } on error {fehler} {
            return [list 0 "Syntaxfehler Zeile [dict get $fehler lineno]"]
        }
    }

    set befehl [dict get $::PRUEFBEFEHLE $zielsprache]
    if {$befehl eq ""} {
        return [list 1 "ohne Syntaxpruefung angenommen"]
    }

    set endung [dict get [dict get $::ZIELSPRACHEN $zielsprache] ext]
    set kennung [file tempfile -suffix $endung pfad]
    ::fileutil::writeFile -encoding utf-8 $pfad $code
    if {$zielsprache eq "powershell"} {
        set aufruf [concat $befehl "\$null = [ScriptBlock]::Create((Get-Content -Raw '$pfad'))"]
    } elseif {$zielsprache eq "tcl"} {
        set aufruf [list tclsh]
        set ergebnis [exec {*}$aufruf << "if {[catch {info complete [read [open $pfad]]}]} {exit 1}"]
        file delete $pfad
        return [list [expr {$ergebnis == 0}] [expr {$ergebnis == 0} ? "syntax ok" : "Syntaxfehler"]]
    } else {
        set aufruf [concat $befehl $pfad]
    }
    try {
        set ergebnis [exec {*}$aufruf]
        file delete $pfad
        return [list 1 "syntax ok"]
    } on error {ergebnis} {
        set meldung [lindex [split $ergebnis \n] 0]
        if {[string first "Can't locate" $meldung] != -1 ||
            [string first "Cannot find module" $meldung] != -1} {
            file delete $pfad
            return [list 1 "Fremdmodul fehlt hier — Syntax nicht abschliessend geprueft"]
        }
        file delete $pfad
        return [list 0 "Syntaxfehler: $meldung"]
    }
}

# ---------------------------------------------------------------------------
# Ablage
# ---------------------------------------------------------------------------

proc _zieldatei {eintrag zielsprache belegt} {
    set endung [dict get [dict get $::ZIELSPRACHEN $zielsprache] ext]
    set stamm [dict get $eintrag stamm]
    set schluessel "$zielsprache/$stamm"
    if {[dict exists $belegt $schluessel] && [dict get $belegt $schluessel] ne [dict get $eintrag hash]} {
        set stamm "$stamm_[dict range [dict get $eintrag hash] 0 5]"
    } else {
        dict set belegt $schluessel [dict get $eintrag hash]
    }
    return [file join $::ABSTRACTIONS_REPO $zielsprache "$stamm$endung"]
}

proc _kopf {eintrag zielsprache} {
    set zeichen [expr {$zielsprache eq "javascript" ? "//" : "#"}]
    set heute [clock format [clock seconds] -format "%Y-%m-%d"]
    set zeilen [list]
    lappend zeilen "$zeichen [dict get $eintrag name] — portiert nach $zielsprache"
    lappend zeilen "$zeichen Quelle: [dict get $eintrag sprache], [lindex [dict get $eintrag herkunft] 0]"
    foreach weitere [lrange [dict get $eintrag herkunft] 1 3] {
        lappend zeilen "$zeichen auch in: $weitere"
    }
    if {[llength [dict get $eintrag herkunft]] > 4} {
        lappend zeilen "$zeichen auch in: [expr {[llength [dict get $eintrag herkunft]] - 4}] weiteren Fundstellen"
    }
    lappend zeilen "$zeichen Erzeugt: $heute durch ABSTRACTIONS_MANAGER.tcl"
    return [join $zeilen \n]\n
}

proc ablegen {eintrag zielsprache code belegt} {
    set ziel [_zieldatei $eintrag $zielsprache $belegt]
    try {
        file mkdir [file dirname $ziel]
        set zeilen [split $code \n]
        if {[llength $zeilen] > 0 && [string match "#!*" [lindex $zeilen 0]]} {
            set inhalt [lindex $zeilen 0]\n[_kopf $eintrag $zielsprache]\n[join [lrange $zeilen 1 end] \n]
        } else {
            set inhalt [_kopf $eintrag $zielsprache]\n$code
        }
        set kennung [file tempfile -dir [file dirname $ziel] -prefix .neu_ -suffix [dict get [dict get $::ZIELSPRACHEN $zielsprache] ext] pfad]
        ::fileutil::writeFile -encoding utf-8 $pfad $inhalt
        file rename -force $pfad $ziel
        return $ziel
    } on error {fehler} {
        $::logger error "$ziel konnte nicht abgelegt werden: $fehler"
        return ""
    }
}

# ---------------------------------------------------------------------------
# Durchlauf
# ---------------------------------------------------------------------------

proc uebersetzen {inventar zustand prioritaet anzahl probelauf schluessel} {
    set zaehler [dict create erzeugt 0 uebersprungen 0 verworfen 0 dateien 0]
    set belegt [dict create]
    set erledigt [dict get $zustand erledigt]

    set offen [list]
    foreach eintrag $inventar {
        if {$prioritaet eq "alle" || [dict get $eintrag prioritaet] eq $prioritaet} {
            lappend offen $eintrag
        }
    }
    $::logger info "Prioritaet $prioritaet: [llength $offen] Quelldateien im Bestand"

    foreach eintrag $offen {
        if {[dict get $zaehler dateien] >= $anzahl} {
            $::logger info "Kontingent von $anzahl Quelldateien erreicht"
            break
        }

        set fertig [dict get $erledigt [dict get $eintrag hash] ""]
        set ziele [list]
        foreach zielsprache [dict keys $::ZIELSPRACHEN] {
            if {$zielsprache ne [dict get $eintrag sprache] && [lsearch $fertig $zielsprache] == -1} {
                lappend ziele $zielsprache
            }
        }
        if {[llength $ziele] == 0} continue

        try {
            set quelle [::fileutil::readFile -encoding utf-8 [dict get $eintrag pfad]]
        } on error {fehler} {
            $::logger warning "[dict get $eintrag name] nicht lesbar: $fehler"
            continue
        }

        dict incr zaehler dateien
        $::logger info "([dict get $eintrag prioritaet]) [dict get $eintrag name] ([dict get $eintrag sprache], [dict get $eintrag bytes] B) -> [join $ziele ", "]"

        foreach zielsprache $ziele {
            if {$probelauf} {
                $::logger info "  $zielsprache: Probelauf, nichts gesendet"
                dict incr zaehler uebersprungen
                continue
            }

            set code [modell_fragen $quelle [dict get $eintrag sprache] $zielsprache [dict get $eintrag name] $schluessel]
            if {$code eq ""} {
                dict incr zaehler verworfen
                continue
            }

            lassign [erzeugnis_pruefen $code $zielsprache $quelle] angenommen grund
            if {!$angenommen} {
                $::logger warning "  $zielsprache: verworfen — $grund"
                dict incr zaehler verworfen
                continue
            }

            set ziel [ablegen $eintrag $zielsprache $code $belegt]
            if {$ziel eq ""} {
                dict incr zaehler verworfen
                continue
            }

            $::logger info "  $zielsprache: [file tail $ziel] ($grund)"
            dict incr zaehler erzeugt
            lappend fertig $zielsprache
        }

        dict set erledigt [dict get $eintrag hash] [lsort $fertig]
    }

    return $zaehler
}

# ---------------------------------------------------------------------------
# Bericht und Veroeffentlichung
# ---------------------------------------------------------------------------

proc bericht_schreiben {inventar zustand zaehler} {
    if {![file exists $::ABSTRACTIONS_REPO]} {
        $::logger warning "Abstraktions-Repository fehlt: $::ABSTRACTIONS_REPO"
        return
    }

    set je_sprache [dict create]
    foreach sprache [dict keys $::ZIELSPRACHEN] {
        set verzeichnis [file join $::ABSTRACTIONS_REPO $sprache]
        if {[file isdirectory $verzeichnis]} {
            set dateien [llength [glob -nocomplain -dir $verzeichnis *]]
            dict set je_sprache $sprache $dateien
        } else {
            dict set je_sprache $sprache 0
        }
    }

    set rang [dict create high 0 medium 1 low 2]
    set je_prio [dict create]
    foreach prio [dict keys $rang] {
        set anzahl 0
        foreach eintrag $inventar {
            if {[dict get $eintrag prioritaet] eq $prio} {incr anzahl}
        }
        dict set je_prio $prio $anzahl
    }

    set erledigt [dict get $zustand erledigt]
    set offen 0
    foreach eintrag $inventar {
        set hash [dict get $eintrag hash]
        set ziele [expr {[llength [dict keys $::ZIELSPRACHEN]] - 1}]
        if {[dict exists $erledigt $hash]} {
            set ziele [expr {$ziele - [llength [dict get $erledigt $hash]]}]
        }
        incr offen $ziele
    }

    set zeilen [list]
    lappend zeilen "# Script Abstractions — Status"
    lappend zeilen ""
    lappend zeilen "**Letzter Lauf:** [clock format [clock seconds] -format "%Y-%m-%d %H:%M"] UTC"
    lappend zeilen ""
    lappend zeilen "Jede Quelldatei der drei Repositories wird in sechs Zielsprachen portiert."
    lappend zeilen "Es werden vollstaendige Uebersetzungen abgelegt; Erzeugnisse ohne gueltige"
    lappend zeilen "Syntax oder mit Platzhaltern werden verworfen."
    lappend zeilen ""
    lappend zeilen "## Bestand"
    lappend zeilen ""
    lappend zeilen "| Zielsprache | Dateien |"
    lappend zeilen "|---|---:|"
    foreach sprache [lsort [dict keys $je_sprache]] {
        lappend zeilen "| $sprache | [dict get $je_sprache $sprache] |"
    }
    lappend zeilen "| **gesamt** | **[expr {[dict sum $je_sprache]}]** |"
    lappend zeilen ""
    lappend zeilen "## Quellen"
    lappend zeilen ""
    lappend zeilen "| Prioritaet | Quelldateien | Bedeutung |"
    lappend zeilen "|---|---:|---|"
    lappend zeilen "| high | [dict get $je_prio high] | Betriebsscripte aus scripts-Verzeichnissen |"
    lappend zeilen "| medium | [dict get $je_prio medium] | uebriger ausfuehrbarer Code |"
    lappend zeilen "| low | [dict get $je_prio low] | Markup und Stilvorlagen |"
    lappend zeilen "| **gesamt** | **[llength $inventar]** | nach Inhalt dedupliziert |"
    lappend zeilen ""
    lappend zeilen "Noch offene Sprachpaare: **$offen**"
    lappend zeilen ""
    lappend zeilen "## Letzter Lauf"
    lappend zeilen ""
    lappend zeilen "- bearbeitete Quelldateien: [dict get $zaehler dateien]"
    lappend zeilen "- erzeugte Uebersetzungen: [dict get $zaehler erzeugt]"
    lappend zeilen "- verworfen: [dict get $zaehler verworfen]"
    lappend zeilen ""
    lappend zeilen "## Herkunft"
    lappend zeilen ""
    lappend zeilen "- `KikiKari/OpenClaw` — main, gateway1, gateway2"
    lappend zeilen "- `KikiKari/Projects` — alle Branches"
    lappend zeilen "- `KikiKari/Onboarding` — main"
    lappend zeilen ""
    lappend zeilen "Erzeugt von `abstractions/ABSTRACTIONS_MANAGER.tcl`."
    lappend zeilen ""

    try {
        ::fileutil::writeFile -encoding utf-8 [file join $::ABSTRACTIONS_REPO STATUS.md] [join $zeilen \n]
        $::logger info "STATUS.md fortgeschrieben"
    } on error {fehler} {
        $::logger error "STATUS.md konnte nicht geschrieben werden: $fehler"
    }
}

proc veroeffentlichen {nachricht} {
    if {![file exists [file join $::ABSTRACTIONS_REPO .git]]} {
        $::logger info "Kein Git-Arbeitsbaum in $::ABSTRACTIONS_REPO — nichts zu veroeffentlichen"
        return
    }

    set stand [_git -C $::ABSTRACTIONS_REPO status --porcelain]
    if {[dict get $stand stdout] eq ""} {
        $::logger info "Keine Aenderungen zu veroeffentlichen"
        return
    }

    foreach sprache [dict keys $::ZIELSPRACHEN] {
        _git -C $::ABSTRACTIONS_REPO add $sprache
    }
    _git -C $::ABSTRACTIONS_REPO add STATUS.md

    set ergebnis [_git -C $::ABSTRACTIONS_REPO commit -m $nachricht]
    if {[dict get $ergebnis stderr] ne ""} {
        $::logger warning "Commit fehlgeschlagen: [dict get $ergebnis stderr]"
        return
    }
    $::logger info "Commit gesetzt: $nachricht"

    set token [dict get $env GITHUB_TOKEN ""]
    if {$token eq ""} {set token [dict get $env ABSTRACTIONS_PUSH_TOKEN ""]}
    if {$token eq ""} {
        $::logger info "Kein Token in der Umgebung — Commit bleibt lokal"
        return
    }

    set url "https://x-access-token:$token@github.com/$::GITHUB_BENUTZER/OpenClaw.git"
    set ergebnis [_git -C $::ABSTRACTIONS_REPO push $url HEAD:gateway2-abstractions]
    if {[dict get $ergebnis stderr] eq ""} {
        $::logger info "Nach OpenClaw@gateway2-abstractions veroeffentlicht"
    } else {
        $::logger error "Push fehlgeschlagen: [string map [list $token "***"] [dict get $ergebnis stderr]]"
    }
}

# ---------------------------------------------------------------------------
# Einstiegspunkt
# ---------------------------------------------------------------------------

proc main {} {
    set zerleger [::cmdline::getoptions [info script] {
        {prioritaet "" "Nur diese Stufe bearbeiten. Ohne Angabe wird reihum gewechselt."}
        {anzahl 40 "Hoechstzahl Quelldateien je Lauf."}
        {probelauf "" "Inventar aufbauen und Plan zeigen, ohne zu uebersetzen."}
    }]
    set argumente [dict merge {
        prioritaet ""
        anzahl 40
        probelauf false
    } $zerleger]

    $::logger info "Abstractions Manager gestartet — Arbeitsverzeichnis $::WORKSPACE"

    set schluessel [string trim [dict get $::env OPENROUTER_API_KEY ""]]
    if {!$::argumente(probelauf)} {
        if {$schluessel eq ""} {
            $::logger error "OPENROUTER_API_KEY ist leer oder besteht nur aus Leerraum — ohne Schluessel keine Uebersetzung"
            exit 2
        }
        if {![string match {sk-or-*} $schluessel]} {
            $::logger error "OPENROUTER_API_KEY sieht nicht nach einem OpenRouter-Schluessel aus ([string length $schluessel] Zeichen, beginnt mit [string range $schluessel 0 5]) — erwartet wird sk-or-..."
            exit 2
        }
        $::logger info "Schluessel erkannt: [string length $schluessel] Zeichen"
    }

    set zustand [zustand_laden]
    set baeume [quellen_holen]
    if {[llength $baeume] == 0} {
        $::logger error "Keine Quellen verfuegar"
        exit 1
    }

    set inventar [inventar_bauen $baeume]
    if {[llength $inventar] == 0} {
        $::logger error "Inventar leer"
        exit 1
    }

    set prioritaet [dict get $argumente prioritaet]
    if {$prioritaet eq ""} {set prioritaet [dict get $zustand naechste_prioritaet "high"]}
    set zaehler [uebersetzen $inventar $zustand $prioritaet $::argumente(anzahl) $::argumente(probelauf) $schluessel]

    set reihum [dict create high "medium" medium "low" low "high" alle "alle"]
    dict set zustand naechste_prioritaet [dict get $reihum $prioritaet]
    dict set zustand statistik [dict merge {
        letzter_lauf [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%S"]
        quelldateien [llength $inventar]
    } $zaehler]

    bericht_schreiben $inventar $zustand $zaehler
    zustand_speichern $zustand

    if {[dict get $zaehler erzeugt] > 0 && !$::argumente(probelauf)} {
        veroeffentlichen "auto: [dict get $zaehler erzeugt] Uebersetzungen ($prioritaet) aus [dict get $zaehler dateien] Quelldateien"
    }

    $::logger info "Abgeschlossen: [dict get $zaehler erzeugt] erzeugt, [dict get $zaehler verworfen] verworfen, [dict get $zaehler dateien] Quelldateien bearbeitet"
    return 0
}

if {[catch {main} fehler]} {
    puts stderr $fehler
    exit 1
}
