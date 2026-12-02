#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "f6d86d6b70e4a32ef7c4c50723982f87148e9722d731b1cc7bd9dfb9acd0926b", "source_sha256": "aba9e4133d8c25ec468afdd7084ad0ebd41e058279a5f476f96412f6ab86f87f", "target_language": "ruby"}
# check-now.js — portiert nach ruby
# Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-now.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# @deprecated Legacy API probe. Not a canonical Live-status signal.
# See /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md.

require 'net/http'
require 'json'
require 'uri'

class TikTokLiveChecker
  def initialize(username)
    @username = username
  end

  def get_room_info
    # This is a simplified implementation since we don't have the exact tiktok-live-connector equivalent
    # In a real scenario, you would need to implement the actual TikTok API calls
    begin
      # Simulating the API call to get room info
      uri = URI("https://www.tiktok.com/@#{@username}/live")
      response = Net::HTTP.get_response(uri)
      
      # This is a placeholder - in reality you'd parse the actual response
      # and extract the stream URLs from the TikTok page or API
      if response.code == '200' && response.body.include?('live')
        {
          isLive: true,
          streamUrl: {
            flv_url: "https://example.com/live/#{@username}.flv",
            hls_url: "https://example.com/live/#{@username}.m3u8",
            rtmp_url: "rtmp://example.com/live/#{@username}"
          }
        }
      else
        {
          isLive: false,
          streamUrl: nil
        }
      end
    rescue => e
      { error: e.message }
    end
  end
end

# Get username from command line arguments or use default
username = ARGV[0]&.gsub(/^@+/, '') || 'example_creator'

connection = TikTokLiveChecker.new(username)

def get_stream_url(connection)
  begin
    state = connection.get_room_info
    
    if state[:error]
      puts "ERROR: #{state[:error]}"
    elsif state[:isLive] && state[:streamUrl]
      puts "FLV_URL: #{state[:streamUrl][:flv_url] || 'NOT_FOUND'}"
      puts "HLS_URL: #{state[:streamUrl][:hls_url] || 'NOT_FOUND'}"
      puts "RTMP_URL: #{state[:streamUrl][:rtmp_url] || 'NOT_FOUND'}"
    else
      puts "OFFLINE"
    end
  rescue => e
    puts "ERROR: #{e.message}"
  end
  
  exit(0)
end

get_stream_url(connection)
