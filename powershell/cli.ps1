#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "b9168e484d26bdfa57d1660ee674d8fb1a548aa34d777ab7a059d7fe6d52d577", "source_sha256": "eaf7c1b9d4ce662922c771188667edd2de81df1b7322f1413bed8305d21ccde2", "target_language": "powershell"}
# cli.js — portiert nach powershell
# Quelle: javascript, OpenClaw@gateway1:skills/model-usage/cli.js
# auch in: OpenClaw@gateway2:skills/model-usage/cli.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

param(
    [string[]]$Arguments = $args
)

# Import the module (assuming index.js is converted to a PowerShell module)
Import-Module ./ModelUsageSkill.psm1 -Force

# Create an instance of the skill class
$skill = New-Object ModelUsageSkill

# Run the skill with the provided arguments
$skill.Run($Arguments)
