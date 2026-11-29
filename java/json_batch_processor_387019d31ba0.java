// abstraction-provenance: {"artifact_sha256": "c2908bd734ca4364ee3297326ac106d5116f91c11c23b7845ecc1daed987aa47", "source_sha256": "40b902ee3739509c4b2ef72ed57b4d983e5b509f6e446d20ab14d630d9773322", "target_language": "java"}
// json_batch_processor.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/json-utils/scripts/json_batch_processor.py
// auch in: OpenClaw@gateway2:skills/json-utils/scripts/json_batch_processor.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.function.*;
import com.fasterxml.jackson.databind.*;
import com.fasterxml.jackson.core.*;

/**
 * Batch JSON Processor - Verarbeitet mehrere JSON-Dateien oder JSON-Lines (NDJSON).
 */
public class JsonBatchProcessor {
    
    private static final ObjectMapper objectMapper = new ObjectMapper();
    private static boolean HAS_VALIDATION = false;
    
    /**
     * Ergebnis einer Batch-Verarbeitung.
     */
    public static class BatchResult {
        public int index;
        public String source;
        public boolean success;
        public Object data;
        public String error;
        
        public BatchResult(int index, String source, boolean success, Object data, String error) {
            this.index = index;
            this.source = source;
            this.success = success;
            this.data = data;
            this.error = error;
        }
        
        public Map<String, Object> toMap() {
            Map<String, Object> map = new HashMap<>();
            map.put("index", index);
            map.put("source", source);
            map.put("success", success);
            map.put("data", data);
            map.put("error", error);
            return map;
        }
    }
    
    /**
     * Custom exception for JSON processing errors
     */
    public static class JSONProcessingException extends Exception {
        public JSONProcessingException(String message) {
            super(message);
        }
        
        public JSONProcessingException(String message, Throwable cause) {
            super(message, cause);
        }
    }
    
    /**
     * Reads JSON-Lines (NDJSON) file line by line.
     *
     * @param filePath Path to the .jsonl or .ndjson file
     * @return Iterator of parsed JSON objects
     */
    public static Iterable<BatchResult> readJsonl(Path filePath) {
        List<BatchResult> results = new ArrayList<>();
        try (BufferedReader reader = Files.newBufferedReader(filePath)) {
            String line;
            int lineNum = 0;
            while ((line = reader.readLine()) != null) {
                lineNum++;
                line = line.trim();
                if (line.isEmpty()) {
                    continue;
                }
                try {
                    Object data = objectMapper.readValue(line, Object.class);
                    results.add(new BatchResult(lineNum, filePath.toString() + ":" + lineNum, true, data, null));
                } catch (IOException e) {
                    results.add(new BatchResult(lineNum, filePath.toString() + ":" + lineNum, false, null, 
                                              "JSON decode error: " + e.getMessage()));
                }
            }
        } catch (IOException e) {
            System.err.println("Error reading file: " + e.getMessage());
        }
        return results;
    }
    
    /**
     * Processes a list of inputs in parallel.
     *
     * @param inputs List of inputs to process
     * @param processor Function that takes (input, index) and returns BatchResult
     * @param maxWorkers Number of parallel workers
     * @return List of BatchResult objects
     */
    public static List<BatchResult> processBatch(List<?> inputs, 
                                                  BiFunction<Object, Integer, BatchResult> processor, 
                                                  int maxWorkers) {
        List<BatchResult> results = Collections.synchronizedList(new ArrayList<>());
        ExecutorService executor = Executors.newFixedThreadPool(maxWorkers);
        List<Future<?>> futures = new ArrayList<>();
        
        for (int i = 0; i < inputs.size(); i++) {
            final int index = i;
            final Object input = inputs.get(i);
            Future<?> future = executor.submit(() -> {
                try {
                    BatchResult result = processor.apply(input, index);
                    results.add(result);
                } catch (Exception e) {
                    results.add(new BatchResult(index, input.toString(), false, null, 
                                              "Unexpected error: " + e.getMessage()));
                }
            });
            futures.add(future);
        }
        
        // Wait for all tasks to complete
        for (Future<?> future : futures) {
            try {
                future.get();
            } catch (InterruptedException | ExecutionException e) {
                Thread.currentThread().interrupt();
            }
        }
        
        executor.shutdown();
        
        // Sort by index
        results.sort(Comparator.comparingInt(r -> r.index));
        return new ArrayList<>(results);
    }
    
    /**
     * Processes multiple JSON files in batch.
     *
     * @param filePaths List of file paths
     * @param repair Whether to apply JSON repair
     * @param maxWorkers Parallel workers
     * @return List of BatchResult objects
     */
    public static List<BatchResult> processFileBatch(List<Path> filePaths, 
                                                     boolean repair, 
                                                     int maxWorkers) {
        BiFunction<Object, Integer, BatchResult> processor = (pathObj, idx) -> {
            Path path = (Path) pathObj;
            try {
                String content = Files.readString(path);
                Object data = parseJson(content, repair);
                return new BatchResult(idx, path.toString(), true, data, null);
            } catch (JSONProcessingException e) {
                return new BatchResult(idx, path.toString(), false, null, e.getMessage());
            } catch (Exception e) {
                return new BatchResult(idx, path.toString(), false, null, 
                                     e.getClass().getSimpleName() + ": " + e.getMessage());
            }
        };
        
        return processBatch(new ArrayList<>(filePaths), processor, maxWorkers);
    }
    
