// Usage: node run_phase4.mjs <host-binary>. Builds through the app's host.js and project.js.
import { buildApp, runWasm } from '../phase3/app.mjs';
import { cppExtra } from '../flags.mjs';
import { cases } from './cases.mjs';

let failed = 0;
const check = (name, reason) => { if (reason) failed++; console.log(`${reason ? 'FAIL' : 'PASS'}  ${name}${reason ? '\n      ' + reason : ''}`); };
check('app-flags', cppExtra.join(' ') === '-frtti -fno-exceptions' ? null : 'got ' + cppExtra.join(' '));
for (const t of cases) {
  const r = await buildApp({ files: t.files, entry: 'main.cpp' });
  let reason = null;
  if (t.buildError) reason = !r.ok && t.buildError.test(r.diagnostics) ? null : 'expected a build error';
  else if (!r.ok) reason = r.diagnostics.slice(0, 400);
  else {
    const run = runWasm(process.argv[2], r.wasm);
    const good = t.trap ? run.status !== 0 && /unreachable/.test(run.err) : run.status === 0 && run.code === 0;
    if (!good || run.out !== t.out) reason = `status ${run.status}, exit ${run.code}, output ${JSON.stringify(run.out)} ${run.err.slice(-200)}`;
    else if (t.reused && !r.reused) reason = 'no object files were reused';
  }
  check(t.name, reason);
}
console.log(`\n${cases.length + 1 - failed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
