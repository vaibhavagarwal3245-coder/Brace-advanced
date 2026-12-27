// WasmRunner.c – embeds WAMR (interpreter only) to execute WASI programs.
// This file is compiled twice. Xcode builds it against the fast interpreter. scripts/build_wamr.sh builds it
// again with ATHARV_EH_ENGINE against the classic interpreter, the only one in WAMR with exception handling,
// and keeps that copy's symbols private apart from the two atharv_eh_* entry points.
#ifdef ATHARV_EH_ENGINE
#define atharv_wasm_run atharv_eh_wasm_run
#define atharv_wasm_request_stop atharv_eh_wasm_request_stop
#define atharv_wasm_runtime_name atharv_eh_wasm_runtime_name
#define atharv_sqlite_enable_dqs atharv_eh_sqlite_enable_dqs
#endif
#include "WasmRunner.h"
#include "BraceHost.h"

#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include <sqlite3.h>

#include "wasm_export.h"

static pthread_mutex_t g_lock = PTHREAD_MUTEX_INITIALIZER;
static bool g_runtime_ready = false;
static wasm_module_inst_t g_active_instance = NULL;
/* Per-invocation stop flag. Always cleared at the start of atharv_wasm_run so a
 * prior Stop cannot cancel an unrelated later program. */
static volatile int g_stop_requested = 0;

static void put_error(char *error, size_t capacity, const char *prefix, const char *detail) {
    if (error && capacity > 0) {
        snprintf(error, capacity, "%s%s%s", prefix ? prefix : "",
                 (prefix && detail) ? ": " : "", detail ? detail : "");
    }
}


/* ------------------------------------------------------------------------------------------------
 * SQL connector for C/C++ programs.
 *
 * Programs run as WebAssembly, so they cannot link SQLite themselves. Instead the app's own SQLite
 * engine is exposed through a small set of host functions (import module "kodex_sql"); the
 * <sqlite3.h> that Kodex puts on the include path wraps them in the familiar sqlite3_* API.
 * Databases are plain SQLite files inside the project folder, so Python's sqlite3 module opens the
 * very same file. Every handle belongs to one run and is closed when that run ends (also on Stop).
 * Guest pointers are always validated before use.
 * ---------------------------------------------------------------------------------------------- */
#define KSQL_MAX_DB 8
#define KSQL_MAX_STMT 128

typedef struct {
    char dir[1024];
    sqlite3 *db[KSQL_MAX_DB];
    sqlite3_stmt *stmt[KSQL_MAX_STMT];
    int stmt_db[KSQL_MAX_STMT];
} KSQLContext;

static KSQLContext *ksql_create(const char *dir) {
    KSQLContext *ctx = (KSQLContext *)calloc(1, sizeof *ctx);
    if (ctx) snprintf(ctx->dir, sizeof ctx->dir, "%s", dir ? dir : ".");
    return ctx;
}

static void ksql_destroy(KSQLContext *ctx) {
    if (!ctx) return;
    for (int i = 0; i < KSQL_MAX_STMT; i++) if (ctx->stmt[i]) sqlite3_finalize(ctx->stmt[i]);
    for (int i = 0; i < KSQL_MAX_DB; i++) if (ctx->db[i]) sqlite3_close(ctx->db[i]);
    free(ctx);
}

static KSQLContext *ksql_ctx(wasm_exec_env_t env) {
    return (KSQLContext *)wasm_runtime_get_custom_data(wasm_runtime_get_module_inst(env));
}
static void *ksql_ptr(wasm_exec_env_t env, uint32_t offset, uint32_t size) {
    wasm_module_inst_t inst = wasm_runtime_get_module_inst(env);
    if (offset == 0 || !wasm_runtime_validate_app_addr(inst, offset, size ? size : 1)) return NULL;
    return wasm_runtime_addr_app_to_native(inst, offset);
}
static const char *ksql_str(wasm_exec_env_t env, uint32_t offset) {
    wasm_module_inst_t inst = wasm_runtime_get_module_inst(env);
    if (offset == 0 || !wasm_runtime_validate_app_str_addr(inst, offset)) return NULL;
    return (const char *)wasm_runtime_addr_app_to_native(inst, offset);
}
static sqlite3 *ksql_db(KSQLContext *ctx, int32_t handle) {
    return (ctx && handle >= 1 && handle <= KSQL_MAX_DB) ? ctx->db[handle - 1] : NULL;
}
static sqlite3_stmt *ksql_stmt(KSQLContext *ctx, int32_t handle) {
    return (ctx && handle >= 1 && handle <= KSQL_MAX_STMT) ? ctx->stmt[handle - 1] : NULL;
}
/* Copies `text` into guest memory (always NUL-terminated); returns the full length of `text`. */
static int32_t ksql_copy_out(wasm_exec_env_t env, const char *text, uint32_t buf, uint32_t cap) {
    size_t length = text ? strlen(text) : 0;
    char *dst = (cap > 0) ? (char *)ksql_ptr(env, buf, cap) : NULL;
    if (dst) {
        size_t n = length < cap - 1 ? length : cap - 1;
        if (n) memcpy(dst, text, n);
        dst[n] = '\0';
    }
    return (int32_t)length;
}

