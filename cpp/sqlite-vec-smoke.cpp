// abstraction-provenance: {"artifact_sha256": "becb6345c8fb3b549627792877b463aab9ebf1a8802611cb05f70ec49354e877", "source_sha256": "8ec3d801d0245c44e6cd926baa89388c6e541d4fa4c4caa70ff0c0c94f6369d9", "target_language": "cpp"}
// sqlite-vec-smoke.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/sqlite-vec-smoke.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <sqlite3.h>

#include <cstdlib>
#include <iomanip>
#include <iostream>
#include <string>

namespace {

std::string getLoadablePath() {
    if (const char* path = std::getenv("SQLITE_VEC_EXTENSION_PATH")) {
        return path;
    }
#ifdef SQLITE_VEC_EXTENSION_PATH
    return SQLITE_VEC_EXTENSION_PATH;
#else
    return "vec0";
#endif
}

void checkSqlite(int result, sqlite3* db, const std::string& operation) {
    if (result != SQLITE_OK) {
        throw std::runtime_error(operation + ": " + sqlite3_errmsg(db));
    }
}

void bindVector(sqlite3_stmt* statement, int index, const float values[4]) {
    const int result = sqlite3_bind_blob(
        statement,
        index,
        values,
        static_cast<int>(sizeof(float) * 4),
        SQLITE_TRANSIENT
    );
    if (result != SQLITE_OK) {
        throw std::runtime_error("Failed to bind vector");
    }
}

}  // namespace

int main() {
    sqlite3* db = nullptr;
    const int openResult = sqlite3_open(":memory:", &db);
    if (openResult != SQLITE_OK) {
        std::cerr << "sqlite-vec load failed:\n";
        std::cerr << (db ? sqlite3_errmsg(db) : "Failed to open database") << '\n';
        std::cerr << "expected extension path: " << getLoadablePath() << '\n';
        if (db) {
            sqlite3_close(db);
        }
        return 1;
    }

    const std::string extensionPath = getLoadablePath();
    sqlite3_enable_load_extension(db, 1);

    char* loadError = nullptr;
    const int loadResult =
        sqlite3_load_extension(db, extensionPath.c_str(), nullptr, &loadError);
    if (loadResult != SQLITE_OK) {
        std::cerr << "sqlite-vec load failed:\n";
        std::cerr << (loadError ? loadError : sqlite3_errmsg(db)) << '\n';
        std::cerr << "expected extension path: " << extensionPath << '\n';
        sqlite3_free(loadError);
        sqlite3_close(db);
        return 1;
    }
    sqlite3_free(loadError);

    try {
        char* errorMessage = nullptr;
        const char* createSql =
            "CREATE VIRTUAL TABLE v USING vec0("
            "id TEXT PRIMARY KEY,"
            "embedding FLOAT[4]"
            ");";
        const int createResult = sqlite3_exec(db, createSql, nullptr, nullptr, &errorMessage);
        if (createResult != SQLITE_OK) {
            std::string message = errorMessage ? errorMessage : sqlite3_errmsg(db);
            sqlite3_free(errorMessage);
            throw std::runtime_error(message);
        }

        sqlite3_stmt* insert = nullptr;
        checkSqlite(
            sqlite3_prepare_v2(db, "INSERT INTO v (id, embedding) VALUES (?, ?)", -1,
                               &insert, nullptr),
            db, "Failed to prepare insert");

        const float vectorA[] = {1.0f, 0.0f, 0.0f, 0.0f};
        const float vectorB[] = {0.0f, 1.0f, 0.0f, 0.0f};
        const float vectorC[] = {0.2f, 0.2f, 0.0f, 0.0f};

        const char* ids[] = {"a", "b", "c"};
        const float* vectors[] = {vectorA, vectorB, vectorC};
        for (int i = 0; i < 3; ++i) {
            sqlite3_reset(insert);
            sqlite3_clear_bindings(insert);
            checkSqlite(sqlite3_bind_text(insert, 1, ids[i], -1, SQLITE_TRANSIENT),
                        db, "Failed to bind id");
            bindVector(insert, 2, vectors[i]);
            checkSqlite(sqlite3_step(insert), db, "Failed to insert vector");
        }
        sqlite3_finalize(insert);

        sqlite3_stmt* query = nullptr;
        checkSqlite(
            sqlite3_prepare_v2(
                db,
                "SELECT id, vec_distance_cosine(embedding, ?) AS dist "
                "FROM v ORDER BY dist ASC",
                -1, &query, nullptr),
            db, "Failed to prepare query");

        const float queryVector[] = {1.0f, 0.0f, 0.0f, 0.0f};
        bindVector(query, 1, queryVector);

        std::cout << "sqlite-vec ok\n";
        std::cout << '[';
        bool first = true;
        int stepResult;
        while ((stepResult = sqlite3_step(query)) == SQLITE_ROW) {
            if (!first) {
                std::cout << ',';
            }
            std::cout << "\n  { id: '"
                      << reinterpret_cast<const char*>(sqlite3_column_text(query, 0))
                      << "', dist: "
                      << std::setprecision(15) << sqlite3_column_double(query, 1)
                      << " }";
            first = false;
        }
        if (stepResult != SQLITE_DONE) {
            std::string message = sqlite3_errmsg(db);
            sqlite3_finalize(query);
            throw std::runtime_error("Failed to execute query: " + message);
        }
        if (!first) {
            std::cout << '\n';
        }
        std::cout << "]\n";
        sqlite3_finalize(query);
    } catch (const std::exception& error) {
        std::cerr << error.what() << '\n';
        sqlite3_close(db);
        return 1;
    }

    sqlite3_close(db);
    return 0;
}
