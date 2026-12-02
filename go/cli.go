// abstraction-provenance: {"artifact_sha256": "40041a333a25cc8e35d6a7e008b54a65946cc4ffec27e2c4afd744daec152208", "source_sha256": "eaf7c1b9d4ce662922c771188667edd2de81df1b7322f1413bed8305d21ccde2", "target_language": "go"}
// cli.js — portiert nach go
// Quelle: javascript, OpenClaw@gateway1:skills/model-usage/cli.js
// auch in: OpenClaw@gateway2:skills/model-usage/cli.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"os"
	"./index"
)

func main() {
	skill := index.NewModelUsageSkill()
	args := os.Args[1:]
	skill.Run(args)
}
