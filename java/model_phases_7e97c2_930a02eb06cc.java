// abstraction-provenance: {"artifact_sha256": "464e8d677698de27f560d5d07e7a3394c820ba5f0de41d590a86474ccb6c00da", "source_sha256": "7e97c2943a2a98c7793d10409722083d11d54efdb0bda40c99be12efcff72f21", "target_language": "java"}
// model_phases.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-12-12 durch ABSTRACTIONS_MANAGER.py

import java.util.*;
import java.util.concurrent.TimeUnit;

/**
 * Configured translation model chains for each execution phase.
 */
public class ModelPhases {

    private static final Map<String, List<String>> PHASE_MODELS = new HashMap<>();

    static {
        PHASE_MODELS.put("external", Arrays.asList(
                "openrouter/deepseek/deepseek-v4.1-flash-1017",
                "openrouter/z-ai/glm-5.3",
                "openrouter/qwen/qwen3-coder-next",
                "openrouter/nvidia/nemotron-3-ultra-550b-a55b:free",
                "openai/gpt-6-luna"
        ));
        PHASE_MODELS.put("hybrid", Arrays.asList(
                "ollama/gemma4:12b",
                "ollama/qwen3.5:9b",
                "openai/gpt-6-luna",
                "openrouter/nvidia/nemotron-3-ultra-550b-a55b:free",
                "openrouter/auto-code"
        ));
        PHASE_MODELS.put("local", Arrays.asList(
                "ollama/mimo-v2.6:9b",
                "ollama/qwen3.5:9b",
                "ollama/gemma4:12b",
                "ollama/qwen3.5:4b",
                "ollama/gemma4:e4b"
        ));
    }

    /**
     * Returns the list of models for a given phase.
     * If override is provided, returns a list containing only the override.
     *
     * @param phase   the phase name
     * @param override optional override model
     * @return list of model names
     * @throws IllegalArgumentException if phase is unknown
     */
    public static List<String> modelsForPhase(String phase, String override) {
        if (!PHASE_MODELS.containsKey(phase)) {
            throw new IllegalArgumentException("unknown translation phase");
        }
        return override != null ? Collections.singletonList(override) : new ArrayList<>(PHASE_MODELS.get(phase));
    }

    /**
     * Return the next eligible phase for a node within a single cycle.
     *
     * @param nodeState current state of the node
     * @param cycleEnd  end timestamp of the cycle (in ms since epoch)
     * @param now       current timestamp (in ms since epoch)
     * @return next phase name or null if cycle ended
     */
    public static String nextPhase(Map<String, Object> nodeState, long cycleEnd, long now) {
        if (now >= cycleEnd) {
            return null;
        }
        if (!(Boolean) nodeState.getOrDefault("external_finished", false)) {
            return "external";
        }
        if (!(Boolean) nodeState.getOrDefault("hybrid_finished", false)) {
            return "hybrid";
        }
        return "local";
    }

    /**
     * Mark an external or hybrid pass complete, including terminal failure.
     *
     * @param nodeState current state of the node
     * @param phase     phase to finish
     * @throws IllegalArgumentException if phase is unknown or invalid state
     */
    public static void finishPhase(Map<String, Object> nodeState, String phase) {
        if ("external".equals(phase)) {
            nodeState.put("external_finished", true);
        } else if ("hybrid".equals(phase)) {
            if (!(Boolean) nodeState.getOrDefault("external_finished", false)) {
                throw new IllegalArgumentException("external phase has not finished");
            }
            nodeState.put("hybrid_finished", true);
        } else if (!"local".equals(phase)) {
            throw new IllegalArgumentException("unknown translation phase");
        }
    }

    /**
     * Determines whether a failed entry can be retried in the given phase.
     *
     * @param entry   the job entry
     * @param phase   the target phase
     * @param now     current timestamp (in ms since epoch); if null, uses System.currentTimeMillis()
     * @return true if retry is allowed
     */
    public static boolean canRetryFailed(Map<String, Object> entry, String phase, Long now) {
        if (!(entry instanceof Map) || !"failed".equals(entry.get("status"))) {
            return false;
        }
        Object jobObj = entry.get("job");
        if (!(jobObj instanceof Map)) {
            return false;
        }
        Map<String, Object> job = (Map<String, Object>) jobObj;
        String old = (String) job.get("model_phase");
        if (("external".equals(old) && "hybrid".equals(phase)) ||
            ("hybrid".equals(old) && "local".equals(phase))) {
            return true;
        }
        Object failedAtObj = entry.get("failed_at");
        if (!(failedAtObj instanceof Number) || failedAtObj instanceof Boolean) {
            return false;
        }
        long failedAt = ((Number) failedAtObj).longValue();
        long currentTime = now != null ? now : System.currentTimeMillis();
        long cooldown = 300_000; // 5 minutes in milliseconds
        boolean retryableCapacity = "worker_capacity".equals(entry.get("failure_reason"));
        return old != null && old.equals(phase) &&
                ("local".equals(phase) || retryableCapacity) &&
                currentTime - failedAt >= cooldown;
    }

