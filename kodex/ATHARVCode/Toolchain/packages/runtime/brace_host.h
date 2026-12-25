/* Raw host imports of the Brace display/terminal bridge (module "brace"). */
#ifndef BRACE_HOST_H
#define BRACE_HOST_H
#ifdef __cplusplus
extern "C" {
#endif
#define BRACE_IMPORT(n) __attribute__((__import_module__("brace"), __import_name__(n)))
BRACE_IMPORT("gfx_open") void brace_gfx_open(int w, int h, const char *title);
BRACE_IMPORT("gfx_present") void brace_gfx_present(const void *rgba, int w, int h);
BRACE_IMPORT("poll_event") int brace_poll_event(int *ev8);
BRACE_IMPORT("term_raw") void brace_term_raw(int raw);
#ifdef __cplusplus
}
#endif
#endif
