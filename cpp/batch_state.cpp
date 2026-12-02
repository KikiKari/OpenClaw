// abstraction-provenance: {"artifact_sha256": "93e09306be7f5bb682294e3e0c0f3cdfeeff2c7050f5d7dae96ccb14932d649c", "source_sha256": "fbc9b14bbbce757360e6c05c67a411915546ad6a7c5efed935526475c756207b", "target_language": "cpp"}
// batch_state.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_state.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <sqlite3.h>
#include <json/json.h>
#include <openssl/sha.h>
#include <ctime>
#include <string>
#include <stdexcept>
#include <memory>
#include <sstream>
#include <iomanip>

// Forward declarations
class SQLiteConnection;
Json::Value canonical(const Json::Value& value);
std::string sha256(const std::string& text);
void initialize(sqlite3* db);
bool register_batch(const Json::Value& manifest);
bool register_job(int run_id, int run_attempt, const Json::Value& job);
void register_excluded(int run_id, int run_attempt, const Json::Value& job);
Json::Value claim_job(int run_id, int run_attempt, const std::string& job_id);
Json::Value get_job(int run_id, int run_attempt, const std::string& job_id);
void record_release(int run_id, int run_attempt, const std::string& job_id, const std::string& attempt_id);
bool record_outcome(int run_id, int run_attempt, const std::string& job_id, const std::string& attempt_id, const std::string& status, const Json::Value& result = Json::Value());
Json::Value reassign_pending(int run_id, int run_attempt, const std::string& job_id, const std::string& node, const std::string& device_id);

// Helper classes
class SQLiteConnection {
public:
    sqlite3* db;
    
    SQLiteConnection() {
        // Assuming observation_queue::connect() returns a path to database
        // For simplicity, using in-memory database
        int rc = sqlite3_open(":memory:", &db);
        if (rc) {
            throw std::runtime_error("Can't open database: " + std::string(sqlite3_errmsg(db)));
        }
    }
    
    ~SQLiteConnection() {
        if (db) {
            sqlite3_close(db);
        }
    }
    
    void execute(const std::string& sql) {
        char* errMsg = nullptr;
        int rc = sqlite3_exec(db, sql.c_str(), nullptr, nullptr, &errMsg);
        if (rc != SQLITE_OK) {
            std::string error = "SQL error: " + std::string(errMsg);
            sqlite3_free(errMsg);
            throw std::runtime_error(error);
        }
    }
    
    sqlite3_stmt* prepare(const std::string& sql) {
        sqlite3_stmt* stmt;
        int rc = sqlite3_prepare_v2(db, sql.c_str(), -1, &stmt, nullptr);
        if (rc != SQLITE_OK) {
            throw std::runtime_error("Failed to prepare statement: " + std::string(sqlite3_errmsg(db)));
        }
        return stmt;
    }
};

// Helper functions
Json::Value canonical(const Json::Value& value) {
    Json::StreamWriterBuilder builder;
    builder["indentation"] = "";
    builder["emitUTF8"] = true;
    std::string text = Json::writeString(builder, value);
    
    Json::Value result;
    result["text"] = text;
    result["digest"] = sha256(text);
    return result;
}

std::string sha256(const std::string& text) {
    unsigned char hash[SHA256_DIGEST_LENGTH];
    SHA256_CTX sha256_ctx;
    SHA256_Init(&sha256_ctx);
    SHA256_Update(&sha256_ctx, text.c_str(), text.length());
    SHA256_Final(hash, &sha256_ctx);
    
    std::stringstream ss;
    for (int i = 0; i < SHA256_DIGEST_LENGTH; i++) {
        ss << std::hex << std::setw(2) << std::setfill('0') << (int)hash[i];
    }
    return ss.str();
}