    /**
     * Callback interface for running a pass.
     */
    public interface RunPassCallback {
        /**
         * Runs a pass for a node in a given phase.
         *
         * @param node       node identifier
         * @param phase      phase name
         * @param cycleEnd   end timestamp of the cycle (ms since epoch)
         * @return result map with keys: 'erzeugt', 'uebersprungen', 'verworfen', 'dateien', 'nicht_zugeordnet', 'zeitfenster_abgelaufen', 'node_nicht_verfuegbar', 'gestartet'
         */
        Map<String, Object> runPass(String node, String phase, long cycleEnd);
    }

    /**
     * Callback interface for saving state.
     */
    public interface SaveCallback {
        void save(Map<String, Object> state);
    }

    /**
     * Run resumable per-node passes, then local passes within the cycle.
     *
     * @param state           current state map
     * @param nodes           list of all nodes
     * @param localNodes      list of nodes eligible for local phase
     * @param runPass         callback to run a pass
     * @param save            callback to persist state
     * @param clock           supplier of current time in ms (default: System::currentTimeMillis)
     * @param sleep           sleep function (ms) (default: Thread::sleep)
     * @param duration        cycle duration in ms (default: 6 hours)
     * @param pendingCollection key for pending jobs in state (default: "auftraege")
     * @param priority        optional priority value
     * @return totals map with keys: 'erzeugt', 'uebersprungen', 'verworfen', 'dateien'
     */
    public static Map<String, Object> runGatewayCycle(
            Map<String, Object> state,
            List<String> nodes,
            List<String> localNodes,
            RunPassCallback runPass,
            SaveCallback save,
            Supplier<Long> clock,
            Consumer<Long> sleep,
            long duration,
            String pendingCollection,
            Object priority) {

        if (duration <= 0) {
            throw new IllegalArgumentException("cycle duration must be positive");
        }

        long now = clock.get();
        Map<String, Object> cycle = (Map<String, Object>) state.getOrDefault("modellzyklus", new HashMap<>());
        if (!(cycle instanceof Map) || now >= ((Number) cycle.getOrDefault("ende", 0L)).longValue()) {
            cycle = new HashMap<>();
            cycle.put("start", now);
            cycle.put("ende", now + duration);
            cycle.put("nodes", new ArrayList<>(new LinkedHashSet<>(nodes))); // deduplicate while preserving order
            cycle.put("status", new HashMap<>());
            if (priority != null) {
                cycle.put("prioritaet", priority);
            }
            state.put("modellzyklus", cycle);
            save.save(state);
        }

        Map<String, Integer> totals = new HashMap<>();
        totals.put("erzeugt", 0);
        totals.put("uebersprungen", 0);
        totals.put("verworfen", 0);
        totals.put("dateien", 0);
        int unassigned = 0;

        List<String> phases = Arrays.asList("external", "hybrid");

        while (clock.get() < ((Number) cycle.get("ende")).longValue()) {
            for (String phase : phases) {
                for (String node : (List<String>) cycle.get("nodes")) {
                    if (clock.get() >= ((Number) cycle.get("ende")).longValue()) {
                        return finish(state, cycle, pendingCollection, totals, unassigned);
                    }
                    Map<String, Object> nodeState = (Map<String, Object>) cycle.getOrDefault("status", new HashMap<>())
                            .computeIfAbsent(node, k -> new HashMap<>());
                    if ((Boolean) nodeState.getOrDefault(phase + "_finished", false)) {
                        continue;
                    }
                    if ("hybrid".equals(phase) && !(Boolean) nodeState.getOrDefault("external_finished", false)) {
                        continue;
                    }
                    Map<String, Object> result = runPass.runPass(node, phase, ((Number) cycle.get("ende")).longValue());
                    for (String key : totals.keySet()) {
                        totals.put(key, totals.get(key) + (Integer) result.getOrDefault(key, 0));
                    }
                    unassigned += (Integer) result.getOrDefault("nicht_zugeordnet", 0);
                    if ((Boolean) result.getOrDefault("zeitfenster_abgelaufen", false)) {
                        return finish(state, cycle, pendingCollection, totals, unassigned);
                    }
                    if (!(Boolean) result.getOrDefault("node_nicht_verfuegbar", false) &&
                            (Integer) result.getOrDefault("gestartet", 1) > 0) {
                        finishPhase(nodeState, phase);
                        save.save(state);
                    }
                }
            }

            int progress = 0;
            boolean failed = false;
            for (String node : (List<String>) cycle.get("nodes")) {
                if (clock.get() >= ((Number) cycle.get("ende")).longValue()) {
                    break;
                }
                if (!localNodes.contains(node) ||
                        !(Boolean) cycle.getOrDefault("status", new HashMap<>())
                                .getOrDefault(node, new HashMap<>())
                                .getOrDefault("hybrid_finished", false)) {
                    continue;
                }
                Map<String, Object> result = runPass.runPass(node, "local", ((Number) cycle.get("ende")).longValue());
                for (String key : totals.keySet()) {
                    totals.put(key, totals.get(key) + (Integer) result.getOrDefault(key, 0));
                }
                unassigned += (Integer) result.getOrDefault("nicht_zugeordnet", 0);
                progress += (Integer) result.getOrDefault("erzeugt", 0);
                failed |= (Boolean) result.getOrDefault("verworfen", false) ||
                        (Boolean) result.getOrDefault("node_nicht_verfuegbar", false);
                if ((Boolean) result.getOrDefault("zeitfenster_abgelaufen", false)) {
                    return finish(state, cycle, pendingCollection, totals, unassigned);
                }
            }

            if (progress == 0) {
                boolean pending = false;
                Map<String, Object> pendingMap = (Map<String, Object>) state.getOrDefault(pendingCollection, new HashMap<>());
                for (Object entryObj : pendingMap.values()) {
                    if (!(entryObj instanceof Map)) continue;
                    Map<String, Object> entry = (Map<String, Object>) entryObj;
                    if (!"failed".equals(entry.get("status"))) continue;
                    Object jobObj = entry.get("job");
                    if (!(jobObj instanceof Map)) continue;
                    Map<String, Object> job = (Map<String, Object>) jobObj;
                    String modelPhase = (String) job.get("model_phase");
                    if (!Arrays.asList("external", "hybrid", "local").contains(modelPhase)) continue;
                    Object failedAtObj = entry.get("failed_at");
                    if (!(failedAtObj instanceof Number) || failedAtObj instanceof Boolean) continue;
                    long failedAt = ((Number) failedAtObj).longValue();
                    if (failedAt >= ((Number) cycle.get("start")).longValue()) {
                        pending = true;
                        break;
                    }
                }

                if (!failed && !pending) {
                    break;
                }
                long remaining = ((Number) cycle.get("ende")).longValue() - clock.get();
                if (remaining <= 0) {
                    break;
                }
                long sleepMs = Math.min(300_000, remaining);
                sleep.accept(sleepMs);
            }
        }

        return finish(state, cycle, pendingCollection, totals, unassigned);
    }

