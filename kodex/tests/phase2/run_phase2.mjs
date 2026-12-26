// Compiles, links and runs each case with the bundled Clang and checks exact output and exit status.
// Mirrors the app: compiler flags (ClangToolchain.swift), source selection (ExecutionService.gatherSources)
// and package setup (PackageStore.plan). Usage: node run_phase2.mjs <host-binary> [name-filter]
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { cases } from './cases.mjs';

const root = new URL('../../', import.meta.url).pathname;
const tc = root + 'ATHARVCode/Toolchain';
const { runClang, runLLVM } = await import(tc + '/clang/gen/bundle.js');
const { buildTree, normalizeIncludes } = await import(tc + '/host.js');
const swift = fs.readFileSync(root + 'ATHARVCode/Runtime/ClangToolchain.swift', 'utf8').replace(/\r/g, '');

// Fail loudly if the app's flags drift away from what is mirrored below.
for (const flag of ['--target=wasm32-wasip1', '-std=gnu17', '-std=gnu++20', '-D_WASI_EMULATED_SIGNAL', '-fno-exceptions', '-fno-rtti',
  '-lwasi-emulated-signal', 'stack-size=8388608', 'max-memory=536870912', 'initial-memory=33554432', '-lc++abi']) {
  assert.ok(swift.includes(flag), 'ClangToolchain.swift no longer contains ' + flag);
}
const shim = swift.match(/runtimeShim = """\n([\s\S]*?)\n    """/)[1].replace(/^    /gm, '') + '\n';
const sqlite = swift.match(/sqliteHeader = #"""\n([\s\S]*?)\n"""#/)[1] + '\n';
const catalog = JSON.parse(fs.readFileSync(tc + '/packages/catalog.json', 'utf8'));

// The app's own main() detection, read from ExecutionService.swift so the two cannot drift.
const exec = fs.readFileSync(root + 'ATHARVCode/Runtime/ExecutionService.swift', 'utf8');
const nonCode = new RegExp(exec.match(/nonCodePattern = #"(.*)"#/)[1], 'g');
const definesMain = (source) => /\bmain\s*\(/.test(source.replace(nonCode, '$1 '));

const SOURCE = { c: /\.c$/, cpp: /\.(cc|cpp|cxx)$/ };
/// Same selection rule as the app: entry file, plus same-folder sources that do not mention main(.
function gather(files, entry, lang) {
  const dir = path.posix.dirname(entry);
  return [entry, ...Object.keys(files).sort().filter((p) => p !== entry && SOURCE[lang].test(p)
    && path.posix.dirname(p) === dir && !definesMain(files[p]))];
}

/// Same steps as PackageStore.plan for bundled-only packages (sdl2).
function packagePlan(names, lang) {
  const plan = { files: {}, sources: [], args: [] };
  for (const name of names) {
    const pkg = catalog.packages.find((p) => p.name === name);
    const prefix = `deps/${name}/`;
    const sources = [...pkg.sources.filter(() => pkg.versions[0].files.length === 0)];
    for (const item of pkg.bundle) {
      const relative = item.split('/').slice(1).join('/');
      plan.files[prefix + relative] = fs.readFileSync(`${tc}/packages/${item}`, 'utf8');
      if (item.endsWith('.cc')) sources.push(relative);
    }
    for (const source of sources) {
      let p = prefix + source;
      if (lang === 'cpp' && p.endsWith('.c') && plan.files[p] !== undefined) {
        plan.files[p + 'pp'] = plan.files[p]; delete plan.files[p]; p += 'pp';
      }
      plan.sources.push(p);
    }
    plan.args.push(...pkg.include.map((i) => `-Iwork/${prefix}${i}`), ...pkg.args, ...pkg.libs);
  }
  return plan;
}

function appArgs(t, sources, extra) {
  const cpp = t.lang === 'cpp';
  return [cpp ? 'clang++' : 'clang', '--target=wasm32-wasip1', '-std=' + (t.std ?? (cpp ? 'gnu++20' : 'gnu17')), '-O1', '-Iwork',
    '-D_WASI_EMULATED_SIGNAL', '-o', 'work/out.wasm', ...(cpp ? ['-fno-exceptions', '-fno-rtti'] : []),
    ...sources.map((s) => 'work/' + s), ...extra, '-lwasi-emulated-signal',
    '-Wl,-z,stack-size=8388608', '-Wl,--max-memory=536870912', '-Wl,--initial-memory=33554432',
    ...(cpp ? ['-lc++', '-lc++abi'] : [])];
}

async function tool(fn, args, files) {
  let diag = '';
  const sink = (b) => { if (b) diag += new TextDecoder().decode(b); };
  try {
    // normalizeIncludes handles source text only; objects and archives are passed through untouched.
    const text = Object.fromEntries(Object.entries(files).filter(([, v]) => typeof v === 'string'));
    const out = await fn(args, buildTree({ ...files, ...normalizeIncludes(text) }), { stdout: sink, stderr: sink, decodeASCII: false });
    return { ok: true, out, diag };
  } catch (e) {
    return { ok: false, diag: diag || String(e.stack ?? e) };
  }
}
const prefixed = (files) => Object.fromEntries(Object.entries(files).map(([k, v]) => ['work/' + k, v]));
const firstError = (diag) => (diag.split('\n').find((l) => /error:|undefined symbol|duplicate symbol/.test(l)) ?? diag.slice(0, 200)).trim();

async function build(t) {
  const pkg = packagePlan(t.packages ?? [], t.lang);
  const rt = t.lang === 'cpp' ? '__atharv_rt.cpp' : '__atharv_rt.c';
  const files = { ...t.files, ...pkg.files, [rt]: shim, 'sqlite3.h': sqlite };
  for (const h of ['brace_host.h', 'termios.h']) files[h] = fs.readFileSync(`${tc}/packages/runtime/${h}`, 'utf8');
  const entry = t.entry ?? Object.keys(t.files)[0];
  let sources = gather(t.files, entry, t.lang);
  const all = prefixed(files);
  const libArgs = [];
  if (t.library) {
    // Static library: compile each member to an object, archive with llvm-ar, link the .a.
    const objects = {};
    for (const [i, member] of t.library.entries()) {
      const c = await tool(runClang, [t.lang === 'cpp' ? 'clang++' : 'clang', '-c', '--target=wasm32-wasip1',
        '-std=' + (t.lang === 'cpp' ? 'gnu++20' : 'gnu17'), '-O1', '-Iwork',
        ...(t.lang === 'cpp' ? ['-fno-exceptions', '-fno-rtti'] : []), 'work/' + member, '-o', `work/m${i}.o`], all);
      if (!c.ok) return { error: c.diag };
      objects[`m${i}.o`] = c.out.work[`m${i}.o`];
    }
    const ar = await tool(runLLVM, ['llvm-ar', 'rcs', 'work/libcase.a', ...Object.keys(objects).map((o) => 'work/' + o)], prefixed(objects));
    if (!ar.ok) return { error: ar.diag };
    const archive = ar.out.work['libcase.a'];
    assert.equal(Buffer.from(archive.slice(0, 7)).toString(), '!<arch>');
    sources = sources.filter((s) => !t.library.includes(s));
    if (!t.omitLibrary) { all['work/libcase.a'] = archive; libArgs.push('work/libcase.a'); }
  }
  const r = await tool(runClang, appArgs(t, [...sources, rt, ...pkg.sources], [...pkg.args, ...libArgs]), all);
  return r.ok ? { wasm: r.out.work['out.wasm'] } : { error: r.diag };
}

function execute(t, wasm, dir) {
  const file = path.join(dir, 'out.wasm');
  fs.writeFileSync(file, wasm);
  if (t.packages?.includes('sdl2')) fs.copyFileSync(`${tc}/packages/sdl2/DejaVuSans.ttf`, path.join(dir, 'DejaVuSans.ttf'));
  const r = spawnSync(process.argv[2], [file, dir], { encoding: 'utf8', input: t.stdin ?? '', timeout: 30000 });
  const status = r.stderr?.match(/@status (\d+) (-?\d+) ?(.*)/);
  return { out: r.stdout ?? '', err: r.stderr ?? '', status: status ? Number(status[1]) : -1,
    code: status ? Number(status[2]) : -1, message: status ? status[3] : `host failed: ${r.error ?? r.signal}` };
}

/// Returns null when the case behaves as specified, otherwise the reason.
async function check(t) {
  const built = await build(t);
  if (built.error) return 'build: ' + firstError(built.error);
  const dir = fs.mkdtempSync(os.tmpdir() + '/brace-p2-');
  try {
    const r = execute(t, built.wasm, dir);
    const code = t.exit ?? 0;
    if (r.status !== (t.status ?? 0) || r.code !== code) return `run: status ${r.status}, exit ${r.code} (wanted ${code}). ${r.message}`;
    if (r.out !== t.out) return `output ${JSON.stringify(r.out)}, wanted ${JSON.stringify(t.out)}`;
    if (t.errText && !r.err.includes(t.errText)) return 'stderr is missing ' + JSON.stringify(t.errText);
    if (t.verify) return t.verify(r, dir) ?? null;
    return null;
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

const count = { PASS: 0, 'KNOWN GAP': 0, 'NOW PASSES': 0, REGRESSION: 0 };
for (const t of cases.filter((c) => c.name.includes(process.argv[3] ?? ''))) {
  let reason;
  try { reason = await check(t); } catch (e) { reason = 'test runner: ' + e.message; }
  // expectError: the failure IS the correct behaviour. gap: a real limitation that must fail in the documented way.
  const result = t.expectError ? (reason !== null && t.expectError.test(reason) ? 'PASS' : 'REGRESSION')
    : t.gap ? (reason === null ? 'NOW PASSES' : t.gap.match.test(reason) ? 'KNOWN GAP' : 'REGRESSION')
    : (reason === null ? 'PASS' : 'REGRESSION');
  count[result]++;
  console.log(`${result.padEnd(11)} ${t.name}${t.expectError ? ' (expected error)' : ''}${reason ? `\n            ${reason}` : ''}${result === 'KNOWN GAP' ? `\n            cause: ${t.gap.cause}` : ''}`);
}
console.log('\n' + Object.entries(count).map(([k, v]) => `${k}: ${v}`).join(', '));
process.exit(count.REGRESSION ? 1 : 0);
