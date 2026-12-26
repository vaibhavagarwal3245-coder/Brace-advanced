// Drives the app's own host.js + project.js with the request ClangToolchain.swift builds.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { cppExtra } from '../flags.mjs';

export const root = new URL('../../', import.meta.url).pathname;
export const tc = root + 'ATHARVCode/Toolchain';
const bundle = await import(tc + '/clang/gen/bundle.js');
const { compile } = await import(tc + '/host.js');
const swift = fs.readFileSync(root + 'ATHARVCode/Runtime/ClangToolchain.swift', 'utf8').replace(/\r/g, '');

// Fail loudly if the app's flags drift away from what is mirrored below.
for (const flag of ['--target=wasm32-wasip1', '-std=gnu17', '-std=gnu++20', '-D_WASI_EMULATED_SIGNAL', 
  '-lwasi-emulated-signal', 'stack-size=8388608', 'max-memory=536870912', 'initial-memory=33554432', '-lc++abi']) {
  assert.ok((swift + fs.readFileSync(tc + '/project.js', 'utf8')).includes(flag), 'the app no longer contains ' + flag);
}
export const shim = swift.match(/runtimeShim = """\n([\s\S]*?)\n    """/)[1].replace(/^    /gm, '') + '\n';
export const sqlite = swift.match(/sqliteHeader = #"""\n([\s\S]*?)\n"""#/)[1] + '\n';
const catalog = JSON.parse(fs.readFileSync(tc + '/packages/catalog.json', 'utf8'));

/// Same steps as PackageStore.plan for bundled-only packages (sdl2).
export function packagePlan(names, lang) {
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

export async function buildApp({ files, entry, packages = [], skipped = {}, std, cppPlan }) {
  const support = { 'sqlite3.h': sqlite };
  for (const h of ['brace_host.h', 'termios.h']) support[h] = fs.readFileSync(`${tc}/packages/runtime/${h}`, 'utf8');
  const isC = entry.endsWith('.c');
  const project = {
    entry, files, skipped, support, shim,
    shimNames: { c: '__atharv_rt.c', cpp: '__atharv_rt.cpp' },
    flags: {
      target: '--target=wasm32-wasip1', optimization: '-O1',
      c: { driver: 'clang', std: isC && std ? '-std=' + std : '-std=gnu17', extra: [], libs: [] },
      cpp: { driver: 'clang++', std: !isC && std ? '-std=' + std : '-std=gnu++20', extra: cppExtra, libs: ['-lc++', '-lc++abi'] },
      link: ['-lwasi-emulated-signal', '-Wl,-z,stack-size=8388608', '-Wl,--max-memory=536870912', '-Wl,--initial-memory=33554432'],
    },
    packages: { c: isC ? packagePlan(packages, 'c') : undefined, cpp: cppPlan ?? packagePlan(packages, 'cpp') },
  };
  // A JSON round trip, as the WKWebView bridge would do.
  const r = await compile(JSON.parse(JSON.stringify({ project, output: 'work/out.wasm' })), async () => bundle);
  return { ...r, wasm: r.ok ? Buffer.from(r.wasm, 'base64') : null };
}

/// Runs a module on the test host (real WasmRunner.c + WAMR).
export function runWasm(host, wasm, { stdin = '', font = false } = {}) {
  const dir = fs.mkdtempSync(os.tmpdir() + '/brace-p3-');
  try {
    fs.writeFileSync(dir + '/out.wasm', wasm);
    if (font) fs.copyFileSync(`${tc}/packages/sdl2/DejaVuSans.ttf`, path.join(dir, 'DejaVuSans.ttf'));
    const r = spawnSync(host, [dir + '/out.wasm', dir], { encoding: 'utf8', input: stdin, timeout: 30000 });
    const status = r.stderr?.match(/@status (\d+) (-?\d+) ?(.*)/);
    return { out: r.stdout ?? '', err: r.stderr ?? '', status: status ? Number(status[1]) : -1, code: status ? Number(status[2]) : -1 };
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}
