// abstraction-provenance: {"artifact_sha256": "eb08cf7e6a636ac57d8b72c63ce545523db929aece0f93769bce439eb0c577b4", "source_sha256": "c2b5c6193e772e1d85d1d38851933adae8efc85d22a8077ad5708434a5d6ad51", "target_language": "c"}
// TcpProbe.fs — portiert nach c
// Quelle: fsharp, OpenClaw@main:examples/TcpProbe.fs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <unistd.h>
#include <errno.h>
#include <fcntl.h>

// OpenClaw TCP port probe (C) — checks gateway nodes
int probe(const char* host, int port, int timeoutMs) {
    int sock = socket(AF_INET, SOCK_STREAM, 0);
    if (sock < 0) {
        return 0;
    }

    // Set socket to non-blocking
    int flags = fcntl(sock, F_GETFL, 0);
    fcntl(sock, F_SETFL, flags | O_NONBLOCK);

    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_port = htons(port);
    
    if (inet_aton(host, &addr.sin_addr) == 0) {
        close(sock);
        return 0;
    }

    int result = connect(sock, (struct sockaddr*)&addr, sizeof(addr));
    
    if (result < 0) {
        if (errno != EINPROGRESS) {
            close(sock);
            return 0;
        }
        
        fd_set fdset;
        FD_ZERO(&fdset);
        FD_SET(sock, &fdset);
        
        struct timeval tv;
        tv.tv_sec = timeoutMs / 1000;
        tv.tv_usec = (timeoutMs % 1000) * 1000;
        
        result = select(sock + 1, NULL, &fdset, NULL, &tv);
        
        if (result <= 0) {
            close(sock);
            return 0;
        }
        
        socklen_t len = sizeof(result);
        if (getsockopt(sock, SOL_SOCKET, SO_ERROR, &result, &len) < 0) {
            close(sock);
            return 0;
        }
        
        if (result != 0) {
            close(sock);
            return 0;
        }
    }
    
    // Set socket back to blocking
    fcntl(sock, F_SETFL, flags);
    
    int connected = (result >= 0);
    close(sock);
    return connected;
}

int main() {
    struct {
        const char* host;
        int port;
    } nodes[] = {
        {"localhost", 8080},
        {"localhost", 8081}
    };
    
    int node_count = sizeof(nodes) / sizeof(nodes[0]);
    
    for (int i = 0; i < node_count; i++) {
        const char* status = probe(nodes[i].host, nodes[i].port, 3000) ? "OK  " : "FAIL";
        printf("%s %s:%d\n", status, nodes[i].host, nodes[i].port);
    }
    
    return 0;
}
