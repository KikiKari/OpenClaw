// abstraction-provenance: {"artifact_sha256": "c948c4960a70f6beac5e2d0f08edb9f945ca20c64844ed2936934d66d6f4cfc4", "source_sha256": "5bf001ff6b0527b1a03b42a9ae02210c2ace62c9ee2fe6a52ff79da926cb43ba", "target_language": "java"}
// model_phases.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

import java.util.*;
import java.util.concurrent.TimeUnit;

/**
 * Configured translation model chains for each execution phase.
 */
public class ModelPhases {
    public static final Map<String, String[]> PHASE_MODELS = new HashMap<>();

    static {
        PHASE_MODELS.put("external", new String[]{
            "openai/gpt-6.1-terra", "openrouter/qwen/qwen3-coder",
            "openrouter/deepseek/deepseek-v3", "openrouter/qwen/qwen3-235b-a22b-2507",
            "openai/gpt-5.6-terra", "openrouter/meta-llama/llama-4-maverick",
            "openai/gpt-5.4-mini", "openai/gpt-5.6-luna", "openai/gpt-5.6-sol",
            "openrouter/auto"
        });
        PHASE_MODELS.put("hybrid", new String[]{
            "openrouter/qwen/qwen3-235b-a22b-2507", "openrouter/qwen/qwen3-coder",
            "openrouter/deepseek/deepseek-v3", "openai/gpt-6.1-terra", "openai/gpt-5.6-terra",
            "ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
            "ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
            "ollama/nemotron-3-nano:4b", "openrouter/auto"
        });
        PHASE_MODELS.put("local", new String[]{
            "ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
            "ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
            "ollama/qwen3:8b", "ollama/nemotron-3-nano:4b", "ollama/gemma4:e4b",
            "ollama/llama3.2:3b"
        });
    }

    public static List<String> modelsForPhase(String phase, String override) {
        if (!PHASE_MODELS.containsKey(phase)) {
            throw new IllegalArgumentException("unknown translation phase");
        }
        if (override != null) {
            return Arrays.asList(override);
        }
        return Arrays.asList(PHASE_MODELS.get(phase));
    }

    /**
     * Return the next eligible phase for a node within a single cycle.
     *
     * The caller persists nodeState and only records a phase after its pass has
     * finished. Unknown in-flight attempts are reconciled by the transport, not
     * by this scheduler.
     */
    public static String nextPhase(Map<String, Object> nodeState, long cycleEnd, long now) {
        if (now >= cycleEnd) {
            return null;
        }
        if (!Boolean.TRUE.equals(nodeState.get("external_finished"))) {
            return "external";
        }
        if (!Boolean.TRUE.equals(nodeState.get("hybrid_finished"))) {
            return "hybrid";
        }
        return "local";
    }

    /**
     * Mark an external or hybrid pass complete, including terminal failure.
     */
    public static void finishPhase(Map<String, Object> nodeState, String phase) {
        if ("external".equals(phase)) {
            nodeState.put("external_finished", true);
        } else if ("hybrid".equals(phase)) {
            if (!Boolean.TRUE.equals(nodeState.get("external_finished"))) {
                throw new IllegalArgumentException("external phase has not finished");
            }
            nodeState.put("hybrid_finished", true);
        } else if (!"local".equals(phase)) {
            throw new IllegalArgumentException("unknown translation phase");
        }
    }

    public static boolean canRetryFailed(Map<String, Object> entry, String phase, Long now) {
        if (!(entry instanceof Map) || !"failed".equals(entry.get("status"))) {
            return false;
        }
        Object jobObj = entry.get("job");
        if (!(jobObj instanceof Map)) {
            return false;
        }
        @SuppressWarnings("unchecked")
        Map<String, Object> job = (Map<String, Object>) jobObj;
        String old = (String) job.get("model_phase");
        if (("external".equals(old) && "hybrid".equals(phase)) ||
            ("hybrid".equals(old) && "local".equals(phase))) {
            return true;
        }
        Object failedAtObj = entry.get("failed_at");
        // Capacity rejection occurs before worker execution; retry after cooldown.
        boolean retryableCapacity = "worker_capacity".equals(entry.get("failure_reason"));
        if (old != null && old.equals(phase) && 
            ("local".equals(phase) || retryableCapacity) &&
            (failedAtObj instanceof Number) && !(failedAtObj instanceof Boolean)) {
            
            long failedAt = ((Number) failedAtObj).longValue();
            long currentTime = (now != null) ? now : System.currentTimeMillis() / 1000;
            return currentTime - failedAt >= 300;
        }
        return false;
    }

