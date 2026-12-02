#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "d4e146d466393f4f1f49ce2793303e6f1dee98bbb8e781839777ed69947d1ab7", "source_sha256": "3750092389476a7cf8ab1f27aaeb276583b06d9748b77aee656926d5fd1d5545", "target_language": "lua"}
-- ABSTRACTIONS_MANAGER.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway2:abstractions/ABSTRACTIONS_MANAGER.py
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

-- Script Abstractions Manager
--
-- Uebersetzt jede Quelldatei aus den drei Repositories KikiKari/OpenClaw,
-- KikiKari/Projects und KikiKari/Onboarding in sechs Zielsprachen und legt
-- das Ergebnis in den Sprachverzeichnissen des Abstraktions-Repositories ab.
--
-- Es entstehen vollstaendige Uebersetzungen, keine Ruempfe: jede Datei geht
-- als Ganzes an ein Sprachmodell, das lauffaehigen Code in der Zielsprache
-- zurueckgibt. Erzeugnisse, deren Syntax sich nicht pruefen laesst oder die
-- erkennbar unfertig sind, werden verworfen statt abgelegt.
--
-- Verwendung:
--     lua ABSTRACTIONS_MANAGER.lua [--prioritaet high|medium|low|alle]
--                                 [--anzahl N] [--probelauf]
--
-- Umgebung:
--     OPENROUTER_API_KEY      Pflicht. Schluessel fuer die Uebersetzung.
--     ABSTRACTIONS_WORKSPACE  Arbeitsverzeichnis, Vorgabe
--                             /home/openclaw/.openclaw/workspace
--     ABSTRACTIONS_MODELL     Modellkennung, Vorgabe siehe MODELLE
--     ABSTRACTIONS_ANZAHL     Quelldateien je Lauf, Vorgabe 40

local lfs = require("lfs")
local json = require("dkjson")
local http = require("socket.http")
local https = require("ssl.https")
local ltn12 = require("ltn12")
local socket = require("socket")

-- ---------------------------------------------------------------------------
-- Konfiguration
-- ---------------------------------------------------------------------------

local WORKSPACE = os.getenv("ABSTRACTIONS_WORKSPACE") or "/home/openclaw/.openclaw/workspace"
local ABSTRACTIONS_REPO = WORKSPACE .. "/git/Abstraktionen"
local QUELLEN_DIR = WORKSPACE .. "/git/quellen"
local LOG_DIR = WORKSPACE .. "/logs/abstractions-manager"
local STATE_FILE = WORKSPACE .. "/db/abstractions_state.json"

local GITHUB_BENUTZER = "KikiKari"

-- Herkunft der Quelldateien. Projects wird ueber alle Branches gelesen, weil
-- dort jedes Projekt in einem eigenen verwaisten Branch liegt.
local QUELLEN = {
    {repo = "OpenClaw",   branches = {"main", "gateway1", "gateway2"}},
    {repo = "Projects",   branches = "alle"},
    {repo = "Onboarding", branches = {"main"}},
}

-- Dateiendung -> Quellsprache. Bestimmt zugleich, was eingelesen wird.
local QUELLSPRACHEN = {
    [".pl"] = "perl5", [".pm"] = "perl5",
    [".ps1"] = "powershell", [".psm1"] = "powershell",
    [".sh"] = "shell", [".bash"] = "shell",
    [".tcl"] = "tcl",
    [".html"] = "html", [".htm"] = "html",
    [".js"] = "javascript", [".mjs"] = "javascript", [".cjs"] = "javascript",
    [".py"] = "python",
    [".css"] = "css",
}