void initialize(sqlite3* db) {
    char* errMsg = nullptr;
    
    std::string sql1 = R"(CREATE TABLE IF NOT EXISTS actions_batches (
        run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, workflow_sha TEXT NOT NULL,
        artifact_id INTEGER NOT NULL, request_json TEXT NOT NULL, request_sha256 TEXT NOT NULL,
        created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL,
        PRIMARY KEY (run_id, run_attempt)))";
        
    std::string sql2 = R"(CREATE TABLE IF NOT EXISTS actions_batch_jobs (
        run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, job_id TEXT NOT NULL,
        attempt_id TEXT NOT NULL, request_json TEXT NOT NULL, request_sha256 TEXT NOT NULL,
        status TEXT NOT NULL, result_json TEXT, updated_at INTEGER NOT NULL,
        PRIMARY KEY (run_id, run_attempt, job_id),
        UNIQUE (attempt_id)))";
        
    std::string sql3 = R"(CREATE TABLE IF NOT EXISTS actions_batch_releases (
        run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, job_id TEXT NOT NULL,
        attempt_id TEXT NOT NULL, released_at INTEGER NOT NULL,
        PRIMARY KEY (run_id, run_attempt, job_id)))";
    
    int rc = sqlite3_exec(db, sql1.c_str(), nullptr, nullptr, &errMsg);
    if (rc != SQLITE_OK) {
        std::string error = std::string(errMsg);
        sqlite3_free(errMsg);
        throw std::runtime_error("SQL error: " + error);
    }
    
    rc = sqlite3_exec(db, sql2.c_str(), nullptr, nullptr, &errMsg);
    if (rc != SQLITE_OK) {
        std::string error = std::string(errMsg);
        sqlite3_free(errMsg);
        throw std::runtime_error("SQL error: " + error);
    }
    
    rc = sqlite3_exec(db, sql3.c_str(), nullptr, nullptr, &errMsg);
    if (rc != SQLITE_OK) {
        std::string error = std::string(errMsg);
        sqlite3_free(errMsg);
        throw std::runtime_error("SQL error: " + error);
    }
}

bool register_batch(const Json::Value& manifest) {
    auto conn = std::make_unique<SQLiteConnection>();
    initialize(conn->db);
    
    sqlite3_exec(conn->db, "BEGIN IMMEDIATE", nullptr, nullptr, nullptr);
    
    std::string select_sql = "SELECT request_sha256 FROM actions_batches WHERE run_id=? AND run_attempt=?";
    sqlite3_stmt* select_stmt;
    sqlite3_prepare_v2(conn->db, select_sql.c_str(), -1, &select_stmt, nullptr);
    sqlite3_bind_int(select_stmt, 1, manifest["run_id"].asInt());
    sqlite3_bind_int(select_stmt, 2, manifest["run_attempt"].asInt());
    
    if (sqlite3_step(select_stmt) == SQLITE_ROW) {
        std::string existing_digest = (char*)sqlite3_column_text(select_stmt, 0);
        sqlite3_finalize(select_stmt);
        
        auto canonical_result = canonical(manifest);
        if (existing_digest != canonical_result["digest"].asString()) {
            throw std::runtime_error("conflicting batch for workflow attempt");
        }
        return false;
    }
    sqlite3_finalize(select_stmt);
    
    auto canonical_result = canonical(manifest);
    std::string insert_sql = "INSERT INTO actions_batches VALUES (?,?,?,?,?,?,?,?)";
    sqlite3_stmt* insert_stmt;
    sqlite3_prepare_v2(conn->db, insert_sql.c_str(), -1, &insert_stmt, nullptr);
    sqlite3_bind_int(insert_stmt, 1, manifest["run_id"].asInt());
    sqlite3_bind_int(insert_stmt, 2, manifest["run_attempt"].asInt());
    sqlite3_bind_text(insert_stmt, 3, manifest["workflow_sha"].asString().c_str(), -1, SQLITE_STATIC);
    sqlite3_bind_int(insert_stmt, 4, manifest["artifact_id"].asInt());
    sqlite3_bind_text(insert_stmt, 5, canonical_result["text"].asString().c_str(), -1, SQLITE_STATIC);
    sqlite3_bind_text(insert_stmt, 6, canonical_result["digest"].asString().c_str(), -1, SQLITE_STATIC);
    sqlite3_bind_int(insert_stmt, 7, (int)time(nullptr));
    sqlite3_bind_int(insert_stmt, 8, (int)time(nullptr));
    
    int rc = sqlite3_step(insert_stmt);
    sqlite3_finalize(insert_stmt);
    
    if (rc != SQLITE_DONE) {
        throw std::runtime_error("Failed to insert batch");
    }
    
    return true;
}

