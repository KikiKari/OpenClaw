#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "7bfae1376fc2d836fda07d28a958d59542ac81bab080c11b01fd1710dd016e10", "source_sha256": "50bb3fe2acd882b26beec86755b206d48c75bbe3836b8334e23872916c063ab9", "target_language": "ruby"}
# translation_worker.py — portiert nach ruby
# Quelle: python, workspace@local:plugins/abstractions-transport/translation_worker.py
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

# frozen_string_literal: true

# Experimental JSON/stdin translation worker; not the historical runner.
#
# The launcher must execute this process on the authorized node. --node is an
# operator configuration check, not cryptographic proof of execution location.

require 'json'
require 'net/http'
require 'optparse'
require 'securerandom'
require 'uri'

# Assuming these constants are defined elsewhere or can be hardcoded
MAX_REQUEST_BYTES = 1_048_576
MAX_RESPONSE_BYTES = 1_048_576
IDENTITY = %w[id source_name target_description].freeze
INPUTS = %w[source_language source_text system_prompt selected_node].freeze

API_URL = 'https://openrouter.ai/api/v1/chat/completions'
MODELS = %w[
  qwen/qwen3-coder
  deepseek/deepseek-chat-v3.1
  z-ai/glm-4.6
  mistralai/codestral-2508
  qwen/qwen-2.5-coder-32b-instruct
].freeze
ATTEMPTS = 3
MODEL_TIMEOUT = 240

# Load model_provider functions
def resolve_model(model, api_key)
  # This function needs to be implemented based on Python's model_provider.resolve_model
  # For now, we'll provide a basic implementation assuming OpenRouter
  if model.include?('openrouter') || model.include?('openai')
    [API_URL, model, api_key, 'openrouter']
  elsif model.include?('ollama')
    ['http://localhost:11434/api/generate', model, '', 'ollama']
  else
    # Default fallback
    [API_URL, model, api_key, 'openrouter']
  end
end

class TranslationFailure < StandardError
  attr_reader :category

  def initialize(category)
    @category = category
    super(category)
  end
end

def translate(job, node, api_key)
  # Validate job structure
  unless job.is_a?(Hash) && 
         (IDENTITY + INPUTS).all? { |k| job.key?(k) && job[k].is_a?(String) && !job[k].strip.empty? }
    raise TranslationFailure.new('worker_invalid_job')
  end

  if job['selected_node'] != node
    raise TranslationFailure.new('worker_node_mismatch')
  end

  hint = job.fetch('markup_hint', '')
  unless hint.is_a?(String)
    raise TranslationFailure.new('worker_invalid_job')
  end

  prompt = "Portiere die folgende Datei #{job['source_name']} von #{job['source_language']} "\
           "nach #{job['target_description']}.\n"
  prompt += "#{hint}\n" unless hint.empty?
  prompt += "\n----- Beginn #{job['source_name']} -----\n#{job['source_text']}\n----- Ende #{job['source_name']} -----"

  settings = job['model_settings']
  if settings.nil?
    override = ENV['ABSTRACTIONS_MODELL']
    models = override ? [override] : MODELS
    attempts = ATTEMPTS
    model_timeout = MODEL_TIMEOUT
  else
    unless settings.is_a?(Hash)
      raise TranslationFailure.new('worker_invalid_settings')
    end
    
    models = settings['models']
    attempts = settings['attempts']
    model_timeout = settings['timeout_seconds']
    
    unless models.is_a?(Array) && !models.empty? && models.length <= 16 &&
           models.all? { |m| m.is_a?(String) && !m.strip.empty? } &&
           attempts.is_a?(Integer) && (1..3).include?(attempts) &&
           model_timeout.is_a?(Integer) && (1..MODEL_TIMEOUT).include?(model_timeout)
      raise TranslationFailure.new('worker_invalid_settings')
    end
  end

  failures = Set.new
  
  models.each do |model|
    url, provider_model, credential, provider = resolve_model(model, api_key)
    
    if %w[openai openrouter].include?(provider) && credential.empty?
      failures.add('provider_authentication')
      next
    end
    
    (1..attempts).each do |attempt|
      payload = {
        'model' => provider_model,
        'messages' => [
          {'role' => 'system', 'content' => job['system_prompt']},
          {'role' => 'user', 'content' => prompt}
        ],
        'temperature' => 0.1,
        'max_tokens' => 8000
      }
      
      headers = {'Content-Type' => 'application/json'}
      
      if !credential.empty? && %w[openai openrouter].include?(provider)
        headers['Authorization'] = "Bearer #{credential}"
      end
      
      if provider == 'openrouter'
        headers['HTTP-Referer'] = 'https://github.com/KikiKari/Projects'
        headers['X-Title'] = 'Abstractions Manager'
      end
      
      begin
        uri = URI(url)
        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl = uri.scheme == 'https'
        http.read_timeout = model_timeout
        
        request = Net::HTTP::Post.new(uri, headers)
        request.body = JSON.generate(payload)
        
        response = http.request(request)
        raw = response.body
        
        if raw.bytesize > MAX_RESPONSE_BYTES
          raise TranslationFailure.new('provider_response_too_large')
        end
        
        begin
          document = JSON.parse(raw)
        rescue JSON::ParserError
          raise TranslationFailure.new('provider_invalid_json')
        end
        
        begin
          choice = document['choices'][0]
          code = choice['message']['content']
          finish = choice['finish_reason']
        rescue StandardError
          raise TranslationFailure.new('provider_missing_fields')
        end
        
        if finish != 'stop'
          raise TranslationFailure.new('provider_incomplete_finish')
        end
        
        if !code.is_a?(String) || code.strip.empty?
          raise TranslationFailure.new('provider_empty_content')
        end
        
        identity_hash = {}
        IDENTITY.each { |key| identity_hash[key] = job[key] }
        
        return identity_hash.merge({'status' => 'ok', 'code' => code})
      rescue Net::HTTPError => e
        status = e.response.code.to_i
        message = e.response.body.to_s.downcase
        
        if message.include?('usage limit exceeded')
          failures.add('provider_usage_limit')
        end
        
        error_map = {
          400 => 'provider_invalid_request',
          401 => 'provider_authentication',
          402 => 'provider_billing',
          403 => 'provider_permission',
          404 => 'provider_model_unavailable',
          429 => 'provider_rate_limit'
        }
        
        error_type = error_map[status] || (status >= 500 ? 'provider_server_error' : 'provider_http_error')
        failures.add(error_type)
        
        break if [400, 401, 402, 404].include?(status)
      rescue Net::ReadTimeout, Net::OpenTimeout
        failures.add('provider_timeout')
      rescue SocketError, Errno::ECONNREFUSED
        failures.add('provider_transport')
      rescue TranslationFailure => tf
        failures.add(tf.category)
      rescue StandardError
        failures.add('provider_invalid_response')
      end
      
      sleep_time = [2**attempt, 20].min
      sleep(sleep_time)
    end
  end
  
  precedence = %w[
    provider_usage_limit
    provider_billing
    provider_authentication
    provider_permission
    provider_rate_limit
    provider_invalid_request
    provider_model_unavailable
    provider_server_error
    provider_timeout
    provider_transport
    provider_response_too_large
    provider_invalid_json
    provider_missing_fields
    provider_incomplete_finish
    provider_empty_content
    provider_invalid_response
    provider_http_error
  ]
  
  error_category = precedence.find { |name| failures.include?(name) } || 'worker_failed'
  raise TranslationFailure.new(error_category)
