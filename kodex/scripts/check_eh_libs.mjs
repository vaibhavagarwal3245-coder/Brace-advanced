// Fails if an exception library is missing, shortened, altered, malformed or rejected by the real wasm-ld.
// usage: node check_eh_libs.mjs [Toolchain directory, e.g. inside a built .app or an unzipped IPA]
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL, fileURLToPath } from 'node:url';

const root = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const toolchain = path.resolve(process.argv[2] ?? path.join(root, 'ATHARVCode/Toolchain'));
const load = (file) => import(pathToFileURL(path.join(toolchain, file)).href);
const { libraryProblem } = await load('archive.js');
const { EH_LIBRARIES, ehFileName } = await load('project.js');
const { runLLVM } = await load('clang/gen/bundle.js');
const manifest = JSON.parse(fs.readFileSync(path.join(toolchain, 'eh/manifest.json'), 'utf8'));

let failed = 0;
for (const name of EH_LIBRARIES) {
  const file = path.join(toolchain, 'eh', ehFileName(name));
  let problem = null;
  try {
    const bytes = new Uint8Array(fs.readFileSync(file));
    problem = await libraryProblem(bytes, manifest[name]);
    if (!problem) {
      let text = '';
      const sink = (b) => { if (b) text += new TextDecoder().decode(b); };
      // --whole-archive makes wasm-ld read every member.
      await runLLVM(['wasm-ld', '--no-entry', '--allow-undefined', '--whole-archive', 'a.a', '-o', 'o.wasm'],
        { 'a.a': bytes }, { stdout: sink, stderr: sink, decodeASCII: false })
        .catch((error) => { problem = 'wasm-ld: ' + (text.trim() || error.message); });
    }
  } catch (error) {
    problem = error.message;
  }
  if (problem) failed++;
  console.log(`${problem ? 'FAIL' : 'OK  '} ${file}${problem ? ': ' + problem : ` (${manifest[name].size} bytes)`}`);
}
process.exit(failed ? 1 : 0);
