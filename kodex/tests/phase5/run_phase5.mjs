// Usage: node run_phase5.mjs <host-binary>. Builds through the app's host.js and project.js, runs on WasmRunner.c.
import { buildApp, runWasm } from '../phase3/app.mjs';
import { cases } from './cases.mjs';
import { spawnSync } from 'node:child_process';

let failed = 0;
for (const t of cases) {
  const r = await buildApp({ files: t.files, entry: t.entry ?? 'main.cpp' });
  let reason = null;
  if (r.profile !== t.profile) reason = `profile ${r.profile}, wanted ${t.profile}: ${r.diagnostics.slice(0, 600)}`;
  else if (t.buildError) reason = !r.ok && t.buildError.test(r.diagnostics) ? null : 'expected a build error';
  else if (!r.ok) reason = r.diagnostics.slice(0, 900);
  else {
    const run = runWasm(process.argv[2], r.wasm);
    const good = t.trap ? run.status === 1 && t.err.test(run.err) : run.status === 0 && run.code === (t.code ?? 0);
    if (!good || run.out !== t.out) reason = `status ${run.status}, exit ${run.code}, output ${JSON.stringify(run.out)} ${run.err.slice(-300)}`;
    else if (t.reused && !r.reused) reason = 'no object files were reused';
  }
  if (reason) failed++;
  console.log(`${reason ? 'FAIL' : 'PASS'}  ${t.name}${reason ? '\n      ' + reason : ''}`);
}
console.log(`\n${cases.length - failed} passed, ${failed} failed`);
const archives = spawnSync(process.execPath, [new URL('./archive_check.mjs', import.meta.url).pathname], { stdio: 'inherit' });
process.exit(failed || archives.status !== 0 ? 1 : 0);
