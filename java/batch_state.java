// abstraction-provenance: {"artifact_sha256": "9d1f19116d2267f2704c7dc59feee4af8dc3f2c2b3cde53b9849faca90e32764", "source_sha256": "fbc9b14bbbce757360e6c05c67a411915546ad6a7c5efed935526475c756207b", "target_language": "java"}
// batch_state.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_state.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.sql.*;
import java.time.Instant;
import java.util.*;

public class BatchState {

    private static final String DB_URL = "jdbc:sqlite:observation_queue.db";

    static {
        try {
            Class.forName("org.sqlite.JDBC");
        } catch (ClassNotFoundException e) {
            throw new RuntimeException("SQLite JDBC driver not found", e);
        }
    }

    private static Connection connect() throws SQLException {
        return DriverManager.getConnection(DB_URL);
    }

    private static void initialize(Connection db) throws SQLException {
        try (Statement stmt = db.createStatement()) {
            stmt.execute("""
                CREATE TABLE IF NOT EXISTS actions_batches (
                    run_id INTEGER NOT NULL,
                    run_attempt INTEGER NOT NULL,
                    workflow_sha TEXT NOT NULL,
                    artifact_id INTEGER NOT NULL,
                    request_json TEXT NOT NULL,
                    request_sha256 TEXT NOT NULL,
                    created_at INTEGER NOT NULL,
                    updated_at INTEGER NOT NULL,
                    PRIMARY KEY (run_id, run_attempt)
                )""");
            stmt.execute("""
                CREATE TABLE IF NOT EXISTS actions_batch_jobs (
                    run_id INTEGER NOT NULL,
                    run_attempt INTEGER NOT NULL,
                    job_id TEXT NOT NULL,
                    attempt_id TEXT NOT NULL,
                    request_json TEXT NOT NULL,
                    request_sha256 TEXT NOT NULL,
                    status TEXT NOT NULL,
                    result_json TEXT,
                    updated_at INTEGER NOT NULL,
                    PRIMARY KEY (run_id, run_attempt, job_id),
                    UNIQUE (attempt_id)
                )""");
            stmt.execute("""
                CREATE TABLE IF NOT EXISTS actions_batch_releases (
                    run_id INTEGER NOT NULL,
                    run_attempt INTEGER NOT NULL,
                    job_id TEXT NOT NULL,
                    attempt_id TEXT NOT NULL,
                    released_at INTEGER NOT NULL,
                    PRIMARY KEY (run_id, run_attempt, job_id)
                )""");
        }
    }

    private static Map.Entry<String, String> canonical(Object value) throws IOException {
        String text;
        if (value instanceof Map || value instanceof List) {
            ObjectMapper mapper = new ObjectMapper();
            mapper.configure(SerializationFeature.ORDER_MAP_ENTRIES_BY_KEYS, true);
            mapper.setSerializationInclusion(JsonInclude.Include.NON_NULL);
            text = mapper.writeValueAsString(value);
        } else {
            throw new IllegalArgumentException("Only Map or List allowed");
        }

        String digest;
        try {
            MessageDigest md = MessageDigest.getInstance("SHA-256");
            byte[] hashBytes = md.digest(text.getBytes(StandardCharsets.UTF_8));
            StringBuilder hexString = new StringBuilder();
            for (byte b : hashBytes) {
                String hex = Integer.toHexString(0xff & b);
                if (hex.length() == 1) hexString.append('0');
                hexString.append(hex);
            }
            digest = hexString.toString();
        } catch (NoSuchAlgorithmException e) {
            throw new RuntimeException("SHA-256 algorithm not available", e);
        }

        return new AbstractMap.SimpleEntry<>(text, digest);
    }

