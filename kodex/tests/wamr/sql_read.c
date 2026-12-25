#include "sqlhelp.h"
void _start(void) {
    sqlite3 *db = 0; sqlite3_stmt *st = 0;
    if (sqlite3_open("kodex_test.db", &db) != SQLITE_OK) proc_exit(2);
    if (sqlite3_prepare_v2(db, "SELECT name FROM people ORDER BY id", -1, &st, 0) != SQLITE_OK) { put(1, "prepare failed: "); put(1, sqlite3_errmsg(db)); proc_exit(3); }
    int n = 0; put(1, "names:");
    while (sqlite3_step(st) == SQLITE_ROW) { n++; put(1, (const char *)sqlite3_column_text(st, 0)); put(1, ","); }
    put(1, " count="); putnum(n); put(1, "\n");
    /* leave the statement and database open on purpose: the host must clean up when the run ends */
}
