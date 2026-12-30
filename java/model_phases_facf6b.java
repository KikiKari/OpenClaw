// abstraction-provenance: {"artifact_sha256": "580392a28a0ead63c56209ef0c3cd7c15817bf2f186957f0a32c64fb63a7914b", "source_sha256": "facf6bb54fcde84e25cd756a9234dc124fd68f3d9f0f68da5c77c0d64f0dea9a", "target_language": "java"}
// model_phases.py — portiert nach java
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

import java.util.ArrayList;
import java.util.Collection;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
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
                "openai/gpt-6-luna"
        ));
        models.put("hybrid", List.of(
                "ollama/gemma4:12b",
                "ollama/qwen3.5:9b",
                "openai/gpt-6-luna",
                "openrouter/auto-code"
        ));
        models.put("local", List.of(
                "ollama/mimo-v2.6:9b",
                "ollama/qwen3.5:9b",
                "ollama/gemma4:12b",
                "ollama/qwen3.5:4b",
                "ollama/gemma4:e4b"
        ));
        PHASE_MODELS = Map.copyOf(models);
    }

    private ModelPhases() {
    }

    public static List<Object> modelsForPhase(String phase, Object override) {
        List<String> models = PHASE_MODELS.get(phase);
        if (models == null) {
            throw new IllegalArgumentException("unknown translation phase");
        }
        if (isTruthy(override)) {
            return new ArrayList<>(List.of(override));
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

    public static boolean canRetryFailed(Object entry, String phase, Double now) {
        if (!(entry instanceof Map<?, ?> entryMap)
                || !"failed".equals(entryMap.get("status"))) {
            return false;
        }

        Object jobValue = entryMap.get("job");
        if (!(jobValue instanceof Map<?, ?> job)) {
            return false;
        }

        Object oldValue = job.get("model_phase");
        String old = oldValue instanceof String ? (String) oldValue : null;

        if (("external".equals(old) && "hybrid".equals(phase))
                || ("hybrid".equals(old) && "local".equals(phase))) {
            return true;
        }

        Object failedAtValue = entryMap.get("failed_at");
        boolean retryableCapacity = "worker_capacity".equals(entryMap.get("failure_reason"));
        if (!oldEqualsPhase(old, phase)
                || !("local".equals(phase) || retryableCapacity)
                || !(failedAtValue instanceof Number)
                || failedAtValue instanceof Boolean) {
            return false;
        }

        double failedAt = ((Number) failedAtValue).doubleValue();
        double currentTime = now == null
                ? System.currentTimeMillis() / 1000.0
                : now;
        return currentTime - failedAt >= 300;
    }

    public static Map<String, Object> runGatewayCycle(
            Map<String, Object> state,
            Collection<?> nodes,
            Collection<?> localNodes,
            PassRunner runPass,
            Consumer<Map<String, Object>> save,
            DoubleSupplier clock,
            Sleeper sleep,
            double duration,
            String pendingCollection,
            Object priority,
            Collection<?> repeatExternal
    ) {
        if (duration <= 0) {
            throw new IllegalArgumentException("cycle duration must be positive");
        }

        double now = clock.getAsDouble();
        Object existingCycle = state.get("modellzyklus");
        Map<String, Object> cycle;
        if (!(existingCycle instanceof Map<?, ?>)
                || now >= numberOrDefault(((Map<?, ?>) existingCycle).get("ende"), 0)) {
            cycle = new LinkedHashMap<>();
            cycle.put("start", now);
            cycle.put("ende", now + duration);
            cycle.put("nodes", new ArrayList<>(new LinkedHashSet<>(nodes)));
            cycle.put("status", new LinkedHashMap<Object, Object>());
            if (priority != null) {
                cycle.put("prioritaet", priority);
            }
            state.put("modellzyklus", cycle);
            save.accept(state);
        } else {
            cycle = stringObjectMap(existingCycle);
        }

        Map<String, Object> totals = new LinkedHashMap<>();
        totals.put("erzeugt", 0L);
        totals.put("uebersprungen", 0L);
        totals.put("verworfen", 0L);
        totals.put("dateien", 0L);

        long[] unassigned = {0};

        class CycleOperations {
            void add(Map<String, Object> result) {
                for (String key : totals.keySet()) {
                    totals.put(key, asLong(totals.get(key)) + asLong(result.get(key)));
                }
                unassigned[0] += asLong(result.get("nicht_zugeordnet"));
            }

            Map<String, Object> finish() {
                long unresolved = 0;
                Object pendingValue = state.get(pendingCollection);
                if (pendingValue instanceof Map<?, ?> pending) {
                    for (Object entryValue : pending.values()) {
                        if (!(entryValue instanceof Map<?, ?> entry)
                                || !(entry.get("job") instanceof Map<?, ?> job)) {
                            continue;
                        }
                        if (!sameValue(job.get("model_cycle"), cycle.get("start"))) {
                            continue;
                        }
                        if (!"completed".equals(entry.get("status"))
                                || !isTruthy(entry.get("accepted"))) {
                            unresolved++;
                        }
                    }
                }

                long unfinishedNodes = 0;
                for (Object node : iterableValue(cycle.get("nodes"))) {
                    Map<Object, Object> status = objectMap(cycle.get("status"));
                    Object nodeStateValue = status.get(node);
                    Map<?, ?> nodeState = nodeStateValue instanceof Map<?, ?>
                            ? (Map<?, ?>) nodeStateValue
                            : Map.of();
                    if (!isTruthy(nodeState.get("external_finished"))
                            || !isTruthy(nodeState.get("hybrid_finished"))) {
                        unfinishedNodes++;
                    }
                }

                totals.put("verworfen", unassigned[0] + unresolved + unfinishedNodes);
                return totals;
            }
        }

        CycleOperations operations = new CycleOperations();
        int idleRounds = 0;

        while (clock.getAsDouble() < numberOrDefault(cycle.get("ende"), 0)) {
            long started = 0;

            for (String phase : List.of("external", "hybrid")) {
                for (Object node : iterableValue(cycle.get("nodes"))) {
                    if (clock.getAsDouble() >= numberOrDefault(cycle.get("ende"), 0)) {
                        return operations.finish();
                    }

                    Map<Object, Object> status = objectMap(cycle.get("status"));
                    Map<String, Object> nodeState = getOrCreateNodeState(status, node);

                    if (isTruthy(nodeState.get(phase + "_finished"))) {
                        continue;
                    }
                    if ("hybrid".equals(phase)
                            && !isTruthy(nodeState.get("external_finished"))) {
                        continue;
                    }

                    Map<String, Object> result = runPass.run(
                            node, phase, numberOrDefault(cycle.get("ende"), 0));
                    started += asLong(result.get("gestartet"));
                    operations.add(result);

                    if (isTruthy(result.get("zeitfenster_abgelaufen"))) {
                        return operations.finish();
                    }
                    if (!isTruthy(result.get("node_nicht_verfuegbar"))) {
                        finishPhase(nodeState, phase);
                        save.accept(state);
                    }
                }
            }

            long progress = 0;
            for (Object node : iterableValue(cycle.get("nodes"))) {
                if (clock.getAsDouble() >= numberOrDefault(cycle.get("ende"), 0)) {
                    break;
                }

                boolean isLocal = localNodes.contains(node);
                boolean isRepeatExternal = repeatExternal.contains(node);
                Map<Object, Object> status = objectMap(cycle.get("status"));
                Object nodeStateValue = status.get(node);
                Map<?, ?> nodeState = nodeStateValue instanceof Map<?, ?>
                        ? (Map<?, ?>) nodeStateValue
                        : Map.of();

                if ((!isLocal && !isRepeatExternal)
                        || !isTruthy(nodeState.get("hybrid_finished"))) {
                    continue;
                }

                String phase = isLocal ? "local" : "external";
                Map<String, Object> result = runPass.run(
                        node, phase, numberOrDefault(cycle.get("ende"), 0));
                started += asLong(result.get("gestartet"));
                operations.add(result);
                progress += asLong(result.get("erzeugt"));

                if (isTruthy(result.get("zeitfenster_abgelaufen"))) {
                    return operations.finish();
                }
            }

            if (progress != 0) {
                idleRounds = 0;
            } else {
                // Ignore historical failures. Allow one further pass for late results.
                idleRounds = started == 0 ? idleRounds + 1 : 0;
                if (idleRounds >= 2) {
                    break;
                }
                if (started == 0) {
                    sleep.sleep(Math.min(
                            15,
                            Math.max(0, numberOrDefault(cycle.get("ende"), 0)
                                    - clock.getAsDouble())));
                    continue;
                }

                double remaining = numberOrDefault(cycle.get("ende"), 0)
                        - clock.getAsDouble();
                if (remaining <= 0) {
                    break;
                }
                sleep.sleep(Math.min(30, remaining));
            }
        }

        return operations.finish();
    }

    public static Map<String, Object> runGatewayCycle(
            Map<String, Object> state,
            Collection<?> nodes,
            Collection<?> localNodes,
            PassRunner runPass,
            Consumer<Map<String, Object>> save
    ) {
        return runGatewayCycle(
                state,
                nodes,
                localNodes,
                runPass,
                save,
                () -> System.currentTimeMillis() / 1000.0,
                seconds -> {
                    try {
                        Thread.sleep((long) (seconds * 1000));
                    } catch (InterruptedException exception) {
                        Thread.currentThread().interrupt();
                        throw new RuntimeException(exception);
                    }
                },
                6 * 60 * 60,
                "auftraege",
                null,
                List.of()
        );
    }

    @FunctionalInterface
    public interface PassRunner {
        Map<String, Object> run(Object node, String phase, double cycleEnd);
    }

    @FunctionalInterface
    public interface Sleeper {
        void sleep(double seconds);
    }

    private static boolean oldEqualsPhase(String old, String phase) {
        return old != null && old.equals(phase);
    }

    private static boolean isTruthy(Object value) {
        if (value == null) {
            return false;
        }
        if (value instanceof Boolean bool) {
            return bool;
        }
        if (value instanceof Number number) {
            return number.doubleValue() != 0.0;
        }
        if (value instanceof CharSequence sequence) {
            return sequence.length() != 0;
        }
        if (value instanceof Collection<?> collection) {
            return !collection.isEmpty();
        }
        if (value instanceof Map<?, ?> map) {
            return !map.isEmpty();
        }
        return true;
    }

    private static long asLong(Object value) {
        return value instanceof Number number ? number.longValue() : 0L;
    }

    private static double numberOrDefault(Object value, double fallback) {
        return value instanceof Number number ? number.doubleValue() : fallback;
    }

    private static boolean sameValue(Object left, Object right) {
        if (left instanceof Number leftNumber && right instanceof Number rightNumber) {
            return Double.compare(leftNumber.doubleValue(), rightNumber.doubleValue()) == 0;
        }
        return left == null ? right == null : left.equals(right);
    }

    private static Iterable<?> iterableValue(Object value) {
        return value instanceof Iterable<?> iterable ? iterable : List.of();
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> stringObjectMap(Object value) {
        return (Map<String, Object>) value;
    }

    @SuppressWarnings("unchecked")
    private static Map<Object, Object> objectMap(Object value) {
        return (Map<Object, Object>) value;
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> getOrCreateNodeState(
            Map<Object, Object> status,
            Object node
    ) {
        Object value = status.get(node);
        if (value == null) {
            Map<String, Object> nodeState = new LinkedHashMap<>();
            status.put(node, nodeState);
            return nodeState;
        }
        return (Map<String, Object>) value;
    }
}