    public static boolean registerBatch(Map<String, Object> manifest) throws SQLException, IOException {
        Map.Entry<String, String> entry = canonical(manifest);
        String payload = entry.getKey();
        String digest = entry.getValue();
        int now = (int) Instant.now().getEpochSecond();

        try (Connection db = connect()) {
            db.setAutoCommit(false);
            initialize(db);

            try (PreparedStatement stmt = db.prepareStatement(
                    "SELECT request_sha256 FROM actions_batches WHERE run_id=? AND run_attempt=?")) {
                stmt.setInt(1, (Integer) manifest.get("run_id"));
                stmt.setInt(2, (Integer) manifest.get("run_attempt"));
                try (ResultSet rs = stmt.executeQuery()) {
                    if (rs.next()) {
                        String existingDigest = rs.getString("request_sha256");
                        if (!existingDigest.equals(digest)) {
                            throw new IllegalArgumentException("conflicting batch for workflow attempt");
                        }
                        return false;
                    }
                }
            }

            try (PreparedStatement stmt = db.prepareStatement(
                    "INSERT INTO actions_batches VALUES (?,?,?,?,?,?,?,?)")) {
                stmt.setInt(1, (Integer) manifest.get("run_id"));
                stmt.setInt(2, (Integer) manifest.get("run_attempt"));
                stmt.setString(3, (String) manifest.get("workflow_sha"));
                stmt.setInt(4, (Integer) manifest.get("artifact_id"));
                stmt.setString(5, payload);
                stmt.setString(6, digest);
                stmt.setInt(7, now);
                stmt.setInt(8, now);
                stmt.executeUpdate();
            }

            db.commit();
            return true;
        } catch (SQLException e) {
            try {
                db.rollback();
            } catch (SQLException ex) {
                e.addSuppressed(ex);
            }
            throw e;
        }
    }

    public static boolean registerJob(int runId, int runAttempt, Map<String, Object> job) throws SQLException, IOException {
        if (!(job instanceof Map) || !(job.get("job_id") instanceof String) || !(job.get("attempt_id") instanceof String)) {
            throw new IllegalArgumentException("job and attempt identity required");
        }

        Map.Entry<String, String> entry = canonical(job);
        String payload = entry.getKey();
        String digest = entry.getValue();
        int now = (int) Instant.now().getEpochSecond();

        try (Connection db = connect()) {
            db.setAutoCommit(false);
            initialize(db);

            try (PreparedStatement stmt = db.prepareStatement(
                    "SELECT 1 FROM actions_batches WHERE run_id=? AND run_attempt=?")) {
                stmt.setInt(1, runId);
                stmt.setInt(2, runAttempt);
                try (ResultSet rs = stmt.executeQuery()) {
                    if (!rs.next()) {
                        throw new IllegalArgumentException("batch not registered");
                    }
                }
            }

            try (PreparedStatement stmt = db.prepareStatement(
                    "SELECT request_sha256 FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?")) {
                stmt.setInt(1, runId);
                stmt.setInt(2, runAttempt);
                stmt.setString(3, (String) job.get("job_id"));
                try (ResultSet rs = stmt.executeQuery()) {
                    if (rs.next()) {
                        String existingDigest = rs.getString("request_sha256");
                        if (!existingDigest.equals(digest)) {
                            throw new IllegalArgumentException("conflicting job identity");
                        }
                        return false;
                    }
                }
            }

            try (PreparedStatement stmt = db.prepareStatement(
                    "INSERT INTO actions_batch_jobs VALUES (?,?,?,?,?,?,?,NULL,?)")) {
                stmt.setInt(1, runId);
                stmt.setInt(2, runAttempt);
                stmt.setString(3, (String) job.get("job_id"));
                stmt.setString(4, (String) job.get("attempt_id"));
                stmt.setString(5, payload);
                stmt.setString(6, digest);
                stmt.setString(7, "pending");
                stmt.setInt(8, now);
                stmt.executeUpdate();
            }

            db.commit();
            return true;
        } catch (SQLException e) {
            try {
                db.rollback();
            } catch (SQLException ex) {
                e.addSuppressed(ex);
            }
            throw e;
        }
    }

