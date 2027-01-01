// abstraction-provenance: {"artifact_sha256": "b7d831caad8e52c802754b45f52d77b8f9921b16b233a1fae8f3be979552bb3e", "source_sha256": "248a2b80960b11f07b45030cfd370ed9634f5f11932a90e6ca5aef7dd96c9a15", "target_language": "cpp"}
// test-live-build-docker.sh — portiert nach cpp
// Quelle: shell, Manager: test-live-build-docker.sh
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

#include <cstdlib>
#include <string>
#include <system_call.h>

#include "docker-e2e-logs.h"

int main(int argc, char** argv) {
    const char* image_name = getenv("OPENCLAW_IMAGE");
    if (image_name == nullptr) {
        image_name = "openclaw:local";
    }
    std::string live_image_name = image_name + "-live";

    const char* skip_docker_build = getenv("OPENCLAW_SKIP_DOCKER_BUILD");
    if (skip_docker_build != nullptr && std::string(skip_docker_build) == "1") {
        std::cout << "==> Reuse live-test image: " << live_image_name << std::endl;
        return 0;
    }

    std::cout << "==> Build live-test image: " << live_image_name << " (target=build)" << std::endl;
    run_logged("live-build", "docker build --target build -t " + live_image_name + " -f " + ROOT_DIR + "/Dockerfile " + ROOT_DIR);
    return 0;
}
