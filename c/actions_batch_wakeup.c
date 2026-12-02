// abstraction-provenance: {"artifact_sha256": "39c14e9ed5651a816ca782d2e143dac2d2d4020736bf0909c1e1ab361ef84a2e", "source_sha256": "adf9a4091a19615b849b1c683d30174e607981f4fc0b5a5274e9dafd064e4643", "target_language": "c"}
// actions_batch_wakeup.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_batch_wakeup.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sqlite3.h>
#include <unistd.h>
#include <sys/wait.h>

// Mocking the github_actions_inbox and github_result_outbox modules
// In a real implementation, these would be proper libraries or re-implementations

typedef struct {
    char *run_id;
    int run_attempt;
} ActionRequest;

// Mock discovery function - returns array of ActionRequest
ActionRequest* discover(const char* token, int* count) {
    // This is a placeholder - actual implementation would query GitHub API
    *count = 0;
    return NULL;
}

// Database connection structure
typedef struct {
    sqlite3* db;
} DBConnection;

// Connect to observation queue database
DBConnection* connect_db() {
    DBConnection* conn = malloc(sizeof(DBConnection));
    if (sqlite3_open("/path/to/database.db", &conn->db) != SQLITE_OK) {
        free(conn);
        return NULL;
    }
    return conn;
}

void close_db(DBConnection* conn) {
    if (conn) {
        sqlite3_close(conn->db);
        free(conn);
    }
}

// Initialize result outbox table
void initialize_result_outbox(DBConnection* conn) {
    // Create table if it doesn't exist
    const char* sql = "CREATE TABLE IF NOT EXISTS actions_result_outbox ("
                      "run_id TEXT, run_attempt INTEGER, status_confirmed INTEGER);";
    sqlite3_exec(conn->db, sql, 0, 0, 0);
}

// Check if request is pending (not delivered)
int is_pending(DBConnection* conn, const char* run_id, int run_attempt) {
    sqlite3_stmt* stmt;
    const char* sql = "SELECT 1 FROM actions_result_outbox WHERE run_id=? AND run_attempt=? AND status_confirmed=1";
    
    if (sqlite3_prepare_v2(conn->db, sql, -1, &stmt, NULL) != SQLITE_OK) {
        return 1; // Assume pending if error
    }
    
    sqlite3_bind_text(stmt, 1, run_id, -1, SQLITE_STATIC);
    sqlite3_bind_int(stmt, 2, run_attempt);
    
    int result = (sqlite3_step(stmt) != SQLITE_ROW);
    sqlite3_finalize(stmt);
    
    return result;
}

// Get pending requests from discovered requests
ActionRequest* get_pending_requests(const char* token, int* pending_count) {
    int discovered_count;
    ActionRequest* discovered = discover(token, &discovered_count);
    
    if (!discovered || discovered_count == 0) {
        *pending_count = 0;
        return NULL;
    }
    
    DBConnection* conn = connect_db();
    if (!conn) {
        *pending_count = discovered_count;
        return discovered;
    }
    
    initialize_result_outbox(conn);
    
    ActionRequest* pending = malloc(discovered_count * sizeof(ActionRequest));
    int count = 0;
    
    for (int i = 0; i < discovered_count; i++) {
        if (is_pending(conn, discovered[i].run_id, discovered[i].run_attempt)) {
            pending[count].run_id = strdup(discovered[i].run_id);
            pending[count].run_attempt = discovered[i].run_attempt;
            count++;
        }
    }
    
    close_db(conn);
    *pending_count = count;
    
    // Free original discovered array
    for (int i = 0; i < discovered_count; i++) {
        free(discovered[i].run_id);
    }
    free(discovered);
    
    return pending;
}

// Wake up the observer service
const char* wake_observer() {
    pid_t pid = fork();
    
    if (pid == 0) {
        // Child process
        execlp("systemctl", "systemctl", "--user", "start", "--no-block", 
               "openclaw-actions-batch-observer.service", NULL);
        exit(1); // If exec fails
    } else if (pid > 0) {
        // Parent process
        int status;
        waitpid(pid, &status, 0);
        
        if (WIFEXITED(status) && WEXITSTATUS(status) == 0) {
            return "requested";
        } else {
            return NULL; // Will cause runtime error
        }
    } else {
        return NULL; // Fork failed
    }
}

// Main wake function
const char* wake(const char* token) {
    int pending_count;
    ActionRequest* requests = get_pending_requests(token, &pending_count);
    
    if (!requests || pending_count == 0) {
        // Free allocated memory
        if (requests) {
            for (int i = 0; i < pending_count; i++) {
                free(requests[i].run_id);
            }
            free(requests);
        }
        return "not_needed";
    }
    
    const char* result = wake_observer();
    
    // Free allocated memory
    for (int i = 0; i < pending_count; i++) {
        free(requests[i].run_id);
    }
    free(requests);
    
    if (!result) {
        fprintf(stderr, "observer_wakeup_failed\n");
        exit(1);
    }
    
    return result;
}