/* name: bare file name inside the project folder ("" = ATHARV.sqlite). Returns handle or -1. */
void atharv_sqlite_enable_dqs(void *db) {
    sqlite3_db_config((sqlite3 *)db, SQLITE_DBCONFIG_DQS_DML, 1, (int *)0);
    sqlite3_db_config((sqlite3 *)db, SQLITE_DBCONFIG_DQS_DDL, 1, (int *)0);
}

static int32_t ksql_open(wasm_exec_env_t env, uint32_t name_off) {
    KSQLContext *ctx = ksql_ctx(env);
    const char *name = ksql_str(env, name_off);
    if (!ctx) return -1;
    char file[256];
    size_t n = 0;
    bool valid = name != NULL;
    for (const char *c = name; valid && *c; c++) {
        bool ok = (*c >= 'a' && *c <= 'z') || (*c >= 'A' && *c <= 'Z') || (*c >= '0' && *c <= '9')
                  || *c == '.' || *c == '_' || *c == '-';
        if (!ok || n + 1 >= sizeof file) valid = false; else file[n++] = *c;
    }
    file[n] = '\0';
    if (!valid || n == 0 || file[0] == '.') snprintf(file, sizeof file, "ATHARV.sqlite");
    char path[1400];
    snprintf(path, sizeof path, "%s/%s", ctx->dir, file);
    for (int i = 0; i < KSQL_MAX_DB; i++) {
        if (ctx->db[i]) continue;
        sqlite3 *db = NULL;
        if (sqlite3_open_v2(path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, NULL) != SQLITE_OK) {
            if (db) sqlite3_close(db);
            return -1;
        }
        sqlite3_busy_timeout(db, 3000);
        atharv_sqlite_enable_dqs(db);
        ctx->db[i] = db;
        return i + 1;
    }
    return -1;
}

static int32_t ksql_close(wasm_exec_env_t env, int32_t handle) {
    KSQLContext *ctx = ksql_ctx(env);
    sqlite3 *db = ksql_db(ctx, handle);
    if (!db) return SQLITE_MISUSE;
    for (int i = 0; i < KSQL_MAX_STMT; i++) {
        if (ctx->stmt[i] && ctx->stmt_db[i] == handle) { sqlite3_finalize(ctx->stmt[i]); ctx->stmt[i] = NULL; }
    }
    sqlite3_close(db);
    ctx->db[handle - 1] = NULL;
    return SQLITE_OK;
}

/* Prepares the first statement of `sql`; *stmt_out gets its handle (0 for blank/comment-only text)
 * and *consumed the number of bytes used, so the guest can loop over a multi-statement script. */
static int32_t ksql_prepare(wasm_exec_env_t env, int32_t handle, uint32_t sql_off, uint32_t stmt_out, uint32_t consumed_out) {
    KSQLContext *ctx = ksql_ctx(env);
    sqlite3 *db = ksql_db(ctx, handle);
    const char *sql = ksql_str(env, sql_off);
    int32_t *out = (int32_t *)ksql_ptr(env, stmt_out, 4);
    int32_t *used = (int32_t *)ksql_ptr(env, consumed_out, 4);
    if (!db || !sql || !out || !used) return SQLITE_MISUSE;
    *out = 0; *used = 0;
    sqlite3_stmt *st = NULL;
    const char *tail = NULL;
    int rc = sqlite3_prepare_v2(db, sql, -1, &st, &tail);
    if (tail) *used = (int32_t)(tail - sql);
    if (rc != SQLITE_OK) return rc;
    if (!st) return SQLITE_OK;
    for (int i = 0; i < KSQL_MAX_STMT; i++) {
        if (!ctx->stmt[i]) { ctx->stmt[i] = st; ctx->stmt_db[i] = handle; *out = i + 1; return SQLITE_OK; }
    }
    sqlite3_finalize(st);
    return SQLITE_NOMEM;
}

