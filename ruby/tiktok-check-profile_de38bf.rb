#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "4f7ccd7b1d7178add96501c0bbab33d763a9bd0e616edb802ca1e3bada859b88", "source_sha256": "de38bfaec055c6550caf4521d2e1fce4a2568e662cd1d591a7577b0f5eb580c3", "target_language": "ruby"}
# tiktok-check-profile.js — portiert nach ruby
# Quelle: javascript, workspace@local:skills/tiktok-live/scripts/tiktok-check-profile.js
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

# frozen_string_literal: true

# TikTok Live Status Checker
# Prüft ausschließlich profilgebundene Live-Indikatoren.
# Der allgemeine TikTok-Navigationspunkt "LIVE" ist kein Statussignal.
# Unterstützt @handle-Normalisierung und optionalen Node-Lastschutz
# via TIKTOK_MAX_LOAD_PER_CPU (Exit-Code 75 bei NODE_BUSY).

require 'json'
require 'os'
require 'net/http'
require 'uri'
require 'time'
require 'selenium-webdriver'
require 'selenium/console_logger'

# Konfiguration
BROWSER = :chrome
HEADLESS = true
USER_AGENT = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'
VIEWPORT = { width: 1920, height: 1080 }
TIMEOUT = 30

# Prüfen auf Befehlszeilenargument
if ARGV.empty?
  warn 'Usage: ruby tiktok-check-profile.rb <username>'
  exit 1
end

raw_username = ARGV[0]
username = raw_username.sub(/^@+/, '')
if username.empty?
  warn 'Username must not be empty'
  exit 1
end

def reject_busy_node
  limit = ENV['TIKTOK_MAX_LOAD_PER_CPU']&.to_f
  return unless limit.finite? && limit > 0

  cpu_count = [1, OS.cpus.length].max
  normalized_load = OS.loadavg.first / cpu_count
  if normalized_load > limit
    warn "NODE_BUSY normalizedLoad=#{normalized_load.round(2)} limit=#{limit}"
    exit 75
  end
end

reject_busy_node

