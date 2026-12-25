#include "sqlhelp.h"
static int on_row(void *arg, int n, char **vals, char **names) { (void)arg; (void)n; put(1, names[1]); put(1, "="); put(1, vals[1]); put(1, ";"); return 0; }
void _start(void) {
    sqlite3 *db = 0;
    if (sqlite3_open("kodex_test.db", &db) != SQLITE_OK) { put(1, "open failed\n"); proc_exit(2); }
    char *err = 0;
    if (sqlite3_exec(db, "DROP TABLE IF EXISTS people; CREATE TABLE people(id INTEGER PRIMARY KEY, name TEXT, score REAL);"
                         "INSERT INTO people(name,score) VALUES('Ada',9.5),('Linus',7.25);", 0, 0, &err) != SQLITE_OK) { put(1, "exec failed\n"); proc_exit(3); }
    sqlite3_stmt *st = 0;
    if (sqlite3_prepare_v2(db, "INSERT INTO people(name,score) VALUES(?,?)", -1, &st, 0) != SQLITE_OK) proc_exit(4);
    sqlite3_bind_text(st, 1, "Grace", -1, SQLITE_TRANSIENT);
    sqlite3_bind_double(st, 2, 8.0);
    if (sqlite3_step(st) != SQLITE_DONE) proc_exit(5);
    sqlite3_finalize(st);
    put(1, "changes="); putnum(sqlite3_changes(db)); put(1, " rowid="); putnum(sqlite3_last_insert_rowid(db)); put(1, "\n");
    sqlite3_prepare_v2(db, "SELECT COUNT(*), MAX(score) FROM people", -1, &st, 0);
    if (sqlite3_step(st) == SQLITE_ROW) { put(1, "rows="); putnum(sqlite3_column_int(st, 0)); put(1, " max*100="); putnum((long long)(sqlite3_column_double(st, 1) * 100)); put(1, "\n"); }
    sqlite3_finalize(st);
    sqlite3_exec(db, "SELECT id, name FROM people ORDER BY id", on_row, 0, &err); put(1, "\n");
    if (sqlite3_prepare_v2(db, "SELEC bogus", -1, &st, 0) != SQLITE_OK) { put(1, "err:"); put(1, sqlite3_errmsg(db)); put(1, "\n"); }
    sqlite3_close(db);
    put(1, "write done\n");
}
