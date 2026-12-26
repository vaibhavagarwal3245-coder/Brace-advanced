// usage: node tests/phase3/run_phase3.mjs <host-binary> [name-filter]   (host: tests/phase3/build_host.sh)
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { buildApp, runWasm, root } from './app.mjs';
import { cases, exampleProject } from './cases.mjs';
const { planProject, definesMain } = await import(root + 'ATHARVCode/Toolchain/project.js');

const host = process.argv[2];
assert.ok(host, 'usage: run_phase3.mjs <host-binary> [name-filter]');
let passed = 0, failed = 0;
async function test(name, body) {
  if (!name.includes(process.argv[3] ?? '')) return;
  try { await body(); passed++; console.log('PASS  ' + name); }
  catch (e) { failed++; console.log('FAIL  ' + name + '\n      ' + String(e.message).replace(/\n/g, '\n      ')); }
}

for (const c of cases) {
  await test(c.name, async () => {
    const entry = c.entry ?? Object.keys(c.files)[0];
    const r = await buildApp({ ...c, entry });
    if (c.note) assert.match(r.notes.join('\n'), c.note);
    if (c.fail) {
      assert.equal(r.ok, false, 'build unexpectedly succeeded');
      assert.equal(r.stage, c.fail[0], r.diagnostics);
      assert.match(r.diagnostics, c.fail[1]);
      return;
    }
    assert.ok(r.ok, r.diagnostics);
    if (c.sources) assert.equal(r.compiled.length, c.sources, r.compiled.join());
    const run = runWasm(host, r.wasm);
    assert.deepEqual([run.status, run.code, run.out], [0, 0, c.out], run.err);
  });
}

// The folder that is copied to the iPad, built exactly as it is on disk.
await test('ipad-test-project', async () => {
  const dir = root + 'tests/phase3/ipad-test-project/';
  const files = Object.fromEntries(fs.readdirSync(dir, { recursive: true }).filter((f) => /\.(c|cpp|h)$/.test(f))
    .map((f) => [f, fs.readFileSync(dir + f, 'utf8')]));
  const r = await buildApp({ files, entry: 'p3.cpp' });
  assert.ok(r.ok, r.diagnostics);
  assert.equal(r.compiled.length, 6, r.compiled.join());
  const run = runWasm(host, r.wasm);
  assert.deepEqual([run.status, run.code, run.out], [0, 0, 'player=2 world=3 render=4 square=16 c=5\n'], run.err);
});

await test('main-detection', () => {
  for (const s of ['int main(){}', 'int\nmain (int argc, char **argv)\n{}', 'auto main() -> int { return 0; }', 'extern "C" int main(){}',
    '#ifdef A\nint main(){}\n#endif', '#if 0\n#else\nint main(){}\n#endif', 'main(){}']) assert.ok(definesMain(s), s);
  for (const s of ['int main(void);', 'int f(){ return main(); }', 'void A::main(){}', 'void f(){ o->main(); }', 'class A { void main() {} };',
    'int domain(){}', '#define X main(\n', 'const char *s = "main(){}";']) assert.ok(!definesMain(s), s);
});

await test('deterministic-order', () => {
  const reversed = Object.fromEntries(Object.entries(exampleProject).reverse());
  assert.deepEqual(planProject({ files: reversed, entry: 'main.cpp' }), planProject({ files: exampleProject, entry: 'main.cpp' }));
});

await test('object-cache', async () => {
  const files = { 'main.cpp': '#include "v.h"\n#include <cstdio>\nint f();int main(){std::printf("%d",f()+V);}', 'v.h': '#define V 100\n',
    's/f.cpp': '#warning kept\nint f(){return 1;}', 's/g.cpp': 'int g(){return 0;}' };
  const build = async (f) => { const r = await buildApp({ files: f, entry: 'main.cpp' }); assert.ok(r.ok, r.diagnostics); return [r.reused, runWasm(host, r.wasm).out, r]; };
  const [first] = await build(files);
  assert.equal(first, 0);
  const [again, , r] = await build(files);
  assert.equal(again, 4);                                  // three sources and the console shim
  assert.match(r.diagnostics, /warning: kept/);            // warnings are not lost by reuse
  assert.deepEqual((await build({ ...files, 's/f.cpp': 'int f(){return 2;}' })).slice(0, 2), [3, '102']);
  assert.deepEqual((await build({ ...files, 'v.h': '#define V 200\n' })).slice(0, 2), [0, '201']);
  const dated = { ...files, 's/g.cpp': 'const char *g(){return __TIME__;}' };
  await build(dated);
  assert.equal((await build(dated))[0], 0);                // never cached
});

console.log(`\n${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
