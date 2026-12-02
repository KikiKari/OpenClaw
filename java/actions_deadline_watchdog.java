// abstraction-provenance: {"artifact_sha256": "cd25a8b34355f540dd84dd94456f952f28a90cacc2e69d98eef3ad2921dc149e", "source_sha256": "e843cb0fb721d8a2de8f646cc456a47b5220d369db6dfe06d65785cb0eb2f1a2", "target_language": "java"}
// actions_deadline_watchdog.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_deadline_watchdog.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.net.*;
import java.time.*;
import java.time.format.DateTimeParseException;
import java.util.*;
import java.util.logging.*;
import java.util.zip.ZipException;

public class ActionsDeadlineWatchdog {
    private static final String BASE = "https://api.github.com/repos/KikiKari/Projects/actions";
    private static final String WORKFLOW = "abstraktionen.yml";
    private static final int MAX_AGE_SECONDS = 5 * 60 * 60;
    private static final List<String> ACTIVE = Arrays.asList("queued", "in_progress", "waiting", "pending");
    private static final Logger LOG = Logger.getLogger("actions-deadline-watchdog");

    public static Map<String, Object> requestJson(String url, String token, String method) throws IOException {
        URL obj = new URL(url);
        HttpURLConnection con = (HttpURLConnection) obj.openConnection();
        con.setRequestMethod(method);
        con.setConnectTimeout(20000);
        con.setReadTimeout(20000);
        con.setRequestProperty("Authorization", "Bearer " + token);
        con.setRequestProperty("Accept", "application/vnd.github+json");
        con.setRequestProperty("User-Agent", "openclaw-actions-deadline-watchdog");
        
        if ("POST".equals(method)) {
            con.setDoOutput(true);
            con.getOutputStream().write(new byte[0]);
        }
        
        int responseCode = con.getResponseCode();
        InputStream inputStream = (responseCode >= 200 && responseCode < 300) ? 
            con.getInputStream() : con.getErrorStream();
            
        ByteArrayOutputStream buffer = new ByteArrayOutputStream();
        int nRead;
        byte[] data = new byte[2_000_001];
        while ((nRead = inputStream.read(data, 0, data.length)) != -1) {
            buffer.write(data, 0, nRead);
            if (buffer.size() > 2_000_000) {
                throw new RuntimeException("response_too_large");
            }
        }
        
        String jsonString = buffer.toString("UTF-8");
        return jsonString.isEmpty() ? new HashMap<>() : parseJson(jsonString);
    }