    /**
     * Processes a JSON-Lines file.
     *
     * @param filePath Path to the .jsonl file
     * @param repair Whether to apply repair
     * @return List of BatchResult objects
     */
    public static List<BatchResult> processJsonlFile(Path filePath, boolean repair) {
        List<BatchResult> results = new ArrayList<>();
        try (BufferedReader reader = Files.newBufferedReader(filePath)) {
            String line;
            int lineNum = 0;
            while ((line = reader.readLine()) != null) {
                lineNum++;
                line = line.trim();
                if (line.isEmpty()) {
                    continue;
                }
                
                try {
                    Object data = parseJson(line, repair);
                    results.add(new BatchResult(lineNum, filePath.toString() + ":" + lineNum, true, data, null));
                } catch (JSONProcessingException e) {
                    results.add(new BatchResult(lineNum, filePath.toString() + ":" + lineNum, false, null, e.getMessage()));
                }
            }
        } catch (IOException e) {
            System.err.println("Error reading file: " + e.getMessage());
        }
        return results;
    }
    
    /**
     * Parses and optionally repairs JSON string.
     *
     * @param jsonString JSON string to parse
     * @param repair Whether to attempt repair of malformed JSON
     * @return Parsed JSON object
     * @throws JSONProcessingException If parsing fails
     */
    public static Object parseJson(String jsonString, boolean repair) throws JSONProcessingException {
        try {
            return objectMapper.readValue(jsonString, Object.class);
        } catch (IOException e) {
            if (repair) {
                // Attempt simple repair by trimming and trying again
                String repaired = jsonString.trim();
                try {
                    return objectMapper.readValue(repaired, Object.class);
                } catch (IOException e2) {
                    throw new JSONProcessingException("Failed to parse JSON even after repair attempts", e2);
                }
            } else {
                throw new JSONProcessingException("Failed to parse JSON", e);
            }
        }
    }
    
    /**
     * Writes BatchResult list as JSON-Lines.
     *
     * @param results List of results
     * @param outputPath Output file
     * @param onlySuccessful Only write successful results
     */
    public static void writeJsonl(List<BatchResult> results, Path outputPath, boolean onlySuccessful) {
        try (BufferedWriter writer = Files.newBufferedWriter(outputPath)) {
            for (BatchResult result : results) {
                if (onlySuccessful && !result.success) {
                    continue;
                }
                writer.write(objectMapper.writeValueAsString(result.toMap()));
                writer.newLine();
            }
        } catch (IOException e) {
            System.err.println("Error writing to file: " + e.getMessage());
        }
    }
    
    public static void main(String[] args) {
        // Simple argument parsing
        List<String> inputs = new ArrayList<>();
        boolean jsonlMode = false;
        boolean repair = true;
        int workers = 4;
        String outputFile = null;
        boolean summary = false;
        
        for (int i = 0; i < args.length; i++) {
            switch (args[i]) {
                case "--jsonl":
                case "-l":
                    jsonlMode = true;
                    break;
                case "--repair":
                case "-r":
                    repair = true;
                    break;
                case "--workers":
                case "-w":
                    if (i + 1 < args.length) {
                        workers = Integer.parseInt(args[++i]);
                    }
                    break;
                case "--output":
                case "-o":
                    if (i + 1 < args.length) {
                        outputFile = args[++i];
                    }
                    break;
                case "--summary":
                case "-s":
                    summary = true;
                    break;
                default:
                    if (!args[i].startsWith("-")) {
                        inputs.add(args[i]);
                    }
                    break;
            }
        }
        
        if (inputs.isEmpty()) {
            System.err.println("No input files provided");
            System.exit(1);
            return;
        }
        
        List<BatchResult> allResults = new ArrayList<>();
        
        if (jsonlMode) {
            // JSON-Lines mode
            for (String inputPath : inputs) {
                List<BatchResult> results = processJsonlFile(Paths.get(inputPath), repair);
                allResults.addAll(results);
            }
        } else {
            // Standard JSON batch
            List<Path> filePaths = new ArrayList<>();
            for (String input : inputs) {
                filePaths.add(Paths.get(input));
            }
            allResults = processFileBatch(filePaths, repair, workers);
        }
        
        // Output
        int successful = 0;
        for (BatchResult result : allResults) {
            if (result.success) {
                successful++;
            }
        }
        int failed = allResults.size() - successful;
        
        if (summary) {
            System.out.println("Processed: " + allResults.size());
            System.out.println("Successful: " + successful);
            System.out.println("Failed: " + failed);
        } else {
            for (BatchResult result : allResults) {
                if (result.success) {
                    try {
                        System.out.println(objectMapper.writeValueAsString(result.data));
                    } catch (Exception e) {
                        System.err.println("Error serializing result: " + e.getMessage());
                    }
                } else {
                    System.err.println("ERROR [" + result.source + "]: " + result.error);
                }
            }
        }
        
        // Optional: JSONL Output
        if (outputFile != null) {
            writeJsonl(allResults, Paths.get(outputFile), false);
            System.err.println("\nResults written to: " + outputFile);
        }
        
        // Exit code
        System.exit(failed == 0 ? 0 : 1);
    }
}
