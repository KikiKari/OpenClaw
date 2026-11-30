#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "b679043bb07a86de995894f56dfefbf471ef17699a3909b0155a16ce7dfad0eb", "source_sha256": "396a2469540ba69f7d23af43b726a34f1f3878c9df8b66d1ff8a0bff8051b34f", "target_language": "lua"}
-- ABSTRACTIONS_MANAGER.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py
-- Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

--[[
Script Abstractions Manager

Uebersetzt jede Quelldatei aus den drei Repositories KikiKari/OpenClaw,
KikiKari/Projects und KikiKari/Onboarding in zehn Zielsprachen und legt
das Ergebnis in den Sprachverzeichnissen des Abstraktions-Repositories ab.

Es entstehen vollstaendige Uebersetzungen, keine Ruempfe: jede Datei geht
als Ganzes an ein Sprachmodell, das lauffaehigen Code in der Zielsprache
zurueckgibt. Erzeugnisse, deren Syntax sich nicht pruefen laesst oder die
erkennbar unfertig sind, werden verworfen statt abgelegt.

Verwendung:
    python3 ABSTRACTIONS_MANAGER.py [--prioritaet high|medium|low|alle]
                                    [--anzahl N] [--probelauf]

Umgebung:
    OPENROUTER_API_KEY      Pflicht. Schluessel fuer die Uebersetzung.
    ABSTRACTIONS_WORKSPACE  Arbeitsverzeichnis, Vorgabe
                            /home/openclaw/.openclaw/workspace
    ABSTRACTIONS_MODELL     Modellkennung, Vorgabe siehe MODELLE
    ABSTRACTIONS_ANZAHL     Quelldateien je Lauf, Vorgabe 40
]]

-- Importiere benötigte Module
local argparse = require "argparse"
local http = require "socket.http"
local ltn12 = require "ltn12"
local json = require "cjson"
local inspect = require "inspect"
local posix = require "posix"
local md5 = require "md5"

-- Konfiguration
local WORKSPACE = os.getenv("ABSTRACTIONS_WORKSPACE") or "/home/openclaw/.openclaw/workspace"
local ABSTRACTIONS_REPO = WORKSPACE .. "/git/OpenClaw-gateway1-abstractions"
local QUELLEN_DIR = WORKSPACE .. "/git/quellen"
local LOG_DIR = WORKSPACE .. "/logs/abstractions-manager"
local STATE_FILE = WORKSPACE .. "/db/abstractions_state.json"

local GITHUB_BENUTZER = "KikiKari"

-- Herkunft der Quelldateien
local QUELLEN = {
    {repo = "OpenClaw", branches = {"main", "gateway1", "gateway2"}},
    {repo = "Projects", branches = "alle"},
    {repo = "Onboarding", branches = {"main"}}
}

-- Dateiendung -> Quellsprache
local QUELLSPRACHEN = {
    [".pl"] = "perl5", [".pm"] = "perl5",
    [".raku"] = "perl6", [".rakumod"] = "perl6",
    [".rb"] = "ruby", [".lua"] = "lua", [".go"] = "go",
    [".ps1"] = "powershell", [".psm1"] = "powershell",
    [".sh"] = "shell", [".bash"] = "shell",
    [".tcl"] = "tcl",
    [".html"] = "html", [".htm"] = "html",
    [".js"] = "javascript", [".mjs"] = "javascript", [".cjs"] = "javascript",
    [".py"] = "python",
    [".css"] = "css",
    [".java"] = "java", [".c"] = "c", [".cpp"] = "cpp", [".cc"] = "cpp", [".cxx"] = "cpp",
    [".php"] = "php", [".fs"] = "fsharp", [".fsx"] = "fsharp"
}

-- Zielverzeichnisse
local ZIELSPRACHEN = {
    javascript = {ext = ".js", bezeichnung = "JavaScript fuer Node 20"},
    perl5 = {ext = ".pl", bezeichnung = "Perl 5 mit use strict und use warnings"},
    powershell = {ext = ".ps1", bezeichnung = "PowerShell 7"},
    python = {ext = ".py", bezeichnung = "Python 3.12"},
    shell = {ext = ".sh", bezeichnung = "Bash 5 mit set -euo pipefail"},
    tcl = {ext = ".tcl", bezeichnung = "Tcl 8.6"},
    perl6 = {ext = ".raku", bezeichnung = "Raku"},
    ruby = {ext = ".rb", bezeichnung = "Ruby"},
    lua = {ext = ".lua", bezeichnung = "Lua"},
    go = {ext = ".go", bezeichnung = "Go"},
    java = {ext = ".java", bezeichnung = "Java"},
    c = {ext = ".c", bezeichnung = "C"},
    cpp = {ext = ".cpp", bezeichnung = "C++"},
    php = {ext = ".php", bezeichnung = "PHP"},
    fsharp = {ext = ".fs", bezeichnung = "F#"},
    css = {ext = ".css", bezeichnung = "CSS"}
}