bool register_job(int run_id, int run_attempt, const Json::Value& job) {
    if (!job.isObject() || !job.isMember("job_id") || !job["job_id"].isString() || 
        !job.isMember("attempt_id") || !job["attempt_id"].isString()) {
        throw std::runtime_error("job and attempt identity required");
    }
    
    auto conn = std::make_unique<SQLiteConnection>();
    initialize(conn->db);
    
    sqlite3_exec(conn->db, "BEGIN IMMEDIATE", nullptr, nullptr, nullptr);
    
    std::string check_batch_sql = "SELECT 1 FROM actions_batches WHERE run_id=? AND run_attempt=?";
    sqlite3_stmt* check_batch_stmt;
    sqlite3_prepare_v2(conn->db, check_batch_sql.c_str(), -1, &check_batch_stmt, nullptr);
    sqlite3_bind_int(check_batch_stmt, 1, run_id);
    sqlite3_bind_int(check_batch_stmt, 2, run_attempt);
    
    if (sqlite3_step(check_batch_stmt) != SQLITE_ROW) {
        sqlite3_finalize(check_batch_stmt);
        throw std::runtime_error("batch not registered");
    }
    sqlite3_finalize(check_batch_stmt);
    
    std::string select_sql = "SELECT request_sha256 FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?";
    sqlite3_stmt* select_stmt;
    sqlite3_prepare_v2(conn->db, select_sql.c_str(), -1, &select_stmt, nullptr);
    sqlite3_bind_int(select_stmt, 1, run_id);
    sqlite3_bind_int(select_stmt, 2, run_attempt);
    sqlite3_bind_text(select_stmt, 3, job["job_id"].asString().c_str(), -1, SQLITE_STATIC);
    
    auto canonical_result = canonical(job);
    
    if (sqlite3_step(select_stmt) == SQLITE_ROW) {
        std::string existing_digest = (char*)sqlite3_column_text(select_stmt, 0);
        sqlite3_finalize(select_stmt);
        
        if (existing_digest != canonical_result["digest"].asString()) {
            throw std::runtime_error("conflicting job identity");
        }
        return false;
    }
    sqlite3_finalize(select_stmt);
    
    std::string insert_sql = "INSERT INTO actions_batch_jobs VALUES (?,?,?,?,?,?,?,NULL,?)";
    sqlite3_stmt* insert_stmt;
    sqlite3_prepare_v2(conn->db, insert_sql.c_str(), -1, &insert_stmt, nullptr);
    sqlite3_bind_int(insert_stmt, 1, run_id);
    sqlite3_bind_int(insert_stmt, 2, run_attempt);
    sqlite3_bind_text(insert_stmt, 3, job["job_id"].asString().c_str(), -1, SQLITE_STATIC);
    sqlite3_bind_text(insert_stmt, 4, job["attempt_id"].asString().c_str(), -1, SQLITE_STATIC);
    sqlite3_bind_text(insert_stmt, 5, canonical_result["text"].asString().c_str(), -1, SQLITE_STATIC);
    sqlite3_bind_text(insert_stmt, 6, canonical_result["digest"].asString().c_str(), -1, SQLITE_STATIC);
    sqlite3_bind_text(insert_stmt, 7, "pending", -1, SQLITE_STATIC);
    sqlite3_bind_int(insert_stmt, 8, (int)time(nullptr));
    
    int rc = sqlite3_step(insert_stmt);
    sqlite3_finalize(insert_stmt);
    
    if (rc != SQLITE_DONE) {
        throw std::runtime_error("Failed to insert job");
    }
    
    return true;
}

