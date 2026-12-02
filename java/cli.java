// abstraction-provenance: {"artifact_sha256": "b0dffd04fa11f8664e17246b3d1907c97440e4747023448d5f9da27a806d82b4", "source_sha256": "eaf7c1b9d4ce662922c771188667edd2de81df1b7322f1413bed8305d21ccde2", "target_language": "java"}
// cli.js — portiert nach java
// Quelle: javascript, OpenClaw@gateway1:skills/model-usage/cli.js
// auch in: OpenClaw@gateway2:skills/model-usage/cli.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

public class Cli {
    public static void main(String[] args) {
        ModelUsageSkill skill = new ModelUsageSkill();
        skill.run(args);
    }
}
