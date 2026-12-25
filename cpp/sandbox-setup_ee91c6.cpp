// abstraction-provenance: {"artifact_sha256": "345ee9770d83516ddd3cfe19cd60f2380a3e00d7283360cc52eb0d193f6a068d", "source_sha256": "ee91c6d59c97c113be329cbf6d85d5b60f185a132a531636ae9e2b7b5200119a", "target_language": "cpp"}
// sandbox-setup.sh — portiert nach cpp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/sandbox-setup.sh
// Erzeugt: 2026-12-25 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <cstdlib>

int main() {
    const std::string IMAGE_NAME = "openclaw-sandbox:bookworm-slim";
    const std::string dockerBuildCommand = "docker build -t \"" + IMAGE_NAME + "\" -f Dockerfile.sandbox .";
    
    int result = std::system(dockerBuildCommand.c_str());
    
    if (result != 0) {
        return 1;
    }
    
    std::cout << "Built " << IMAGE_NAME << std::endl;
    
    return 0;
}