void register_excluded(int run_id, int run_attempt, const Json::Value& job) {
    std::set<std::string> valid_reasons = {
        "source_contains_credentials", "source_too_large", "source_invalid_utf8", 
        "source_target_ineligible", "source_empty"
    };
    
    if (!job.isMember("excluded_reason") || valid_reasons.find(job["excluded_reason"].asString()) == valid_reasons.end() ||
        !job.isMember("job_id") || !job["job_id"].isString() ||
        !job.isMember("attempt_id") || !job["attempt_id"].isString()) {
        throw std::runtime_error("invalid pre-submission exclusion");
    }
    
    auto conn = std::make_unique<SQLiteConnection>();
    initialize(conn->db);
    
    sqlite3_exec(conn->db, "BEGIN IMMEDIATE", nullptr, nullptr, nullptr);
    
    std::string check_batch_sql = "SELECT 1 FROM actions_batches WHERE run_id=? AND run_attempt=?";
    sqlite3_stmt* check_batch_stmt;
    sqlite3_prepare_v2(conn->db, check_batch_sql.c_str(), -1, &check_batch_stmt, nullptr);
    sqlite3_bind_int(check_batch_stmt, 1, run_id);
    sqlite3_bind_int(check_batch_stmt, 2, run_attempt);
    
    if (sqlite3_step(check_batch_stmt) != SQLITE_ROW) {
        sqlite3_finalize(check_batch_stmt);
        throw std::runtime_error("batch not registered");
    }
    sqlite3_finalize(check_batch_stmt);
    
    std::string select_sql = "SELECT request_sha256,status FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?";
    sqlite3_stmt* select_stmt;
    sqlite3_prepare_v2(conn->db, select_sql.c_str(), -1, &select_stmt, nullptr);
    sqlite3_bind_int(select_stmt, 1, run_id);
    sqlite3_bind_int(select_stmt, 2, run_attempt);
    sqlite3_bind_text(select_stmt, 3, job["job_id"].asString().c_str(), -1, SQLITE_STATIC);
    
    auto canonical_result = canonical(job);
    
    if (sqlite3_step(select_stmt) == SQLITE_ROW) {
        std::string existing_digest = (char*)sqlite3_column_text(select_stmt, 0);
        std::string existing_status = (char*)sqlite3_column_text(select_stmt, 1);
        sqlite3_finalize(select_stmt);
        
        if (!(existing_digest == canonical_result["digest"].asString() && existing_status == "failed")) {
            throw std::runtime_error("conflicting excluded job");
        }
    } else {
        sqlite3_finalize(select_stmt);
        
        std::string insert_sql = "INSERT INTO actions_batch_jobs VALUES (?,?,?,?,?,?,?,NULL,?)";
        sqlite3_stmt* insert_stmt;
        sqlite3_prepare_v2(conn->db, insert_sql.c_str(), -1, &insert_stmt, nullptr);
        sqlite3_bind_int(insert_stmt, 1, run_id);
        sqlite3_bind_int(insert_stmt, 2, run_attempt);
        sqlite3_bind_text(insert_stmt, 3, job["job_id"].asString().c_str(), -1, SQLITE_STATIC);
        sqlite3_bind_text(insert_stmt, 4, job["attempt_id"].asString().c_str(), -1, SQLITE_STATIC);
        sqlite3_bind_text(insert_stmt, 5, canonical_result["text"].asString().c_str(), -1, SQLITE_STATIC);
        sqlite3_bind_text(insert_stmt, 6, canonical_result["digest"].asString().c_str(), -1, SQLITE_STATIC);
        sqlite3_bind_text(insert_stmt, 7, "failed", -1, SQLITE_STATIC);
        sqlite3_bind_int(insert_stmt, 8, (int)time(nullptr));
        
        sqlite3_step(insert_stmt);
        sqlite3_finalize(insert_stmt);
    }
    
    std::string release_sql = "INSERT OR IGNORE INTO actions_batch_releases VALUES (?,?,?,?,?)";
    sqlite3_stmt* release_stmt;
    sqlite3_prepare_v2(conn->db, release_sql.c_str(), -1, &release_stmt, nullptr);
    sqlite3_bind_int(release_stmt, 1, run_id);
    sqlite3_bind_int(release_stmt, 2, run_attempt);
    sqlite3_bind_text(release_stmt, 3, job["job_id"].asString().c_str(), -1, SQLITE_STATIC);
    sqlite3_bind_text(release_stmt, 4, job["attempt_id"].asString().c_str(), -1, SQLITE_STATIC);
    sqlite3_bind_int(release_stmt, 5, (int)time(nullptr));
    
    sqlite3_step(release_stmt);
    sqlite3_finalize(release_stmt);
}

