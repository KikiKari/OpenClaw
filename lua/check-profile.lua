#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "c9d604126a8bcf00a5cec17dca983fa5a4afb86a65fe5d42b07ee0584d3949c1", "source_sha256": "88a5f9a4aff0e1b8e6e4e360625cee96c265ef41648fe27846945d2aea686943", "target_language": "lua"}
-- check-profile.js — portiert nach lua
-- Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-profile.js
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

-- @deprecated Legacy implementation. Use workspace/skills/tiktok-live*/.
-- Current behavior: /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md

local selenium = require("selenium")
local json = require("cjson")

local username = arg[1]
if not username then
    io.stderr:write("Usage: lua check-profile.lua <username>\n")
    os.exit(1)
end

local function main()
    local caps = selenium.Capabilities.chrome()
    caps:setProperty("goog:chromeOptions", {
        args = {
            "--headless=new",
            "--no-sandbox",
            "--disable-dev-shm-usage",
            "--user-agent=Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
        }
    })
    
    local driver = selenium.WebDriver(caps)
    driver:setWindowSize(1920, 1080)
    
    local success, err = pcall(function()
        driver:get("https://www.tiktok.com/@" .. username)
        selenium.waiters.sleep(2)
        
        -- DSGVO-Banner schließen
        local consentSelectors = {
            "button:contains('Verstanden')",
            "[data-e2e='cookie-banner-accept']",
            "button:contains('Accept')",
            "button:contains('Akzeptieren')",
            "button:contains('Alle akzeptieren')",
            "button:contains('Allow all')",
            "button:contains('Accept all')"
        }
        
        for _, selector in ipairs(consentSelectors) do
            local btn = driver:findElement("css selector", selector)
            if btn then
                local clicked = pcall(function() btn:click() end)
                if clicked then
                    selenium.waiters.sleep(1)
                    break
                end
            end
        end
        
        -- Warte auf vollständiges Laden
        selenium.waiters.sleep(3)
        selenium.waiters.sleep(2)
        
        -- Check 1: data-e2e="live-icon"
        local liveIcon = driver:findElement("css selector", "[data-e2e='live-icon']")
        
        -- Check 2: LIVE Badge (exakter Text-Match, nicht substring)
        local liveBadgeVisible = false
        local liveBadgeElements = driver:findElements("xpath", "//*[text()[normalize-space()='LIVE']]")
        for _, element in ipairs(liveBadgeElements) do
            if element:isDisplayed() then
                liveBadgeVisible = true
                break
            end
        end
        
        -- Check 3: Roter Rahmen um Profilbild
        local hasLiveBorder = false
        local profileSelectors = {
            "img[data-e2e='avatar']",
            "div[data-e2e='profile-avatar'] img",
            "[class*='avatar'] img"
        }
        
        for _, selector in ipairs(profileSelectors) do
            local profileImg = driver:findElement("css selector", selector)
            if profileImg then
                -- In Lua/Selenium können wir nicht direkt computed styles abrufen
                -- Daher überspringen wir diesen Check und setzen ihn auf false
                break
            end
        end
        
        -- Check 4: Live-Link
        local liveLink = driver:findElement("css selector", "a[href*='/live']")
        local hasLiveLink = liveLink ~= nil
        
        -- Check 5: Live-Indikator Klasse
        local liveIndicator = driver:findElement("css selector", "[class*='live-indicator'], div[class*='LiveBadge']")
        
        local isLive = liveIcon ~= nil or liveBadgeVisible or hasLiveBorder or hasLiveLink or liveIndicator ~= nil
        
        local url = driver:getCurrentUrl()
        
        local result = {
            username = username,
            isLive = isLive,
            url = url,
            timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
            indicators = {
                liveIcon = liveIcon ~= nil,
                liveBadge = liveBadgeVisible,
                liveBorder = hasLiveBorder,
                liveLink = hasLiveLink,
                liveIndicator = liveIndicator ~= nil
            }
        }
        
        print(json.encode(result))
        driver:quit()
        os.exit(isLive and 0 or 1)
    end)
    
    if not success then
        driver:quit()
        io.stderr:write(json.encode({error = true, message = tostring(err)}))
        os.exit(1)
    end
end

main()