    public static void registerExcluded(int runId, int runAttempt, Map<String, Object> job) throws SQLException, IOException {
        String excludedReason = (String) job.get("excluded_reason");
        Set<String> validReasons = new HashSet<>(Arrays.asList(
                "source_contains_credentials", "source_too_large", "source_invalid_utf8",
                "source_target_ineligible", "source_empty"));
        if (!validReasons.contains(excludedReason) ||
                !(job.get("job_id") instanceof String) ||
                !(job.get("attempt_id") instanceof String)) {
            throw new IllegalArgumentException("invalid pre-submission exclusion");
        }

        Map.Entry<String, String> entry = canonical(job);
        String payload = entry.getKey();
        String digest = entry.getValue();
        int now = (int) Instant.now().getEpochSecond();

        try (Connection db = connect()) {
            db.setAutoCommit(false);
            initialize(db);

            try (PreparedStatement stmt = db.prepareStatement(
                    "SELECT 1 FROM actions_batches WHERE run_id=? AND run_attempt=?")) {
                stmt.setInt(1, runId);
                stmt.setInt(2, runAttempt);
                try (ResultSet rs = stmt.executeQuery()) {
                    if (!rs.next()) {
                        throw new IllegalArgumentException("batch not registered");
                    }
                }
            }

            try (PreparedStatement stmt = db.prepareStatement(
                    "SELECT request_sha256,status FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?")) {
                stmt.setInt(1, runId);
                stmt.setInt(2, runAttempt);
                stmt.setString(3, (String) job.get("job_id"));
                try (ResultSet rs = stmt.executeQuery()) {
                    if (rs.next()) {
                        String existingDigest = rs.getString("request_sha256");
                        String existingStatus = rs.getString("status");
                        if (!existingDigest.equals(digest) || !"failed".equals(existingStatus)) {
                            throw new IllegalArgumentException("conflicting excluded job");
                        }
                    } else {
                        try (PreparedStatement insertStmt = db.prepareStatement(
                                "INSERT INTO actions_batch_jobs VALUES (?,?,?,?,?,?,?,NULL,?)")) {
                            insertStmt.setInt(1, runId);
                            insertStmt.setInt(2, runAttempt);
                            insertStmt.setString(3, (String) job.get("job_id"));
                            insertStmt.setString(4, (String) job.get("attempt_id"));
                            insertStmt.setString(5, payload);
                            insertStmt.setString(6, digest);
                            insertStmt.setString(7, "failed");
                            insertStmt.setInt(8, now);
                            insertStmt.executeUpdate();
                        }
                    }
                }
            }

            try (PreparedStatement stmt = db.prepareStatement(
                    "INSERT OR IGNORE INTO actions_batch_releases VALUES (?,?,?,?,?)")) {
                stmt.setInt(1, runId);
                stmt.setInt(2, runAttempt);
                stmt.setString(3, (String) job.get("job_id"));
                stmt.setString(4, (String) job.get("attempt_id"));
                stmt.setInt(5, now);
                stmt.executeUpdate();
            }

            db.commit();
        } catch (SQLException e) {
            try {
                db.rollback();
            } catch (SQLException ex) {
                e.addSuppressed(ex);
            }
            throw e;
        }
    }

    public static Map<String, Object> claimJob(int runId, int runAttempt, String jobId) throws SQLException, IOException {
        int now = (int) Instant.now().getEpochSecond();

        try (Connection db = connect()) {
            db.setAutoCommit(false);
            initialize(db);

            try (PreparedStatement stmt = db.prepareStatement(
                    "UPDATE actions_batch_jobs SET status='submitted', updated_at=? " +
                            "WHERE run_id=? AND run_attempt=? AND job_id=? AND status='pending'")) {
                stmt.setInt(1, now);
                stmt.setInt(2, runId);
                stmt.setInt(3, runAttempt);
                stmt.setString(4, jobId);
                int changed = stmt.executeUpdate();
                if (changed == 0) {
                    return null;
                }
            }

            try (PreparedStatement stmt = db.prepareStatement(
                    "SELECT request_json FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?")) {
                stmt.setInt(1, runId);
                stmt.setInt(2, runAttempt);
                stmt.setString(3, jobId);
                try (ResultSet rs = stmt.executeQuery()) {
                    if (rs.next()) {
                        String requestJson = rs.getString("request_json");
                        ObjectMapper mapper = new ObjectMapper();
                        return mapper.readValue(requestJson, Map.class);
                    }
                }
            }

            db.commit();
            return null;
        } catch (SQLException e) {
            try {
                db.rollback();
            } catch (SQLException ex) {
                e.addSuppressed(ex);
            }
            throw e;
        }
    }

