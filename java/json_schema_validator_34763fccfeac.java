// abstraction-provenance: {"artifact_sha256": "5c252ccaa2c74f6f5861df7070fa3fabaeff3261355581e292d32518a50125c6", "source_sha256": "f55ff3c9a1d0fb13ff0d5dd08f91e1c1a304c7d83f3d1bb93f165f2437d276b9", "target_language": "java"}
// json_schema_validator.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/json-utils/scripts/json_schema_validator.py
// auch in: OpenClaw@gateway2:skills/json-utils/scripts/json_schema_validator.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.regex.Pattern;
import com.fasterxml.jackson.databind.*;
import com.fasterxml.jackson.databind.node.*;
import com.networknt.schema.*;
import jakarta.validation.ConstraintViolation;
import jakarta.validation.Validation;
import jakarta.validation.Validator;
import jakarta.validation.ValidatorFactory;

public class JsonSchemaValidator {
    
    private static final ObjectMapper objectMapper = new ObjectMapper();
    private static final boolean HAS_JSON_SCHEMA;
    
    static {
        boolean hasJsonSchema;
        try {
            Class.forName("com.networknt.schema.JsonSchemaFactory");
            hasJsonSchema = true;
        } catch (ClassNotFoundException e) {
            hasJsonSchema = false;
        }
        HAS_JSON_SCHEMA = hasJsonSchema;
    }
    
    public static class SchemaValidationError extends Exception {
        public SchemaValidationError(String message) {
            super(message);
        }
        
        public SchemaValidationError(String message, Throwable cause) {
            super(message, cause);
        }
    }
    
    public static JsonNode loadSchema(Object schemaSource) throws SchemaValidationError {
        try {
            if (schemaSource instanceof JsonNode) {
                return (JsonNode) schemaSource;
            }
            
            if (schemaSource instanceof String) {
                String schemaStr = (String) schemaSource;
                Path schemaPath = Paths.get(schemaStr);
                if (Files.exists(schemaPath)) {
                    String content = Files.readString(schemaPath);
                    return objectMapper.readTree(content);
                }
                
                // Try parsing as JSON string
                return objectMapper.readTree(schemaStr);
            }
            
            throw new SchemaValidationError("Invalid schema source type: " + schemaSource.getClass());
            
        } catch (Exception e) {
            throw new SchemaValidationError("Failed to load schema: " + e.getMessage(), e);
        }
    }
    
    public static boolean validateWithJsonSchema(Object data, Object schema, String draft) 
            throws SchemaValidationError {
        if (!HAS_JSON_SCHEMA) {
            throw new SchemaValidationError("JSON Schema validation library not available. " +
                "Add com.networknt:json-schema-validator dependency.");
        }
        
        try {
            JsonNode schemaNode = loadSchema(schema);
            JsonNode dataNode;
            
            if (data instanceof String) {
                dataNode = objectMapper.readTree((String) data);
            } else if (data instanceof JsonNode) {
                dataNode = (JsonNode) data;
            } else {
                dataNode = objectMapper.valueToTree(data);
            }
            
            JsonSchemaFactory factory = JsonSchemaFactory.getInstance(SpecVersionDetector.detect(schemaNode));
            JsonSchema jsonSchema = factory.getSchema(schemaNode);
            
            Set<ValidationMessage> errors = jsonSchema.validate(dataNode);
            if (!errors.isEmpty()) {
                ValidationMessage firstError = errors.iterator().next();
                throw new SchemaValidationError("Schema validation failed: " + firstError.getMessage() + 
                    " at " + firstError.getPath());
            }
            
            return true;
            
        } catch (Exception e) {
            if (e instanceof SchemaValidationError) {
                throw (SchemaValidationError) e;
            }
            throw new SchemaValidationError("Validation error: " + e.getMessage(), e);
        }
    }
    