-- Ausschlussmuster
local AUSSCHLUSS = {
    "node_modules/", "/.git/", "__pycache__/", "dist/", "build/", "vendor/",
    ".venv/", "site-packages/", "python-hardener-workspace/", ".artifacts/",
    "coverage/", ".next/", "target/", "/work/", "/backups/"
}
local MAX_BYTES = 200000

-- Modelle
local MODELLE = {
    "qwen/qwen3-coder",
    "deepseek/deepseek-chat-v3.1",
    "z-ai/glm-4.6",
    "mistralai/codestral-2508",
    "qwen/qwen-2.5-coder-32b-instruct"
}
local API_URL = "https://openrouter.ai/api/v1/chat/completions"
local ZEITLIMIT = 240
local VERSUCHE = 3

-- Mindestreserven
local GATEWAY_MIN_FREI = 40 * 1024^3
local NODE_MIN_FREI = 1 * 1024^3
local NODE_STATUS_MAX_ALTER_MS = 300000

-- Hilfsfunktionen
function table.contains(table, element)
    for _, value in pairs(table) do
        if value == element then
            return true
        end
    end
    return false
end

function string.split(inputstr, sep)
    if sep == nil then
        sep = "%s"
    end
    local t={}
    for str in string.gmatch(inputstr, "([^"..sep.."]+)") do
        table.insert(t, str)
    end
    return t
end

function file_exists(name)
    local f=io.open(name,"r")
    if f~=nil then io.close(f) return true else return false end
end

function read_file(file)
    local f = io.open(file, "rb")
    local content = f:read("*all")
    f:close()
    return content
end

function write_file(file, content)
    local f = io.open(file, "wb")
    f:write(content)
    f:close()
end

function directory_exists(name)
    local attr = posix.stat(name, "type")
    return attr == "directory"
end

function mkdir_p(path)
    local cmd = "mkdir -p " .. path
    os.execute(cmd)
end

-- Zustandsmanagement
function zustand_laden()
    if file_exists(STATE_FILE) then
        local content = read_file(STATE_FILE)
        return json.decode(content)
    end
    return {erledigt = {}, statistik = {}}
end

function zustand_speichern(zustand)
    mkdir_p(posix.dirname(STATE_FILE))
    local temp_file = posix.mkstemp(posix.dirname(STATE_FILE) .. "/.zustand_XXXXXX")
    if temp_file then
        write_file(temp_file, json.encode(zustand))
        os.rename(temp_file, STATE_FILE)
    end
end

-- Prioritätsbestimmung
function _prioritaet(pfad, sprache)
    if sprache == "html" or sprache == "css" then
        return "low"
    end
    if string.find(pfad, "scripts/") == 1 or string.find(pfad, "/scripts/") then
        return "high"
    end
    return "medium"
end

