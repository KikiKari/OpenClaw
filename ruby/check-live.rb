#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "7b60a8227d648daa5a16f4e3b4f8f512ed067dda64cec83b9e594a618216e3b1", "source_sha256": "c359490b2e3dc4b36d5ecbf94f7303d0eb3cb5cf5531b040dbb34c26499aa85d", "target_language": "ruby"}
# check-live.js — portiert nach ruby
# Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-live.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# @deprecated Legacy API probe. Not a canonical Live-status signal.
# See /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md.

require 'net/http'
require 'json'
require 'uri'

username = ARGV[0]&.gsub(/^@+/, '') || 'example_creator'

def check_live_status(username)
  begin
    # TikTok API endpoint for room info
    url = "https://www.tiktok.com/api/live/studio/feed/?secUid=&uniqueId=#{username}"
    
    uri = URI(url)
    response = Net::HTTP.get_response(uri)
    
    if response.code == '200'
      data = JSON.parse(response.body)
      
      # Check if user exists and has live data
      if data['liveRoomUserInfo'] && data['liveRoomUserInfo']['room']
        room = data['liveRoomUserInfo']['room']
        is_live = room['status'] == 4 # 4 means live on TikTok
        
        if is_live
          puts "✅ @#{username} IST LIVE!"
          puts "Stream ID: #{room['roomId'] || 'unbekannt'}"
          puts "Zuschauer: #{room['user_count'] || 'unbekannt'}"
          puts "Startzeit: #{Time.now.strftime('%d.%m.%Y, %H:%M:%S')}"
        else
          puts "❌ @#{username} ist NICHT live."
        end
      else
        puts "❌ @#{username} ist NICHT live."
      end
    else
      puts "Fehler beim Prüfen des Status: HTTP #{response.code}"
      exit 1
    end
    
  rescue => e
    puts "Fehler beim Prüfen des Status: #{e.message}"
    exit 1
  end
  
  exit 0
end

check_live_status(username)