    public static boolean validateWithJsonSchema(Object data, Object schema) 
            throws SchemaValidationError {
        return validateWithJsonSchema(data, schema, "auto");
    }
    
    public static Object validateAndConvert(String rawInput, Object schema, boolean repair) 
            throws SchemaValidationError {
        try {
            Object data = JsonProcessor.parseJson(rawInput, repair);
            validateWithJsonSchema(data, schema);
            return data;
        } catch (JsonProcessingException e) {
            throw new SchemaValidationError("JSON processing error: " + e.getMessage(), e);
        }
    }
    
    public static Object validateAndConvert(String rawInput, Object schema) 
            throws SchemaValidationError {
        return validateAndConvert(rawInput, schema, true);
    }
    
    public static class SchemaBuilder {
        
        public static Map<String, Object> object(Map<String, Object> properties, List<String> required) {
            Map<String, Object> schema = new HashMap<>();
            schema.put("type", "object");
            schema.put("properties", properties);
            if (required != null) {
                schema.put("required", required);
            }
            return schema;
        }
        
        public static Map<String, Object> object(Map<String, Object> properties) {
            return object(properties, null);
        }
        
        public static Map<String, Object> string(List<String> enumValues, String pattern, Integer minLength) {
            Map<String, Object> schema = new HashMap<>();
            schema.put("type", "string");
            if (enumValues != null) {
                schema.put("enum", enumValues);
            }
            if (pattern != null) {
                schema.put("pattern", pattern);
            }
            if (minLength != null) {
                schema.put("minLength", minLength);
            }
            return schema;
        }
        
        public static Map<String, Object> string() {
            return string(null, null, null);
        }
        
        public static Map<String, Object> integer(Integer minimum, Integer maximum) {
            Map<String, Object> schema = new HashMap<>();
            schema.put("type", "integer");
            if (minimum != null) {
                schema.put("minimum", minimum);
            }
            if (maximum != null) {
                schema.put("maximum", maximum);
            }
            return schema;
        }
        
        public static Map<String, Object> integer() {
            return integer(null, null);
        }
        
        public static Map<String, Object> array(Map<String, Object> items, Integer minItems) {
            Map<String, Object> schema = new HashMap<>();
            schema.put("type", "array");
            schema.put("items", items);
            if (minItems != null) {
                schema.put("minItems", minItems);
            }
            return schema;
        }
        
        public static Map<String, Object> array(Map<String, Object> items) {
            return array(items, null);
        }
    }
    
    public static void main(String[] args) {
        if (args.length < 2) {
            System.err.println("Usage: java JsonSchemaValidator <input> --schema <schema-file>");
            System.exit(1);
            return;
        }
        
        String input = args[0];
        String schemaFile = null;
        boolean isFile = false;
        boolean repair = true;
        
        // Parse arguments
        for (int i = 1; i < args.length; i++) {
            if ("--schema".equals(args[i]) || "-s".equals(args[i])) {
                if (i + 1 < args.length) {
                    schemaFile = args[++i];
                }
            } else if ("--file".equals(args[i]) || "-f".equals(args[i])) {
                isFile = true;
            } else if ("--repair".equals(args[i]) || "-r".equals(args[i])) {
                repair = true;
            }
        }
        
        if (schemaFile == null) {
            System.err.println("Schema file is required (--schema)");
            System.exit(1);
            return;
        }
        
        try {
            String rawInput;
            if (isFile || Files.exists(Paths.get(input))) {
                rawInput = Files.readString(Paths.get(input));
            } else {
                rawInput = input;
            }
            
            Object result = validateAndConvert(rawInput, schemaFile, repair);
            System.out.println(objectMapper.writerWithDefaultPrettyPrinter()
                .writeValueAsString(result));
            System.err.println("\n✓ Validation passed");
            
        } catch (Exception e) {
            System.err.println("✗ Validation failed: " + e.getMessage());
            System.exit(1);
        }
    }
}