    public static Map<String, Object> getJob(int runId, int runAttempt, String jobId) throws SQLException, IOException {
        try (Connection db = connect()) {
            initialize(db);

            try (PreparedStatement stmt = db.prepareStatement(
                    "SELECT status,request_json,result_json, " +
                            "EXISTS (SELECT 1 FROM actions_batch_releases r WHERE r.run_id=j.run_id " +
                            "AND r.run_attempt=j.run_attempt AND r.job_id=j.job_id AND r.attempt_id=j.attempt_id) " +
                            "FROM actions_batch_jobs j " +
                            "WHERE run_id=? AND run_attempt=? AND job_id=?")) {
                stmt.setInt(1, runId);
                stmt.setInt(2, runAttempt);
                stmt.setString(3, jobId);
                try (ResultSet rs = stmt.executeQuery()) {
                    if (!rs.next()) {
                        return null;
                    }

                    String status = rs.getString("status");
                    String requestJson = rs.getString("request_json");
                    String resultJson = rs.getString("result_json");
                    boolean released = rs.getBoolean(4);

                    ObjectMapper mapper = new ObjectMapper();
                    Map<String, Object> job = mapper.readValue(requestJson, Map.class);
                    Map<String, Object> result = null;
                    if (resultJson != null && !resultJson.isEmpty()) {
                        result = mapper.readValue(resultJson, Map.class);
                    }

                    Map<String, Object> response = new HashMap<>();
                    response.put("status", status);
                    response.put("job", job);
                    response.put("result", result);
                    response.put("released", released);
                    return response;
                }
            }
        }
    }

    public static void recordRelease(int runId, int runAttempt, String jobId, String attemptId) throws SQLException {
        int now = (int) Instant.now().getEpochSecond();

        try (Connection db = connect()) {
            db.setAutoCommit(false);
            initialize(db);

            try (PreparedStatement stmt = db.prepareStatement(
                    "SELECT status,attempt_id FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?")) {
                stmt.setInt(1, runId);
                stmt.setInt(2, runAttempt);
                stmt.setString(3, jobId);
                try (ResultSet rs = stmt.executeQuery()) {
                    if (!rs.next()) {
                        throw new IllegalArgumentException("release does not match terminal attempt");
                    }
                    String status = rs.getString("status");
                    String existingAttemptId = rs.getString("attempt_id");
                    if (!("completed".equals(status) || "failed".equals(status)) || !existingAttemptId.equals(attemptId)) {
                        throw new IllegalArgumentException("release does not match terminal attempt");
                    }
                }
            }

            try (PreparedStatement stmt = db.prepareStatement(
                    "INSERT OR IGNORE INTO actions_batch_releases VALUES (?,?,?,?,?)")) {
                stmt.setInt(1, runId);
                stmt.setInt(2, runAttempt);
                stmt.setString(3, jobId);
                stmt.setString(4, attemptId);
                stmt.setInt(5, now);
                stmt.executeUpdate();
            }

            db.commit();
        } catch (SQLException e) {
            try {
                db.rollback();
            } catch (SQLException ex) {
                e.addSuppressed(ex);
            }
            throw e;
        }
    }

