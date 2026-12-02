// abstraction-provenance: {"artifact_sha256": "e231cbc99cb2b0cb41b7babdbfeb182f89e3809976365844e47cbe3a4490602b", "source_sha256": "c2b5c6193e772e1d85d1d38851933adae8efc85d22a8077ad5708434a5d6ad51", "target_language": "java"}
// TcpProbe.fs — portiert nach java
// Quelle: fsharp, OpenClaw@main:examples/TcpProbe.fs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.net.InetSocketAddress;
import java.net.Socket;
import java.util.List;

public class TcpProbe {

    // OpenClaw TCP port probe (Java) — checks gateway nodes
    public static boolean probe(String host, int port, int timeoutMs) {
        try (Socket socket = new Socket()) {
            socket.connect(new InetSocketAddress(host, port), timeoutMs);
            return true;
        } catch (Exception e) {
            return false;
        }
    }

    public static void main(String[] args) {
        List<String[]> nodes = List.of(
            new String[]{"localhost", "8080"},
            new String[]{"localhost", "8081"}
        );

        for (String[] node : nodes) {
            String host = node[0];
            int port = Integer.parseInt(node[1]);
            String status = probe(host, port, 3000) ? "OK  " : "FAIL";
            System.out.printf("%s %s:%d%n", status, host, port);
        }
    }
}
