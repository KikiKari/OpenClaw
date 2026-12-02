// abstraction-provenance: {"artifact_sha256": "2919e63ffb582cdee50bd320138d69d11aba379f847d38483b4b833ee97c3be1", "source_sha256": "79356158ccf6e0f9bc0fda16f3eb6c8afe02a622c9507ad9bd0c510d26852c99", "target_language": "java"}
// batch_coordinator.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_coordinator.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.util.*;
import java.util.concurrent.*;
import java.util.stream.Collectors;

/**
 * Resume a validated Actions batch without changing node identity on retry.
 */
public class BatchCoordinator {

    private static final Map<String, Long> _last_rebalance = new HashMap<>();

    /**
     * Balance only unclaimed work across freshly verified devices and reserves.
     */
    public static void rebalancePending(String runId, int attempt, Map<String, Map<String, Object>> records,
                                        Transport transport, Set<String> blocked) {
        long now = System.nanoTime();
        String key = runId + "/" + attempt;
        Long lastRebalanceTime = _last_rebalance.getOrDefault(key, Long.MIN_VALUE);
        if (now - lastRebalanceTime < TimeUnit.SECONDS.toNanos(60)) return;
        _last_rebalance.put(key, now);

        List<Map<String, Object>> pending = records.values().stream()
                .filter(record -> "pending".equals(record.get("status")))
                .collect(Collectors.toList());

        if (pending.isEmpty()) return;

        try {
            Map<String, Object> availability = transport.available();
            @SuppressWarnings("unchecked")
            Map<String, String> nodeIds = (Map<String, String>) availability.getOrDefault("node_ids", new HashMap<>());
            Manager manager = BatchPreparer.loadManager();
            Map<String, Object> free = manager.nodeSpeicherstatus();

            List<String> supported = Arrays.asList("node1", "node2", "node3", "node4", "node5", "node6").stream()
                    .filter(n -> !blocked.contains(n) && Boolean.TRUE.equals(availability.get(n))
                            && nodeIds.containsKey(n) && nodeIds.get(n) != null && !nodeIds.get(n).isEmpty()
                            && manager.nodeHatReserve(n, nodeIds.get(n), free))
                    .collect(Collectors.toList());

            if (supported.isEmpty()) {
                DependabotMonitor.health("gateway_batch", runId + "/" + attempt, "node_pending_no_eligible_target");
                return;
            }

            Map<String, Integer> counts = new HashMap<>();
            for (String node : supported) {
                int count = 0;
                for (Map<String, Object> record : records.values()) {
                    @SuppressWarnings("unchecked")
                    Map<String, Object> job = (Map<String, Object>) record.get("job");
                    if (job != null && node.equals(job.get("selected_node"))) {
                        count++;
                    }
                }
                counts.put(node, count);
            }

            Map<String, Integer> sourceCounts = new HashMap<>();
            for (Map<String, Object> record : records.values()) {
                @SuppressWarnings("unchecked")
                Map<String, Object> job = (Map<String, Object>) record.get("job");
                if (job != null) {
                    String sha = (String) job.get("source_sha256");
                    if (sha != null) {
                        sourceCounts.put(sha, sourceCounts.getOrDefault(sha, 0) + 1);
                    }
                }
            }

            for (Map<String, Object> record : pending) {
                @SuppressWarnings("unchecked")
                Map<String, Object> job = (Map<String, Object>) record.get("job");
                String old = (String) job.get("selected_node");
                String text = (String) job.get("source_text");

                if (!(text instanceof String)) continue;

                String sha = (String) job.get("source_sha256");
                int weight = text.getBytes("UTF-8").length * sourceCounts.getOrDefault(sha, 1);

                List<String> choices = Arrays.asList("node1", "node2", "node3", "node4", "node5", "node6");
                List<String> eligible = choices.stream()
                        .filter(node -> supported.contains(node) &&
                                (((Integer) job.get("source_contract_version")) != 2 ||
                                        Set.of("node2", "node3", "node4", "node6").contains(node)))
                        .collect(Collectors.toList());

                if (eligible.isEmpty()) continue;

                String target = Collections.min(eligible, Comparator.comparing(counts::get));
                boolean currentValid = old != null && eligible.contains(old) &&
                        job.get("selected_device_id").equals(nodeIds.get(old));

                if (currentValid && (target.equals(old) || counts.get(old) <= counts.get(target) + 1)) continue;

                Map<String, Object> moved = BatchState.reassignPending(runId, attempt, (String) job.get("job_id"),
                        target, nodeIds.get(target));
                if (moved != null) {
                    if (counts.containsKey(old)) {
                        counts.put(old, counts.get(old) - 1);
                    }
                    counts.put(target, counts.get(target) + 1);
                    record.put("job", moved);
                }
            }
        } catch (Exception e) {
            DependabotMonitor.health("gateway_batch", runId + "/" + attempt, "node_pending_rebalance_unavailable");
            // Preserve persisted work; retry after the next verified status.
        }
    }

