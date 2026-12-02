#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "554c8942863b35015a53a0938f48b7eb61c6e562de046c026816f46270999f6f", "source_sha256": "cc42f5ac5bb81f85f36374ef4f2b53d7c2f9837b601cde5059849a307c543c5b", "target_language": "ruby"}
# check-profile.js — portiert nach ruby
# Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-profile.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# LEGACY PROTOTYPE: broad visual selectors may produce false positives.
# Use tiktok-monitor/tiktok_dispatch.py for account-scoped classification.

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
options.add_preference('userAgent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36')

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
      button = driver.find_element(:css, selector)
      button.click
      sleep(1)
      break
    rescue Selenium::WebDriver::Error::NoSuchElementError
      next
    end
  end

  # Warte auf vollständiges Laden
  sleep(3)
  begin
    driver.manage.timeouts.implicit_wait = 5
  rescue StandardError
  end
  sleep(2)

  # Check 1: data-e2e="live-icon"
  live_icon = nil
  begin
    live_icon = driver.find_element(:css, '[data-e2e="live-icon"]')
  rescue Selenium::WebDriver::Error::NoSuchElementError
  end

  # Check 2: LIVE Badge (exakter Text-Match, nicht substring)
  live_badge_visible = false
  begin
    elements = driver.find_elements(:xpath, "//*[text()='LIVE' or text()='live' or text()='Live']")
    live_badge_visible = !elements.empty?
  rescue StandardError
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
      
      # Selenium kann keine direkte Style-Abfrage wie in JS machen, daher vereinfachte Prüfung
      # Wir prüfen stattdessen bekannte Live-Klassen oder Attribute
      parent = profile_img.find_element(:xpath, '..') rescue nil
      if parent
        classes = parent.attribute('class') || ''
        if classes.include?('live') || classes.include?('Live') || classes.include?('LIVE')
          has_live_border = true
          break
        end
      end
    rescue Selenium::WebDriver::Error::NoSuchElementError
      next
    end
  end

  # Check 4: Live-Link
  has_live_link = false
  begin
    driver.find_element(:css, 'a[href*="/live"]')
    has_live_link = true
  rescue Selenium::WebDriver::Error::NoSuchElementError
  end

  # Check 5: Live-Indikator Klasse
  live_indicator = nil
  begin
    live_indicator = driver.find_element(:css, '[class*="live-indicator"], div[class*="LiveBadge"]')
  rescue Selenium::WebDriver::Error::NoSuchElementError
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
