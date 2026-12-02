#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "a225fd83128b2fd9632584d88b9f4f2bdc2f7392fb898a718cd87e3437e62de9", "source_sha256": "38476e9a299fa7e2f81820028a4b70ddb0e2fc16410a97cd30c4d688dca56843", "target_language": "ruby"}
# claude-cli.js — portiert nach ruby
# Quelle: javascript, OpenClaw@gateway2:tools/claude-cli.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# claude-cli.rb - Command-line interface for Claude AI agent
# 
# Usage:
#   ruby claude-cli.rb "Your question here"
#   echo "Your question" | ruby claude-cli.rb
#   ruby claude-cli.rb --file prompt.txt
# 
# Environment:
#   ANTHROPIC_API_KEY - Required API key
#   CLAUDE_MODEL      - Optional model (default: claude-haiku-4-5)

require 'net/http'
require 'json'
require 'uri'

MODEL = ENV['CLAUDE_MODEL'] || 'claude-3-haiku-20240307'

def main
  # Check API key
  if !ENV['ANTHROPIC_API_KEY']
    STDERR.puts 'Error: ANTHROPIC_API_KEY environment variable is required'
    exit 1
  end

  # Parse arguments
  prompt = ''
  args = ARGV.dup
  
  if args.include?('--file') || args.include?('-f')
    file_index = args.find_index { |a| a == '--file' || a == '-f' }
    file_path = args[file_index + 1]
    if !file_path
      STDERR.puts 'Error: No file specified'
      exit 1
    end
    prompt = File.read(file_path)
  elsif args.length > 0
    prompt = args.join(' ')
  elsif !STDIN.tty?
    # Read from stdin
    prompt = STDIN.read
  end

  if prompt.strip.empty?
    STDERR.puts 'Error: No prompt provided'
    STDERR.puts 'Usage: claude-cli "your question"'
    exit 1
  end

  begin
    response = make_api_call(prompt)
    puts response
  rescue => error
    STDERR.puts "Error: #{error.message}"
    exit 1
  end
end

def make_api_call(prompt)
  uri = URI('https://api.anthropic.com/v1/messages')
  
  http = Net::HTTP.new(uri.host, uri.port)
  http.use_ssl = true
  
  request = Net::HTTP::Post.new(uri)
  request['x-api-key'] = ENV['ANTHROPIC_API_KEY']
  request['anthropic-version'] = '2023-06-01'
  request['content-type'] = 'application/json'
  
  data = {
    model: MODEL,
    max_tokens: 4096,
    messages: [{ role: 'user', content: prompt }]
  }
  
  request.body = data.to_json
  
  response = http.request(request)
  
  if response.code != '200'
    raise "API request failed with status #{response.code}: #{response.body}"
  end
  
  result = JSON.parse(response.body)
  
  # Extract and join response text
  texts = result['content'].select { |c| c['type'] == 'text' }.map { |c| c['text'] }
  texts.join("\n")
end

main if __FILE__ == $0
