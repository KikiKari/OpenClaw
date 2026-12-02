#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "f3d8bf87021a9af59e02fa0c9254eba852cc04a7069fda236644affd198c5252", "source_sha256": "8f8a6b0dbd6de6cd3061742d10bee7ff634605d694ceb987db9352d7c390268f", "target_language": "ruby"}
# actions_batch_service.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_batch_service.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Gateway-side handling of authenticated Projects Actions batches.

require 'json'
require 'digest'
require 'fileutils'

SCRIPTS = Pathname.new("/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts")
SIGNING_KEY = Pathname.new("/home/openclaw/.ssh/id_ed25519_openclaw_admin")

def request_identity(manifest)
  # artifact_id is assigned by GitHub after the runner wrote request.json.
  request = manifest.reject { |key, _| key == "artifact_id" }
  encoded = JSON.generate(request.sort.to_h).gsub(/\s+/, '')
  {
    "run_id" => manifest["run_id"],
    "run_attempt" => manifest["run_attempt"],
    "workflow_sha" => manifest["workflow_sha"],
    "request_sha256" => Digest::SHA256.hexdigest(encoded)
  }
end

def gateway_transport
  unless $:.include?(SCRIPTS.to_s)
    $:.unshift(SCRIPTS.to_s)
  end
  require 'gateway_transport'
  token = gateway_token()
  url = ENV.fetch("ABSTRACTIONS_GATEWAY_URL", "http://127.0.0.1:18789/plugins/abstractions-transport")
  GatewayTransport.new({}, ->(_state) {}, url, token)
end

def tick(manifest, token, transport: nil, signing_key: SIGNING_KEY, deliver: method(:deliver))
  # Advance a verified v2 batch; retry an already persisted result first.
  raise ArgumentError, "request lacks authenticated-result public key" unless manifest.key?("runner_public_key")
  
  run_id, attempt = manifest["run_id"], manifest["run_attempt"]
  
  if queued(run_id, attempt)
    return deliver.call(run_id, attempt, token) ? "delivered" : "delivery_pending"
  end
  
  raise ArgumentError, "gateway signing key unavailable" unless signing_key.file?
  
  records = process_batch(manifest, token, transport || gateway_transport)
  return "running" if records.any? { |record| !%w[completed failed].include?(record["status"]) }
  return "cleanup_pending" if records.any? { |record| !record["released"] }
  
  payload = build_batch_results(manifest, records)
  envelope = seal_result(payload, manifest["runner_public_key"], request_identity(manifest), signing_key)
  put_result(run_id, attempt, manifest["workflow_sha"], envelope)
  
  deliver.call(run_id, attempt, token) ? "delivered" : "delivery_pending"
end

private

def deliver(run_id, attempt, token)
  # Placeholder - assuming this comes from github_result_outbox
  # You'll need to implement or import this functionality
  raise NotImplementedError, "github_result_outbox.deliver needs implementation"
end

def queued(run_id, attempt)
  # Placeholder - assuming this comes from github_result_outbox
  # You'll need to implement or import this functionality
  raise NotImplementedError, "github_result_outbox.queued needs implementation"
end

def process_batch(manifest, token, transport)
  # Placeholder - assuming this comes from batch_coordinator
  # You'll need to implement or import this functionality
  raise NotImplementedError, "batch_coordinator.process needs implementation"
end

def build_batch_results(manifest, records)
  # Placeholder - assuming this comes from batch_results
  # You'll need to implement or import this functionality
  raise NotImplementedError, "batch_results.build needs implementation"
end

def seal_result(payload, runner_public_key, identity, signing_key)
  # Placeholder - assuming this comes from secure_result_channel
  # You'll need to implement or import this functionality
  raise NotImplementedError, "secure_result_channel.seal needs implementation"
end

def put_result(run_id, attempt, workflow_sha, envelope)
  # Placeholder - assuming this comes from github_result_outbox
  # You'll need to implement or import this functionality
  raise NotImplementedError, "github_result_outbox.put needs implementation"
end

def gateway_token
  # Placeholder - assuming this comes from gateway_transport
  # You'll need to implement or import this functionality
  raise NotImplementedError, "gateway_token needs implementation"
end

class GatewayTransport
  # Placeholder - assuming this comes from gateway_transport
  # You'll need to implement or import this functionality
  def initialize(state, callback, url, token)
    # Implementation needed
  end
end