    /**
     * Prepare each new job once and reconcile all attempts using durable state.
     *
     * The caller supplies a previously authenticated request and must deliver
     * persisted results to its runner. This function does not publish results.
     */
    public static List<Map<String, Object>> process(Map<String, Object> manifest, String token, Transport transport) {
        @SuppressWarnings("unchecked")
        List<Map<String, Object>> jobs = (List<Map<String, Object>>) manifest.get("jobs");
        int count = (Integer) manifest.get("count");
        GitHubActionsInbox.validateJobs(jobs, count);

        BatchState.registerBatch(manifest);

        String runId = (String) manifest.get("run_id");
        int attempt = (Integer) manifest.get("run_attempt");

        Map<String, Map<String, Object>> existing = new HashMap<>();
        List<Map<String, Object>> newItems = new ArrayList<>();

        for (Map<String, Object> item : jobs) {
            Map<String, Object> record = BatchState.getJob(runId, attempt, (String) item.get("job_id"));
            if (record == null) {
                newItems.add(item);
            } else {
                @SuppressWarnings("unchecked")
                Map<String, Object> original = (Map<String, Object>) record.get("job");
                String excludedReason = (String) original.get("excluded_reason");
                if (Set.of("source_contains_credentials", "source_too_large", "source_invalid_utf8",
                        "source_target_ineligible", "source_empty").contains(excludedReason)) {
                    DependabotMonitor.health("gateway_worker", runId + "/" + attempt + "/" + item.get("job_id"), excludedReason);
                }

                if (!Objects.equals(original.get("source_sha256"), item.get("source_sha256")) ||
                        !Objects.equals(original.get("source_language"), item.get("source_language")) ||
                        !Objects.equals(original.get("target_language"), item.get("target_language"))) {
                    throw new IllegalArgumentException("persisted job does not match request");
                }
                existing.put((String) item.get("job_id"), original);
            }
        }

        if (!newItems.isEmpty()) {
            Map<String, Object> newManifest = new HashMap<>(manifest);
            newManifest.put("jobs", newItems);
            for (Map<String, Object> job : BatchPreparer.prepare(newManifest, token, transport)) {
                String excludedReason = (String) job.get("excluded_reason");
                if (Set.of("source_contains_credentials", "source_too_large", "source_invalid_utf8",
                        "source_target_ineligible", "source_empty").contains(excludedReason)) {
                    BatchState.registerExcluded(runId, attempt, job);
                    DependabotMonitor.health("gateway_worker", runId + "/" + attempt + "/" + job.get("job_id"), excludedReason);
                } else {
                    BatchState.registerJob(runId, attempt, job);
                }
                existing.put((String) job.get("job_id"), job);
            }
        }

        // A node has limited concurrent slots shared with the ordinary manager.
        // Reconcile existing submissions first; keep one batch attempt per node
        // active at a time so a large manifest does not overwhelm it.
        Map<String, Map<String, Object>> records = new HashMap<>();
        for (Map<String, Object> item : jobs) {
            String jobId = (String) item.get("job_id");
            records.put(jobId, BatchState.getJob(runId, attempt, jobId));
        }

        // A definite provider failure blocks only that node for this run. Reassign
        // exclusively never-claimed jobs to other device-bound nodes with reserve.
        Set<String> blocked = new HashSet<>();
        Map<String, Long> billingLatest = new HashMap<>();
        boolean creditFresh = false;

        try (ObservationQueue db = ObservationQueue.connect()) {
            DependabotMonitor.init(db);
            List<Map<String, Object>> failures = db.execute(
                    "SELECT scope,state,updated_at FROM provider_health WHERE provider='gateway_worker' AND scope LIKE ?",
                    runId + "/" + attempt + "/%");

            Map<String, Object> creditRow = db.execute(
                    "SELECT state,updated_at FROM provider_health WHERE provider='gateway_provider_credit' AND scope='openrouter-gateway'")
                    .stream().findFirst().orElse(null);

            if (creditRow != null) {
                String state = (String) creditRow.get("state");
                Long updatedAt = (Long) creditRow.get("updated_at");
                long nowSeconds = System.currentTimeMillis() / 1000;
                creditFresh = "ok".equals(state) && updatedAt != null && 0 <= nowSeconds - updatedAt && nowSeconds - updatedAt <= 900;
            }

            for (Map<String, Object> row : failures) {
                String scope = (String) row.get("scope");
                String reason = (String) row.get("state");
                Long updatedAt = (Long) row.get("updated_at");

                String[] parts = scope.split("/");
                String jid = parts[parts.length - 1];

                if (!records.containsKey(jid) || !"failed".equals(records.get(jid).get("status"))) continue;

                @SuppressWarnings("unchecked")
                Map<String, Object> job = (Map<String, Object>) records.get(jid).get("job");
                String node = (String) job.get("selected_node");

                if (Set.of("provider_authentication", "provider_permission").contains(reason)) {
                    blocked.add(node);
                } else if ("provider_billing".equals(reason)) {
                    billingLatest.put(node, Math.max(billingLatest.getOrDefault(node, 0L), updatedAt != null ? updatedAt : 0L));
                }
            }

            Set<String> recovering = new HashSet<>();
            for (Map.Entry<String, Long> entry : billingLatest.entrySet()) {
                String node = entry.getKey();
                Long stamp = entry.getValue();
                if (creditFresh && ((Long) creditRow.get("updated_at")) > stamp && !blocked.contains(node)) {
                    recovering.add(node);
                }
            }

            blocked.addAll(billingLatest.keySet().stream()
                    .filter(node -> !recovering.contains(node))
                    .collect(Collectors.toSet()));

            if (!recovering.isEmpty()) {
                try {
                    Map<String, Object> recoveryAvailability = transport.available();
                    @SuppressWarnings("unchecked")
                    Map<String, String> recoveryIds = (Map<String, String>) recoveryAvailability.getOrDefault("node_ids", new HashMap<>());
                    Manager manager = BatchPreparer.loadManager();
                    Map<String, Object> recoverySpace = manager.nodeSpeicherstatus();

                    for (String node : recovering) {
                        String device = recoveryIds.get(node);
                        if (!Boolean.TRUE.equals(recoveryAvailability.get(node)) || !(device instanceof String) || device.isEmpty()) {
                            blocked.add(node);
                            continue;
                        }

                        boolean hasPendingWithDifferentDevice = records.values().stream()
                                .anyMatch(record -> "pending".equals(record.get("status")) &&
                                        node.equals(((Map<String, Object>) record.get("job")).get("selected_node")) &&
                                        !device.equals(((Map<String, Object>) record.get("job")).get("selected_device_id")));

                        if (hasPendingWithDifferentDevice || !manager.nodeHatReserve(node, device, recoverySpace)) {
                            blocked.add(node);
                        }
                    }
                } catch (Exception e) {
                    blocked.addAll(recovering);
                }
            }

            if (!blocked.isEmpty()) {
                try {
                    Map<String, Object> availability = transport.available();
                    @SuppressWarnings("unchecked")
                    Map<String, String> nodeIds = (Map<String, String>) availability.getOrDefault("node_ids", new HashMap<>());
                    Manager manager = BatchPreparer.loadManager();
                    Map<String, Object> free = manager.nodeSpeicherstatus();

                    List<String> candidates = Arrays.asList("node1", "node2", "node3", "node4", "node5", "node6").stream()
                            .filter(node -> !blocked.contains(node) && Boolean.TRUE.equals(availability.get(node))
                                    && nodeIds.containsKey(node) && nodeIds.get(node) != null && !nodeIds.get(node).isEmpty()
                                    && manager.nodeHatReserve(node, nodeIds.get(node), free))
                            .collect(Collectors.toList());

                    Map<String, Integer> load = new HashMap<>();
                    for (String node : candidates) {
                        int count = 0;
                        for (Map<String, Object> record : records.values()) {
                            @SuppressWarnings("unchecked")
                            Map<String, Object> job = (Map<String, Object>) record.get("job");
                            if ("pending".equals(record.get("status")) && node.equals(job.get("selected_node"))) {
                                count++;
                            }
                        }
                        load.put(node, count);
                    }

                    if (candidates.isEmpty() && records.values().stream().anyMatch(record ->
                            "pending".equals(record.get("status")) &&
                                    blocked.contains(((Map<String, Object>) record.get("job")).get("selected_node")))) {
                        DependabotMonitor.health("gateway_batch", runId + "/" + attempt, "node_pending_no_eligible_target");
                    }

                    for (Map<String, Object> item : jobs) {
                        String jid = (String) item.get("job_id");
                        Map<String, Object> record = records.get(jid);

                        if (!"pending".equals(record.get("status")) ||
                                !blocked.contains(((Map<String, Object>) record.get("job")).get("selected_node"))) {
                            continue;
                        }

                        List<String> supported = candidates.stream()
                                .filter(node -> ((Integer) ((Map<String, Object>) record.get("job")).get("source_contract_version")) != 2 ||
                                        Set.of("node2", "node3", "node4", "node6").contains(node))
                                .collect(Collectors.toList());

                        if (supported.isEmpty()) continue;

                        String node = Collections.min(supported, Comparator.comparing(load::get));
                        Map<String, Object> changed = BatchState.reassignPending(runId, attempt, jid, node, nodeIds.get(node));

                        if (changed != null) {
                            existing.put(jid, changed);
                            @SuppressWarnings("unchecked")
                            Map<String, Object> updatedRecord = new HashMap<>((Map<String, Object>) record);
                            updatedRecord.put("job", changed);
                            records.put(jid, updatedRecord);
                            load.put(node, load.get(node) + 1);
                        }
                    }
                } catch (Exception e) {
                    // Keep blocked pending jobs and retry after the next health check.
                }
            }

            rebalancePending(runId, attempt, records, transport, blocked);

            for (Map.Entry<String, Map<String, Object>> entry : records.entrySet()) {
                String jid = entry.getKey();
                Map<String, Object> record = entry.getValue();
                if ("pending".equals(record.get("status"))) {
                    @SuppressWarnings("unchecked")
                    Map<String, Object> job = (Map<String, Object>) record.get("job");
                    existing.put(jid, job);
                }
            }

            // Reconcile separate nodes concurrently, while preserving per-node ordering.
            Map<String, List<String>> groups = new HashMap<>();
            for (Map<String, Object> item : jobs) {
                String jid = (String) item.get("job_id");
                Map<String, Object> record = records.get(jid);
                String status = (String) record.get("status");
                boolean released = (Boolean) record.get("released");

                if (!"pending".equals(status) && !("completed".equals(status) || "failed".equals(status)) && !released) {
                    @SuppressWarnings("unchecked")
                    Map<String, Object> job = (Map<String, Object>) record.get("job");
                    String node = (String) job.get("selected_node");
                    groups.computeIfAbsent(node, k -> new ArrayList<>()).add(jid);
                }
            }

            List<Callable<List<Map.Entry<String, Map<String, Object>>>>> tasks = new ArrayList<>();
            for (List<String> ids : groups.values()) {
                tasks.add(() -> {
                    List<Map.Entry<String, Map<String, Object>>> result = new ArrayList<>();
                    for (String jid : ids) {
                        Map<String, Object> record = BatchExecutor.executeOrResume(runId, attempt, existing.get(jid), transport);
                        result.add(new AbstractMap.SimpleEntry<>(jid, record));
                    }
                    return result;
                });
            }

            if (!groups.isEmpty()) {
                ExecutorService executor = Executors.newFixedThreadPool(Math.min(6, groups.size()));
                try {
                    List<Future<List<Map.Entry<String, Map<String, Object>>>>> futures = executor.invokeAll(tasks);
                    for (Future<List<Map.Entry<String, Map<String, Object>>>> future : futures) {
                        List<Map.Entry<String, Map<String, Object>>> group = future.get();
                        for (Map.Entry<String, Map<String, Object>> entry : group) {
                            records.put(entry.getKey(), entry.getValue());
                        }
                    }
                } finally {
                    executor.shutdown();
                }
            }

            Set<String> busy = records.values().stream()
                    .filter(record -> Set.of("submitted", "unknown").contains(record.get("status")) ||
                            (("completed".equals(record.get("status")) || "failed".equals(record.get("status"))) && !(Boolean) record.get("released")))
                    .map(record -> {
                        @SuppressWarnings("unchecked")
                        Map<String, Object> job = (Map<String, Object>) record.get("job");
                        return (String) job.get("selected_node");
                    })
                    .collect(Collectors.toSet());
            busy.addAll(blocked);

            // Claim at most one pending job per free node, then submit nodes in parallel.
            List<String> candidates = new ArrayList<>();
            for (Map<String, Object> item : jobs) {
                String jid = (String) item.get("job_id");
                Map<String, Object> record = records.get(jid);
                if (!"pending".equals(record.get("status"))) {
                    continue;
                }
                @SuppressWarnings("unchecked")
                Map<String, Object> job = (Map<String, Object>) record.get("job");
                String node = (String) job.get("selected_node");
                if (busy.contains(node)) {
                    continue;
                }
                busy.add(node);
                candidates.add(jid);
            }

            List<Callable<Map.Entry<String, Map<String, Object>>>> submitTasks = new ArrayList<>();
            for (String jid : candidates) {
                submitTasks.add(() -> {
                    Map<String, Object> record = BatchExecutor.executeOrResume(runId, attempt, existing.get(jid), transport);
                    return new AbstractMap.SimpleEntry<>(jid, record);
                });
            }

            if (!candidates.isEmpty()) {
                ExecutorService executor = Executors.newFixedThreadPool(Math.min(6, candidates.size()));
                try {
                    List<Future<Map.Entry<String, Map<String, Object>>>> futures = executor.invokeAll(submitTasks);
                    for (Future<Map.Entry<String, Map<String, Object>>> future : futures) {
                        Map.Entry<String, Map<String, Object>> entry = future.get();
                        records.put(entry.getKey(), entry.getValue());
                    }
                } finally {
                    executor.shutdown();
                }
            }

            return jobs.stream()
                    .map(item -> records.get(item.get("job_id")))
                    .collect(Collectors.toList());

        } catch (Exception e) {
            throw new RuntimeException(e);
        }
    }
}