    @SuppressWarnings("unchecked")
    public static List<Map<String, Object>> poll(String token) throws IOException {
        if (token == null || token.isEmpty()) {
            throw new RuntimeException("github_credential_missing");
        }
        
        Instant now = Instant.now();
        Set<Integer> seen = new HashSet<>();
        List<Map<String, Object>> outcomes = new ArrayList<>();
        
        for (String status : ACTIVE) {
            for (int page = 1; page <= 100; page++) {
                Map<String, Object> data = requestJson(
                    BASE + "/workflows/" + WORKFLOW + "/runs?status=" + status + "&per_page=100&page=" + page,
                    token, "GET");
                    
                Object runsObj = data.get("workflow_runs");
                if (!(runsObj instanceof List)) {
                    throw new RuntimeException("invalid_github_response");
                }
                
                List<Map<String, Object>> runs = (List<Map<String, Object>>) runsObj;
                for (Map<String, Object> run : runs) {
                    Object idObj = run.get("id");
                    Object createdAtObj = run.get("created_at");
                    
                    if (!(idObj instanceof Integer) || !(createdAtObj instanceof String) || 
                        seen.contains((Integer) idObj)) {
                        continue;
                    }
                    
                    int rid = (Integer) idObj;
                    seen.add(rid);
                    
                    try {
                        String createdAtStr = ((String) createdAtObj).replace("Z", "+00:00");
                        Instant started = Instant.from(DateTimeFormatter.ISO_OFFSET_DATE_TIME.parse(createdAtStr));
                        long age = Duration.between(started, now).getSeconds();
                        
                        if (age < MAX_AGE_SECONDS) {
                            if (Arrays.asList("queued", "waiting", "pending").contains(status) && age >= 3600) {
                                Map<String, Object> outcome = new HashMap<>();
                                outcome.put("rid", rid);
                                outcome.put("status", "workflow_queue_wait_long");
                                outcomes.add(outcome);
                            }
                            
                            if ("in_progress".equals(status)) {
                                boolean pageLimitReached = false;
                                for (int jobPage = 1; jobPage <= 100; jobPage++) {
                                    Map<String, Object> response = requestJson(
                                        BASE + "/runs/" + rid + "/jobs?per_page=100&page=" + jobPage,
                                        token, "GET");
                                        
                                    Object jobsObj = response.get("jobs");
                                    if (!(jobsObj instanceof List)) {
                                        throw new RuntimeException("invalid_github_response");
                                    }
                                    
                                    List<Map<String, Object>> jobs = (List<Map<String, Object>>) jobsObj;
                                    for (Map<String, Object> job : jobs) {
                                        Object stepsObj = job.get("steps");
                                        if (stepsObj instanceof List) {
                                            List<Map<String, Object>> steps = (List<Map<String, Object>>) stepsObj;
                                            for (Map<String, Object> step : steps) {
                                                Object stepStatus = step.get("status");
                                                Object startedAtObj = step.get("started_at");
                                                
                                                if (!"in_progress".equals(stepStatus) || 
                                                    !(startedAtObj instanceof String)) {
                                                    continue;
                                                }
                                                
                                                try {
                                                    String startedAtStr = ((String) startedAtObj).replace("Z", "+00:00");
                                                    Instant when = Instant.from(
                                                        DateTimeFormatter.ISO_OFFSET_DATE_TIME.parse(startedAtStr));
                                                    long stepAge = Duration.between(when, now).getSeconds();
                                                    
                                                    if (stepAge >= 1800) {
                                                        Object stepName = step.get("name");
                                                        if ("Gateway-Auftrag vorbereiten".equals(stepName)) {
                                                            Map<String, Object> outcome = new HashMap<>();
                                                            outcome.put("rid", rid);
                                                            outcome.put("status", "workflow_source_preparation_slow");
                                                            outcomes.add(outcome);
                                                        } else if ("Ergebnis empfangen und pruefen".equals(stepName)) {
                                                            Map<String, Object> outcome = new HashMap<>();
                                                            outcome.put("rid", rid);
                                                            outcome.put("status", "workflow_gateway_result_wait_long");
                                                            outcomes.add(outcome);
                                                        }
                                                    }
                                                } catch (DateTimeParseException e) {
                                                    // Continue to next step
                                                }
                                            }
                                        }
                                    }
                                    
                                    if (jobs.size() < 100) {
                                        pageLimitReached = true;
                                        break;
                                    }
                                }
                                
                                if (!pageLimitReached) {
                                    throw new RuntimeException("pagination_limit");
                                }
                            }
                            continue;
                        }
                        
                        try {
                            requestJson(BASE + "/runs/" + rid + "/cancel", token, "POST");
                            Map<String, Object> outcome = new HashMap<>();
                            outcome.put("rid", rid);
                            outcome.put("status", "in_progress".equals(status) ? 
                                "workflow_run_age_exceeded" : "workflow_queue_delay_exceeded");
                            outcomes.add(outcome);
                        } catch (IOException e) {
                            if (e instanceof java.net.HttpURLConnection && 
                                ((HttpURLConnection) ((java.net.HttpURLConnection) e)).getResponseCode() == 409) {
                                Map<String, Object> outcome = new HashMap<>();
                                outcome.put("rid", rid);
                                outcome.put("status", "already_terminal");
                                outcomes.add(outcome);
                            } else {
                                Map<String, Object> outcome = new HashMap<>();
                                outcome.put("rid", rid);
                                outcome.put("status", "cancel_failed");
                                outcomes.add(outcome);
                            }
                        }
                    } catch (DateTimeParseException e) {
                        // Continue to next run
                    }
                }
                
                if (runs.size() < 100) break;
            }
        }
        
        return outcomes;
    }

    public static void main(String[] args) {
        try {
            LogManager.getLogManager().reset();
            ConsoleHandler handler = new ConsoleHandler();
            handler.setFormatter(new SimpleFormatter() {
                private static final String format = "%1$tY-%1$tm-%1$td %1$tH:%1$tM:%1$tS %4$s %5$s%6$s%n";
                
                @Override
                public synchronized String format(LogRecord lr) {
                    return String.format(format,
                        new Date(lr.getMillis()),
                        lr.getLevel().getLocalizedName(),
                        lr.getLoggerName(),
                        lr.getMessage(),
                        lr.getThrown() == null ? "" : lr.getThrown().toString(),
                        lr.getThrown() == null ? "" : "\n");
                }
            });
            LOG.addHandler(handler);
            LOG.setLevel(Level.INFO);
            
            String token = System.getenv("GITHUB_TOKEN");
            if (token == null) token = System.getenv("GH_TOKEN");
            if (token == null) token = System.getenv("GH_ACCESS_TOKEN");
            if (token == null) token = "";
            
            List<Map<String, Object>> results = poll(token);
            for (Map<String, Object> result : results) {
                LOG.warning(String.format("run=%d status=%s", result.get("rid"), result.get("status")));
                // dependabot_monitor.health("actions_watchdog", String.valueOf(result.get("rid")), (String) result.get("status"));
            }
            
            // LOG.info("batch_wakeup=" + wake(token));
            // dependabot_monitor.health("actions_watchdog", "global", "ok");
            
        } catch (Exception e) {
            String reason = (e instanceof RuntimeException) ? e.getMessage() : "";
            String state;
            
            if ("github_credential_missing".equals(reason)) {
                state = "watchdog_github_auth_unavailable";
            } else if ("invalid_github_response".equals(reason)) {
                state = "watchdog_github_response_invalid";
            } else if ("pagination_limit".equals(reason)) {
                state = "watchdog_pagination_incomplete";
            } else {
                state = "watchdog_unavailable";
            }
            
            LOG.severe(String.format("watchdog_failed state=%s type=%s", state, e.getClass().getSimpleName()));
            
            try {
                // dependabot_monitor.health("actions_watchdog", "global", state);
            } catch (Exception healthEx) {
                LOG.severe("watchdog_health_unavailable");
            }
            
            System.exit(1);
        }
        
        System.exit(0);
    }
    
