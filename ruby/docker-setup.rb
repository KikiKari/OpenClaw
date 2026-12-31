#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "4592bf17b5f18aa24a0e64e9a9eb20c556024b460227d39c9de378bc8b843890", "source_sha256": "95615daf15acdd0cdb8f7ee4c511a1482058ef3793d285e75dace6c512c7b768", "target_language": "ruby"}
# docker-setup.sh — portiert nach ruby
# Quelle: shell, Manager: docker-setup.sh
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

# frozen_string_literal: true

ROOT_DIR = Path.dirname(__FILE__).expand_path
SCRIPT_PATH = ROOT_DIR.join("scripts/docker/setup.sh")

raise "Docker setup script not found at #{SCRIPT_PATH}" unless SCRIPT_PATH.file?

load SCRIPT_PATH, "docker_setup"
exit docker_setup(*ARGV)