    private static Map<String, Object> finish(
            Map<String, Object> state,
            Map<String, Object> cycle,
            String pendingCollection,
            Map<String, Integer> totals,
            int unassigned) {

        int unresolved = 0;
        Map<String, Object> pendingMap = (Map<String, Object>) state.getOrDefault(pendingCollection, new HashMap<>());
        for (Object entryObj : pendingMap.values()) {
            if (!(entryObj instanceof Map)) continue;
            Map<String, Object> entry = (Map<String, Object>) entryObj;
            if (!(entry.get("job") instanceof Map)) continue;
            Map<String, Object> job = (Map<String, Object>) entry.get("job");
            if (!Objects.equals(job.get("model_cycle"), cycle.get("start"))) continue;
            if (!"completed".equals(entry.get("status")) || !(Boolean) entry.getOrDefault("accepted", false)) {
                unresolved++;
            }
        }

        List<String> nodes = (List<String>) cycle.get("nodes");
        int unfinishedNodes = 0;
        for (String node : nodes) {
            Map<String, Object> nodeStatus = (Map<String, Object>) cycle.getOrDefault("status", new HashMap<>())
                    .getOrDefault(node, new HashMap<>());
            boolean allFinished = true;
            for (String phase : Arrays.asList("external", "hybrid")) {
                if (!(Boolean) nodeStatus.getOrDefault(phase + "_finished", false)) {
                    allFinished = false;
                    break;
                }
            }
            if (!allFinished) {
                unfinishedNodes++;
            }
        }

        totals.put("verworfen", unassigned + unresolved + unfinishedNodes);
        return totals;
    }

    // Convenience overloads with defaults
    public static Map<String, Object> runGatewayCycle(
            Map<String, Object> state,
            List<String> nodes,
            List<String> localNodes,
            RunPassCallback runPass,
            SaveCallback save) {
        return runGatewayCycle(
                state, nodes, localNodes, runPass, save,
                System::currentTimeMillis,
                t -> {
                    try {
                        Thread.sleep(t);
                    } catch (InterruptedException e) {
                        Thread.currentThread().interrupt();
                    }
                },
                6 * 60 * 60 * 1000L, // 6 hours in ms
                "auftraege",
                null
        );
    }
}
