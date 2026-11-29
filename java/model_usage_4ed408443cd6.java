// abstraction-provenance: {"artifact_sha256": "26d9db91548d8d4a266891b04d82d7f35c0b3776d0a4296755d7c4e3cffe2722", "source_sha256": "502dcda47466a4ab74da59badbe4b12c4782ed031c43d5038f8bd8534373cd35", "target_language": "java"}
// model_usage.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/model-usage/scripts/model_usage.py
// auch in: OpenClaw@gateway2:skills/model-usage/scripts/model_usage.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.time.*;
import java.time.format.*;
import java.util.*;
import java.util.stream.*;
import com.google.gson.*;

public class ModelUsage {

    private static final Gson gson = new Gson();
    private static final DateTimeFormatter DATE_FORMATTER = DateTimeFormatter.ofPattern("yyyy-MM-dd");

    public static void main(String[] args) {
        try {
            System.exit(run(args));
        } catch (Exception e) {
            System.err.println(e.getMessage());
            System.exit(1);
        }
    }

    private static int run(String[] args) {
        // Parse arguments
        String provider = "codex";
        String mode = "current";
        String modelArg = null;
        String inputPath = null;
        Integer days = null;
        String format = "text";
        boolean pretty = false;

        for (int i = 0; i < args.length; i++) {
            switch (args[i]) {
                case "--provider":
                    provider = args[++i];
                    break;
                case "--mode":
                    mode = args[++i];
                    break;
                case "--model":
                    modelArg = args[++i];
                    break;
                case "--input":
                    inputPath = args[++i];
                    break;
                case "--days":
                    days = Integer.parseInt(args[++i]);
                    break;
                case "--format":
                    format = args[++i];
                    break;
                case "--pretty":
                    pretty = true;
                    break;
            }
        }

        JsonObject payload;
        try {
            payload = loadPayload(inputPath, provider);
        } catch (Exception e) {
            System.err.println(e.getMessage());
            return 1;
        }

        List<JsonObject> entries = parseDailyEntries(payload);
        entries = filterByDays(entries, days);

        if ("current".equals(mode)) {
            String model = modelArg;
            String latestDate = null;
            if (model == null || model.isEmpty()) {
                ModelDatePair current = pickCurrentModel(entries);
                if (current != null) {
                    model = current.model;
                    latestDate = current.date;
                }
            }
            if (model == null || model.isEmpty()) {
                System.err.println("No model data found in codexbar cost payload.");
                return 2;
            }

            Map<String, Double> totals = aggregateCosts(entries);
            Double totalCost = totals.get(model);
            CostDatePair latestDayCost = latestDayCost(entries, model);

            if ("json".equals(format)) {
                JsonObject output = buildJsonCurrent(
                        provider, model, latestDate, totalCost,
                        latestDayCost.cost, latestDayCost.date, entries.size());
                System.out.println(gson.toJson(output));
            } else {
                System.out.println(renderTextCurrent(
                        provider, model, latestDate, totalCost,
                        latestDayCost.cost, latestDayCost.date, entries.size()));
            }
            return 0;
        } else {
            Map<String, Double> totals = aggregateCosts(entries);
            if (totals.isEmpty()) {
                System.err.println("No model breakdowns found in codexbar cost payload.");
                return 2;
            }

            if ("json".equals(format)) {
                JsonObject output = buildJsonAll(provider, totals);
                System.out.println(gson.toJson(output));
            } else {
                System.out.println(renderTextAll(provider, totals));
            }
            return 0;
        }
    }

    private static JsonObject loadPayload(String inputPath, String provider) throws IOException {
        String raw;
        if (inputPath != null && !inputPath.isEmpty()) {
            if ("-".equals(inputPath)) {
                raw = new Scanner(System.in).useDelimiter("\\A").next();
            } else {
                raw = Files.readString(Paths.get(inputPath));
            }
        } else {
            raw = runCodexbarCost(provider);
        }

        JsonElement element = JsonParser.parseString(raw);
        if (element.isJsonObject()) {
            return element.getAsJsonObject();
        } else if (element.isJsonArray()) {
            JsonArray array = element.getAsJsonArray();
            for (JsonElement item : array) {
                if (item.isJsonObject()) {
                    JsonObject obj = item.getAsJsonObject();
                    JsonElement providerElem = obj.get("provider");
                    if (providerElem != null && providerElem.getAsString().equals(provider)) {
                        return obj;
                    }
                }
            }
            throw new RuntimeException("Provider '" + provider + "' not found in codexbar payload.");
        }
        throw new RuntimeException("Unsupported JSON input format.");
    }