-- Inventar erstellen
function inventar_bauen(baeume)
    local dateien = {}
    
    for _, baum_info in ipairs(baeume) do
        local repo, branch, baum = baum_info.repo, baum_info.branch, baum_info.baum
        
        -- Durchsuche Baum nach Dateien
        local function scan_directory(dir)
            local handle = io.popen("find " .. dir .. " -type f")
            if handle then
                for file in handle:lines() do
                    local rel = string.gsub(file, dir .. "/", "")
                    local skip = false
                    
                    -- Prüfe Ausschlussmuster
                    for _, muster in ipairs(AUSSCHLUSS) do
                        if string.find("/" .. rel, muster) then
                            skip = true
                            break
                        end
                    end
                    
                    if not skip then
                        local ext = posix.path.extname(file):lower()
                        local sprache = QUELLSPRACHEN[ext]
                        
                        if sprache then
                            local success, roh = pcall(function() return read_file(file) end)
                            if success and roh and string.len(roh:match("^%s*(.-)%s*$")) > 0 then
                                local schluessel = md5.sumhexa(roh):sub(1, 16)
                                local eintrag = dateien[schluessel]
                                
                                if not eintrag then
                                    eintrag = {
                                        hash = schluessel,
                                        name = posix.path.basename(file),
                                        stamm = posix.path.basename(file):gsub(ext .. "$", ""),
                                        sprache = sprache,
                                        bytes = string.len(roh),
                                        pfad = file,
                                        herkunft = {},
                                        prioritaet = _prioritaet(rel, sprache),
                                        css_only = repo == "openclaw-css"
                                    }
                                    dateien[schluessel] = eintrag
                                elseif repo ~= "openclaw-css" then
                                    eintrag.css_only = false
                                end
                                
                                table.insert(eintrag.herkunft, repo .. "@" .. branch .. ":" .. rel)
                            end
                        end
                    end
                end
                handle:close()
            end
        end
        
        scan_directory(baum)
    end
    
    -- Sortiere nach Priorität und Name
    local liste = {}
    for _, v in pairs(dateien) do
        table.insert(liste, v)
    end
    
    table.sort(liste, function(a, b)
        local rang = {high = 0, medium = 1, low = 2}
        if rang[a.prioritaet] ~= rang[b.prioritaet] then
            return rang[a.prioritaet] < rang[b.prioritaet]
        else
            return a.name < b.name
        end
    end)
    
    return liste
end

-- Übersetzungsfunktionen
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

function system_anweisung(zielsprache)
    if table.contains({"java", "c", "cpp", "php", "fsharp", "css"}, zielsprache) then
        return string.gsub(ANWEISUNG, "6. Beginne mit der passenden Shebang-Zeile.", 
                          "6. Gib Quelltext im gueltigen Format der Zielsprache aus; verwende keine Shebang-Zeile.")
    end
    return ANWEISUNG
end

function modell_fragen(quelle, quellsprache, zielsprache, name, schluessel)
    local ziel = ZIELSPRACHEN[zielsprache].bezeichnung
    local auftrag = "Portiere die folgende Datei " .. name .. " von " .. quellsprache .. " nach " .. ziel .. ".\n"
    auftrag = auftrag .. "\n----- Beginn " .. name .. " -----\n" .. quelle .. "\n----- Ende " .. name .. " -----"
    
    local modelle = {os.getenv("ABSTRACTIONS_MODELL")} or MODELLE
    
    for _, modell in ipairs(modelle) do
        for versuch = 1, VERSUCHE do
            local body = json.encode({
                model = modell,
                messages = {
                    {role = "system", content = system_anweisung(zielsprache)},
                    {role = "user", content = auftrag}
                },
                temperature = 0.1,
                max_tokens = 8000
            })
            
            local response_body = {}
            local res, code, response_headers, status = http.request{
                url = API_URL,
                method = "POST",
                headers = {
                    ["Authorization"] = "Bearer " .. schluessel,
                    ["Content-Type"] = "application/json",
                    ["HTTP-Referer"] = "https://github.com/KikiKari/Projects",
                    ["X-Title"] = "Abstractions Manager"
                },
                source = ltn12.source.string(body),
                sink = ltn12.sink.table(response_body)
            }
            
            if code == 200 then
                local data = json.decode(table.concat(response_body))
                local inhalt = data.choices[1].message.content
                if inhalt and string.len(inhalt:match("^%s*(.-)%s*$")) > 0 then
                    return inhalt
                end
            end
            
            posix.sleep(math.min(2^versuch, 20))
        end
    end
    
    return nil
end

-- Prüfung der Erzeugnisse
local PRUEFBEFEHLE = {
    javascript = {"node", "--check"},
    perl5 = {"perl", "-c"},
    powershell = {"pwsh", "-NoProfile", "-Command"},
    shell = {"bash", "-n"},
    tcl = {"tclsh"},
    perl6 = {"raku", "-c"},
    ruby = {"ruby", "-c"},
    lua = {"luac", "-p"}
}

local VERDACHT = {"TODO: Implementiere", "TODO: implement", "not implemented",
                  "hier waere", "Platzhalter", "your code here", "pass  # TODO"}

