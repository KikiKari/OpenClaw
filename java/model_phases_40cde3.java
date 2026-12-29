// abstraction-provenance: {"artifact_sha256": "c0f8c23855d5e3d468aa9ab0b0af033264c273d7643e285d8019a951ae89ee87", "source_sha256": "40cde3c3a7763544b296ef10a0cfe4d0183d3e7346b66c01eaaeb8f52ebfdf2a", "target_language": "java"}
// model_phases.py — portiert nach java
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

import java.util.ArrayList;
import java.util.Collection;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.function.Consumer;
import java.util.function.DoubleSupplier;

public final class ModelPhases {
    public static final Map<String, List<String>> PHASE_MODELS;

    static {
        Map<String, List<String>> models = new LinkedHashMap<>();
        models.put("external", List.of(
                "openrouter/deepseek/deepseek-v4.1-flash-1017",
                "openrouter/z-ai/glm-5.3",
                "openrouter/qwen/qwen3-coder-next",
                "openai/gpt-6-luna"));
        models.put("hybrid", List.of(
                "ollama/gemma4:12b",
                "ollama/qwen3.5:9b",
                "openai/gpt-6-luna",
                "openrouter/auto-code"));
        models.put("local", List.of(
                "ollama/mimo-v2.6:9b",
                "ollama/qwen3.5:9b",
                "ollama/gemma4:12b",
                "ollama/qwen3.5:4b",
                "ollama/gemma4:e4b"));
        PHASE_MODELS = Collections.unmodifiableMap(models);
    }

    private ModelPhases() {
    }

    public static List<Object> modelsForPhase(String phase, Object override) {
        List<String> models = PHASE_MODELS.get(phase);
        if (models == null) {
            throw new IllegalArgumentException("unknown translation phase");
        }
        if (isTruthy(override)) {
            return new ArrayList<>(Collections.singletonList(override));
        }
        return new ArrayList<>(models);
    }

    public static String nextPhase(Map<String, Object> nodeState, double cycleEnd, double now) {
        if (now >= cycleEnd) {
            return null;
        }
        if (!isTruthy(nodeState.get("external_finished"))) {
            return "external";
        }
        if (!isTruthy(nodeState.get("hybrid_finished"))) {
            return "hybrid";
        }
        return "local";
    }

    public static void finishPhase(Map<String, Object> nodeState, String phase) {
        if ("external".equals(phase)) {
            nodeState.put("external_finished", true);
        } else if ("hybrid".equals(phase)) {
            if (!isTruthy(nodeState.get("external_finished"))) {
                throw new IllegalArgumentException("external phase has not finished");
            }
            nodeState.put("hybrid_finished", true);
        } else if (!"local".equals(phase)) {
            throw new IllegalArgumentException("unknown translation phase");
        }
    }

    public static boolean canRetryFailed(Map<?, ?> entry, String phase) {
        return canRetryFailed(entry, phase, null);
    }

    public static boolean canRetryFailed(Map<?, ?> entry, String phase, Double now) {
        if (entry == null || !"failed".equals(entry.get("status"))) {
            return false;
        }
        Object jobValue = entry.get("job");
        if (!(jobValue instanceof Map<?, ?>)) {
            return false;
        }

        Map<?, ?> job = (Map<?, ?>) jobValue;
        Object old = job.get("model_phase");
        if (("external".equals(old) && "hybrid".equals(phase))
                || ("hybrid".equals(old) && "local".equals(phase))) {
            return true;
        }

        Object failedAt = entry.get("failed_at");
        boolean retryableCapacity = "worker_capacity".equals(entry.get("failure_reason"));
        if (!Objects.equals(old, phase)
                || !("local".equals(phase) || retryableCapacity)
                || !isPythonNumber(failedAt)) {
            return false;
        }

        double currentTime = now == null ? System.currentTimeMillis() / 1000.0 : now;
        return currentTime - ((Number) failedAt).doubleValue() >= 300;
    }

    public static Map<String, Object> runGatewayCycle(
            Map<String, Object> state,
            Collection<?> nodes,
            Collection<?> localNodes,
            RunPass runPass,
            Consumer<Map<String, Object>> save) {
        return runGatewayCycle(
                state, nodes, localNodes, runPass, save,
                () -> System.currentTimeMillis() / 1000.0,
                seconds -> {
                    try {
                        Thread.sleep((long) (seconds * 1000.0));
                    } catch (InterruptedException e) {
                        Thread.currentThread().interrupt();
                    }
                },
                6 * 60 * 60,
                "auftraege",
                null,
                Collections.emptyList());
    }

