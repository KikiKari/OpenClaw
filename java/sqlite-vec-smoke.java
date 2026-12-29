// abstraction-provenance: {"artifact_sha256": "2de32a99e4a9d986cf41c3a8597ea437006fca16397735c93d7d0b1db36a1cba", "source_sha256": "8ec3d801d0245c44e6cd926baa89388c6e541d4fa4c4caa70ff0c0c94f6369d9", "target_language": "java"}
// sqlite-vec-smoke.mjs — portiert nach java
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/sqlite-vec-smoke.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import org.sqlite.SQLiteConfig;

import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;

public class SqliteVecSmoke {
    private static byte[] vec(float[] values) {
        ByteBuffer buffer = ByteBuffer.allocate(values.length * Float.BYTES)
                .order(ByteOrder.nativeOrder());
        for (float value : values) {
            buffer.putFloat(value);
        }
        return buffer.array();
    }

    private static String getLoadablePath() {
        String configured = System.getProperty("sqlite.vec.extension");
        if (configured == null || configured.isBlank()) {
            configured = System.getenv("SQLITE_VEC_EXTENSION");
        }
        if (configured != null && !configured.isBlank()) {
            return Path.of(configured).toAbsolutePath().normalize().toString();
        }

        String os = System.getProperty("os.name", "").toLowerCase();
        String[] candidates;
        if (os.contains("win")) {
            candidates = new String[] { "vec0.dll", "sqlite_vec.dll" };
        } else if (os.contains("mac") || os.contains("darwin")) {
            candidates = new String[] { "vec0.dylib", "libvec0.dylib" };
        } else {
            candidates = new String[] { "vec0.so", "libvec0.so" };
        }

        for (String candidate : candidates) {
            Path path = Path.of(candidate).toAbsolutePath().normalize();
            if (java.nio.file.Files.exists(path)) {
                return path.toString();
            }
        }
        return Path.of(candidates[0]).toAbsolutePath().normalize().toString();
    }

    private static void load(Connection connection, String extensionPath) throws SQLException {
        try (PreparedStatement statement = connection.prepareStatement("SELECT load_extension(?)")) {
            statement.setString(1, extensionPath);
            statement.execute();
        }
    }

    public static void main(String[] args) throws Exception {
        SQLiteConfig config = new SQLiteConfig();
        config.enableLoadExtension(true);

        try (Connection connection = DriverManager.getConnection("jdbc:sqlite::memory:", config.toProperties())) {
            try {
                load(connection, getLoadablePath());
            } catch (Exception err) {
                System.err.println("sqlite-vec load failed:");
                String message = err.getMessage();
                System.err.println(message == null ? err.toString() : message);
                System.err.println("expected extension path: " + getLoadablePath());
                System.exit(1);
                return;
            }

            try (Statement statement = connection.createStatement()) {
                statement.execute("""
                    CREATE VIRTUAL TABLE v USING vec0(
                      id TEXT PRIMARY KEY,
                      embedding FLOAT[4]
                    );
                    """);
            }

            try (PreparedStatement insert =
                         connection.prepareStatement("INSERT INTO v (id, embedding) VALUES (?, ?)")) {
                insert.setString(1, "a");
                insert.setBytes(2, vec(new float[] { 1, 0, 0, 0 }));
                insert.executeUpdate();

                insert.setString(1, "b");
                insert.setBytes(2, vec(new float[] { 0, 1, 0, 0 }));
                insert.executeUpdate();

                insert.setString(1, "c");
                insert.setBytes(2, vec(new float[] { 0.2f, 0.2f, 0, 0 }));
                insert.executeUpdate();
            }

            List<Map<String, Object>> rows = new ArrayList<>();
            try (PreparedStatement query = connection.prepareStatement(
                    "SELECT id, vec_distance_cosine(embedding, ?) AS dist FROM v ORDER BY dist ASC")) {
                query.setBytes(1, vec(new float[] { 1, 0, 0, 0 }));
                try (ResultSet result = query.executeQuery()) {
                    while (result.next()) {
                        Map<String, Object> row = new LinkedHashMap<>();
                        row.put("id", result.getString("id"));
                        row.put("dist", result.getDouble("dist"));
                        rows.add(row);
                    }
                }
            }

            System.out.println("sqlite-vec ok");
            System.out.println(rows);
        }
    }
}