def check_live_status(username)
  options = Selenium::WebDriver::Chrome::Options.new
  options.add_argument('--headless=new') if HEADLESS
  options.add_argument("--user-agent=#{USER_AGENT}")
  options.add_argument('--disable-gpu')
  options.add_argument('--no-sandbox')
  options.add_argument('--disable-dev-shm-usage')

  driver = Selenium::WebDriver.for(BROWSER, options: options)
  driver.manage.window.size = Selenium::WebDriver::Dimension.new(VIEWPORT[:width], VIEWPORT[:height])

  begin
    driver.navigate.to("https://www.tiktok.com/@#{username}")
    sleep(2)

    # DSGVO-Banner schließen - mehrere Varianten probieren
    # Variante 1: "Verstanden" Button (deutsch)
    begin
      verstanden_button = driver.find_element(xpath: '//button[contains(text(), "Verstanden") or contains(@data-e2e, "cookie-banner-accept") or contains(text(), "Accept")]')
      verstanden_button.click
      sleep(1)
    rescue Selenium::WebDriver::Error::NoSuchElementError
      # Ignorieren, falls nicht vorhanden
    end

    # Variante 2: Andere Cookie-Buttons
    cookie_selectors = [
      '//button[contains(text(), "Akzeptieren")]',
      '//button[contains(text(), "Alle akzeptieren")]',
      '//button[contains(text(), "Allow all")]',
      '//button[contains(text(), "Accept all")]',
      '//button[contains(@class, "TUXButton") and contains(text(), "Accept")]',
      '//*[contains(@data-testid, "cookie-policy-banner-accept")]'
    ]

    cookie_selectors.each do |selector|
      begin
        btn = driver.find_element(xpath: selector)
        btn.click
        sleep(0.5)
        break
      rescue Selenium::WebDriver::Error::NoSuchElementError
        # Nächsten Selektor probieren
      end
    end

    sleep(3)
    begin
      driver.wait(timeout: 5).until { driver.execute_script('return document.readyState') == 'complete' }
    rescue Selenium::WebDriver::Error::TimeOutError
      # Ignorieren - Seite sollte trotzdem genug geladen sein
    end

    sleep(2)

    # Screenshot für Debugging (optional, nur wenn DEBUG=1)
    if ENV['DEBUG'] == '1'
      driver.save_screenshot("/tmp/tiktok-#{username}.png")
    end

    # Check for LIVE indicators
    # Method 1: data-e2e="live-icon"
    live_icon_visible = false
    begin
      profile_scope = driver.find_element(xpath: '//*[contains(@data-e2e, "creator-page-header") or contains(@data-e2e, "profile-avatar")]')
      live_icon = profile_scope.find_element(xpath: '//*[contains(@data-e2e, "live-icon")]')
      live_icon_visible = live_icon.displayed?
    rescue Selenium::WebDriver::Error::NoSuchElementError
      # Ignorieren
    end

    # Method 2: LIVE text/badge (scoped to profile header/avatar)
    live_badge_visible = false
    begin
      profile_scope = driver.find_element(xpath: '//*[contains(@data-e2e, "creator-page-header") or contains(@data-e2e, "profile-avatar")]')
      live_badge = profile_scope.find_element(xpath: '//span[contains(text(), "LIVE") or contains(text(), "LIVE")]')
      live_badge_visible = live_badge.displayed?
    rescue Selenium::WebDriver::Error::NoSuchElementError
      # Ignorieren
    end

    # Method 3: Roter Rahmen um Profilbild - mehrere Selektoren
    profile_selectors = [
      '//img[contains(@data-e2e, "avatar")]',
      '//div[contains(@data-e2e, "profile-avatar")]//img',
      '//div[contains(@data-e2e, "creator-page-header")]//img[contains(@alt, "profile")]'
    ]

    has_live_border = false
    profile_selectors.each do |selector|
      begin
        profile_img = driver.find_element(xpath: selector)
        styles = driver.execute_script(<<~JS, profile_img)
          const el = arguments[0];
          const computed = window.getComputedStyle(el);
          const parent = el.parentElement;
          const parentComputed = parent ? window.getComputedStyle(parent) : null;
          return {
            borderColor: computed.borderColor,
            borderStyle: computed.borderStyle,
            borderWidth: computed.borderWidth,
            outlineColor: computed.outlineColor,
            boxShadow: computed.boxShadow,
            parentBorderColor: parentComputed ? parentComputed.borderColor : null,
            parentBorderStyle: parentComputed ? parentComputed.borderStyle : null,
            parentBorderWidth: parentComputed ? parentComputed.borderWidth : null
          };
        JS

        red_indicators = [
          styles['borderColor'],
          styles['outlineColor'],
          styles['parentBorderColor']
        ]

        red_indicators.each do |color|
          next if color.nil? || color.empty?
          if color.include?('255') || color.include?('red') || color.include?('rgb(254') || color.include?('fe2c55') || color.include?('#fe2c')
            has_live_border = true
            break
          end
        end

        # Box-Shadow für Live-Indikator (TikTok nutzt oft Glow-Effekte)
        if styles['boxShadow'] && (styles['boxShadow'].include?('255') || styles['boxShadow'].include?('254'))
          has_live_border = true
        end

        break if has_live_border
      rescue Selenium::WebDriver::Error::NoSuchElementError
        # Nächsten Selektor probieren
      end
    end

    # Method 4: Check für Live-Link oder Live-Button
    has_live_link = false
    begin
      live_link = driver.find_element(xpath: "//a[contains(@href, '/@#{username}/live')]")
      has_live_link = live_link.displayed?
    rescue Selenium::WebDriver::Error::NoSuchElementError
      # Ignorieren
    end

    # Method 5: Check für pulsierenden roten Punkt (Live-Indikator)
    live_indicator_visible = false
    begin
      profile_scope = driver.find_element(xpath: '//*[contains(@data-e2e, "creator-page-header") or contains(@data-e2e, "profile-avatar")]')
      live_indicator = profile_scope.find_element(xpath: '//*[contains(@class, "live-indicator") or contains(@class, "LiveBadge")]')
      live_indicator_visible = live_indicator.displayed?
    rescue Selenium::WebDriver::Error::NoSuchElementError
      # Ignorieren
    end

    is_live = live_icon_visible || live_badge_visible || has_live_border || has_live_link || live_indicator_visible

    result = {
      username: username,
      isLive: is_live,
      timestamp: Time.now.utc.iso8601,
      indicators: {
        liveIcon: live_icon_visible,
        liveBadge: live_badge_visible,
        liveBorder: has_live_border,
        liveLink: has_live_link,
        liveIndicator: live_indicator_visible
      }
    }

    puts JSON.pretty_generate(result)
    driver.quit
    return is_live

  rescue => error
    driver&.quit
    result = {
      error: true,
      message: error.message,
      stack: error.backtrace.join("\n"),
      timestamp: Time.now.utc.iso8601
    }
    warn JSON.pretty_generate(result)
    exit 1
  end
end

is_live = check_live_status(username)
exit is_live ? 0 : 1
