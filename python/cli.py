#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "ed07f54a2b6473cad2b3e3c328c50c74029b47e050e92234e0ae859cc7fbeeac", "source_sha256": "eaf7c1b9d4ce662922c771188667edd2de81df1b7322f1413bed8305d21ccde2", "target_language": "python"}
# cli.js — portiert nach python
# Quelle: javascript, OpenClaw@gateway1:skills/model-usage/cli.js
# auch in: OpenClaw@gateway2:skills/model-usage/cli.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import sys
from index import ModelUsageSkill

skill = ModelUsageSkill()
skill.run(sys.argv[1:])