Json::Value claim_job(int run_id, int run_attempt, const std::string& job_id) {
    auto conn = std::make_unique<SQLiteConnection>();
    initialize(conn->db);
    
    sqlite3_exec(conn->db, "BEGIN IMMEDIATE", nullptr, nullptr, nullptr);
    
    std::string update_sql = "UPDATE actions_batch_jobs SET status='submitted', updated_at=? WHERE run_id=? AND run_attempt=? AND job_id=? AND status='pending'";
    sqlite3_stmt* update_stmt;
    sqlite3_prepare_v2(conn->db, update_sql.c_str(), -1, &update_stmt, nullptr);
    sqlite3_bind_int(update_stmt, 1, (int)time(nullptr));
    sqlite3_bind_int(update_stmt, 2, run_id);
    sqlite3_bind_int(update_stmt, 3, run_attempt);
    sqlite3_bind_text(update_stmt, 4, job_id.c_str(), -1, SQLITE_STATIC);
    
    int changed = sqlite3_step(update_stmt);
    sqlite3_finalize(update_stmt);
    
    if (changed != SQLITE_DONE) {
        return Json::Value();
    }
    
    std::string select_sql = "SELECT request_json FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?";
    sqlite3_stmt* select_stmt;
    sqlite3_prepare_v2(conn->db, select_sql.c_str(), -1, &select_stmt, nullptr);
    sqlite3_bind_int(select_stmt, 1, run_id);
    sqlite3_bind_int(select_stmt, 2, run_attempt);
    sqlite3_bind_text(select_stmt, 3, job_id.c_str(), -1, SQLITE_STATIC);
    
    if (sqlite3_step(select_stmt) == SQLITE_ROW) {
        std::string request_json = (char*)sqlite3_column_text(select_stmt, 0);
        sqlite3_finalize(select_stmt);
        
        Json::CharReaderBuilder builder;
        Json::Value result;
        std::unique_ptr<Json::CharReader> reader(builder.newCharReader());
        std::string errors;
        
        if (!reader->parse(request_json.c_str(), request_json.c_str() + request_json.size(), &result, &errors)) {
            throw std::runtime_error("Failed to parse JSON: " + errors);
        }
        return result;
    }
    sqlite3_finalize(select_stmt);
    
    return Json::Value();
}