    public static Map<String, Object> runGatewayCycle(
            Map<String, Object> state,
            Collection<?> nodes,
            Collection<?> localNodes,
            RunPass runPass,
            Consumer<Map<String, Object>> save,
            DoubleSupplier clock,
            SleepFunction sleep,
            double duration,
            String pendingCollection,
            Object priority,
            Collection<?> repeatExternal) {
        if (duration <= 0) {
            throw new IllegalArgumentException("cycle duration must be positive");
        }

        double now = clock.getAsDouble();
        Object existingCycle = state.get("modellzyklus");
        Map<Object, Object> cycle;
        if (!(existingCycle instanceof Map<?, ?>)
                || now >= numberOrDefault(((Map<?, ?>) existingCycle).get("ende"), 0)) {
            cycle = new LinkedHashMap<>();
            cycle.put("start", now);
            cycle.put("ende", now + duration);
            cycle.put("nodes", new ArrayList<>(new LinkedHashSet<>(nodes)));
            cycle.put("status", new LinkedHashMap<>());
            if (priority != null) {
                cycle.put("prioritaet", priority);
            }
            state.put("modellzyklus", cycle);
            save.accept(state);
        } else {
            cycle = mutableMap(existingCycle);
        }

        double cycleEnd = numberOrDefault(cycle.get("ende"), 0);
        double cycleStart = numberOrDefault(cycle.get("start"), 0);
        List<Object> cycleNodes = asList(cycle.get("nodes"));
        Map<Object, Object> cycleStatus = mutableMap(cycle.get("status"));

        Map<String, Object> totals = new LinkedHashMap<>();
        totals.put("erzeugt", 0L);
        totals.put("uebersprungen", 0L);
        totals.put("verworfen", 0L);
        totals.put("dateien", 0L);
        long[] unassigned = {0};

        while (clock.getAsDouble() < cycleEnd) {
            for (String phase : List.of("external", "hybrid")) {
                for (Object node : cycleNodes) {
                    if (clock.getAsDouble() >= cycleEnd) {
                        return finishCycle(state, pendingCollection, cycleStart, cycleNodes,
                                cycleStatus, totals, unassigned[0]);
                    }

                    Map<Object, Object> nodeState = mutableMap(cycleStatus.get(node));
                    cycleStatus.putIfAbsent(node, nodeState);
                    if (isTruthy(nodeState.get(phase + "_finished"))) {
                        continue;
                    }
                    if ("hybrid".equals(phase)
                            && !isTruthy(nodeState.get("external_finished"))) {
                        continue;
                    }

                    Map<String, Object> result = runPass.run(node, phase, cycleEnd);
                    addResult(result, totals, unassigned);
                    if (isTruthy(result.get("zeitfenster_abgelaufen"))) {
                        return finishCycle(state, pendingCollection, cycleStart, cycleNodes,
                                cycleStatus, totals, unassigned[0]);
                    }
                    if (!isTruthy(result.get("node_nicht_verfuegbar"))
                            && numberOrDefault(result.getOrDefault("gestartet", 1), 1) > 0) {
                        finishPhase(nodeState, phase);
                        save.accept(state);
                    }
                }
            }

            long progress = 0;
            boolean failed = false;
            for (Object node : cycleNodes) {
                if (clock.getAsDouble() >= cycleEnd) {
                    break;
                }
                if ((!localNodes.contains(node) && !repeatExternal.contains(node))
                        || !isTruthy(nestedValue(cycleStatus, node, "hybrid_finished"))) {
                    continue;
                }

                String phase = localNodes.contains(node) ? "local" : "external";
                Map<String, Object> result = runPass.run(node, phase, cycleEnd);
                addResult(result, totals, unassigned);
                progress += (long) numberOrDefault(result.get("erzeugt"), 0);
                failed |= isTruthy(result.get("verworfen"))
                        || isTruthy(result.get("node_nicht_verfuegbar"));
                if (isTruthy(result.get("zeitfenster_abgelaufen"))) {
                    return finishCycle(state, pendingCollection, cycleStart, cycleNodes,
                            cycleStatus, totals, unassigned[0]);
                }
            }

            if (progress == 0) {
                boolean pending = hasPendingFailure(state.get(pendingCollection), cycleStart);
                if (!(failed || pending)) {
                    break;
                }
                double remaining = cycleEnd - clock.getAsDouble();
                if (remaining <= 0) {
                    break;
                }
                sleep.sleep(Math.min(300, remaining));
            }
        }

        return finishCycle(state, pendingCollection, cycleStart, cycleNodes,
                cycleStatus, totals, unassigned[0]);
    }