static int32_t ksql_step(wasm_exec_env_t env, int32_t h) { sqlite3_stmt *s = ksql_stmt(ksql_ctx(env), h); return s ? sqlite3_step(s) : SQLITE_MISUSE; }
static int32_t ksql_reset(wasm_exec_env_t env, int32_t h) { sqlite3_stmt *s = ksql_stmt(ksql_ctx(env), h); return s ? sqlite3_reset(s) : SQLITE_MISUSE; }
static int32_t ksql_finalize(wasm_exec_env_t env, int32_t h) {
    KSQLContext *ctx = ksql_ctx(env);
    sqlite3_stmt *s = ksql_stmt(ctx, h);
    if (!s) return SQLITE_OK;
    ctx->stmt[h - 1] = NULL;
    return sqlite3_finalize(s);
}
static int32_t ksql_clear_bindings(wasm_exec_env_t env, int32_t h) { sqlite3_stmt *s = ksql_stmt(ksql_ctx(env), h); return s ? sqlite3_clear_bindings(s) : SQLITE_MISUSE; }
static int32_t ksql_column_count(wasm_exec_env_t env, int32_t h) { sqlite3_stmt *s = ksql_stmt(ksql_ctx(env), h); return s ? sqlite3_column_count(s) : 0; }
static int32_t ksql_column_type(wasm_exec_env_t env, int32_t h, int32_t c) { sqlite3_stmt *s = ksql_stmt(ksql_ctx(env), h); return s ? sqlite3_column_type(s, c) : SQLITE_NULL; }
static int32_t ksql_column_int(wasm_exec_env_t env, int32_t h, int32_t c) { sqlite3_stmt *s = ksql_stmt(ksql_ctx(env), h); return s ? sqlite3_column_int(s, c) : 0; }
static int64_t ksql_column_int64(wasm_exec_env_t env, int32_t h, int32_t c) { sqlite3_stmt *s = ksql_stmt(ksql_ctx(env), h); return s ? sqlite3_column_int64(s, c) : 0; }
static double ksql_column_double(wasm_exec_env_t env, int32_t h, int32_t c) { sqlite3_stmt *s = ksql_stmt(ksql_ctx(env), h); return s ? sqlite3_column_double(s, c) : 0; }
static int32_t ksql_column_bytes(wasm_exec_env_t env, int32_t h, int32_t c) { sqlite3_stmt *s = ksql_stmt(ksql_ctx(env), h); return s ? sqlite3_column_bytes(s, c) : 0; }
static int32_t ksql_column_text(wasm_exec_env_t env, int32_t h, int32_t c, uint32_t buf, uint32_t cap) {
    sqlite3_stmt *s = ksql_stmt(ksql_ctx(env), h);
    return s ? ksql_copy_out(env, (const char *)sqlite3_column_text(s, c), buf, cap) : 0;
}
static int32_t ksql_column_name(wasm_exec_env_t env, int32_t h, int32_t c, uint32_t buf, uint32_t cap) {
    sqlite3_stmt *s = ksql_stmt(ksql_ctx(env), h);
    return s ? ksql_copy_out(env, sqlite3_column_name(s, c), buf, cap) : 0;
}
static int32_t ksql_bind_int64(wasm_exec_env_t env, int32_t h, int32_t i, int64_t v) { sqlite3_stmt *s = ksql_stmt(ksql_ctx(env), h); return s ? sqlite3_bind_int64(s, i, v) : SQLITE_MISUSE; }
static int32_t ksql_bind_double(wasm_exec_env_t env, int32_t h, int32_t i, double v) { sqlite3_stmt *s = ksql_stmt(ksql_ctx(env), h); return s ? sqlite3_bind_double(s, i, v) : SQLITE_MISUSE; }
static int32_t ksql_bind_null(wasm_exec_env_t env, int32_t h, int32_t i) { sqlite3_stmt *s = ksql_stmt(ksql_ctx(env), h); return s ? sqlite3_bind_null(s, i) : SQLITE_MISUSE; }
static int32_t ksql_bind_text(wasm_exec_env_t env, int32_t h, int32_t i, uint32_t text, int32_t len) {
    sqlite3_stmt *s = ksql_stmt(ksql_ctx(env), h);
    const char *p = len > 0 ? (const char *)ksql_ptr(env, text, (uint32_t)len) : "";
    if (!s || !p) return SQLITE_MISUSE;
    return sqlite3_bind_text(s, i, p, len > 0 ? len : 0, SQLITE_TRANSIENT);
}
static int32_t ksql_bind_parameter_count(wasm_exec_env_t env, int32_t h) { sqlite3_stmt *s = ksql_stmt(ksql_ctx(env), h); return s ? sqlite3_bind_parameter_count(s) : 0; }
static int32_t ksql_errmsg(wasm_exec_env_t env, int32_t h, uint32_t buf, uint32_t cap) {
    sqlite3 *db = ksql_db(ksql_ctx(env), h);
    return ksql_copy_out(env, db ? sqlite3_errmsg(db) : "invalid database handle", buf, cap);
}
static int32_t ksql_errcode(wasm_exec_env_t env, int32_t h) { sqlite3 *db = ksql_db(ksql_ctx(env), h); return db ? sqlite3_errcode(db) : SQLITE_MISUSE; }
static int32_t ksql_changes(wasm_exec_env_t env, int32_t h) { sqlite3 *db = ksql_db(ksql_ctx(env), h); return db ? sqlite3_changes(db) : 0; }
static int64_t ksql_last_insert_rowid(wasm_exec_env_t env, int32_t h) { sqlite3 *db = ksql_db(ksql_ctx(env), h); return db ? sqlite3_last_insert_rowid(db) : 0; }

