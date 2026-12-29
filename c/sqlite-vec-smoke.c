// abstraction-provenance: {"artifact_sha256": "c719fb4208dd4bc49a8f552e97d73c30512df9648fe7580d3613f3bc157ef895", "source_sha256": "8ec3d801d0245c44e6cd926baa89388c6e541d4fa4c4caa70ff0c0c94f6369d9", "target_language": "c"}
// sqlite-vec-smoke.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/sqlite-vec-smoke.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <sqlite3.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int execute_sql(sqlite3 *db, const char *sql) {
    char *error_message = NULL;
    int rc = sqlite3_exec(db, sql, NULL, NULL, &error_message);

    if (rc != SQLITE_OK) {
        fprintf(stderr, "%s\n", error_message != NULL ? error_message : sqlite3_errmsg(db));
        sqlite3_free(error_message);
        return 0;
    }

    return 1;
}

static int bind_vector(sqlite3_stmt *stmt, int index, const float values[4]) {
    return sqlite3_bind_blob(stmt, index, values, (int)(4 * sizeof(float)), SQLITE_TRANSIENT) == SQLITE_OK;
}

static int insert_row(sqlite3 *db, sqlite3_stmt *insert, const char *id, const float values[4]) {
    int rc;

    if (sqlite3_bind_text(insert, 1, id, -1, SQLITE_TRANSIENT) != SQLITE_OK ||
        !bind_vector(insert, 2, values)) {
        fprintf(stderr, "%s\n", sqlite3_errmsg(db));
        return 0;
    }

    rc = sqlite3_step(insert);
    if (rc != SQLITE_DONE) {
        fprintf(stderr, "%s\n", sqlite3_errmsg(db));
        sqlite3_reset(insert);
        sqlite3_clear_bindings(insert);
        return 0;
    }

    sqlite3_reset(insert);
    sqlite3_clear_bindings(insert);
    return 1;
}

static int load_vec_extension(sqlite3 *db, const char **expected_path) {
    const char *environment_path = getenv("SQLITE_VEC_EXTENSION_PATH");
    const char *candidates[] = {
        "./node_modules/sqlite-vec/vec0.so",
        "./node_modules/sqlite-vec/dist/vec0.so",
        "./node_modules/sqlite-vec/vec0.dylib",
        "./node_modules/sqlite-vec/dist/vec0.dylib",
        "./node_modules/sqlite-vec/vec0.dll",
        "./node_modules/sqlite-vec-linux-x64/vec0.so",
        "./node_modules/sqlite-vec-linux-arm64/vec0.so",
        "./node_modules/sqlite-vec-darwin-x64/vec0.dylib",
        "./node_modules/sqlite-vec-darwin-arm64/vec0.dylib",
        "vec0"
    };
    const char *last_error = NULL;
    char *sqlite_error = NULL;
    size_t i;

    if (environment_path != NULL && environment_path[0] != '\0') {
        *expected_path = environment_path;
        if (sqlite3_load_extension(db, environment_path, "sqlite3_vec_init", &sqlite_error) == SQLITE_OK) {
            sqlite3_free(sqlite_error);
            return 1;
        }
        last_error = sqlite_error;
        sqlite_error = NULL;
    } else {
        *expected_path = candidates[0];
    }

    for (i = 0; i < sizeof(candidates) / sizeof(candidates[0]); ++i) {
        if (sqlite3_load_extension(db, candidates[i], "sqlite3_vec_init", &sqlite_error) == SQLITE_OK) {
            sqlite3_free(sqlite_error);
            return 1;
        }
        if (sqlite_error != NULL) {
            sqlite3_free((char *)last_error);
            last_error = sqlite_error;
            sqlite_error = NULL;
        }
    }

    fprintf(stderr, "sqlite-vec load failed:\n");
    fprintf(stderr, "%s\n", last_error != NULL ? last_error : sqlite3_errmsg(db));
    fprintf(stderr, "expected extension path: %s\n", *expected_path);

    sqlite3_free((char *)last_error);
    return 0;
}

int main(void) {
    sqlite3 *db = NULL;
    sqlite3_stmt *insert = NULL;
    sqlite3_stmt *query = NULL;
    const char *expected_path = NULL;
    const float vector_a[4] = {1.0f, 0.0f, 0.0f, 0.0f};
    const float vector_b[4] = {0.0f, 1.0f, 0.0f, 0.0f};
    const float vector_c[4] = {0.2f, 0.2f, 0.0f, 0.0f};
    const float query_vector[4] = {1.0f, 0.0f, 0.0f, 0.0f};
    int rc;
    int first = 1;

    rc = sqlite3_open(":memory:", &db);
    if (rc != SQLITE_OK) {
        fprintf(stderr, "%s\n", db != NULL ? sqlite3_errmsg(db) : "Unable to open in-memory database");
        sqlite3_close(db);
        return 1;
    }

    if (sqlite3_enable_load_extension(db, 1) != SQLITE_OK) {
        fprintf(stderr, "%s\n", sqlite3_errmsg(db));
        sqlite3_close(db);
        return 1;
    }

    if (!load_vec_extension(db, &expected_path)) {
        sqlite3_close(db);
        return 1;
    }

    if (!execute_sql(db,
        "CREATE VIRTUAL TABLE v USING vec0("
        "id TEXT PRIMARY KEY,"
        "embedding FLOAT[4]"
        ");")) {
        sqlite3_close(db);
        return 1;
    }

    rc = sqlite3_prepare_v2(db, "INSERT INTO v (id, embedding) VALUES (?, ?)", -1, &insert, NULL);
    if (rc != SQLITE_OK) {
        fprintf(stderr, "%s\n", sqlite3_errmsg(db));
        sqlite3_close(db);
        return 1;
    }

    if (!insert_row(db, insert, "a", vector_a) ||
        !insert_row(db, insert, "b", vector_b) ||
        !insert_row(db, insert, "c", vector_c)) {
        sqlite3_finalize(insert);
        sqlite3_close(db);
        return 1;
    }
    sqlite3_finalize(insert);

    rc = sqlite3_prepare_v2(
        db,
        "SELECT id, vec_distance_cosine(embedding, ?) AS dist "
        "FROM v ORDER BY dist ASC",
        -1,
        &query,
        NULL
    );
    if (rc != SQLITE_OK) {
        fprintf(stderr, "%s\n", sqlite3_errmsg(db));
        sqlite3_close(db);
        return 1;
    }

    if (!bind_vector(query, 1, query_vector)) {
        fprintf(stderr, "%s\n", sqlite3_errmsg(db));
        sqlite3_finalize(query);
        sqlite3_close(db);
        return 1;
    }

    printf("sqlite-vec ok\n");
    printf("[");
    while ((rc = sqlite3_step(query)) == SQLITE_ROW) {
        const unsigned char *id = sqlite3_column_text(query, 0);
        double distance = sqlite3_column_double(query, 1);

        printf("%s{ id: '%s', dist: %g }", first ? "" : ", ", id != NULL ? (const char *)id : "", distance);
        first = 0;
    }
    printf("]\n");

    if (rc != SQLITE_DONE) {
        fprintf(stderr, "%s\n", sqlite3_errmsg(db));
        sqlite3_finalize(query);
        sqlite3_close(db);
        return 1;
    }

    sqlite3_finalize(query);
    sqlite3_close(db);
    return 0;
}
