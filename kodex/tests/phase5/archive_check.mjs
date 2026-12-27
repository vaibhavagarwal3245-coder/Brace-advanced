// Regression test: damaged exception libraries must be rejected by the CI check and by the app's loader.
// usage: node archive_check.mjs   (after scripts/build_eh_runtime.sh)
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath, pathToFileURL } from 'node:url';

const kodex = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const real = path.join(kodex, 'ATHARVCode/Toolchain');
const check = (dir) => spawnSync(process.execPath, [path.join(kodex, 'scripts/check_eh_libs.mjs'), dir], { encoding: 'utf8' });
let failed = 0;
const expect = (name, ok, detail = '') => {
  if (!ok) failed++;
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}${ok ? '' : '\n' + detail}`);
};

let r = check(real);
expect('libraries as built are accepted', r.status === 0, r.stdout + r.stderr);

const damage = {
  'last byte missing': (b) => b.subarray(0, b.length - 1),
  'cut short': (b) => b.subarray(0, b.length >> 1),
  'one byte changed': (b) => { const c = Uint8Array.from(b); c[c.length >> 1] ^= 1; return c; },
};
for (const [name, change] of Object.entries(damage)) {
  const copy = fs.mkdtempSync(path.join(os.tmpdir(), 'ehlibs-'));
  fs.cpSync(real, copy, { recursive: true });
  const file = path.join(copy, 'eh/libc++.wasmlib');
  fs.writeFileSync(file, change(fs.readFileSync(file)));
  r = check(copy);
  expect(`CI check rejects: ${name}`, r.status !== 0 && /FAIL .*libc\+\+\.wasmlib/.test(r.stdout), r.stdout + r.stderr);
  const { compile } = await import(pathToFileURL(path.join(copy, 'host.js')).href);
  const flags = { c: { extra: [], libs: [] }, cpp: { extra: ['-fno-exceptions'], libs: [] }, link: [] };
  const built = await compile({ output: 'work/a.wasm', project: { entry: 'main.cpp', optimization: '-O1', flags,
    files: { 'main.cpp': 'int main(){try{throw 1;}catch(int){}}' }, packages: {} } },
  () => import(pathToFileURL(path.join(copy, 'clang/gen/bundle.js')).href));
  expect(`app refuses to link: ${name}`, !built.ok && /eh\/libc\+\+\.wasmlib/.test(built.diagnostics), built.diagnostics);
  fs.rmSync(copy, { recursive: true, force: true });
}
process.exit(failed ? 1 : 0);