static NativeSymbol g_ksql_symbols[] = {
    { "open", ksql_open, "(i)i", NULL },
    { "close", ksql_close, "(i)i", NULL },
    { "prepare", ksql_prepare, "(iiii)i", NULL },
    { "step", ksql_step, "(i)i", NULL },
    { "reset", ksql_reset, "(i)i", NULL },
    { "finalize", ksql_finalize, "(i)i", NULL },
    { "clear_bindings", ksql_clear_bindings, "(i)i", NULL },
    { "column_count", ksql_column_count, "(i)i", NULL },
    { "column_type", ksql_column_type, "(ii)i", NULL },
    { "column_int", ksql_column_int, "(ii)i", NULL },
    { "column_int64", ksql_column_int64, "(ii)I", NULL },
    { "column_double", ksql_column_double, "(ii)F", NULL },
    { "column_bytes", ksql_column_bytes, "(ii)i", NULL },
    { "column_text", ksql_column_text, "(iiii)i", NULL },
    { "column_name", ksql_column_name, "(iiii)i", NULL },
    { "bind_int64", ksql_bind_int64, "(iiI)i", NULL },
    { "bind_double", ksql_bind_double, "(iiF)i", NULL },
    { "bind_null", ksql_bind_null, "(ii)i", NULL },
    { "bind_text", ksql_bind_text, "(iiii)i", NULL },
    { "bind_parameter_count", ksql_bind_parameter_count, "(i)i", NULL },
    { "errmsg", ksql_errmsg, "(iii)i", NULL },
    { "errcode", ksql_errcode, "(i)i", NULL },
    { "changes", ksql_changes, "(i)i", NULL },
    { "last_insert_rowid", ksql_last_insert_rowid, "(i)I", NULL },
};

static bool ksql_register(void) {
    return wasm_runtime_register_natives("kodex_sql", g_ksql_symbols,
                                         (uint32_t)(sizeof g_ksql_symbols / sizeof g_ksql_symbols[0]));
}

static char g_init_log[1024];