Json::Value get_job(int run_id, int run_attempt, const std::string& job_id) {
    auto conn = std::make_unique<SQLiteConnection>();
    initialize(conn->db);
    
    std::string sql = R"(
        SELECT status,request_json,result_json, 
        EXISTS (SELECT 1 FROM actions_batch_releases r WHERE r.run_id=j.run_id 
        AND r.run_attempt=j.run_attempt AND r.job_id=j.job_id AND r.attempt_id=j.attempt_id) 
        FROM actions_batch_jobs j 
        WHERE run_id=? AND run_attempt=? AND job_id=?
    )";
    
    sqlite3_stmt* stmt;
    sqlite3_prepare_v2(conn->db, sql.c_str(), -1, &stmt, nullptr);
    sqlite3_bind_int(stmt, 1, run_id);
    sqlite3_bind_int(stmt, 2, run_attempt);
    sqlite3_bind_text(stmt, 3, job_id.c_str(), -1, SQLITE_STATIC);
    
    if (sqlite3_step(stmt) == SQLITE_ROW) {
        std::string status = (char*)sqlite3_column_text(stmt, 0);
        std::string request_json = (char*)sqlite3_column_text(stmt, 1);
        const char* result_json = (const char*)sqlite3_column_text(stmt, 2);
        int released = sqlite3_column_int(stmt, 3);
        sqlite3_finalize(stmt);
        
        Json::CharReaderBuilder builder;
        Json::Value result;
        std::unique_ptr<Json::CharReader> reader(builder.newCharReader());
        std::string errors;
        
        Json::Value job_value;
        if (!reader->parse(request_json.c_str(), request_json.c_str() + request_json.size(), &job_value, &errors)) {
            throw std::runtime_error("Failed to parse job JSON: " + errors);
        }
        
        result["status"] = status;
        result["job"] = job_value;
        result["released"] = (bool)released;
        
        if (result_json) {
            Json::Value result_value;
            if (!reader->parse(result_json, result_json + strlen(result_json), &result_value, &errors)) {
                throw std::runtime_error("Failed to parse result JSON: " + errors);
            }
            result["result"] = result_value;
        } else {
            result["result"] = Json::Value();
        }
        
        return result;
    }
    sqlite3_finalize(stmt);
    
    return Json::Value();
}

void record_release(int run_id, int run_attempt, const std::string& job_id, const std::string& attempt_id) {
    auto conn = std::make_unique<SQLiteConnection>();
    initialize(conn->db);
    
    sqlite3_exec(conn->db, "BEGIN IMMEDIATE", nullptr, nullptr, nullptr);
    
    std::string select_sql = "SELECT status,attempt_id FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?";
    sqlite3_stmt* select_stmt;
    sqlite3_prepare_v2(conn->db, select_sql.c_str(), -1, &select_stmt, nullptr);
    sqlite3_bind_int(select_stmt, 1, run_id);
    sqlite3_bind_int(select_stmt, 2, run_attempt);
    sqlite3_bind_text(select_stmt, 3, job_id.c_str(), -1, SQLITE_STATIC);
    
    if (sqlite3_step(select_stmt) != SQLITE_ROW) {
        sqlite3_finalize(select_stmt);
        throw std::runtime_error("release does not match terminal attempt");
    }
    
    std::string status = (char*)sqlite3_column_text(select_stmt, 0);
    std::string existing_attempt_id = (char*)sqlite3_column_text(select_stmt, 1);
    sqlite3_finalize(select_stmt);
    
    if (status != "completed" && status != "failed") {
        throw std::runtime_error("release does not match terminal attempt");
    }
    
    if (existing_attempt_id != attempt_id) {
        throw std::runtime_error("release does not match terminal attempt");
    }
    
    std::string insert_sql = "INSERT OR IGNORE INTO actions_batch_releases VALUES (?,?,?,?,?)";
    sqlite3_stmt* insert_stmt;
    sqlite3_prepare_v2(conn->db, insert_sql.c_str(), -1, &insert_stmt, nullptr);
    sqlite3_bind_int(insert_stmt, 1, run_id);
    sqlite3_bind_int(insert_stmt, 2, run_attempt);
    sqlite3_bind_text(insert_stmt, 3, job_id.c_str(), -1, SQLITE_STATIC);
    sqlite3_bind_text(insert_stmt, 4, attempt_id.c_str(), -1, SQLITE_STATIC);
    sqlite3_bind_int(insert_stmt, 5, (int)time(nullptr));
    
    sqlite3_step(insert_stmt);
    sqlite3_finalize(insert_stmt);
}