end

def load_provider_environment(path = nil)
  path ||= begin
    state_dir = ENV['OPENCLAW_STATE_DIR'] || File.join(Dir.home, '.openclaw')
    File.join(state_dir, '.env')
  end
  
  allowed = %w[OPENROUTER_API_KEY OPENAI_API_KEY OLLAMA_API_KEY
               ABSTRACTIONS_LOCAL_PROVIDER ABSTRACTIONS_LOCAL_API_BASE].to_set
  
  return unless File.exist?(path)
  
  File.readlines(path, chomp: true).each do |line|
    next if line.start_with?('#') || line.strip.empty?
    
    begin
      parts = Shellwords.shellsplit(line)
      next if parts.empty?
      
      key_value = parts.first.split('=', 2)
      next unless key_value.length == 2
      
      key, value = key_value
      ENV[key] = value if allowed.include?(key) && !value.empty? && ENV[key].nil?
    rescue ArgumentError
      # Skip invalid lines
      next
    end
  end
rescue Errno::ENOENT
  # File not found, continue silently
end

def main
  options = {}
  OptionParser.new do |opts|
    opts.banner = "Usage: #{$0} [options]"
    opts.on('--node NODE', 'Node identifier') do |node|
      options[:node] = node
    end
  end.parse!

  raise OptionParser::MissingArgument.new('--node') unless options[:node]

  begin
    if options[:node] == 'node5' && Gem.win_platform? && ENV['LOCALAPPDATA']
      env_path = File.join(ENV['LOCALAPPDATA'], 'OpenClawNode5Abstractions', '.env')
      load_provider_environment(env_path)
    else
      load_provider_environment
    end

    raw = $stdin.read(MAX_REQUEST_BYTES + 1)
    if raw.bytesize > MAX_REQUEST_BYTES
      raise TranslationFailure.new('request exceeds limit')
    end

    job = JSON.parse(raw)
    response = translate(job, options[:node], ENV.fetch('OPENROUTER_API_KEY', ''))
    response['diagnostic_contract'] = 'provider-errors-v2'

    encoded = JSON.generate(response).force_encoding('UTF-8')
    if encoded.bytesize > MAX_RESPONSE_BYTES
      raise TranslationFailure.new('response exceeds limit')
    end

    puts encoded
    0
  rescue TranslationFailure => e
    puts JSON.generate({
      'status' => 'error',
      'reason' => e.category,
      'diagnostic_contract' => 'provider-errors-v2'
    })
    1
  rescue StandardError
    puts JSON.generate({
      'status' => 'error',
      'reason' => 'worker_input_or_system',
      'diagnostic_contract' => 'provider-errors-v2'
    })
    1
  end
end

exit(main) if __FILE__ == $0
