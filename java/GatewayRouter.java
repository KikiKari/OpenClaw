// abstraction-provenance: {"artifact_sha256": "83cfb9385b5fadae08c32accddfc8925213bb1fe5cbe434f56452c88f91a4f16", "source_sha256": "892119212006951803be1acaf07f1b8a5e812a5dea30f1b780f9d1d935ea8b4f", "target_language": "java"}
// GatewayRouter.fs — portiert nach java
// Quelle: fsharp, OpenClaw@main:examples/GatewayRouter.fs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.util.Random;

public class GatewayRouter {
    // OpenClaw gateway router — upstream node selection (port of nginx-gateway)
    private static final String[] nodes = { "gateway1.openclaw.internal", "gateway2.openclaw.internal" };
    
    private static final Random random = new Random();
    
    private static String getNode() {
        return nodes[random.nextInt(nodes.length)];
    }
    
    public static void main(String[] args) {
        System.out.println("OpenClaw routing to: " + getNode());
    }
}
