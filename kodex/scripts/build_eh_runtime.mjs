// Builds libunwind, libc++abi and libc++ WITH WebAssembly exceptions, using the same clang the app ships.
// The bundled sysroot only has -fno-exceptions libraries. Run fetch_clang_toolchain.sh first.
// usage: node build_eh_runtime.mjs <llvm-project checkout> <output dir>
// Normally run through scripts/build_eh_runtime.sh.
import fs from 'node:fs';
import path from 'node:path';
import { createHash } from 'node:crypto';

const [llvm, out] = process.argv.slice(2);
if (!llvm || !out) throw new Error('usage: node build_eh_runtime.mjs <llvm-project> <out>');
const { runClang, runLLVM } = await import(new URL('../ATHARVCode/Toolchain/clang/gen/bundle.js', import.meta.url));

// The WASI-hosted clang cannot resolve `#include "../x"`, so use the app's own rewrite for that.
const { buildTree, normalizeIncludes } = await import(new URL('../ATHARVCode/Toolchain/host.js', import.meta.url));
const text = {};
const load = (dir, as) => {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) load(p, as + '/' + e.name);
    else if (e.isFile()) text[as + '/' + e.name] = fs.readFileSync(p, 'utf8');
  }
};
load(llvm + '/libunwind', 'unwind'); load(llvm + '/libcxxabi', 'abi');
load(llvm + '/libcxx/src', 'cxx'); load(llvm + '/libc', 'libc');
const tree = { ...buildTree(normalizeIncludes(text)), o: {} };

async function tool(run, args, files) {
  let text = '';
  const sink = (b) => { if (b) text += new TextDecoder().decode(b); };
  try {
    return { files: await run(args, files, { stdout: sink, stderr: sink, decodeASCII: false }), text };
  } catch (error) {
    throw new Error(args.join(' ') + '\n' + text + '\n' + error.message);
  }
}

const common = ['--target=wasm32-wasip1', '-O2', '-DNDEBUG', '-fwasm-exceptions', '-D_WASI_EMULATED_SIGNAL', '-c'];
const cxxFlags = ['-std=c++23', '-frtti', '-D_LIBCPP_BUILDING_LIBRARY', '-DLIBC_NAMESPACE=__llvm_libc_common_utils',
  '-Icxx', '-Ilibc', '-Iabi/include'];
const abiFlags = [...cxxFlags, '-D_LIBCXXABI_BUILDING_LIBRARY', '-Iabi/src', '-Iunwind/include'];
const cxxSources = fs.readdirSync(llvm + '/libcxx/src').filter((f) => f.endsWith('.cpp')).map((f) => 'cxx/' + f)
  .concat(['filesystem', 'ryu'].flatMap((d) => fs.readdirSync(`${llvm}/libcxx/src/${d}`)
    .filter((f) => f.endsWith('.cpp')).map((f) => `cxx/${d}/${f}`)));

const libraries = {
  'libunwind.a': [['unwind/src/Unwind-wasm.c', 'clang', ['-Iunwind/include', '-D_LIBUNWIND_HIDE_SYMBOLS']]],
  'libc++abi.a': ['abort_message', 'cxa_aux_runtime', 'cxa_default_handlers', 'cxa_demangle', 'cxa_exception',
    'cxa_exception_storage', 'cxa_guard', 'cxa_handlers', 'cxa_personality', 'cxa_vector', 'cxa_virtual',
    'fallback_malloc', 'private_typeinfo', 'stdlib_exception', 'stdlib_new_delete', 'stdlib_stdexcept', 'stdlib_typeinfo']
    .map((n) => [`abi/src/${n}.cpp`, 'clang++', abiFlags]),
  'libc++.a': cxxSources.map((s) => [s, 'clang++', [...cxxFlags, '-DLIBCXX_BUILDING_LIBCXXABI']]),
};

fs.mkdirSync(out, { recursive: true });
const { ehFileName } = await import(new URL('../ATHARVCode/Toolchain/project.js', import.meta.url));
const manifest = {};
for (const [name, units] of Object.entries(libraries)) {
  const members = {};
  for (const [index, [source, driver, flags]] of units.entries()) {
    const object = `${name.replace(/\W/g, '_')}_${index}.o`;
    const result = await tool(runClang, [driver, ...common, ...flags, source, '-o', 'o/' + object], tree);
    members[object] = result.files.o[object];
  }
  const archive = await tool(runLLVM, ['llvm', 'ar', 'rcsD', name, ...Object.keys(members)], members);
  const bytes = archive.files[name];
  fs.writeFileSync(path.join(out, ehFileName(name)), bytes);
  manifest[name] = { size: bytes.length, sha256: createHash('sha256').update(bytes).digest('hex') };
  console.log(`${name}: ${units.length} objects, ${archive.files[name].length} bytes`);
}
fs.writeFileSync(path.join(out, 'manifest.json'), JSON.stringify(manifest, null, 2) + '\n');
