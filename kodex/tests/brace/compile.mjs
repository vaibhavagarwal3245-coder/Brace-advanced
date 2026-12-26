// Compiles a test project with the same flags the app uses. usage: node compile.mjs <dir> <out.wasm>
import { cppExtra } from '../flags.mjs';
import {runClang} from '@yowasp/clang'; import fs from 'fs'; import path from 'path';
import {buildTree, normalizeIncludes} from '../../ATHARVCode/Toolchain/host.js';
const R = (process.env.KODEX || new URL('../..', import.meta.url).pathname), P = R + '/ATHARVCode/Toolchain/packages';
const [dir, out] = process.argv.slice(2), files = {};
const add = (src, as) => files['work/' + as] = fs.readFileSync(src, 'utf8');
for (const f of fs.readdirSync(dir)) if (/\.(c|cpp|h)$/.test(f)) add(path.join(dir, f), f);
for (const f of ['brace_host.h', 'termios.h']) add(`${P}/runtime/${f}`, f);
const sources = Object.keys(files).filter(f => /\.cpp$/.test(f));
if (fs.readFileSync(sources.length ? path.join(dir, path.basename(sources[0])) : '', 'utf8').includes('SDL2/')) {
  for (const f of ['SDL.h', 'SDL_ttf.h']) add(`${P}/sdl2/include/SDL2/${f}`, `deps/sdl2/include/SDL2/${f}`);
  for (const f of ['brace_sdl', 'brace_ttf']) { add(`${P}/sdl2/src/${f}.c`, `deps/sdl2/src/${f}.cpp`); sources.push(`work/deps/sdl2/src/${f}.cpp`); }
  add(`${P}/sdl2/src/stb_truetype.h`, 'deps/sdl2/src/stb_truetype.h');
}
let d = ''; const s = b => { if (b) d += new TextDecoder().decode(b); };
const args = ['clang++', '--target=wasm32-wasip1', '-std=gnu++20', '-O2', '-Iwork', '-Iwork/deps/sdl2/include', ...cppExtra,
  '-D_WASI_EMULATED_SIGNAL', ...sources, '-o', 'work/out.wasm', '-Wl,-z,stack-size=8388608', '-Wl,--max-memory=536870912', '-Wl,--initial-memory=33554432',
  '-lwasi-emulated-signal', '-lc++', '-lc++abi'];
try { const o = await runClang(args, buildTree(normalizeIncludes(files)), {stdout: s, stderr: s, decodeASCII: false});
  fs.writeFileSync(out, o.work['out.wasm']); console.log('compiled', dir); if (d) console.log(d.slice(0, 1500)); }
catch (e) { console.log(d.slice(0, 4000) || e); process.exit(1); }
