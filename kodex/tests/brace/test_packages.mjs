// Installs every catalog package from its real URL (checksummed, cached for offline reuse), compiles
// its smoke program with the catalog's flags and runs it. Needs @yowasp/clang next to this file.
import { cppExtra } from '../flags.mjs';
import {runClang} from '@yowasp/clang'; import fs from 'fs'; import path from 'path'; import crypto from 'crypto'; import {execFileSync} from 'child_process';
import {buildTree, normalizeIncludes} from '../../ATHARVCode/Toolchain/host.js';
const P = (process.env.KODEX || new URL('../..', import.meta.url).pathname) + '/ATHARVCode/Toolchain/packages', T = (process.env.KODEX || new URL('../..', import.meta.url).pathname) + '/tests/brace';
const {packages} = JSON.parse(fs.readFileSync(P + '/catalog.json'));
const expect = JSON.parse(fs.readFileSync(T + '/smoke/expect.json'));
const smokeName = {'nlohmann-json': 'json', googletest: 'gtest', 'tl-expected': 'expected'};
async function get(name, ver, f) {
  const local = path.join('store', name, ver, f.path);
  let data = fs.existsSync(local) ? fs.readFileSync(local) : null;
  if (!data) { const r = await fetch(f.url); if (!r.ok) throw new Error(r.status + ' ' + f.url); data = Buffer.from(await r.arrayBuffer()); }
  if (crypto.createHash('sha256').update(data).digest('hex') !== f.sha256) throw new Error('checksum ' + f.url);
  fs.mkdirSync(path.dirname(local), {recursive: true}); fs.writeFileSync(local, data);
  return data.toString('utf8');
}
let failed = 0;
for (const p of packages.filter(p => p.name !== "sdl2" && (!process.env.ONLY || p.name === process.env.ONLY))) for (const v of p.versions) {
  const key = smokeName[p.name] || p.name, pre = `work/deps/${p.name}/`, files = {};
  let diag = '';
  try {
    const queue = [...v.files];
    await Promise.all(Array.from({length: 12}, async () => { for (let f; (f = queue.pop());) files[pre + f.path] = await get(p.name, v.version, f); }));
    files['work/main.cpp'] = fs.readFileSync(`${T}/smoke/${key}.cpp`, 'utf8');
    const extra = p.bundle.map(b => { const n = b.split('/').slice(1).join('/'); files[pre + n] = fs.readFileSync(`${P}/${b}`, 'utf8'); return pre + n; });
    const s = b => { if (b) diag += new TextDecoder().decode(b); };
    const out = await runClang(['clang++', '--target=wasm32-wasip1', '-std=gnu++20', '-O1', ...cppExtra, '-D_WASI_EMULATED_SIGNAL', '-Iwork',
      'work/main.cpp', ...p.sources.map(x => pre + x), ...extra, ...p.include.map(i => `-I${pre}${i}`), ...p.args, ...p.libs, '-lwasi-emulated-signal',
      '-o', 'work/out.wasm', '-Wl,-z,stack-size=8388608'], buildTree(normalizeIncludes(files)), {stdout: s, stderr: s, decodeASCII: false});
    fs.writeFileSync(`p_${key}.wasm`, out.work['out.wasm']);
    const run = execFileSync(process.env.HARNESS, [path.resolve(`p_${key}.wasm`), 'run', 'none'], {encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore']});
    const ok = run.includes(expect[key]) && run.includes('status=0 code=0');
    if (!ok) failed++;
    console.log(ok ? 'PASS' : 'FAIL', p.name, v.version, ok ? '' : run.slice(-600));
  } catch (e) { failed++; console.log('FAIL', p.name, v.version, diag.split('\n').filter(l => /error/.test(l)).slice(0, 3).join('\n') || String(e.message)); }
}
process.exit(failed ? 1 : 0);