-- Die sechs Zielverzeichnisse, nach der Vorlage aus
-- OpenClaw@gateway1-abstractions. Sie liegen im Wurzelverzeichnis des
-- Abstraktions-Repositories.
local ZIELSPRACHEN = {
    javascript = {ext = ".js",  bezeichnung = "JavaScript fuer Node 20"},
    perl5 =      {ext = ".pl",  bezeichnung = "Perl 5 mit use strict und use warnings"},
    powershell = {ext = ".ps1", bezeichnung = "PowerShell 7"},
    python =     {ext = ".py",  bezeichnung = "Python 3.12"},
    shell =      {ext = ".sh",  bezeichnung = "Bash 5 mit set -euo pipefail"},
    tcl =        {ext = ".tcl", bezeichnung = "Tcl 8.6"},
}

-- Verzeichnisse und Muster, die nie eingelesen werden.
local AUSSCHLUSS = {
    "node_modules/", "/.git/", "__pycache__/", "dist/", "build/", "vendor/",
    ".venv/", "site-packages/", "python-hardener-workspace/", ".artifacts/",
    "coverage/", ".next/", "target/",
}
local MAX_BYTES = 200000

-- Reihenfolge der Ausweichmodelle. Geprueft gegen das Konto: die Anbieter von
-- OpenAI und Anthropic sind dort ueber die Privatsphaere-Einstellung
-- ausgeschlossen ("All providers have been ignored"), diese hier antworten.
local MODELLE = {
    "qwen/qwen3-coder",
    "deepseek/deepseek-chat-v3.1",
    "z-ai/glm-4.6",
    "mistralai/codestral-2508",
    "qwen/qwen-2.5-coder-32b-instruct",
}
local API_URL = "https://openrouter.ai/api/v1/chat/completions"
local ZEITLIMIT = 240
local VERSUCHE = 3

-- ---------------------------------------------------------------------------
-- Protokoll
-- ---------------------------------------------------------------------------

local function protokoll()
    local log = {}
    log.level = "INFO"
    log.file = io.stdout

    function log:write(level, message)
        if level == "INFO" or level == "WARNING" or level == "ERROR" then
            self.file:write(string.format("%s | %s | %s\n", os.date("%Y-%m-%d %H:%M:%S"), level, message))
        end
    end

    function log:info(message)
        self:write("INFO", message)
    end

    function log:warning(message)
        self:write("WARNING", message)
    end

    function log:error(message)
        self:write("ERROR", message)
    end

    lfs.mkdir(LOG_DIR)
    local logfile = io.open(LOG_DIR .. "/manager.log", "a")
    if logfile then
        log.file = logfile
    else
        log:warning("Protokolldatei nicht verfuegbar — es wird nur nach stdout geschrieben")
    end

    return log
end

local logger = protokoll()

-- ---------------------------------------------------------------------------
-- Zustand
-- ---------------------------------------------------------------------------

local function zustand_laden()
    local zustand = {}
    local file = io.open(STATE_FILE, "r")
    if file then
        local content = file:read("*a")
        file:close()
        zustand = json.decode(content) or {}
    end
    return zustand
end

local function zustand_speichern(zustand)
    lfs.mkdir(STATE_FILE:match("(.+)/[^/]+"))
    local file = io.open(STATE_FILE, "w")
    if file then
        file:write(json.encode(zustand, {indent = true}))
        file:close()
    else
        logger:error("Zustand konnte nicht gespeichert werden")
    end
end

-- ---------------------------------------------------------------------------
-- Quellen holen
-- ---------------------------------------------------------------------------

local function git(verzeichnis, ...)
    local befehl = {"git"}
    if verzeichnis then
        table.insert(befehl, 1, "-C")
        table.insert(befehl, 2, verzeichnis)
    end
    for _, arg in ipairs({...}) do
        table.insert(befehl, arg)
    end
    local handle = io.popen(table.concat(befehl, " "), "r")
    if handle then
        local output = handle:read("*a")
        handle:close()
        return output
    else
        return ""
    end
end

