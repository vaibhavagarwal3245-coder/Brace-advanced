// WAMR host functions (import module "brace").
#include "BraceHost.h"
#include <stddef.h>
#include "wasm_export.h"
extern BraceDisplay brace_display;

static void gfx_open(wasm_exec_env_t env, int32_t w, int32_t h, const char *title) { (void)env; if (brace_display.open) brace_display.open(brace_display.ctx, w, h, title); }
/* "*~" signature: WAMR validates that pointer + byte length lies inside guest memory. */
static void gfx_present(wasm_exec_env_t env, const uint8_t *px, uint32_t w, uint32_t h) {
    wasm_module_inst_t inst = wasm_runtime_get_module_inst(env);
    if (!w || !h || w > 2048 || h > 2048 || !wasm_runtime_validate_native_addr(inst, (void *)px, (uint64_t)w * h * 4)) return;
    if (brace_display.frame) brace_display.frame(brace_display.ctx, px, (int)w, (int)h);
}
static int32_t poll_event(wasm_exec_env_t env, int32_t *out) {
    wasm_module_inst_t inst = wasm_runtime_get_module_inst(env);
    if (!wasm_runtime_validate_native_addr(inst, out, 32)) return 0;
    return brace_host_next_event(out);
}
static void term_raw(wasm_exec_env_t env, int32_t raw) { (void)env; if (brace_display.term_raw) brace_display.term_raw(brace_display.ctx, raw); }

static NativeSymbol symbols[] = {
    { "gfx_open", (void *)gfx_open, "(ii$)", NULL },
    { "gfx_present", (void *)gfx_present, "(*ii)", NULL },
    { "poll_event", (void *)poll_event, "(*)i", NULL },
    { "term_raw", (void *)term_raw, "(i)", NULL },
};
bool brace_host_register(void) { return wasm_runtime_register_natives("brace", symbols, sizeof symbols / sizeof symbols[0]); }
