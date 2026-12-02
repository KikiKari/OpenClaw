// abstraction-provenance: {"artifact_sha256": "d6a0cfba648c82fcbf68c46446c54a11ad1266537bff14b863df1c910dcb0895", "source_sha256": "c2b5c6193e772e1d85d1d38851933adae8efc85d22a8077ad5708434a5d6ad51", "target_language": "cpp"}
// TcpProbe.fs — portiert nach cpp
// Quelle: fsharp, OpenClaw@main:examples/TcpProbe.fs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <vector>
#include <string>
#include <chrono>
#include <thread>
#include <future>
#include <asio.hpp>

using namespace std;
using namespace asio::ip;

// OpenClaw TCP port probe (C++) — checks gateway nodes
bool probe(const string& host, int port, int timeoutMs) {
    try {
        asio::io_context io_context;
        tcp::resolver resolver(io_context);
        auto endpoints = resolver.resolve(host, to_string(port));
        
        tcp::socket socket(io_context);
        auto connect_result = socket.async_connect(*endpoints, asio::use_future);
        
        if (connect_result.wait_for(chrono::milliseconds(timeoutMs)) == future_status::timeout) {
            return false;
        }
        
        connect_result.get(); // This will throw if connection failed
        return true;
    } catch (...) {
        return false;
    }
}

int main() {
    vector<pair<string, int>> nodes = { {"localhost", 8080}, {"localhost", 8081} };
    
    for (const auto& node : nodes) {
        const string& host = node.first;
        int port = node.second;
        string status = probe(host, port, 3000) ? "OK  " : "FAIL";
        cout << status << " " << host << ":" << port << endl;
    }
    
    return 0;
}
