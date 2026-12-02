// abstraction-provenance: {"artifact_sha256": "4ac7a556512c4493c0ca746f614a607132a00ecdbe11c3b9a2145258a567b679", "source_sha256": "eaf7c1b9d4ce662922c771188667edd2de81df1b7322f1413bed8305d21ccde2", "target_language": "fsharp"}
// cli.js — portiert nach fsharp
// Quelle: javascript, OpenClaw@gateway1:skills/model-usage/cli.js
// auch in: OpenClaw@gateway2:skills/model-usage/cli.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

open System
open ModelUsageSkill

let skill = ModelUsageSkill()
let args = Array.sub argv 0 (Array.length argv)
skill.Run(args) |> ignore