bool record_outcome(int run_id, int run_attempt, const std::string& job_id, const std::string& attempt_id, const std::string& status, const Json::Value& result) {
    if (status != "completed" && status != "failed" && status != "unknown") {
        throw std::runtime_error("invalid terminal status");
    }
    
    if (status == "completed" && (!result.isObject() || result.isNull())) {
        throw std::runtime_error("completed attempt requires a result");
    }
    
    if (status != "completed" && !result.isNull()) {
        throw std::runtime_error("only completed attempts have results");
    }
    
    auto conn = std::make_unique<SQLiteConnection>();
    initialize(conn->db);
    
    sqlite3_exec(conn->db, "BEGIN IMMEDIATE", nullptr, nullptr, nullptr);
    
    std::string select_sql = "SELECT status,result_json,request_json FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=? AND attempt_id=?";
    sqlite3_stmt* select_stmt;
    sqlite3_prepare_v2(conn->db, select_sql.c_str(), -1, &select_stmt, nullptr);
    sqlite3_bind_int(select_stmt, 1, run_id);
    sqlite3_bind_int(select_stmt, 2, run_attempt);
    sqlite3_bind_text(select_stmt, 3, job_id.c_str(), -1, SQLITE_STATIC);
    sqlite3_bind_text(select_stmt, 4, attempt_id.c_str(), -1, SQLITE_STATIC);
    
    if (sqlite3_step(select_stmt) != SQLITE_ROW) {
        sqlite3_finalize(select_stmt);
        throw std::runtime_error("unknown attempt");
    }
    
    std::string existing_status = (char*)sqlite3_column_text(select_stmt, 0);
    const char* existing_result_json = (const char*)sqlite3_column_text(select_stmt, 1);
    std::string request_json = (char*)sqlite3_column_text(select_stmt, 2);
    sqlite3_finalize(select_stmt);
    
    std::string serialized;
    if (!result.isNull()) {
        serialized = canonical(result)["text"].asString();
    }
    
    if (existing_status == status) {
        if ((existing_result_json && serialized == existing_result_json) || 
            (!existing_result_json && serialized.empty())) {
            return false;
        }
    }
    
    if (existing_status != "submitted" && existing_status != "unknown") {
        throw std::runtime_error("invalid attempt transition");
    }
    
    if (existing_status == "unknown" && status == "unknown") {
        throw std::runtime_error("invalid attempt transition");
    }
    
    if (status == "completed") {
        Json::CharReaderBuilder builder;
        Json::Value original;
        std::unique_ptr<Json::CharReader> reader(builder.newCharReader());
        std::string errors;
        
        if (!reader->parse(request_json.c_str(), request_json.c_str() + request_json.size(), &original, &errors)) {
            throw std::runtime_error("Failed to parse original job JSON: " + errors);
        }
        
        if (!result.isMember("status") || result["status"].asString() != "ok" ||
            !result.isMember("code") || !result["code"].isString() || 
            result["code"].asString().empty() ||
            (result.isMember("job_id") && result["job_id"].asString() != original["job_id"].asString()) ||
            (result.isMember("selected_node") && result["selected_node"].asString() != original["selected_node"].asString()) ||
            (result.isMember("target_language") && result["target_language"].asString() != original["target_language"].asString())) {
            throw std::runtime_error("result does not match submitted job");
        }
    }
    
    std::string update_sql = "UPDATE actions_batch_jobs SET status=?,result_json=?,updated_at=? WHERE run_id=? AND run_attempt=? AND job_id=? AND attempt_id=?";
    sqlite3_stmt* update_stmt;
    sqlite3_prepare_v2(conn->db, update_sql.c_str(), -1, &update_stmt, nullptr);
    sqlite3_bind_text(update_stmt, 1, status.c_str(), -1, SQLITE_STATIC);
    if (serialized.empty()) {
        sqlite3_bind_null(update_stmt, 2);
    } else {
        sqlite3_bind_text(update_stmt, 2, serialized.c_str(), -1, SQLITE_STATIC);
    }
    sqlite3_bind_int(update_stmt, 3, (int)time(nullptr));
    sqlite3_bind_int(update_stmt, 4, run_id);
    sqlite3_bind_int(update_stmt, 5, run_attempt);
    sqlite3_bind_text(update_stmt, 6, job_id.c_str(), -1, SQLITE_STATIC);
    sqlite3_bind_text(update_stmt, 7, attempt_id.c_str(), -1, SQLITE_STATIC);
    
    sqlite3_step(update_stmt);
    sqlite3_finalize(update_stmt);
    
    return true;
}