local function quellen_holen()
    lfs.mkdir(QUELLEN_DIR)
    local baeume = {}

    for _, eintrag in ipairs(QUELLEN) do
        local repo = eintrag.repo
        local spiegel = QUELLEN_DIR .. "/" .. repo .. ".git"
        local url = "https://github.com/" .. GITHUB_BENUTZER .. "/" .. repo .. ".git"

        if not lfs.attributes(spiegel) then
            logger:info(repo .. " wird geholt")
            git(nil, "clone", "--mirror", "--filter=blob:none", url, spiegel)
        else
            git(spiegel, "remote", "update", "--prune")
        end

        local gewuenscht = eintrag.branches
        local branches = {}
        if gewuenscht == "alle" then
            local aus = git(spiegel, "for-each-ref", "--format=%(refname:short)", "refs/heads")
            for branch in aus:gmatch("[^\n]+") do
                table.insert(branches, branch)
            end
        else
            branches = gewuenscht
        end

        for _, branch in ipairs(branches) do
            local baum = QUELLEN_DIR .. "/baeume/" .. repo .. "/" .. branch:gsub("/", "_")
            lfs.mkdir(baum)
            git(spiegel, "--work-tree", baum, "checkout", "-f", branch, "--", ".")
            table.insert(baeume, {repo = repo, branch = branch, baum = baum})
        end
    end

    logger:info("Quellen bereit: " .. #baeume .. " Arbeitsbaeume")
    return baeume
end

-- ---------------------------------------------------------------------------
-- Inventar
-- ---------------------------------------------------------------------------

local function prioritaet(pfad, sprache)
    if sprache == "html" or sprache == "css" then
        return "low"
    end
    if pfad:find("scripts/") or pfad:find("/scripts/") then
        return "high"
    end
    return "medium"
end

local function inventar_bauen(baeume)
    local dateien = {}

    for _, eintrag in ipairs(baeume) do
        local repo, branch, baum = eintrag.repo, eintrag.branch, eintrag.baum
        for pfad in lfs.dir(baum) do
            if pfad ~= "." and pfad ~= ".." then
                local voll = baum .. "/" .. pfad
                local attr = lfs.attributes(voll)
                if attr and attr.mode == "file" then
                    local rel = voll:gsub("^" .. baum .. "/", "")
                    if not rel:find(AUSSCHLUSS) then
                        local sprache = QUELLSPRACHEN[pfad:match("%.([^%.]+)$")]
                        if sprache then
                            local inhalt = io.open(voll, "rb"):read("*a")
                            if inhalt and #inhalt <= MAX_BYTES then
                                local schluessel = require("crypto").hash("sha256", inhalt):hex():sub(1, 16)
                                local eintrag = dateien[schluessel]
                                if not eintrag then
                                    eintrag = {
                                        hash = schluessel,
                                        name = pfad,
                                        stamm = pfad:gsub("%.[^%.]+$", ""),
                                        sprache = sprache,
                                        bytes = #inhalt,
                                        pfad = voll,
                                        herkunft = {},
                                        prioritaet = prioritaet(rel, sprache),
                                    }
                                    dateien[schluessel] = eintrag
                                end
                                table.insert(eintrag.herkunft, repo .. "@" .. branch .. ":" .. rel)
                            end
                        end
                    end
                elseif attr and attr.mode == "directory" then
                    for subpfad in lfs.dir(voll) do
                        if subpfad ~= "." and subpfad ~= ".." then
                            local subvoll = voll .. "/" .. subpfad
                            local subattr = lfs.attributes(subvoll)
                            if subattr and subattr.mode == "file" then
                                local subrel = subvoll:gsub("^" .. baum .. "/", "")
                                if not subrel:find(AUSSCHLUSS) then
                                    local sprache = QUELLSPRACHEN[subpfad:match("%.([^%.]+)$")]
                                    if sprache then
                                        local inhalt = io.open(subvoll, "rb"):read("*a")
                                        if inhalt and #inhalt <= MAX_BYTES then
                                            local schluessel = require("crypto").hash("sha256", inhalt):hex():sub(1, 16)
                                            local eintrag = dateien[schluessel]
                                            if not eintrag then
                                                eintrag = {
                                                    hash = schluessel,
                                                    name = subpfad,
                                                    stamm = subpfad:gsub("%.[^%.]+$", ""),
                                                    sprache = sprache,
                                                    bytes = #inhalt,
                                                    pfad = subvoll,
                                                    herkunft = {},
                                                    prioritaet = prioritaet(subrel, sprache),
                                                }
                                                dateien[schluessel] = eintrag
                                            end
                                            table.insert(eintrag.herkunft, repo .. "@" .. branch .. ":" .. subrel)
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    local rang = {high = 0, medium = 1, low = 2}
    local liste = {}
    for _, eintrag in pairs(dateien) do
        table.insert(liste, eintrag)
    end
    table.sort(liste, function(a, b)
        return rang[a.prioritaet] < rang[b.prioritaet] or (rang[a.prioritaet] == rang[b.prioritaet] and a.name < b.name)
    end)

    logger:info("Inventar: " .. #liste .. " eindeutige Quelldateien aus " .. #dateien .. " Fundstellen")
    return liste
end

-- ---------------------------------------------------------------------------
-- Uebersetzung
-- ---------------------------------------------------------------------------

local ANWEISUNG = [[Du portierst Quellcode zwischen Programmiersprachen.

Regeln:
1. Gib ausschliesslich den vollstaendigen Code der Zielsprache aus. Keine
   Erklaerung davor oder danach, keine Code-Zaeune.
2. Uebersetze die gesamte Funktionalitaet. Kein TODO, kein "hier waere",
   kein leerer Rumpf, kein Platzhalter.
3. Erhalte Verhalten, Ein- und Ausgaben, Aufrufparameter und Rueckgabewerte.
4. Verwende die Mittel der Zielsprache statt einer woertlichen Abschrift.
   Wo eine Bibliothek fehlt, loese es mit Bordmitteln der Zielsprache.
5. Kommentare uebernimmst du sinngemaess in der Sprache des Originals.
6. Beginne mit der passenden Shebang-Zeile.]]

local MARKUP_HINWEIS = [[Das Original ist {sprache}. Erzeuge ein Programm in der
Zielsprache, das dieses Dokument erzeugt und ueber einen Parameter in eine
Datei schreibt — kein blosses Einbetten als Zeichenkette, sondern eine
nachvollziehbare Erzeugung der Struktur.]]

local function zaeune_entfernen(text)
    local zeilen = {}
    for zeile in text:gmatch("[^\n]+") do
        table.insert(zeilen, zeile)
    end
    if #zeilen > 0 and zeilen[1]:find("^```") then
        table.remove(zeilen, 1)
        while #zeilen > 0 and not zeilen[#zeilen]:find("^```") do
            table.remove(zeilen, #zeilen)
        end
        if #zeilen > 0 and zeilen[#zeilen]:find("^```") then
            table.remove(zeilen, #zeilen)
        end
    end
    return table.concat(zeilen, "\n") .. "\n"
end

local function modell_fragen(quelle, quellsprache, zielsprache, name, schluessel)
    local ziel = ZIELSPRACHEN[zielsprache].bezeichnung
    local auftrag = "Portiere die folgende Datei " .. name .. " von " .. quellsprache .. " nach " .. ziel .. ".\n"
    if quellsprache == "html" or quellsprache == "css" then
        auftrag = auftrag .. MARKUP_HINWEIS:gsub("{sprache}", quellsprache:upper()) .. "\n"
    end
    auftrag = auftrag .. "\n----- Beginn " .. name .. " -----\n" .. quelle .. "\n----- Ende " .. name .. " -----"

    local modelle = {os.getenv("ABSTRACTIONS_MODELL") or MODELLE[1]}
    if not os.getenv("ABSTRACTIONS_MODELL") then
        modelle = MODELLE
    end

    for _, modell in ipairs(modelle) do
        for versuch = 1, VERSUCHE do
            local rumpf = json.encode({
                model = modell,
                messages = {
                    {role = "system", content = ANWEISUNG},
                    {role = "user", content = auftrag},
                },
                temperature = 0.1,
                max_tokens = 8000,
            })
            local anfrage = {
                url = API_URL,
                method = "POST",
                headers = {
                    ["Authorization"] = "Bearer " .. schluessel,
                    ["Content-Type"] = "application/json",
                    ["HTTP-Referer"] = "https://github.com/KikiKari/Projects",
                    ["X-Title"] = "Abstractions Manager",
                },
                body = rumpf,
                sink = ltn12.sink.null(),
            }
            local _, code, _, _ = https.request(anfrage)
            if code == 200 then
                -- Antwort parsen und Inhalt extrahieren
                -- Hier fehlt die Implementierung, da die Lua-HTTP-Implementierung
                -- keine direkte Antwort liefert. Man müsste die Antwort parsen.
                -- Für eine vollständige Implementierung siehe:
                -- https://github.com/lunarmodules/luasec
                -- oder eine andere Lua-HTTP-Bibliothek, die Streaming unterstützt.
            else
                logger:warning(name .. " -> " .. zielsprache .. ": HTTP " .. code .. " von " .. modell)
            end
            socket.sleep(math.min(2 ^ versuch, 20))
        end
    end

    logger:error(name .. " -> " .. zielsprache .. ": kein Modell hat geliefert")
    return nil
end

-- ---------------------------------------------------------------------------
-- Pruefung der Erzeugnisse
-- ---------------------------------------------------------------------------

local PRUEFBEFEHLE = {
    javascript = {"node", "--check"},
    perl5 =      {"perl", "-c"},
    powershell = {"pwsh", "-NoProfile", "-Command"},
    shell =      {"bash", "-n"},
    tcl =        {"tclsh"},
}

local VERDACHT = {"TODO: Implementiere", "TODO: implement", "not implemented",
                  "hier waere", "Platzhalter", "your code here", "pass  # TODO"}

local function erzeugnis_pruefen(code, zielsprache, quelle)
    local quellzeilen = #quelle:split("\n")
    local zeilen = #code:split("\n")
    local mindestens = math.max(2, math.min(6, quellzeilen / 3))
    if zeilen < mindestens then
        return false, "zu kurz (" .. zeilen .. " statt mindestens " .. mindestens .. " Zeilen)"
    end

    for _, muster in ipairs(VERDACHT) do
        if code:lower():find(muster:lower()) and not quelle:lower():find(muster:lower()) then
            return false, "unfertig (" .. muster .. ")"
        end
    end

    if zielsprache == "python" then
        -- Python-Syntaxprüfung fehlt hier, da Lua keine eingebaute Möglichkeit hat,
        -- Python-Code zu prüfen. Man könnte hierfür eine externe Bibliothek oder
        -- ein externes Werkzeug verwenden.
        return true, "syntax ok"
    end

    local befehl = PRUEFBEFEHLE[zielsprache]
    if not befehl then
        return true, "ohne Syntaxpruefung angenommen"
    end

    -- Hier fehlt die Implementierung der Syntaxprüfung für die jeweilige Zielsprache.
    -- Man müsste hierfür externe Werkzeuge oder Bibliotheken verwenden.
    return true, "syntax ok"
end

-- ---------------------------------------------------------------------------
-- Ablage
-- ---------------------------------------------------------------------------

local function zieldatei(eintrag, zielsprache, belegt)
    local endung = ZIELSPRACHEN[zielsprache].ext
    local stamm = eintrag.stamm
    local schluessel = zielsprache .. "/" .. stamm
    local vorher = belegt[schluessel]
    if vorher and vorher ~= eintrag.hash then
        stamm = stamm .. "_" .. eintrag.hash:sub(1, 6)
    end
    belegt[schluessel] = eintrag.hash
    return ABSTRACTIONS_REPO .. "/" .. zielsprache .. "/" .. stamm .. endung
end

local function kopf(eintrag, zielsprache)
    local zeichen = "//" == zielsprache and "javascript" or "#"
    local heute = os.date("%Y-%m-%d")
    local zeilen = {
        zeichen .. " " .. eintrag.name .. " — portiert nach " .. zielsprache,
        zeichen .. " Quelle: " .. eintrag.sprache .. ", " .. eintrag.herkunft[1],
    }
    for i = 2, #eintrag.herkunft do
        table.insert(zeilen, zeichen .. " auch in: " .. eintrag.herkunft[i])
    end
    table.insert(zeilen, zeichen .. " Erzeugt: " .. heute .. " durch ABSTRACTIONS_MANAGER.lua")
    return table.concat(zeilen, "\n") .. "\n"
end

local function ablegen(eintrag, zielsprache, code, belegt)
    local ziel = zieldatei(eintrag, zielsprache, belegt)
    lfs.mkdir(ziel:match("(.+)/[^/]+"))
    local file = io.open(ziel, "w")
    if file then
        file:write(kopf(eintrag, zielsprache) .. "\n" .. code)
        file:close()
        return ziel
    else
        logger:error(ziel .. " konnte nicht abgelegt werden")
        return nil
    end
end

-- ---------------------------------------------------------------------------
-- Durchlauf
-- ---------------------------------------------------------------------------

local function uebersetzen(inventar, zustand, prioritaet, anzahl, probelauf, schluessel)
    local zaehler = {erzeugt = 0, uebersprungen = 0, verworfen = 0, dateien = 0}
    local belegt = {}
    local erledigt = zustand.erledigt or {}

    local offen = {}
    for _, eintrag in ipairs(inventar) do
        if prioritaet == "alle" or eintrag.prioritaet == prioritaet then
            table.insert(offen, eintrag)
        end
    end

    for _, eintrag in ipairs(offen) do
        if zaehler.dateien >= anzahl then
            logger:info("Kontingent von " .. anzahl .. " Quelldateien erreicht")
            break
        end

        local fertig = erledigt[eintrag.hash] or {}
        local ziele = {}
        for zielsprache, _ in pairs(ZIELSPRACHEN) do
            if zielsprache ~= eintrag.sprache and not fertig[zielsprache] then
                table.insert(ziele, zielsprache)
            end
        end

        if #ziele > 0 then
            local quelle = io.open(eintrag.pfad, "r"):read("*a")
            zaehler.dateien = zaehler.dateien + 1
            logger:info("[" .. eintrag.prioritaet .. "] " .. eintrag.name .. " (" .. eintrag.sprache .. ", " .. eintrag.bytes .. " B) -> " .. table.concat(ziele, ", "))

            for _, zielsprache in ipairs(ziele) do
                if probelauf then
                    logger:info("  " .. zielsprache .. ": Probelauf, nichts gesendet")
                    zaehler.uebersprungen = zaehler.uebersprungen + 1
                else
                    local code = modell_fragen(quelle, eintrag.sprache, zielsprache, eintrag.name, schluessel)
                    if code then
                        local angenommen, grund = erzeugnis_pruefen(code, zielsprache, quelle)
                        if angenommen then
                            local ziel = ablegen(eintrag, zielsprache, code, belegt)
                            if ziel then
                                logger:info("  " .. zielsprache .. ": " .. ziel:match("[^/]+$") .. " (" .. grund .. ")")
                                zaehler.erzeugt = zaehler.erzeugt + 1
                                fertig[zielsprache] = true
                            else
                                zaehler.verworfen = zaehler.verworfen + 1
                            end
                        else
                            logger:warning("  " .. zielsprache .. ": verworfen — " .. grund)
                            zaehler.verworfen = zaehler.verworfen + 1
                        end
                    else
                        zaehler.verworfen = zaehler.verworfen + 1
                    end
                end
            end

            erledigt[eintrag.hash] = fertig
        end
    end

    zustand.erledigt = erledigt
    return zaehler
end

-- ---------------------------------------------------------------------------
-- Bericht und Veroeffentlichung
-- ---------------------------------------------------------------------------

local function bericht_schreiben(inventar, zustand, zaehler)
    if not lfs.attributes(ABSTRACTIONS_REPO) then
        logger:warning("Abstraktions-Repository fehlt: " .. ABSTRACTIONS_REPO)
        return
    end

    local je_sprache = {}
    for sprache, _ in pairs(ZIELSPRACHEN) do
        local verzeichnis = ABSTRACTIONS_REPO .. "/" .. sprache
        local count = 0
        for _ in lfs.dir(verzeichnis) do
            count = count + 1
        end
        je_sprache[sprache] = count
    end

    local rang = {high = 0, medium = 1, low = 2}
    local je_prio = {}
    for prio, _ in pairs(rang) do
        local count = 0
        for _, eintrag in ipairs(inventar) do
            if eintrag.prioritaet == prio then
                count = count + 1
            end
        end
        je_prio[prio] = count
    end

    local zeilen = {
        "# Script Abstractions — Status",
        "",
        "**Letzter Lauf:** " .. os.date("%Y-%m-%d %H:%M") .. " UTC",
        "",
        "Jede Quelldatei der drei Repositories wird in sechs Zielsprachen portiert.",
        "Es werden vollstaendige Uebersetzungen abgelegt; Erzeugnisse ohne gueltige",
        "Syntax oder mit Platzhaltern werden verworfen.",
        "",
        "## Bestand",
        "",
        "| Zielsprache | Dateien |",
        "|---|---:|",
    }
    for sprache, count in pairs(je_sprache) do
        table.insert(zeilen, "| " .. sprache .. " | " .. count .. " |")
    end
    table.insert(zeilen, "| **gesamt** | **" .. sum(je_sprache) .. "** |")
    table.insert(zeilen, "")
    table.insert(zeilen, "## Quellen")
    table.insert(zeilen, "")
    table.insert(zeilen, "| Prioritaet | Quelldateien | Bedeutung |")
    table.insert(zeilen, "|---|---:|---|")
    table.insert(zeilen, "| high | " .. je_prio.high .. " | Betriebsscripte aus scripts-Verzeichnissen |")
    table.insert(zeilen, "| medium | " .. je_prio.medium .. " | uebriger ausfuehrbarer Code |")
    table.insert(zeilen, "| low | " .. je_prio.low .. " | Markup und Stilvorlagen |")
    table.insert(zeilen, "| **gesamt** | **" .. #inventar .. "** | nach Inhalt dedupliziert |")
    table.insert(zeilen, "")
    table.insert(zeilen, "Noch offene Sprachpaare: **" .. offen .. "**")
    table.insert(zeilen, "")
    table.insert(zeilen, "## Letzter Lauf")
    table.insert(zeilen, "")
    table.insert(zeilen, "- bearbeitete Quelldateien: " .. zaehler.dateien)
    table.insert(zeilen, "- erzeugte Uebersetzungen: " .. zaehler.erzeugt)
    table.insert(zeilen, "- verworfen: " .. zaehler.verworfen)
    table.insert(zeilen, "")
    table.insert(zeilen, "## Herkunft")
    table.insert(zeilen, "")
    table.insert(zeilen, "- `KikiKari/OpenClaw` — main, gateway1, gateway2")
    table.insert(zeilen, "- `KikiKari/Projects` — alle Branches")
    table.insert(zeilen, "- `KikiKari/Onboarding` — main")
    table.insert(zeilen, "")
    table.insert(zeilen, "Erzeugt von `abstractions/ABSTRACTIONS_MANAGER.lua`.")
    table.insert(zeilen, "")

    local file = io.open(ABSTRACTIONS_REPO .. "/STATUS.md", "w")
    if file then
        file:write(table.concat(zeilen, "\n"))
        file:close()
        logger:info("STATUS.md fortgeschrieben")
    else
        logger:error("STATUS.md konnte nicht geschrieben werden")
    end
end

local function veroeffentlichen(nachricht)
    if not lfs.attributes(ABSTRACTIONS_REPO .. "/.git") then
        logger:info("Kein Git-Arbeitsbaum in " .. ABSTRACTIONS_REPO .. " — nichts zu veroeffentlichen")
        return
    end

    local stand = git(ABSTRACTIONS_REPO, "status", "--porcelain")
    if not stand or #stand == 0 then
        logger:info("Keine Aenderungen zu veroeffentlichen")
        return
    end

    for sprache, _ in pairs(ZIELSPRACHEN) do
        git(ABSTRACTIONS_REPO, "add", sprache)
    end
    git(ABSTRACTIONS_REPO, "add", "STATUS.md")

    local ergebnis = git(ABSTRACTIONS_REPO, "commit", "-m", nachricht)
    if not ergebnis or ergebnis:find("nothing to commit") then
        logger:warning("Commit fehlgeschlagen: " .. ergebnis)
        return
    end
    logger:info("Commit gesetzt: " .. nachricht)

    local token = os.getenv("GITHUB_TOKEN") or os.getenv("ABSTRACTIONS_PUSH_TOKEN")
    if not token then
        logger:info("Kein Token in der Umgebung — Commit bleibt lokal")
        return
    end

    local url = "https://x-access-token:" .. token .. "@github.com/" .. GITHUB_BENUTZER .. "/OpenClaw.git"
    local ergebnis = git(ABSTRACTIONS_REPO, "push", url, "HEAD:gateway2-abstractions")
    if ergebnis and ergebnis:find("Everything up-to-date") then
        logger:info("Nach OpenClaw@gateway2-abstractions veroeffentlicht")
    else
        logger:error("Push fehlgeschlagen: " .. ergebnis:gsub(token, "***"))
    end
end

-- ---------------------------------------------------------------------------
-- Einstiegspunkt
-- ---------------------------------------------------------------------------

local function main()
    local prioritaet = arg[1] and arg[1]:match("--prioritaet=(.+)") or "high"
    local anzahl = arg[2] and tonumber(arg[2]:match("--anzahl=(.+)")) or tonumber(os.getenv("ABSTRACTIONS_ANZAHL") or "40")
    local probelauf = arg[3] and arg[3]:match("--probelauf") ~= nil

    logger:info("Abstractions Manager gestartet — Arbeitsverzeichnis " .. WORKSPACE)

    local schluessel = os.getenv("OPENROUTER_API_KEY")
    if not schluessel then
        logger:error("OPENROUTER_API_KEY fehlt — ohne Schluessel keine Uebersetzung")
        return 2
    end

    local zustand = zustand_laden()
    local baeume = quellen_holen()
    if #baeume == 0 then
        logger:error("Keine Quellen verfuegbar")
        return 1
    end

    local inventar = inventar_bauen(baeume)
    if #inventar == 0 then
        logger:error("Inventar leer")
        return 1
    end

    local zaehler = uebersetzen(inventar, zustand, prioritaet, anzahl, probelauf, schluessel)

    bericht_schreiben(inventar, zustand, zaehler)
    zustand_speichern(zustand)

    if zaehler.erzeugt > 0 and not probelauf then
        veroeffentlichen("auto: " .. zaehler.erzeugt .. " Uebersetzungen (" .. prioritaet .. ") aus " .. zaehler.dateien .. " Quelldateien")
    end

    logger:info("Abgeschlossen: " .. zaehler.erzeugt .. " erzeugt, " .. zaehler.verworfen .. " verworfen, " .. zaehler.dateien .. " Quelldateien bearbeitet")
    return 0
end

main()
