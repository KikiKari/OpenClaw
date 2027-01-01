// abstraction-provenance: {"artifact_sha256": "0f3db97232c0d8023db70121e02c072f7abf2eba27ff7fa52c0cb04987eae4ab", "source_sha256": "b8fa852757ea26959778992a4985b2fc0a35da72b550692b444ccd669260f014", "target_language": "java"}
// child.js — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/test/fixtures/child-process-bridge/child.js
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

public class Child {
    private static final long KEEP_ALIVE_INTERVAL_MS = 1000;
    private volatile boolean running = true;

    public static void main(String[] args) throws Exception {
        System.out.println("ready");

        Runnable keepAliveTask = () -> {
            // Empty loop body as per original logic
            while (running) {
                try {
                    Thread.sleep(KEEP_ALIVE_INTERVAL_MS);
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                    break;
                }
            }
        };

        Thread keepAliveThread = new Thread(keepAliveTask, "keep-alive");
        keepAliveThread.start();

        shutdown();
    }

    private static void shutdown() {
        // Clear interval logic is not directly translatable to threads without stopping the thread.
        // Since the original JS code clears an interval and exits, we stop the thread and exit.
        if (keepAliveThread != null && keepAliveThread.isAlive()) {
            keepAliveThread.interrupt();
        }

        System.exit(0);
    }
}