    public static boolean recordOutcome(int runId, int runAttempt, String jobId, String attemptId,
                                        String status, Map<String, Object> result) throws SQLException, IOException {
        Set<String> validStatuses = new HashSet<>(Arrays.asList("completed", "failed", "unknown"));
        if (!validStatuses.contains(status)) {
            throw new IllegalArgumentException("invalid terminal status");
        }
        if ("completed".equals(status) && !(result instanceof Map)) {
            throw new IllegalArgumentException("completed attempt requires a result");
        }
        if (!"completed".equals(status) && result != null) {
            throw new IllegalArgumentException("only completed attempts have results");
        }

        String serialized = null;
        if (result != null) {
            serialized = canonical(result).getKey();
        }

        int now = (int) Instant.now().getEpochSecond();

        try (Connection db = connect()) {
            db.setAutoCommit(false);
            initialize(db);

            try (PreparedStatement stmt = db.prepareStatement(
                    "SELECT status,result_json,request_json FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=? AND attempt_id=?")) {
                stmt.setInt(1, runId);
                stmt.setInt(2, runAttempt);
                stmt.setString(3, jobId);
                stmt.setString(4, attemptId);
                try (ResultSet rs = stmt.executeQuery()) {
                    if (!rs.next()) {
                        throw new IllegalArgumentException("unknown attempt");
                    }

                    String existingStatus = rs.getString("status");
                    String existingResultJson = rs.getString("result_json");
                    String requestJson = rs.getString("request_json");

                    if (existingStatus.equals(status) && Objects.equals(existingResultJson, serialized)) {
                        return false;
                    }

                    if (!("submitted".equals(existingStatus) || "unknown".equals(existingStatus)) ||
                            ("unknown".equals(existingStatus) && !"unknown".equals(status))) {
                        throw new IllegalArgumentException("invalid attempt transition");
                    }

                    if ("completed".equals(status)) {
                        ObjectMapper mapper = new ObjectMapper();
                        Map<String, Object> original = mapper.readValue(requestJson, Map.class);
                        Map<String, Object> resultValue = (Map<String, Object>) result;

                        if (!"ok".equals(resultValue.get("status")) ||
                                !(resultValue.get("code") instanceof String) ||
                                ((String) resultValue.get("code")).trim().isEmpty() ||
                                !Objects.equals(resultValue.get("job_id"), original.get("job_id")) ||
                                !Objects.equals(resultValue.get("selected_node"), original.get("selected_node")) ||
                                !Objects.equals(resultValue.get("target_language"), original.get("target_language"))) {
                            throw new IllegalArgumentException("result does not match submitted job");
                        }
                    }

                    try (PreparedStatement updateStmt = db.prepareStatement(
                            "UPDATE actions_batch_jobs SET status=?,result_json=?,updated_at=? " +
                                    "WHERE run_id=? AND run_attempt=? AND job_id=? AND attempt_id=?")) {
                        updateStmt.setString(1, status);
                        updateStmt.setString(2, serialized);
                        updateStmt.setInt(3, now);
                        updateStmt.setInt(4, runId);
                        updateStmt.setInt(5, runAttempt);
                        updateStmt.setString(6, jobId);
                        updateStmt.setString(7, attemptId);
                        updateStmt.executeUpdate();
                    }
                }
            }

            db.commit();
            return true;
        } catch (SQLException e) {
            try {
                db.rollback();
            } catch (SQLException ex) {
                e.addSuppressed(ex);
            }
            throw e;
        }
    }

    public static Map<String, Object> reassignPending(int runId, int runAttempt, String jobId, String node, String deviceId) throws SQLException, IOException {
        if (node == null || node.isEmpty() || deviceId == null || deviceId.isEmpty()) {
            throw new IllegalArgumentException("invalid node identity");
        }

        int now = (int) Instant.now().getEpochSecond();

        try (Connection db = connect()) {
            db.setAutoCommit(false);
            initialize(db);

            try (PreparedStatement stmt = db.prepareStatement(
                    "SELECT status,request_json,request_sha256 FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?")) {
                stmt.setInt(1, runId);
                stmt.setInt(2, runAttempt);
                stmt.setString(3, jobId);
                try (ResultSet rs = stmt.executeQuery()) {
                    if (!rs.next() || !"pending".equals(rs.getString("status"))) {
                        return null;
                    }

                    String requestJson = rs.getString("request_json");
                    String existingDigest = rs.getString("request_sha256");

                    ObjectMapper mapper = new ObjectMapper();
                    Map<String, Object> job = mapper.readValue(requestJson, Map.class);
                    Map.Entry<String, String> entry = canonical(job);
                    if (!entry.getValue().equals(existingDigest)) {
                        throw new IllegalArgumentException("persisted job integrity mismatch");
                    }

                    job.put("selected_node", node);
                    job.put("selected_device_id", deviceId);
                    entry = canonical(job);
                    String payload = entry.getKey();
                    String newDigest = entry.getValue();

                    try (PreparedStatement updateStmt = db.prepareStatement(
                            "UPDATE actions_batch_jobs SET request_json=?,request_sha256=?,updated_at=? " +
                                    "WHERE run_id=? AND run_attempt=? AND job_id=? AND status=? AND request_sha256=?")) {
                        updateStmt.setString(1, payload);
                        updateStmt.setString(2, newDigest);
                        updateStmt.setInt(3, now);
                        updateStmt.setInt(4, runId);
                        updateStmt.setInt(5, runAttempt);
                        updateStmt.setString(6, jobId);
                        updateStmt.setString(7, "pending");
                        updateStmt.setString(8, existingDigest);
                        int changed = updateStmt.executeUpdate();
                        if (changed == 1) {
                            return job;
                        }
                    }
                }
            }

            db.commit();
            return null;
        } catch (SQLException e) {
            try {
                db.rollback();
            } catch (SQLException ex) {
                e.addSuppressed(ex);
            }
            throw e;
        }
    }
}