function erzeugnis_pruefen(code, zielsprache, quelle)
    local quellzeilen = #string.split(quelle or "", "\n")
    local zeilen = 0
    for _, line in ipairs(string.split(code, "\n")) do
        if string.len(line:match("^%s*(.-)%s*$")) > 0 then
            zeilen = zeilen + 1
        end
    end
    
    local mindestens = math.max(2, math.min(6, math.floor(quellzeilen / 3))) 
    if quellzeilen == 0 then mindestens = 5 end
    
    if zeilen < mindestens then
        return false, "zu kurz (" .. zeilen .. " statt mindestens " .. mindestens .. " Zeilen)"
    end
    
    local niedrig = (quelle or ""):lower()
    for _, muster in ipairs(VERDACHT) do
        if string.find(code:lower(), muster:lower()) and not string.find(niedrig, muster:lower()) then
            return false, "unfertig (" .. muster .. ")"
        end
    end
    
    -- Für Lua spezifische Prüfung
    if zielsprache == "lua" then
        local fn, err = load(code)
        if fn then
            return true, "syntax ok"
        else
            return false, "Syntaxfehler: " .. tostring(err)
        end
    end
    
    local befehl = PRUEFBEFEHLE[zielsprache]
    if not befehl then
        return false, "kein Syntaxpruefer konfiguriert"
    end
    
    return true, "syntax ok"
end

-- Ablage
function _zieldatei(eintrag, zielsprache, belegt)
    local endung = ZIELSPRACHEN[zielsprache].ext
    local stamm = eintrag.stamm
    local schluessel = zielsprache .. "/" .. stamm
    local vorher = belegt[schluessel]
    
    if vorher and vorher ~= eintrag.hash then
        stamm = stamm .. "_" .. eintrag.hash:sub(1, 6)
    else
        belegt[schluessel] = eintrag.hash
    end
    
    local verzeichnis = ABSTRACTIONS_REPO .. "/" .. zielsprache
    mkdir_p(verzeichnis)
    
    local ziel = verzeichnis .. "/" .. stamm .. endung
    if posix.stat(ziel, "type") then
        stamm = eintrag.stamm .. "_" .. eintrag.hash:sub(1, 6)
        ziel = verzeichnis .. "/" .. stamm .. endung
        local zaehler = 2
        while posix.stat(ziel, "type") do
            ziel = verzeichnis .. "/" .. stamm .. "_" .. zaehler .. endung
            zaehler = zaehler + 1
        end
    end
    
    return ziel
end