    public static Map<String, Object> runGatewayCycle(
            Map<String, Object> state,
            List<String> nodes,
            List<String> localNodes,
            PassRunner runPass,
            StateSaver save,
            ClockProvider clock,
            SleepProvider sleep,
            long duration,
            String pendingCollection,
            Object priority) {
        
        if (duration <= 0) {
            throw new IllegalArgumentException("cycle duration must be positive");
        }
        
        long now = clock.getTime();
        Map<String, Object> cycle = getStateMap(state, "modellzyklus");
        
        if (cycle.isEmpty() || now >= getLongValue(cycle, "ende", 0L)) {
            cycle = new HashMap<>();
            cycle.put("start", now);
            cycle.put("ende", now + duration);
            cycle.put("nodes", new ArrayList<>(new LinkedHashSet<>(nodes)));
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
        int[] unassigned = {0};
        
        AddResult add = result -> {
            for (String key : totals.keySet()) {
                totals.put(key, totals.get(key) + getIntValue(result, key, 0));
            }
            unassigned[0] += getIntValue(result, "nicht_zugeordnet", 0);
        };
        
        FinishFunction finish = () -> {
            int unresolved = 0;
            Map<String, Object> pendingEntries = getStateMap(state, pendingCollection);
            for (Object entryObj : pendingEntries.values()) {
                if (!(entryObj instanceof Map)) continue;
                @SuppressWarnings("unchecked")
                Map<String, Object> entry = (Map<String, Object>) entryObj;
                if (!(entry.get("job") instanceof Map)) continue;
                
                @SuppressWarnings("unchecked")
                Map<String, Object> job = (Map<String, Object>) entry.get("job");
                if (!Objects.equals(job.get("model_cycle"), cycle.get("start"))) continue;
                
                if (!"completed".equals(entry.get("status")) || 
                    !Boolean.TRUE.equals(entry.get("accepted"))) {
                    unresolved++;
                }
            }
            
            @SuppressWarnings("unchecked")
            List<String> cycleNodes = (List<String>) cycle.get("nodes");
            int unfinishedNodes = 0;
            Map<String, Object> status = getStateMap(cycle, "status");
            for (String node : cycleNodes) {
                Map<String, Object> nodeStatus = getStateMap(status, node);
                boolean externalFinished = Boolean.TRUE.equals(nodeStatus.get("external_finished"));
                boolean hybridFinished = Boolean.TRUE.equals(nodeStatus.get("hybrid_finished"));
                if (!(externalFinished && hybridFinished)) {
                    unfinishedNodes++;
                }
            }
            
            totals.put("verworfen", unassigned[0] + unresolved + unfinishedNodes);
            return new HashMap<>(totals);
        };

        while (clock.getTime() < getLongValue(cycle, "ende", 0L)) {
            for (String phase : Arrays.asList("external", "hybrid")) {
                @SuppressWarnings("unchecked")
                List<String> cycleNodes = (List<String>) cycle.get("nodes");
                for (String node : cycleNodes) {
                    if (clock.getTime() >= getLongValue(cycle, "ende", 0L)) {
                        return finish.finish();
                    }
                    
                    Map<String, Object> status = getStateMap(cycle, "status");
                    Map<String, Object> nodeState = getStateMap(status, node);
                    
                    if (Boolean.TRUE.equals(nodeState.get(phase + "_finished"))) {
                        continue;
                    }
                    
                    if ("hybrid".equals(phase) && 
                        !Boolean.TRUE.equals(nodeState.get("external_finished"))) {
                        continue;
                    }
                    
                    Map<String, Object> result = runPass.runPass(node, phase, getLongValue(cycle, "ende", 0L));
                    add.add(result);
                    
                    if (Boolean.TRUE.equals(result.get("zeitfenster_abgelaufen"))) {
                        return finish.finish();
                    }
                    
                    if (!Boolean.TRUE.equals(result.get("node_nicht_verfuegbar")) && 
                        getIntValue(result, "gestartet", 1) > 0) {
                        finishPhase(nodeState, phase);
                        save.save(state);
                    }
                }
            }
            
            int progress = 0;
            boolean failed = false;
            
            @SuppressWarnings("unchecked")
            List<String> cycleNodes = (List<String>) cycle.get("nodes");
            for (String node : cycleNodes) {
                if (clock.getTime() >= getLongValue(cycle, "ende", 0L)) {
                    break;
                }
                
                if (!localNodes.contains(node) || 
                    !Boolean.TRUE.equals(getStateMap(cycle, "status").get(node + ".hybrid_finished"))) {
                    continue;
                }
                
                Map<String, Object> result = runPass.runPass(node, "local", getLongValue(cycle, "ende", 0L));
                add.add(result);
                progress += getIntValue(result, "erzeugt", 0);
                failed |= (getIntValue(result, "verworfen", 0) > 0 || 
                          Boolean.TRUE.equals(result.get("node_nicht_verfuegbar")));
                
                if (Boolean.TRUE.equals(result.get("zeitfenster_abgelaufen"))) {
                    return finish.finish();
                }
            }
            
            if (progress == 0) {
                boolean pending = false;
                Map<String, Object> pendingEntries = getStateMap(state, pendingCollection);
                long cycleStart = getLongValue(cycle, "start", 0L);
                
                for (Object entryObj : pendingEntries.values()) {
                    if (!(entryObj instanceof Map)) continue;
                    @SuppressWarnings("unchecked")
                    Map<String, Object> entry = (Map<String, Object>) entryObj;
                    
                    if (!"failed".equals(entry.get("status"))) continue;
                    if (!(entry.get("job") instanceof Map)) continue;
                    
                    @SuppressWarnings("unchecked")
                    Map<String, Object> job = (Map<String, Object>) entry.get("job");
                    Object modelPhase = job.get("model_phase");
                    Object failedAtObj = entry.get("failed_at");
                    
                    if (Arrays.asList("external", "hybrid", "local").contains(modelPhase) &&
                        (failedAtObj instanceof Number) && 
                        ((Number) failedAtObj).longValue() >= cycleStart) {
                        pending = true;
                        break;
                    }
                }
                
                // A missing node is retained as unfinished, but must not hold the
                // manager lock for hours when no runnable work remains.
                if (!(failed || pending)) {
                    break;
                }
                
                long remaining = getLongValue(cycle, "ende", 0L) - clock.getTime();
                if (remaining <= 0) {
                    break;
                }
                
                try {
                    sleep.sleep(Math.min(300, remaining));
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                    return finish.finish();
                }
            }
        }
        
        return finish.finish();
    }

    // Helper methods
    private static Map<String, Object> getStateMap(Map<String, Object> map, String key) {
        Object value = map.get(key);
        if (value instanceof Map) {
            @SuppressWarnings("unchecked")
            Map<String, Object> result = (Map<String, Object>) value;
            return result;
        }
        Map<String, Object> newMap = new HashMap<>();
        map.put(key, newMap);
        return newMap;
    }

    private static long getLongValue(Map<String, Object> map, String key, long defaultValue) {
        Object value = map.get(key);
        if (value instanceof Number) {
            return ((Number) value).longValue();
        }
        return defaultValue;
    }

    private static int getIntValue(Map<String, Object> map, String key, int defaultValue) {
        Object value = map.get(key);
        if (value instanceof Number) {
            return ((Number) value).intValue();
        }
        return defaultValue;
    }

    // Functional interfaces
    @FunctionalInterface
    public interface PassRunner {
        Map<String, Object> runPass(String node, String phase, long cycleEnd);
    }

    @FunctionalInterface
    public interface StateSaver {
        void save(Map<String, Object> state);
    }

    @FunctionalInterface
    public interface ClockProvider {
        long getTime();
    }

    @FunctionalInterface
    public interface SleepProvider {
        void sleep(long seconds) throws InterruptedException;
    }

    @FunctionalInterface
    private interface AddResult {
        void add(Map<String, Object> result);
    }

    @FunctionalInterface
    private interface FinishFunction {
        Map<String, Object> finish();
    }

    // Default implementations
    public static class Defaults {
        public static final ClockProvider DEFAULT_CLOCK = () -> System.currentTimeMillis() / 1000;
        public static final SleepProvider DEFAULT_SLEEP = seconds -> TimeUnit.SECONDS.sleep(seconds);
    }
}
