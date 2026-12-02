#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "c9445473d487c9e972afba34f89e0732e99cd85d75d10f4aee1090e6835758fd", "source_sha256": "88a5f9a4aff0e1b8e6e4e360625cee96c265ef41648fe27846945d2aea686943", "target_language": "ruby"}
# check-profile.js — portiert nach ruby
# Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-profile.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# @deprecated Legacy implementation. Use workspace/skills/tiktok-live*/.
# Current behavior: /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md

require 'selenium-webdriver'
require 'json'
require 'time'

username = ARGV[0]
if username.nil?
  STDERR.puts 'Usage: ruby check-profile.rb <username>'
  exit 1
end

options = Selenium::WebDriver::Chrome::Options.new
options.add_argument('--headless=new')
options.add_argument('--no-sandbox')
options.add_argument('--disable-dev-shm-usage')
options.add_argument('--window-size=1920,1080')
options.add_argument('--user-agent=Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36')

driver = Selenium::WebDriver.for(:chrome, options: options)

begin
  driver.navigate.to("https://www.tiktok.com/@#{username}")
  sleep(2)
  
  # DSGVO-Banner schließen
  consent_selectors = [
    'button:contains("Verstanden")',
    '[data-e2e="cookie-banner-accept"]',
    'button:contains("Accept")',
    'button:contains("Akzeptieren")',
    'button:contains("Alle akzeptieren")',
    'button:contains("Allow all")',
    'button:contains("Accept all")'
  ]
  
  consent_selectors.each do |selector|
    begin
      btn = driver.find_element(:css, selector)
      btn.click
      sleep(1)
      break
    rescue Selenium::WebDriver::Error::NoSuchElementError
      next
    end
  end
  
  # Warte auf vollständiges Laden
  sleep(3)
  
  # Check 1: data-e2e="live-icon"
  live_icon = nil
  begin
    live_icon = driver.find_element(:css, '[data-e2e="live-icon"]')
  rescue Selenium::WebDriver::Error::NoSuchElementError
    live_icon = nil
  end
  
  # Check 2: LIVE Badge (exakter Text-Match, nicht substring)
  live_badge_visible = false
  begin
    elements = driver.find_elements(:xpath, "//*[text()[normalize-space()='LIVE']]")
    live_badge = elements.first unless elements.empty?
    live_badge_visible = !live_badge.nil? && live_badge.displayed?
  rescue
    live_badge_visible = false
  end
  
  # Check 3: Roter Rahmen um Profilbild
  has_live_border = false
  profile_selectors = [
    'img[data-e2e="avatar"]',
    'div[data-e2e="profile-avatar"] img',
    '[class*="avatar"] img'
  ]
  
  profile_selectors.each do |selector|
    begin
      profile_img = driver.find_element(:css, selector)
      if profile_img
        # In Ruby/Selenium können wir nicht direkt getComputedStyle abrufen
        # Daher prüfen wir einige bekannte CSS-Klassen oder Attribute
        border_color = profile_img.css_value('border-color') rescue ''
        outline_color = profile_img.css_value('outline-color') rescue ''
        box_shadow = profile_img.css_value('box-shadow') rescue ''
        
        red_indicators = [border_color, outline_color]
        red_indicators.each do |color|
          if color&.include?('255') || color&.include?('fe2c55') || color&.include?('#fe2c')
            has_live_border = true
            break
          end
        end
        
        if box_shadow&.include?('255') || box_shadow&.include?('254')
          has_live_border = true
        end
        
        if has_live_border
          break
        end
      end
    rescue
      next
    end
  end
  
  # Check 4: Live-Link
  live_link = nil
  has_live_link = false
  begin
    live_link = driver.find_element(:css, 'a[href*="/live"]')
    has_live_link = !live_link.nil?
  rescue Selenium::WebDriver::Error::NoSuchElementError
    has_live_link = false
  end
  
  # Check 5: Live-Indikator Klasse
  live_indicator = nil
  begin
    live_indicator = driver.find_element(:css, '[class*="live-indicator"], div[class*="LiveBadge"]')
  rescue Selenium::WebDriver::Error::NoSuchElementError
    live_indicator = nil
  end
  
  is_live = !live_icon.nil? || live_badge_visible || has_live_border || has_live_link || !live_indicator.nil?
  url = driver.current_url
  
  result = {
    username: username,
    isLive: is_live,
    url: url,
    timestamp: Time.now.utc.iso8601,
    indicators: {
      liveIcon: !live_icon.nil?,
      liveBadge: live_badge_visible,
      liveBorder: has_live_border,
      liveLink: has_live_link,
      liveIndicator: !live_indicator.nil?
    }
  }
  
  puts JSON.pretty_generate(result)
  driver.quit
  exit(is_live ? 0 : 1)
  
rescue => error
  driver.quit
  STDERR.puts JSON.generate({ error: true, message: error.message })
  exit 1
end