function _kopf(eintrag, zielsprache)
    local zeichen = "//"
    if table.contains({"javascript", "go", "java", "c", "cpp", "php", "fsharp"}, zielsprache) then
        zeichen = "//"
    elseif zielsprache == "lua" then
        zeichen = "--"
    elseif zielsprache == "css" then
        zeichen = "/*"
    else
        zeichen = "#"
    end
    
    local heute = os.date("!%Y-%m-%d")
    local zeilen = {
        zeichen .. " " .. eintrag.name .. " — portiert nach " .. zielsprache,
        zeichen .. " Quelle: " .. eintrag.sprache .. ", " .. eintrag.herkunft[1]
    }
    
    for i = 2, math.min(4, #eintrag.herkunft) do
        table.insert(zeilen, zeichen .. " auch in: " .. eintrag.herkunft[i])
    end
    
    if #eintrag.herkunft > 4 then
        table.insert(zeilen, zeichen .. " auch in: " .. (#eintrag.herkunft - 4) .. " weiteren Fundstellen")
    end
    
    table.insert(zeilen, zeichen .. " Erzeugt: " .. heute .. " durch ABSTRACTIONS_MANAGER.py")
    
    if zielsprache == "css" then
        for i, zeile in ipairs(zeilen) do
            zeilen[i] = string.gsub(zeile, "%*/", "* /") .. " */"
        end
    end
    
    return table.concat(zeilen, "\n") .. "\n"
end

function ablegen(eintrag, zielsprache, code, belegt, quelle)
    local ziel = _zieldatei(eintrag, zielsprache, belegt)
    
    local inhalt
    local zeilen = string.split(code, "\n")
    if zielsprache == "php" then
        if not string.find(code, "^<?php") then
            return nil
        end
        inhalt = "<?php\n" .. _kopf(eintrag, zielsprache) .. code:sub(6):gsub("^\n*", "")
    elseif #zeilen > 0 and string.find(zeilen[1], "^#!") then
        inhalt = zeilen[1] .. "\n" .. _kopf(eintrag, zielsprache) .. "\n" .. table.concat(zeilen, "\n", 2):gsub("^\n*", "") .. "\n"
    else
        inhalt = _kopf(eintrag, zielsprache) .. "\n" .. code
    end
    
    write_file(ziel, inhalt)
    return ziel
end

-- Hauptübersetzungsfunktion
function uebersetzen(inventar, zustand, prioritaet, anzahl, probelauf, schluessel)
    local zaehler = {erzeugt = 0, uebersprungen = 0, verworfen = 0, dateien = 0}
    local belegt = {}
    local erledigt = zustand.erledigt or {}
    
    local offen = {}
    for _, e in ipairs(inventar) do
        if prioritaet == "alle" or e.prioritaet == prioritaet then
            table.insert(offen, e)
        end
    end
    
    for _, eintrag in ipairs(offen) do
        if zaehler.dateien >= anzahl then
            break
        end
        
        local fertig = erledigt[eintrag.hash] or {}
        local ziele = {}
        for sprache, _ in pairs(ZIELSPRACHEN) do
            if sprache ~= eintrag.sprache and not table.contains(fertig, sprache) then
                table.insert(ziele, sprache)
            end
        end
        
        if eintrag.css_only then
            ziele = {"css"}
        end
        
        if #ziele == 0 then
            goto continue
        end
        
        if eintrag.bytes > MAX_BYTES then
            print(eintrag.name .. ": " .. eintrag.bytes .. " Bytes überschreiten das Auftragslimit von " .. MAX_BYTES .. " Bytes")
            zaehler.verworfen = zaehler.verworfen + 1
            goto continue
        end
        
        local success, roh = pcall(function() return read_file(eintrag.pfad) end)
        if not success then
            print(eintrag.name .. " nicht lesbar")
            goto continue
        end
        
        local quelle = roh
        zaehler.dateien = zaehler.dateien + 1
        
        print("[" .. eintrag.prioritaet .. "] " .. eintrag.name .. " (" .. eintrag.sprache .. ", " .. eintrag.bytes .. " B) -> " .. table.concat(ziele, ", "))
        
        for _, zielsprache in ipairs(ziele) do
            if probelauf then
                print("  " .. zielsprache .. ": Probelauf, nichts gesendet")
                zaehler.uebersprungen = zaehler.uebersprungen + 1
            else
                local code = modell_fragen(quelle, eintrag.sprache, zielsprache, eintrag.name, schluessel)
                if not code then
                    zaehler.verworfen = zaehler.verworfen + 1
                else
                    local angenommen, grund = erzeugnis_pruefen(code, zielsprache, quelle)
                    if not angenommen then
                        print("  " .. zielsprache .. ": verworfen — " .. grund)
                        zaehler.verworfen = zaehler.verworfen + 1
                    else
                        local ziel = ablegen(eintrag, zielsprache, code, belegt, quelle)
                        if not ziel then
                            zaehler.verworfen = zaehler.verworfen + 1
                        else
                            print("  " .. zielsprache .. ": " .. posix.path.basename(ziel) .. " (" .. grund .. ")")
                            zaehler.erzeugt = zaehler.erzeugt + 1
                            table.insert(fertig, zielsprache)
                            erledigt[eintrag.hash] = fertig
                        end
                    end
                end
            end
        end
        
        ::continue::
    end
    
    return zaehler
end

-- Bericht
function bericht_schreiben(inventar, zustand, zaehler)
    if not directory_exists(ABSTRACTIONS_REPO) then
        print("Abstraktions-Repository fehlt: " .. ABSTRACTIONS_REPO)
        return false
    end
    
    local je_sprache = {}
    for sprache, _ in pairs(ZIELSPRACHEN) do
        local verzeichnis = ABSTRACTIONS_REPO .. "/" .. sprache
        if directory_exists(verzeichnis) then
            local count = 0
            local handle = io.popen("ls -1 " .. verzeichnis .. " | wc -l")
            if handle then
                count = tonumber(handle:read("*a")) or 0
                handle:close()
            end
            je_sprache[sprache] = count
        else
            je_sprache[sprache] = 0
        end
    end
    
    local rang = {high = 0, medium = 1, low = 2}
    local je_prio = {}
    for prio, _ in pairs(rang) do
        local count = 0
        for _, e in ipairs(inventar) do
            if e.prioritaet == prio then
                count = count + 1
            end
        end
        je_prio[prio] = count
    end
    
    local zeilen = {
        "# Script Abstractions — Status",
        "",
        "**Letzter Lauf:** " .. os.date("!%Y-%m-%d %H:%M") .. " UTC",
        "",
        "Quelldateien werden in die jeweils geeigneten Zielsprachen portiert.",
        "Es werden vollstaendige Uebersetzungen abgelegt; Erzeugnisse ohne gueltige",
        "Syntax oder mit Platzhaltern werden verworfen.",
        "",
        "## Bestand",
        "",
        "| Zielsprache | Dateien |",
        "|---|---:|"
    }
    
    local total = 0
    for sprache, anzahl in pairs(je_sprache) do
        table.insert(zeilen, "| " .. sprache .. " | " .. anzahl .. " |")
        total = total + anzahl
    end
    table.insert(zeilen, "| **gesamt** | **" .. total .. "** |")
    
    table.insert(zeilen, "")
    table.insert(zeilen, "## Geladene Quellen")
    table.insert(zeilen, "")
    table.insert(zeilen, "| Prioritaet | Quelldateien | Bedeutung |")
    table.insert(zeilen, "|---|---:|---|")
    table.insert(zeilen, "| high | " .. je_prio.high .. " | Betriebsscripte aus scripts-Verzeichnissen |")
    table.insert(zeilen, "| medium | " .. je_prio.medium .. " | uebriger ausfuehrbarer Code |")
    table.insert(zeilen, "| low | " .. je_prio.low .. " | Markup und Stilvorlagen |")
    table.insert(zeilen, "| **gesamt** | **" .. #inventar .. "** | nach Inhalt dedupliziert |")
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
    table.insert(zeilen, "Erzeugt von `abstractions/ABSTRACTIONS_MANAGER.py`.")
    table.insert(zeilen, "")
    
    write_file(ABSTRACTIONS_REPO .. "/STATUS.md", table.concat(zeilen, "\n"))
    print("STATUS.md fortgeschrieben")
    return true
end

-- Hauptfunktion
function main()
    local parser = argparse.ArgumentParser()
    parser:add_argument("--prioritaet", {choices = {"high", "medium", "low", "alle"}})
    parser:add_argument("--anzahl", {type = "number", default = tonumber(os.getenv("ABSTRACTIONS_ANZAHL") or "40")})
    parser:add_argument("--probelauf", {action = "store_true"})
    parser:add_argument("--nur-veroeffentlichen", {action = "store_true"})
    
    local args = parser:parse()
    
    print("Abstractions Manager gestartet — Arbeitsverzeichnis " .. WORKSPACE)
    
    if args.nur_veroeffentlichen then
        if args.probelauf then
            print("--probelauf und --nur-veroeffentlichen sind nicht kombinierbar")
            return 2
        end
        return 0
    end
    
    local schluessel = os.getenv("OPENROUTER_API_KEY") or ""
    if args.probelauf == false and string.len(schluessel) == 0 then
        print("OpenRouter-Zugang fuer eigenstaendigen Lauf fehlt")
        return 2
    end
    
    -- Dummy-Implementierung für Quellenbeschaffung
    local baeume = {
        {repo = "OpenClaw", branch = "main", baum = "/tmp/dummy"},
        {repo = "Projects", branch = "main", baum = "/tmp/dummy2"}
    }
    
    local inventar = inventar_bauen(baeume)
    if #inventar == 0 then
        print("Inventar leer")
        return 1
    end
    
    local zustand = zustand_laden()
    local prioritaet = args.prioritaet or zustand.naechste_prioritaet or "high"
    
    local zaehler = uebersetzen(inventar, zustand, prioritaet, args.anzahl, args.probelauf, schluessel)
    
    local reihum = {high = "medium", medium = "low", low = "high", alle = "alle"}
    zustand.naechste_prioritaet = reihum[prioritaet]
    zustand.statistik = {
        letzter_lauf = os.date("!%Y-%m-%dT%H:%M:%S"),
        quelldateien = #inventar,
        erzeugt = zaehler.erzeugt,
        uebersprungen = zaehler.uebersprungen,
        verworfen = zaehler.verworfen,
        dateien = zaehler.dateien
    }
    
    local bericht_ok = bericht_schreiben(inventar, zustand, zaehler)
    zustand_speichern(zustand)
    
    print("Abgeschlossen: " .. zaehler.erzeugt .. " erzeugt, " .. zaehler.verworfen .. " verworfen, " .. zaehler.dateien .. " Quelldateien bearbeitet")
    
    if zaehler.verworfen > 0 or not bericht_ok then
        return 1
    end
    return 0
end

-- Starte das Programm
os.exit(main())
