// abstraction-provenance: {"artifact_sha256": "3fb4a4789c2b1d280df56dd2f875bb535fb846ee44553325ecddbc7e595e7ba9", "source_sha256": "adf9a4091a19615b849b1c683d30174e607981f4fc0b5a5274e9dafd064e4643", "target_language": "java"}
// actions_batch_wakeup.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_batch_wakeup.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.concurrent.TimeUnit;
import java.util.logging.Logger;

public class ActionsBatchWakeup {
    
    private static final Logger LOG = Logger.getLogger("actions-batch-wakeup");
    
    public static class Request {
        private final String runId;
        private final int runAttempt;
        
        public Request(String runId, int runAttempt) {
            this.runId = runId;
            this.runAttempt = runAttempt;
        }
        
        public String getRunId() { return runId; }
        public int getRunAttempt() { return runAttempt; }
    }
    
    public interface DiscoverFunction {
        List<Request> discover(String token);
    }
    
    public interface StartFunction {
        ProcessResult start(String[] command) throws IOException, InterruptedException;
    }
    
    public static class ProcessResult {
        private final int returnCode;
        
        public ProcessResult(int returnCode) {
            this.returnCode = returnCode;
        }
        
        public int getReturnCode() { return returnCode; }
    }
    
    private static final DiscoverFunction DEFAULT_DISCOVER = GithubActionsInbox::discover;
    private static final StartFunction DEFAULT_START = ActionsBatchWakeup::defaultStart;
    
    public static List<Request> pending(List<Request> requests) throws SQLException {
        try (Connection db = connect()) {
            GithubResultOutbox.initialize(db);
            List<Request> pendingRequests = new ArrayList<>();
            
            for (Request request : requests) {
                try (PreparedStatement stmt = db.prepareStatement(
                        "SELECT 1 FROM actions_result_outbox WHERE run_id=? AND run_attempt=? AND status_confirmed=1")) {
                    stmt.setString(1, request.getRunId());
                    stmt.setInt(2, request.getRunAttempt());
                    
                    try (ResultSet rs = stmt.executeQuery()) {
                        if (!rs.next()) {
                            pendingRequests.add(request);
                        }
                    }
                }
            }
            return pendingRequests;
        }
    }
    
    public static String wake(String token) throws Exception {
        return wake(token, DEFAULT_DISCOVER, DEFAULT_START);
    }
    
    public static String wake(String token, DiscoverFunction discover, StartFunction start) throws Exception {
        List<Request> requests = pending(discover.discover(token));
        if (requests.isEmpty()) {
            return "not_needed";
        }
        
        ProcessResult result = start.start(new String[]{
            "systemctl", "--user", "start", "--no-block", "openclaw-actions-batch-observer.service"
        });
        
        if (result.getReturnCode() != 0) {
            throw new RuntimeException("observer_wakeup_failed");
        }
        return "requested";
    }
    
    private static Connection connect() throws SQLException {
        // This would need to be implemented based on your database configuration
        // For example, using SQLite:
        // return DriverManager.getConnection("jdbc:sqlite:path_to_database.db");
        throw new UnsupportedOperationException("Database connection needs to be implemented");
    }
    
    private static ProcessResult defaultStart(String[] command) throws IOException, InterruptedException {
        ProcessBuilder pb = new ProcessBuilder(command);
        pb.redirectErrorStream(true);
        Process process = pb.start();
        
        boolean finished = process.waitFor(15, TimeUnit.SECONDS);
        if (!finished) {
            process.destroyForcibly();
            process.waitFor();
        }
        
        return new ProcessResult(process.exitValue());
    }
}
