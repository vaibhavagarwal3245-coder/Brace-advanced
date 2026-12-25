#include "sqlhelp.h"
/* A hostile or buggy program hands out-of-range pointers to the SQL host functions. */
void _start(void) {
    int db = __kodex_sql_open("kodex_test.db");
    int rc1 = __kodex_sql_prepare(db, (const char *)0x7ffffff0, (int *)0x7ffffff0, (int *)0x7ffffff4);
    int rc2 = __kodex_sql_open((const char *)0x7ffffff0);          /* bad name pointer: falls back, must not crash */
    int rc3 = __kodex_sql_errmsg(db, (char *)0x7ffffff0, 64);       /* bad buffer: nothing written */
    int rc4 = __kodex_sql_column_text(999, 0, (char *)0x7ffffff0, 64);
    int rc5 = __kodex_sql_step(12345);                              /* unknown handle */
    put(1, "bad prepare="); putnum(rc1); put(1, " bad step="); putnum(rc5); put(1, " survived\n");
    (void)rc2; (void)rc3; (void)rc4;
}