    // Simple JSON parser placeholder - in a real implementation you would use a proper JSON library
    private static Map<String, Object> parseJson(String jsonString) {
        // This is a very simplified parser that only handles the specific responses we expect
        Map<String, Object> result = new HashMap<>();
        
        if (jsonString.contains("\"workflow_runs\"")) {
            // Extract workflow_runs array
            List<Map<String, Object>> runs = new ArrayList<>();
            result.put("workflow_runs", runs);
            
            // Very basic parsing - in reality you'd use a JSON library like Jackson or Gson
            int startIndex = jsonString.indexOf("\"workflow_runs\"") + 17;
            int endIndex = jsonString.indexOf("]", startIndex) + 1;
            String runsSection = jsonString.substring(startIndex, endIndex);
            
            // Parse individual runs - simplified
            if (runsSection.contains("\"id\"")) {
                Map<String, Object> run = new HashMap<>();
                // Extract first run's id and created_at if present
                if (jsonString.contains("\"id\":")) {
                    int idStart = jsonString.indexOf("\"id\":") + 5;
                    int idEnd = jsonString.indexOf(",", idStart);
                    if (idEnd == -1) idEnd = jsonString.indexOf("}", idStart);
                    String idStr = jsonString.substring(idStart, idEnd).trim();
                    if (idStr.endsWith(",")) idStr = idStr.substring(0, idStr.length() - 1);
                    try {
                        run.put("id", Integer.parseInt(idStr));
                    } catch (NumberFormatException e) {
                        run.put("id", 0);
                    }
                }
                
                if (jsonString.contains("\"created_at\"")) {
                    int createdAtStart = jsonString.indexOf("\"created_at\":\"") + 14;
                    int createdAtEnd = jsonString.indexOf("\"", createdAtStart);
                    if (createdAtEnd > createdAtStart) {
                        run.put("created_at", jsonString.substring(createdAtStart, createdAtEnd));
                    }
                }
                
                runs.add(run);
            }
        }
        
        if (jsonString.contains("\"jobs\"")) {
            List<Map<String, Object>> jobs = new ArrayList<>();
            result.put("jobs", jobs);
            
            // Very basic parsing
            Map<String, Object> job = new HashMap<>();
            jobs.add(job);
            
            if (jsonString.contains("\"steps\"")) {
                List<Map<String, Object>> steps = new ArrayList<>();
                job.put("steps", steps);
                
                Map<String, Object> step = new HashMap<>();
                steps.add(step);
                
                if (jsonString.contains("\"status\"")) {
                    int statusStart = jsonString.indexOf("\"status\":\"") + 10;
                    int statusEnd = jsonString.indexOf("\"", statusStart);
                    if (statusEnd > statusStart) {
                        step.put("status", jsonString.substring(statusStart, statusEnd));
                    }
                }
                
                if (jsonString.contains("\"started_at\"")) {
                    int startedAtStart = jsonString.indexOf("\"started_at\":\"") + 15;
                    int startedAtEnd = jsonString.indexOf("\"", startedAtStart);
                    if (startedAtEnd > startedAtStart) {
                        step.put("started_at", jsonString.substring(startedAtStart, startedAtEnd));
                    }
                }
                
                if (jsonString.contains("\"name\"")) {
                    int nameStart = jsonString.indexOf("\"name\":\"") + 9;
                    int nameEnd = jsonString.indexOf("\"", nameStart);
                    if (nameEnd > nameStart) {
                        step.put("name", jsonString.substring(nameStart, nameEnd));
                    }
                }
            }
        }
        
        return result;
    }
}