/// Initialises WAMR once. WAMR reports why it fails by printing to stdout/stderr, so those
/// descriptors are redirected into a pipe during init and the text is attached to the error.
static bool ensure_runtime(char *error, size_t capacity) {
    pthread_mutex_lock(&g_lock);
    if (!g_runtime_ready) {
        int fds[2] = { -1, -1 };
        int saved_out = -1, saved_err = -1;
        bool captured = (pipe(fds) == 0);
        if (captured) {
            fcntl(fds[0], F_SETFL, O_NONBLOCK);
            fflush(stdout);
            fflush(stderr);
            saved_out = dup(1);
            saved_err = dup(2);
            dup2(fds[1], 1);
            dup2(fds[1], 2);
        }

        RuntimeInitArgs init;
        memset(&init, 0, sizeof init);
        init.mem_alloc_type = Alloc_With_System_Allocator;
        init.running_mode = 1;   /* Mode_Interp: be explicit instead of relying on 0 = default */
        bool ok = wasm_runtime_full_init(&init);
#ifndef ATHARV_EH_ENGINE
        if (ok) wasm_runtime_set_max_thread_num(16);   /* default is 4 per program */
#endif
        if (ok && !ksql_register()) { ok = false; printf("could not register the SQL host functions\n"); }

        if (ok && !brace_host_register()) { ok = false; printf("could not register the display host functions\n"); }

        if (captured) {
            fflush(stdout);
            fflush(stderr);
            dup2(saved_out, 1);
            dup2(saved_err, 2);
            close(saved_out);
            close(saved_err);
            close(fds[1]);
            ssize_t n = read(fds[0], g_init_log, sizeof g_init_log - 1);
            g_init_log[n > 0 ? n : 0] = '\0';
            close(fds[0]);
        }
        g_runtime_ready = ok;
    }
    bool ready = g_runtime_ready;
    pthread_mutex_unlock(&g_lock);
    if (!ready) {
        put_error(error, capacity, "WAMR runtime initialisation failed",
                  g_init_log[0] ? g_init_log : "(WAMR printed no message)");
    }
    return ready;
}

static int dup_fd(int fd) {
    int copy = fcntl(fd, F_DUPFD_CLOEXEC, 3);
    return copy;
}

static void close_if_open(int fd) {
    if (fd >= 0 && fcntl(fd, F_GETFD) != -1) close(fd);
}

#if defined(ATHARV_HAS_EH_ENGINE) && !defined(ATHARV_EH_ENGINE)
int atharv_eh_wasm_run(const uint8_t *, size_t, const char *, int, int, int, uint32_t, char *, size_t, int *);
void atharv_eh_wasm_request_stop(void);

/* Only a module built with exceptions has a tag section (id 13). */
static bool uses_exceptions(const uint8_t *wasm, size_t size) {
    size_t at = 8;
    while (wasm && at < size) {
        uint8_t id = wasm[at++];
        uint64_t length = 0;
        for (unsigned shift = 0; at < size && shift < 35; shift += 7) {
            uint8_t byte = wasm[at++];
            length |= (uint64_t)(byte & 0x7f) << shift;
            if (!(byte & 0x80)) break;
        }
        if (id == 13) return true;
        if (length > size - at) break;
        at += (size_t)length;
    }
    return false;
}
#endif

