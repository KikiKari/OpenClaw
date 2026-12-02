#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "143ec82b53423f6fb057d91f09f0dca5a40931c9c1366c3e3a38b71422744c2a", "source_sha256": "9dae1ae02d88adc12af0be33e04a09bc63a03cbd30c5de42bce72544cac8891d", "target_language": "ruby"}
# GatewayConnector.java — portiert nach ruby
# Quelle: java, OpenClaw@main:examples/GatewayConnector.java
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

require 'net/http'
require 'uri'
require 'timeout'

class GatewayConnector
  def initialize(base_url)
    @base_url = base_url
    @client = Net::HTTP
  end

  def check_health
    uri = URI.parse("#{@base_url}/health")
    http = @client.new(uri.host, uri.port)
    http.use_ssl = (uri.scheme == 'https')
    http.open_timeout = 5
    http.read_timeout = 5
    
    request = Net::HTTP::Get.new(uri.request_uri)
    response = http.request(request)
    response.code.to_i
  rescue => e
    raise e
  end

  def self.main(args)
    url = args.length > 0 ? args[0] : "http://localhost:8080"
    status = new(url).check_health
    puts "Gateway #{url} -> HTTP #{status}"
  end
end

if __FILE__ == $0
  GatewayConnector.main(ARGV)
end
