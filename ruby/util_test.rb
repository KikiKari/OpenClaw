# abstraction-provenance: {"artifact_sha256": "65df6861c8331d7d40d9da055eec973f3c57d11fa61fa0f3d939be6a4d315090", "source_sha256": "242f9f8f3caafa5af61a2086fcb9d7fe61bc3cc9eac266951be6db80ae2fa960", "target_language": "ruby"}
# util_test.go — portiert nach ruby
# Quelle: go, Manager: util_test.go
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

require 'dotenv'
require 'securerandom'

ENV['DOCS_I18N_PROVIDER'] = ENV.fetch('DOCS_I18N_PROVIDER', '')
ENV['OPENAI_API_KEY'] = ENV.fetch('OPENAI_API_KEY', '')
ENV['ANTHROPIC_API_KEY'] = ENV.fetch('ANTHROPIC_API_KEY', '')

DEFAULT_ANTHROPIC_MODEL = 'claude-3-5-sonnet-latest'
DEFAULT_OPENAI_MODEL = 'gpt-4o'

def docs_pi_provider
  provider = ENV.fetch('DOCS_I18N_PROVIDER', '').strip.downcase
  return provider if provider && !provider.empty?
  
  openai_key = ENV['OPENAI_API_KEY']
  anthropic_key = ENV['ANTHROPIC_API_KEY']
  
  if openai_key && !openai_key.empty?
    'openai'
  elsif anthropic_key && !anthropic_key.empty?
    'anthropic'
  else
    raise "No API key configured for provider: #{provider}"
  end
end

def docs_pi_model
  model = ENV.fetch('DOCS_I18N_MODEL', '').strip.downcase
  
  if model && !model.empty?
    return model
  end
  
  provider = docs_pi_provider
  
  case provider
  when 'openai'
    DEFAULT_OPENAI_MODEL
  when 'anthropic'
    DEFAULT_ANTHROPIC_MODEL
  else
    raise "Unknown provider: #{provider}"
  end
end

def run_tests
  puts "Running tests..."
  
  # Test 1: Explicit override preference
  ENV['DOCS_I18N_PROVIDER'] = 'anthropic'
  ENV['OPENAI_API_KEY'] = 'openai-key'
  ENV['ANTHROPIC_API_KEY'] = 'anthropic-key'
  
  result = docs_pi_provider
  if result != 'anthropic'
    puts "FAIL: expected anthropic override, got #{result.inspect}"
    exit 1
  end
  puts "PASS: TestDocsPiProviderPrefersExplicitOverride"
  
  # Test 2: OpenAI env preference when available
  ENV['DOCS_I18N_PROVIDER'] = ''
  ENV['OPENAI_API_KEY'] = 'openai-key'
  ENV['ANTHROPIC_API_KEY'] = 'anthropic-key'
  
  result = docs_pi_provider
  if result != 'openai'
    puts "FAIL: expected openai provider, got #{result.inspect}"
    exit 1
  end
  puts "PASS: TestDocsPiProviderPrefersOpenAIEnvWhenAvailable"
  
  # Test 3: Model uses provider default
  ENV['DOCS_I18N_PROVIDER'] = 'anthropic'
  ENV['DOCS_I18N_MODEL'] = ''
  
  result = docs_pi_model
  if result != DEFAULT_ANTHROPIC_MODEL
    puts "FAIL: expected anthropic default model, got #{result.inspect}"
    exit 1
  end
  puts "PASS: TestDocsPiModelUsesProviderDefault"
  
  # Test 4: Model keeps OpenAI default at GPT54
  ENV['DOCS_I18N_PROVIDER'] = 'openai'
  ENV['DOCS_I18N_MODEL'] = ''
  
  result = docs_pi_model
  if result != DEFAULT_OPENAI_MODEL
    puts "FAIL: expected OpenAI default model #{DEFAULT_OPENAI_MODEL.inspect}, got #{result.inspect}"
    exit 1
  end
  puts "PASS: TestDocsPiModelKeepsOpenAIDefaultAtGPT54"
  
  # Test 5: Model prefers explicit override
  ENV['DOCS_I18N_PROVIDER'] = 'openai'
  ENV['DOCS_I18N_MODEL'] = 'gpt-5.2'
  
  result = docs_pi_model
  if result != 'gpt-5.2'
    puts "FAIL: expected explicit model override, got #{result.inspect}"
    exit 1
  end
  puts "PASS: TestDocsPiModelPrefersExplicitOverride"
  
  puts "All tests passed!"
end

run_tests
