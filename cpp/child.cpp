// abstraction-provenance: {"artifact_sha256": "fe5c9d01be5329f196cdf20482a981ff858e09655b06407d4dff51ab2c856e84", "source_sha256": "b8fa852757ea26959778992a4985b2fc0a35da72b550692b444ccd669260f014", "target_language": "cpp"}
// child.js — portiert nach cpp
// Quelle: javascript, Manager: child.js
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

#include <csignal>
#include <cstdio>
#include <cstdlib>

int main() {
    std::printf("ready\n");
    std::fflush(stdout);

    auto shutdown = []() {
        std::exit(0);
    };

    std::signal(SIGTERM, shutdown);
    std::signal(SIGINT, shutdown);

    return 0;
}