    private static String runCodexbarCost(String provider) {
        try {
            ProcessBuilder pb = new ProcessBuilder("codexbar", "cost", "--format", "json", "--provider", provider);
            Process process = pb.start();
            BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()));
            StringBuilder output = new StringBuilder();
            String line;
            while ((line = reader.readLine()) != null) {
                output.append(line).append("\n");
            }
            int exitCode = process.waitFor();
            if (exitCode != 0) {
                throw new RuntimeException("codexbar cost failed (exit " + exitCode + ").");
            }
            return output.toString();
        } catch (IOException | InterruptedException e) {
            throw new RuntimeException("codexbar not found on PATH. Install CodexBar CLI first.", e);
        }
    }

    private static List<JsonObject> parseDailyEntries(JsonObject payload) {
        JsonElement dailyElem = payload.get("daily");
        if (dailyElem == null || !dailyElem.isJsonArray()) {
            return new ArrayList<>();
        }
        JsonArray daily = dailyElem.getAsJsonArray();
        List<JsonObject> result = new ArrayList<>();
        for (JsonElement elem : daily) {
            if (elem.isJsonObject()) {
                result.add(elem.getAsJsonObject());
            }
        }
        return result;
    }

    private static LocalDate parseDate(String value) {
        try {
            return LocalDate.parse(value, DATE_FORMATTER);
        } catch (Exception e) {
            return null;
        }
    }

    private static List<JsonObject> filterByDays(List<JsonObject> entries, Integer days) {
        if (days == null) {
            return entries;
        }
        LocalDate cutoff = LocalDate.now().minusDays(days - 1);
        List<JsonObject> filtered = new ArrayList<>();
        for (JsonObject entry : entries) {
            JsonElement dateElem = entry.get("date");
            if (dateElem != null && dateElem.isJsonPrimitive()) {
                LocalDate parsed = parseDate(dateElem.getAsString());
                if (parsed != null && !parsed.isBefore(cutoff)) {
                    filtered.add(entry);
                }
            }
        }
        return filtered;
    }

    private static Map<String, Double> aggregateCosts(List<JsonObject> entries) {
        Map<String, Double> totals = new HashMap<>();
        for (JsonObject entry : entries) {
            JsonElement breakdownsElem = entry.get("modelBreakdowns");
            if (breakdownsElem != null && breakdownsElem.isJsonArray()) {
                JsonArray breakdowns = breakdownsElem.getAsJsonArray();
                for (JsonElement itemElem : breakdowns) {
                    if (itemElem.isJsonObject()) {
                        JsonObject item = itemElem.getAsJsonObject();
                        JsonElement modelElem = item.get("modelName");
                        JsonElement costElem = item.get("cost");
                        if (modelElem != null && modelElem.isJsonPrimitive() &&
                            costElem != null && (costElem.isJsonPrimitive() && costElem.getAsJsonPrimitive().isNumber())) {
                            String model = modelElem.getAsString();
                            double cost = costElem.getAsDouble();
                            totals.put(model, totals.getOrDefault(model, 0.0) + cost);
                        }
                    }
                }
            }
        }
        return totals;
    }

    private static class ModelDatePair {
        final String model;
        final String date;

        ModelDatePair(String model, String date) {
            this.model = model;
            this.date = date;
        }
    }

    private static ModelDatePair pickCurrentModel(List<JsonObject> entries) {
        if (entries.isEmpty()) {
            return null;
        }

        List<JsonObject> sortedEntries = new ArrayList<>(entries);
        sortedEntries.sort((a, b) -> {
            String dateA = a.has("date") ? a.get("date").getAsString() : "";
            String dateB = b.has("date") ? b.get("date").getAsString() : "";
            return dateA.compareTo(dateB);
        });

        for (int i = sortedEntries.size() - 1; i >= 0; i--) {
            JsonObject entry = sortedEntries.get(i);
            JsonElement breakdownsElem = entry.get("modelBreakdowns");
            if (breakdownsElem != null && breakdownsElem.isJsonArray() && !breakdownsElem.getAsJsonArray().isEmpty()) {
                JsonArray breakdowns = breakdownsElem.getAsJsonArray();
                List<ModelCost> scored = new ArrayList<>();
                for (JsonElement itemElem : breakdowns) {
                    if (itemElem.isJsonObject()) {
                        JsonObject item = itemElem.getAsJsonObject();
                        JsonElement modelElem = item.get("modelName");
                        JsonElement costElem = item.get("cost");
                        if (modelElem != null && modelElem.isJsonPrimitive() &&
                            costElem != null && (costElem.isJsonPrimitive() && costElem.getAsJsonPrimitive().isNumber())) {
                            String model = modelElem.getAsString();
                            double cost = costElem.getAsDouble();
                            scored.add(new ModelCost(model, cost));
                        }
                    }
                }
                if (!scored.isEmpty()) {
                    scored.sort((a, b) -> Double.compare(b.cost, a.cost));
                    JsonElement dateElem = entry.get("date");
                    String dateStr = dateElem != null && dateElem.isJsonPrimitive() ? dateElem.getAsString() : null;
                    return new ModelDatePair(scored.get(0).model, dateStr);
                }
            }

            JsonElement modelsUsedElem = entry.get("modelsUsed");
            if (modelsUsedElem != null && modelsUsedElem.isJsonArray() && !modelsUsedElem.getAsJsonArray().isEmpty()) {
                JsonArray modelsUsed = modelsUsedElem.getAsJsonArray();
                JsonElement lastElem = modelsUsed.get(modelsUsed.size() - 1);
                if (lastElem.isJsonPrimitive()) {
                    JsonElement dateElem = entry.get("date");
                    String dateStr = dateElem != null && dateElem.isJsonPrimitive() ? dateElem.getAsString() : null;
                    return new ModelDatePair(lastElem.getAsString(), dateStr);
                }
            }
        }
        return null;
    }

    private static class ModelCost {
        final String model;
        final double cost;

        ModelCost(String model, double cost) {
            this.model = model;
            this.cost = cost;
        }
    }

    private static String usd(Double value) {
        if (value == null) {
            return "—";
        }
        return String.format("$%,.2f", value);
    }

    private static class CostDatePair {
        final Double cost;
        final String date;

        CostDatePair(Double cost, String date) {
            this.cost = cost;
            this.date = date;
        }
    }

    private static CostDatePair latestDayCost(List<JsonObject> entries, String model) {
        if (entries.isEmpty()) {
            return new CostDatePair(null, null);
        }

        List<JsonObject> sortedEntries = new ArrayList<>(entries);
        sortedEntries.sort((a, b) -> {
            String dateA = a.has("date") ? a.get("date").getAsString() : "";
            String dateB = b.has("date") ? b.get("date").getAsString() : "";
            return dateA.compareTo(dateB);
        });

        for (int i = sortedEntries.size() - 1; i >= 0; i--) {
            JsonObject entry = sortedEntries.get(i);
            JsonElement breakdownsElem = entry.get("modelBreakdowns");
            if (breakdownsElem != null && breakdownsElem.isJsonArray()) {
                JsonArray breakdowns = breakdownsElem.getAsJsonArray();
                for (JsonElement itemElem : breakdowns) {
                    if (itemElem.isJsonObject()) {
                        JsonObject item = itemElem.getAsJsonObject();
                        JsonElement modelNameElem = item.get("modelName");
                        if (modelNameElem != null && modelNameElem.getAsString().equals(model)) {
                            JsonElement costElem = item.get("cost");
                            Double cost = null;
                            if (costElem != null && costElem.isJsonPrimitive() && costElem.getAsJsonPrimitive().isNumber()) {
                                cost = costElem.getAsDouble();
                            }
                            JsonElement dateElem = entry.get("date");
                            String dateStr = dateElem != null && dateElem.isJsonPrimitive() ? dateElem.getAsString() : null;
                            return new CostDatePair(cost, dateStr);
                        }
                    }
                }
            }
        }
        return new CostDatePair(null, null);
    }

    private static String renderTextCurrent(
            String provider,
            String model,
            String latestDate,
            Double totalCost,
            Double latestCost,
            String latestCostDate,
            int entryCount) {
        List<String> lines = new ArrayList<>();
        lines.add("Provider: " + provider);
        lines.add("Current model: " + model);
        if (latestDate != null) {
            lines.add("Latest model date: " + latestDate);
        }
        lines.add("Total cost (rows): " + usd(totalCost));
        if (latestCostDate != null) {
            lines.add("Latest day cost: " + usd(latestCost) + " (" + latestCostDate + ")");
        }
        lines.add("Daily rows: " + entryCount);
        return String.join("\n", lines);
    }

    private static String renderTextAll(String provider, Map<String, Double> totals) {
        List<String> lines = new ArrayList<>();
        lines.add("Provider: " + provider);
        lines.add("Models:");
        totals.entrySet().stream()
                .sorted(Map.Entry.<String, Double>comparingByValue().reversed())
                .forEach(entry -> lines.add("- " + entry.getKey() + ": " + usd(entry.getValue())));
        return String.join("\n", lines);
    }

    private static JsonObject buildJsonCurrent(
            String provider,
            String model,
            String latestDate,
            Double totalCost,
            Double latestCost,
            String latestCostDate,
            int entryCount) {
        JsonObject obj = new JsonObject();
        obj.addProperty("provider", provider);
        obj.addProperty("mode", "current");
        obj.addProperty("model", model);
        obj.addProperty("latestModelDate", latestDate);
        obj.addProperty("totalCostUSD", totalCost);
        obj.addProperty("latestDayCostUSD", latestCost);
        obj.addProperty("latestDayCostDate", latestCostDate);
        obj.addProperty("dailyRowCount", entryCount);
        return obj;
    }

    private static JsonObject buildJsonAll(String provider, Map<String, Double> totals) {
        JsonObject obj = new JsonObject();
        obj.addProperty("provider", provider);
        obj.addProperty("mode", "all");

        JsonArray modelsArray = new JsonArray();
        totals.entrySet().stream()
                .sorted(Map.Entry.<String, Double>comparingByValue().reversed())
                .forEach(entry -> {
                    JsonObject modelObj = new JsonObject();
                    modelObj.addProperty("model", entry.getKey());
                    modelObj.addProperty("totalCostUSD", entry.getValue());
                    modelsArray.add(modelObj);
                });
        obj.add("models", modelsArray);
        return obj;
    }
}