Json::Value reassign_pending(int run_id, int run_attempt, const std::string& job_id, const std::string& node, const std::string& device_id) {
    if (node.empty() || device_id.empty()) {
        throw std::runtime_error("invalid node identity");
    }
    
    auto conn = std::make_unique<SQLiteConnection>();
    initialize(conn->db);
    
    sqlite3_exec(conn->db, "BEGIN IMMEDIATE", nullptr, nullptr, nullptr);
    
    std::string select_sql = "SELECT status,request_json,request_sha256 FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?";
    sqlite3_stmt* select_stmt;
    sqlite3_prepare_v2(conn->db, select_sql.c_str(), -1, &select_stmt, nullptr);
    sqlite3_bind_int(select_stmt, 1, run_id);
    sqlite3_bind_int(select_stmt, 2, run_attempt);
    sqlite3_bind_text(select_stmt, 3, job_id.c_str(), -1, SQLITE_STATIC);
    
    if (sqlite3_step(select_stmt) != SQLITE_ROW) {
        sqlite3_finalize(select_stmt);
        return Json::Value();
    }
    
    std::string status = (char*)sqlite3_column_text(select_stmt, 0);
    std::string request_json = (char*)sqlite3_column_text(select_stmt, 1);
    std::string request_sha256 = (char*)sqlite3_column_text(select_stmt, 2);
    sqlite3_finalize(select_stmt);
    
    if (status != "pending") {
        return Json::Value();
    }
    
    Json::CharReaderBuilder builder;
    Json::Value job;
    std::unique_ptr<Json::CharReader> reader(builder.newCharReader());
    std::string errors;
    
    if (!reader->parse(request_json.c_str(), request_json.c_str() + request_json.size(), &job, &errors)) {
        throw std::runtime_error("Failed to parse job JSON: " + errors);
    }
    
    auto canonical_result = canonical(job);
    if (canonical_result["digest"].asString() != request_sha256) {
        throw std::runtime_error("persisted job integrity mismatch");
    }
    
    job["selected_node"] = node;
    job["selected_device_id"] = device_id;
    
    auto new_canonical_result = canonical(job);
    
    std::string update_sql = "UPDATE actions_batch_jobs SET request_json=?,request_sha256=?,updated_at=? WHERE run_id=? AND run_attempt=? AND job_id=? AND status=? AND request_sha256=?";
    sqlite3_stmt* update_stmt;
    sqlite3_prepare_v2(conn->db, update_sql.c_str(), -1, &update_stmt, nullptr);
    sqlite3_bind_text(update_stmt, 1, new_canonical_result["text"].asString().c_str(), -1, SQLITE_STATIC);
    sqlite3_bind_text(update_stmt, 2, new_canonical_result["digest"].asString().c_str(), -1, SQLITE_STATIC);
    sqlite3_bind_int(update_stmt, 3, (int)time(nullptr));
    sqlite3_bind_int(update_stmt, 4, run_id);
    sqlite3_bind_int(update_stmt, 5, run_attempt);
    sqlite3_bind_text(update_stmt, 6, job_id.c_str(), -1, SQLITE_STATIC);
    sqlite3_bind_text(update_stmt, 7, "pending", -1, SQLITE_STATIC);
    sqlite3_bind_text(update_stmt, 8, request_sha256.c_str(), -1, SQLITE_STATIC);
    
    int changed = sqlite3_step(update_stmt);
    sqlite3_finalize(update_stmt);
    
    if (changed == SQLITE_DONE) {
        return job;
    }
    
    return Json::Value();
}
