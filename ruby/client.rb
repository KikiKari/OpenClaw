#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "c423064673e624892f30f17025c2aa7a86beaec8c4800f0561aa4f7afa1ac656", "source_sha256": "f7457ec6452a4969ad6708091f75664b03dee50579a9e0760734e91cbf81285d", "target_language": "ruby"}
# client.py — portiert nach ruby
# Quelle: python, OpenClaw@main:openclaw/client.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

require 'net/http'
require 'json'
require 'uri'

class GatewayClient
  # HTTP client for a single OpenClaw gateway node.

  def initialize(url, timeout = 5)
    @url = url.chomp('/')
    @timeout = timeout
  end

  def health
    uri = URI("#{@url}/health")
    response = Net::HTTP.get_response(uri, nil, open_timeout: @timeout, read_timeout: @timeout)
    JSON.parse(response.body)
  end

  def send(payload, endpoint = '/api/agent')
    uri = URI("#{@url}#{endpoint}")
    http = Net::HTTP.new(uri.host, uri.port)
    http.open_timeout = @timeout
    http.read_timeout = @timeout
    
    if uri.scheme == 'https'
      http.use_ssl = true
    end
    
    request = Net::HTTP::Post.new(uri)
    request['Content-Type'] = 'application/json'
    request.body = payload.to_json
    
    response = http.request(request)
    JSON.parse(response.body)
  end
end