    private static Map<String, Object> finishCycle(
            Map<String, Object> state,
            String pendingCollection,
            double cycleStart,
            List<Object> cycleNodes,
            Map<Object, Object> cycleStatus,
            Map<String, Object> totals,
            long unassigned) {
        long unresolved = 0;
        Object pendingValue = state.get(pendingCollection);
        if (pendingValue instanceof Map<?, ?>) {
            for (Object value : ((Map<?, ?>) pendingValue).values()) {
                if (!(value instanceof Map<?, ?>)) {
                    continue;
                }
                Map<?, ?> entry = (Map<?, ?>) value;
                Object jobValue = entry.get("job");
                if (!(jobValue instanceof Map<?, ?>)) {
                    continue;
                }
                Map<?, ?> job = (Map<?, ?>) jobValue;
                if (!numericEquals(job.get("model_cycle"), cycleStart)) {
                    continue;
                }
                if (!"completed".equals(entry.get("status")) || !isTruthy(entry.get("accepted"))) {
                    unresolved++;
                }
            }
        }

        long unfinishedNodes = 0;
        for (Object node : cycleNodes) {
            Object statusValue = cycleStatus.get(node);
            Map<?, ?> status = statusValue instanceof Map<?, ?> ? (Map<?, ?>) statusValue
                    : Collections.emptyMap();
            if (!isTruthy(status.get("external_finished"))
                    || !isTruthy(status.get("hybrid_finished"))) {
                unfinishedNodes++;
            }
        }
        totals.put("verworfen", unassigned + unresolved + unfinishedNodes);
        return totals;
    }

    private static void addResult(
            Map<String, Object> result,
            Map<String, Object> totals,
            long[] unassigned) {
        for (String key : totals.keySet()) {
            if ("verworfen".equals(key)) {
                continue;
            }
            totals.put(key, ((Number) totals.get(key)).longValue()
                    + (long) numberOrDefault(result.get(key), 0));
        }
        unassigned[0] += (long) numberOrDefault(result.get("nicht_zugeordnet"), 0);
    }

    private static boolean hasPendingFailure(Object pendingValue, double cycleStart) {
        if (!(pendingValue instanceof Map<?, ?>)) {
            return false;
        }
        for (Object value : ((Map<?, ?>) pendingValue).values()) {
            if (!(value instanceof Map<?, ?>)) {
                continue;
            }
            Map<?, ?> entry = (Map<?, ?>) value;
            if (!"failed".equals(entry.get("status"))
                    || !(entry.get("job") instanceof Map<?, ?>)
                    || !List.of("external", "hybrid", "local")
                            .contains(((Map<?, ?>) entry.get("job")).get("model_phase"))
                    || !isPythonNumber(entry.get("failed_at"))) {
                continue;
            }
            if (((Number) entry.get("failed_at")).doubleValue() >= cycleStart) {
                return true;
            }
        }
        return false;
    }

    private static Object nestedValue(Map<Object, Object> status, Object node, String key) {
        Object value = status.get(node);
        return value instanceof Map<?, ?> ? ((Map<?, ?>) value).get(key) : null;
    }

    @SuppressWarnings("unchecked")
    private static Map<Object, Object> mutableMap(Object value) {
        if (value instanceof Map<?, ?>) {
            return (Map<Object, Object>) value;
        }
        return new LinkedHashMap<>();
    }

    @SuppressWarnings("unchecked")
    private static List<Object> asList(Object value) {
        return (List<Object>) value;
    }

    private static boolean isPythonNumber(Object value) {
        return value instanceof Number && !(value instanceof Boolean);
    }

    private static double numberOrDefault(Object value, double defaultValue) {
        return isPythonNumber(value) ? ((Number) value).doubleValue() : defaultValue;
    }

    private static boolean numericEquals(Object value, double expected) {
        return isPythonNumber(value) && ((Number) value).doubleValue() == expected;
    }

    private static boolean isTruthy(Object value) {
        if (value == null) {
            return false;
        }
        if (value instanceof Boolean) {
            return (Boolean) value;
        }
        if (value instanceof Number) {
            return ((Number) value).doubleValue() != 0;
        }
        if (value instanceof CharSequence) {
            return ((CharSequence) value).length() != 0;
        }
        if (value instanceof Collection<?>) {
            return !((Collection<?>) value).isEmpty();
        }
        if (value instanceof Map<?, ?>) {
            return !((Map<?, ?>) value).isEmpty();
        }
        return true;
    }

    @FunctionalInterface
    public interface RunPass {
        Map<String, Object> run(Object node, String phase, double cycleEnd);
    }

    @FunctionalInterface
    public interface SleepFunction {
        void sleep(double seconds);
    }
}
