#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "73387f97c0a2dd5be2c865068351aa615762561569630c4d79d947531fc6e183", "source_sha256": "8f3bcfeb907857210afe8682d8b39371aa2b135cef0d4ae2ff8cc04bbf3eef79", "target_language": "ruby"}
# translation_worker.py — portiert nach ruby
# Quelle: python, workspace@local:abstraction-manager/development/translation_worker.py
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

# Experimental JSON/stdin translation worker; not the historical runner.
#
# The launcher must execute this process on the authorized node. --node is an
# operator configuration check, not cryptographic proof of execution location.

require 'json'
require 'net/http'
require 'uri'
require 'securerandom'

IDENTITY = ['id', 'source_name', 'source_language', 'target_description']
INPUTS = ['system_prompt', 'source_text']
MAX_REQUEST_BYTES = 1_000_000
MAX_RESPONSE_BYTES = 1_000_000

API_URL = 'https://openrouter.ai/api/v1/chat/completions'
MODELS = %w[
  qwen/qwen3-coder
  deepseek/deepseek-chat-v3.1
  z-ai/glm-4.6
  mistralai/codestral-2508
  qwen/qwen-2.5-coder-32b-instruct
]
ATTEMPTS = 3
MODEL_TIMEOUT = 240

def translate(job, node, api_key, opener: nil, sleep: nil)
  opener ||= method(:default_opener)
  sleep ||= method(:default_sleep)

  unless job.is_a?(Hash) && 
         (IDENTITY + INPUTS).all? { |k| job.key?(k) && job[k].is_a?(String) && !job[k].strip.empty? }
    raise ArgumentError, 'invalid job'
  end

  raise ArgumentError, 'job does not match configured node' if job['selected_node'] != node
  raise ArgumentError, 'OPENROUTER_API_KEY is missing' if !api_key || api_key.strip.empty?

  hint = job.fetch('markup_hint', '')
  raise ArgumentError, 'invalid markup hint' unless hint.is_a?(String)

  prompt = "Portiere die folgende Datei #{job['source_name']} von #{job['source_language']} nach #{job['target_description']}.\n"
  prompt += "#{hint}\n" unless hint.empty?
  prompt += "\n----- Beginn #{job['source_name']} -----\n#{job['source_text']}\n----- Ende #{job['source_name']} -----"

  settings = job['model_settings']
  if settings.nil?
    override = ENV['ABSTRACTIONS_MODELL']
    models, attempts, model_timeout = (override ? [override] : MODELS), ATTEMPTS, MODEL_TIMEOUT
  else
    raise ArgumentError, 'invalid model settings' unless settings.is_a?(Hash)
    
    models = settings['models']
    attempts = settings['attempts']
    model_timeout = settings['timeout_seconds']
    
    unless models.is_a?(Array) && !models.empty? && models.length <= 10 &&
           models.all? { |m| m.is_a?(String) && !m.strip.empty? } &&
           attempts.is_a?(Integer) && (1..3).include?(attempts) &&
           model_timeout.is_a?(Integer) && (1..MODEL_TIMEOUT).include?(model_timeout)
      raise ArgumentError, 'invalid model settings'
    end
  end

  models.each do |model|
    (1..attempts).each do |attempt|
      payload = {
        'model' => model,
        'messages' => [
          {'role' => 'system', 'content' => job['system_prompt']},
          {'role' => 'user', 'content' => prompt}
        ],
        'temperature' => 0.1,
        'max_tokens' => 8000
      }

      headers = {
        'Authorization' => "Bearer #{api_key.strip}",
        'Content-Type' => 'application/json',
        'HTTP-Referer' => 'https://github.com/KikiKari/Projects',
        'X-Title' => 'Abstractions Manager'
      }

      begin
        uri = URI(API_URL)
        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl = true
        http.open_timeout = model_timeout
        http.read_timeout = model_timeout
        
        request = Net::HTTP::Post.new(uri, headers)
        request.body = JSON.generate(payload)
        
        response = http.request(request)
        raw = response.body
        
        if raw.bytesize > MAX_RESPONSE_BYTES
          raise ArgumentError, 'model response exceeds limit'
        end
        
        data = JSON.parse(raw)
        choice = data['choices'][0]
        code = choice['message']['content']
        
        if choice['finish_reason'] != 'stop' || !code.is_a?(String) || code.strip.empty?
          raise ArgumentError, 'model response incomplete'
        end
        
        result = {}
        IDENTITY.each { |key| result[key] = job[key] }
        result['status'] = 'ok'
        result['code'] = code
        return result
        
      rescue Net::HTTPError => e
        status = e.response.code.to_i
        if [400, 401, 402, 404].include?(status)
          break
        end
      rescue StandardError
        # Continue to next attempt
      end
      
      sleep.call([2**attempt, 20].min)
    end
  end
  
  raise ArgumentError, 'no model returned a complete response'
end

def default_opener(request, timeout:)
  # This is a placeholder since Ruby's Net::HTTP doesn't have the same interface
  # The actual HTTP call is done inline in the translate method above
end

def default_sleep(duration)
  sleep(duration)
end

def main
  require 'optparse'
  
  options = {}
  OptionParser.new do |opts|
    opts.banner = "Usage: #{$0} [options]"
    opts.on('--node NODE', 'Node identifier') do |node|
      options[:node] = node
    end
  end.parse!
  
  raise OptionParser::MissingArgument, '--node' unless options[:node]
  
  raw = STDIN.read.force_encoding('BINARY')
  if raw.bytesize > MAX_REQUEST_BYTES
    raise ArgumentError, 'request exceeds limit'
  end
  
  job = JSON.parse(raw)
  response = translate(job, options[:node], ENV['OPENROUTER_API_KEY'])
  encoded = JSON.generate(response).force_encoding('UTF-8')
  
  if encoded.bytesize > MAX_RESPONSE_BYTES
    raise ArgumentError, 'response exceeds limit'
  end
  
  STDOUT.write(encoded + "\n")
  0
rescue => e
  STDERR.puts('translation worker failed')
  1
end

if __FILE__ == $0
  exit(main)
end
