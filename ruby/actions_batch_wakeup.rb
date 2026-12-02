#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "767d914c58b25e7ab68785696a8ff46a9cc7ff8ddacc9c6e700207ebb62011e3", "source_sha256": "adf9a4091a19615b849b1c683d30174e607981f4fc0b5a5274e9dafd064e4643", "target_language": "ruby"}
# actions_batch_wakeup.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_batch_wakeup.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Wake the normal observer for active, undelivered Actions requests.
require 'logger'
require 'open3'
require_relative 'github_actions_inbox'
require_relative 'github_result_outbox'
require_relative 'observation_queue'

LOG = Logger.new(STDERR)
LOG.progname = 'actions-batch-wakeup'

def pending(requests)
  db = connect()
  begin
    github_result_outbox.initialize(db)
    requests.select do |x|
      !db.execute(
        'SELECT 1 FROM actions_result_outbox WHERE run_id=? AND run_attempt=? AND status_confirmed=1',
        [x['run_id'], x['run_attempt']]
      ).first
    end
  ensure
    db.close if db
  end
end

def wake(token, discover: method(:github_actions_inbox.discover), start: Open3.method(:capture3))
  requests = pending(discover.call(token))
  return 'not_needed' if requests.empty?
  
  stdout, stderr, status = start.call(['systemctl', '--user', 'start', '--no-block', 'openclaw-actions-batch-observer.service'], 
                                      stdin_data: '', 
                                      timeout: 15)
  
  raise RuntimeError, 'observer_wakeup_failed' unless status.success?
  'requested'
end