int atharv_wasm_run(const uint8_t *wasm, size_t wasm_size, const char *host_dir,
                    int stdin_fd, int stdout_fd, int stderr_fd, uint32_t stack_bytes,
                    char *error, size_t error_capacity, int *exit_code) {
#if defined(ATHARV_HAS_EH_ENGINE) && !defined(ATHARV_EH_ENGINE)
    if (uses_exceptions(wasm, wasm_size))
        return atharv_eh_wasm_run(wasm, wasm_size, host_dir, stdin_fd, stdout_fd, stderr_fd, stack_bytes,
                                  error, error_capacity, exit_code);
#endif
    if (exit_code) *exit_code = -1;
    if (!wasm || wasm_size == 0) {
        put_error(error, error_capacity, "Empty WebAssembly module", NULL);
        return ATHARV_WASM_LOAD_ERROR;
    }
    if (!ensure_runtime(error, error_capacity)) return ATHARV_WASM_LOAD_ERROR;

    g_stop_requested = 0;
    brace_host_reset_events();
    char detail[256] = "";
    /* WAMR requires this on every thread that was not created by WAMR itself. */
    bool thread_env_ready = wasm_runtime_init_thread_env();
    if (!thread_env_ready) {
        put_error(error, error_capacity, "Could not initialise the WAMR thread environment", NULL);
        return ATHARV_WASM_LOAD_ERROR;
    }
    int result = ATHARV_WASM_LOAD_ERROR;

    // WAMR keeps pointers into the buffer while the module is loaded.
    uint8_t *image = (uint8_t *)malloc(wasm_size);
    if (!image) {
        put_error(error, error_capacity, "Out of memory copying module", NULL);
        return ATHARV_WASM_LOAD_ERROR;
    }
    memcpy(image, wasm, wasm_size);

    int in_copy = dup_fd(stdin_fd), out_copy = dup_fd(stdout_fd), err_copy = dup_fd(stderr_fd);
    wasm_module_t module = NULL;
    wasm_module_inst_t instance = NULL;
    KSQLContext *ksql = NULL;

    if (in_copy < 0 || out_copy < 0 || err_copy < 0) {
        put_error(error, error_capacity, "Could not duplicate stdio descriptors", strerror(errno));
        goto cleanup;
    }

    module = wasm_runtime_load(image, (uint32_t)wasm_size, detail, sizeof detail);
    if (!module) {
        put_error(error, error_capacity, "Invalid WebAssembly module", detail);
        goto cleanup;
    }

    char map_root[1100], map_cwd[1100];
    snprintf(map_root, sizeof map_root, "/::%s", host_dir);
    snprintf(map_cwd, sizeof map_cwd, ".::%s", host_dir);
    const char *map_dirs[] = { map_root, map_cwd };
    char program_name[] = "main";
    char *argv[] = { program_name };
    wasm_runtime_set_wasi_args_ex(module, NULL, 0, map_dirs, 2, NULL, 0, argv, 1,
                                  (int64_t)in_copy, (int64_t)out_copy, (int64_t)err_copy);

    instance = wasm_runtime_instantiate(module, stack_bytes ? stack_bytes : 2u * 1024 * 1024,
                                        0, detail, sizeof detail);
    if (!instance) {
        put_error(error, error_capacity, "Could not start program", detail);
        goto cleanup;
    }

    ksql = ksql_create(host_dir);
    if (ksql) wasm_runtime_set_custom_data(instance, ksql);

    pthread_mutex_lock(&g_lock);
    g_active_instance = instance;
    int stop_early = g_stop_requested;
    pthread_mutex_unlock(&g_lock);

    bool ok = !stop_early && wasm_application_execute_main(instance, 1, argv);
    (void)ok;

    pthread_mutex_lock(&g_lock);
    g_active_instance = NULL;
    pthread_mutex_unlock(&g_lock);

    const char *exception = wasm_runtime_get_exception(instance);
    if (g_stop_requested) {
        result = ATHARV_WASM_STOPPED;
        if (exit_code) *exit_code = 130;
    } else if (exception && strstr(exception, "wasi proc exit") == NULL) {
        result = ATHARV_WASM_TRAP;
        put_error(error, error_capacity, "Runtime error", exception);
        if (exit_code) *exit_code = 134;
    } else {
        // WAMR 2.x clears the "wasi proc exit" exception inside wasm_application_execute_main and
        // reports success, so the exit() status must always be read from the WASI context.
        result = ATHARV_WASM_OK;
        if (exit_code) *exit_code = (int)wasm_runtime_get_wasi_exit_code(instance);
    }

cleanup:
    ksql_destroy(ksql);   /* closes every database/statement the program left open */
    if (instance) wasm_runtime_deinstantiate(instance);
    if (module) wasm_runtime_unload(module);
    free(image);
    wasm_runtime_destroy_thread_env();
    close_if_open(in_copy);
    close_if_open(out_copy);
    close_if_open(err_copy);
    return result;
}

void atharv_wasm_request_stop(void) {
    pthread_mutex_lock(&g_lock);
    g_stop_requested = 1;
    if (g_active_instance) wasm_runtime_terminate(g_active_instance);
    pthread_mutex_unlock(&g_lock);
#if defined(ATHARV_HAS_EH_ENGINE) && !defined(ATHARV_EH_ENGINE)
    atharv_eh_wasm_request_stop();
#endif
}

const char *atharv_wasm_runtime_name(void) { return "WAMR (interpreter, WASI)"; }
