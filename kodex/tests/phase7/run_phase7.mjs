// Usage: node run_phase7.mjs <host-binary>. Compiles through host.js/project.js and RUNS each program on WAMR.
import { buildApp, runWasm } from '../phase3/app.mjs';
import { cases } from './cases.mjs';

let failed = 0;
for (const t of cases) {
  const t0 = performance.now();
  const r = await buildApp({ files: t.files, entry: t.entry ?? 'main.cpp', packages: t.packages });
  const t1 = performance.now();
  let reason = null;
  if (t.buildError) reason = !r.ok && t.buildError.test(r.diagnostics) ? null : 'expected a build error';
  else if (!r.ok) reason = r.diagnostics.slice(0, 600);
  else {
    const run = runWasm(process.argv[2], r.wasm);
    const good = t.trap ? run.status !== 0 && run.status !== -1 : run.status === 0 && run.code === 0 && run.out === t.out;
    if (!good) reason = `status ${run.status}, exit ${run.code}, output ${JSON.stringify(run.out)} ${run.err.slice(-250)}`;
  }
  if (reason) failed++;
  console.log(`${reason ? 'FAIL' : 'PASS'}  ${t.name} (build ${Math.round(t1 - t0)} ms, run ${Math.round(performance.now() - t1)} ms)${reason ? '\n      ' + reason : ''}`);
}
console.log(`\n${cases.length - failed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
