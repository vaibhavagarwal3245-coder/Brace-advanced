// Project-wide C/C++ builds: chooses which sources form the program, then compiles and links them.
// Pure JavaScript with no WebKit dependency, so tests/phase3 runs exactly the code the app ships.

const SOURCE = /\.(c|cc|cpp|cxx)$/i;
const CPP = /\.(cc|cpp|cxx)$/i;
const HEADER = /\.(h|hh|hpp|hxx|inc|inl|tpp|ipp)$/i;
// Folders whose sources are never compiled into the program above them (their headers stay usable).
const EXCLUDED = /^(build|dist|out|bin|obj|cmake-build-.*|deriveddata|node_modules|deps|vendor|third_party|external|tests?|testing|examples?|fixtures|__pycache__)$/i;
const SOURCE_FOLDER = /^(src|source|sources|lib)$/i;

const dirOf = (p) => p.slice(0, Math.max(p.lastIndexOf('/'), 0));
const nameOf = (p) => p.slice(p.lastIndexOf('/') + 1);
const under = (p, dir) => dir === '' || p === dir || p.startsWith(dir + '/');
const relativeTo = (p, dir) => (dir === '' ? p : p.slice(dir.length + 1));
const byPath = (a, b) => (a < b ? -1 : a > b ? 1 : 0);

// Comments and literals. Group 1 is a raw string's delimiter; group 2 is a word or number,
// which is kept so that u8R"..." is read as a raw string and 1'000 not as a character literal.
// No lookbehind: the app supports iOS 16.0 and WebKit only added it in 16.4.
const NON_CODE = /\/\/(?:\\\r?\n|[^\n])*|\/\*[^*]*\*+(?:[^/*][^*]*\*+)*\/|(?:u8|[uUL])?R"([^()\\\s]{0,16})\([\s\S]*?\)\1"|([A-Za-z_]\w*|\.?[0-9](?:'?[\w.])*)|"[^"\\\n]*(?:\\[\s\S][^"\\\n]*)*"|'[^'\\\n]*(?:\\.[^'\\\n]*)*'/g;
const COMMENT_OR_STRING = /("[^"\\\n]*(?:\\[\s\S][^"\\\n]*)*")|\/\/[^\n]*|\/\*[\s\S]*?\*\//g;

/// True when the file defines a global main(): not one in a comment, a string, a class, a call,
/// a declaration or an `#if 0` block.
export function definesMain(source) {
  const lines = source.replace(NON_CODE, (_, delimiter, word) => word ?? ' ').replace(/\\\r?\n/g, ' ').split('\n');
  const code = [];
  const conditions = [];   // one entry per open #if
  let braces = [];         // true = a brace that opens a new scope (not `extern "C" {`)
  let previous = ['', ''];
  let dead = 0;            // nesting inside #if 0
  for (const line of lines) {
    const directive = line.match(/^\s*#\s*(\w+)\s*(.*?)\s*$/);
    if (directive) {
      const [, word, rest] = directive;
      if (dead) {
        if (/^if/.test(word)) dead++;
        else if (word === 'endif') dead--;
        else if ((word === 'else' || word === 'elif') && dead === 1) { dead = 0; conditions.push({ start: braces.slice(), first: null }); }
        continue;
      }
      if (word === 'if' && rest === '0') dead = 1;
      else if (/^if/.test(word)) conditions.push({ start: braces.slice(), first: null });
      else if ((word === 'else' || word === 'elif') && conditions.length) {
        const c = conditions[conditions.length - 1];
        c.first ??= braces.slice();
        braces = c.start.slice();     // each branch starts from the same nesting
      } else if (word === 'endif' && conditions.length) {
        const c = conditions.pop();
        if (c.first) braces = c.first;
      }
      continue;
    }
    if (dead) continue;
    for (const token of line.match(/[A-Za-z_]\w*|::|->|\S/g) ?? []) {
      if (token === '{') braces.push(previous[1] !== 'extern');
      else if (token === '}') braces.pop();
      code.push({ token, top: !braces.includes(true), before: previous[1] });
      previous = [previous[1], token];
    }
  }
  return code.some((t, i) => {
    if (t.token !== 'main' || !t.top || ['.', '->', '::'].includes(t.before) || code[i + 1]?.token !== '(') return false;
    let depth = 0;
    for (let j = i + 1; j < code.length; j++) {
      if (code[j].token === '(') depth++;
      else if (code[j].token === ')' && --depth === 0) return ![';', ','].includes(code[j + 1]?.token);
    }
    return false;
  });
}

/// Source files that another file pulls in with #include: compiling them again would duplicate symbols.
function includedSources(files) {
  const found = new Set();
  for (const [path, text] of Object.entries(files)) {
    const code = text.replace(COMMENT_OR_STRING, (_, string) => string ?? ' ');
    for (const [, target] of code.matchAll(/^[ \t]*#[ \t]*include[ \t]*"([^"\n]+\.(?:c|cc|cpp|cxx))"/gim)) {
      for (const base of [dirOf(path), '']) {
        const parts = base ? base.split('/') : [];
        for (const part of target.split('/')) {
          if (part === '..') parts.pop();
          else if (part && part !== '.') parts.push(part);
        }
        const resolved = parts.join('/');
        if (Object.hasOwn(files, resolved)) { found.add(resolved); break; }
      }
    }
  }
  return found;
}

/// Decides what belongs to the program started from `entry`. Paths are relative to the project folder.
export function planProject({ files, entry, skipped = {} }) {
  const notes = [];
  if (!Object.hasOwn(files, entry)) return { error: `Missing source file: ${entry} could not be read.`, notes };

  // The program is the entry file's folder and everything below it. An entry inside src/ also gets
  // the sibling lib/ sources and the parent's headers.
  const home = dirOf(entry);
  const hoisted = SOURCE_FOLDER.test(nameOf(home));
  const base = hoisted ? dirOf(home) : home;
  const roots = [home];
  if (hoisted) roots.push(base ? base + '/lib' : 'lib');
  const inScope = (p) => roots.some((r) => under(p, r));
  const excludedFolder = (p, root) => {
    const parts = relativeTo(p, root).split('/').slice(0, -1);
    const i = parts.findIndex((part) => EXCLUDED.test(part));
    return i < 0 ? null : [root, ...parts.slice(0, i + 1)].filter(Boolean).join('/');
  };

  const ignored = new Map();
  let candidates = [];
  for (const path of Object.keys(files).sort(byPath)) {
    if (path === entry || !SOURCE.test(path) || !inScope(path)) continue;
    const folder = excludedFolder(path, roots.find((r) => under(path, r)));
    if (folder) ignored.set(folder, (ignored.get(folder) ?? 0) + 1);
    else candidates.push(path);
  }
  for (const [folder, count] of ignored) notes.push(`Not compiled: ${count} source file(s) in ${folder}/ (build, test, example or dependency folder).`);
  for (const [path, reason] of Object.entries(skipped).sort()) {
    if (SOURCE.test(path) && inScope(path)) notes.push(`Missing source: ${path} was not compiled (${reason}).`);
  }

  // Other main() functions. Shallowest first, so a separate program's whole folder goes at once.
  const conflicts = [];
  const separate = [];
  const others = [];       // every other program found
  const depth = (p) => p.split('/').length;
  for (const path of [...candidates].sort((a, b) => depth(a) - depth(b) || byPath(a, b))) {
    if (separate.some((d) => under(path, d)) || !definesMain(files[path])) continue;
    others.push(path);
    const folder = dirOf(path);
    const top = relativeTo(path, base).split('/');
    if (folder === home || folder === base) {
      candidates = candidates.filter((p) => p !== path);
      notes.push(`Left out ${path}: it has its own main().`);
    } else if (top.length > 1 && SOURCE_FOLDER.test(top[0])) {
      conflicts.push(path);
    } else {
      separate.push(folder);
      notes.push(`Left out ${folder}/: ${path} has main(), so that folder is a separate program.`);
    }
  }
  candidates = candidates.filter((p) => !separate.some((d) => under(p, d)));
  const entryHasMain = definesMain(files[entry]);
  if (conflicts.length && entryHasMain) {
    return { error: `Multiple entry points: main() is defined in ${[entry, ...conflicts].join(' and ')}. `
      + 'Keep one, or move the other program into its own folder outside src/ and lib/.', notes };
  }

  const included = includedSources(files);
  const sources = [entry, ...candidates.filter((p) => !included.has(p))];

  // Quoted includes may name any header by its path from a header folder. -iquote never shadows <...>.
  const separateOrExcluded = (p) => separate.some((d) => under(p, d)) || (under(p, base) && excludedFolder(p, base));
  const quoteDirs = new Set();
  const angleDirs = new Set();
  for (const path of Object.keys(files).sort(byPath)) {
    if (!HEADER.test(path) || !under(path, base) || separateOrExcluded(path)) continue;
    const parts = dirOf(path).split('/').filter(Boolean);
    for (let n = parts.length; n > 0; n--) {
      const dir = parts.slice(0, n).join('/');
      if (!under(dir, base) || dir === base) break;
      if (/^(include|inc)$/i.test(parts[n - 1])) angleDirs.add(dir);
      if (n === parts.length) quoteDirs.add(dir);
    }
  }
  if (hoisted && base) quoteDirs.add(base);
  const includeArgs = [
    ...[...angleDirs].sort(byPath).map((d) => '-Iwork/' + d),
    ...[...quoteDirs].filter((d) => !angleDirs.has(d)).sort(byPath).flatMap((d) => ['-iquote', 'work/' + d]),
  ];

  return { sources, cpp: sources.some((p) => CPP.test(p)), includeArgs, notes, entryHasMain, others };
}

// ---- C++ profiles -------------------------------------------------------------------------------
// standard:   the flags Swift sends (-fno-exceptions) with the sysroot's libraries; fast interpreter.
// exceptions: -fwasm-exceptions with the libraries from scripts/build_eh_runtime.mjs; classic interpreter.
// A program is built with exactly one of them.
export const EH_LIBRARIES = ['libc++.a', 'libc++abi.a', 'libunwind.a'];
// Inside the app they are not named *.a, so that Apple build tools leave the WebAssembly archives alone.
export const ehFileName = (library) => library.replace(/\.a$/, '.wasmlib');
const EH_WORD = /\b(throw|try|catch|__cpp_exceptions|__EXCEPTIONS|exception_ptr|current_exception|make_exception_ptr|rethrow_exception|uncaught_exceptions?|throw_with_nested|rethrow_if_nested|\w*THROWS?(?:_\w+)?)\b/;
const EH_DISABLED = /with exceptions disabled/;
// Catalog flags that switch a library's exceptions off.
const EH_OFF_DEFINE = /^-D(FMT_EXCEPTIONS|FMT_USE_EXCEPTIONS|JSON_NOEXCEPTION|EIGEN_NO_EXCEPTIONS|CATCH_CONFIG_DISABLE_EXCEPTIONS|CXXOPTS_NO_EXCEPTIONS|TL_EXPECTED_EXCEPTIONS_ENABLED=0|GTEST_HAS_EXCEPTIONS=0)($|=)/;
// An exception nothing catches would otherwise surface as a bare WebAssembly fault.
const EH_MAIN = `#include <cstdio>
#include <exception>
extern "C" int __real___main_void();
extern "C" int __wrap___main_void() {
  try { return __real___main_void(); }
  catch (...) { std::fflush(nullptr); std::terminate(); }
}
`;

/// Looks for exception syntax in the program's own sources and in the project headers they include
/// (not in package or system headers, which mention exceptions even when nobody uses them).
export function exceptionUse(files, sources) {
  const seen = new Set();
  const queue = [...sources];
  while (queue.length) {
    const path = queue.shift();
    if (seen.has(path) || typeof files[path] !== 'string') continue;
    seen.add(path);
    const code = files[path].replace(NON_CODE, (_, delimiter, word) => word ?? ' ');
    const found = code.match(EH_WORD);
    if (found) return `found "${found[1]}" in ${path}`;
    const withoutComments = files[path].replace(COMMENT_OR_STRING, (_, string) => string ?? ' ');
    for (const [, name] of withoutComments.matchAll(/^[ \t]*#[ \t]*include[ \t]*["<]([^">\n]+)[">]/gm)) {
      const tail = name.replace(/^(\.\.?\/)+/, '');
      for (const other of Object.keys(files)) if (other === tail || other.endsWith('/' + tail)) queue.push(other);
    }
  }
  return null;
}

// Object files of unchanged translation units, kept while the compiler page is alive.
const cache = new Map();
const CACHE_LIMIT = 64 * 1024 * 1024;
let cacheBytes = 0;

function remember(key, value) {
  cacheBytes += value.object.length - (cache.get(key)?.object.length ?? 0);
  cache.delete(key);
  cache.set(key, value);
  for (const [old, entry] of cache) {
    if (cacheBytes <= CACHE_LIMIT) break;
    cache.delete(old);
    cacheBytes -= entry.object.length;
  }
}

/// `run(args, files)` invokes the compiler and resolves to { ok, output(path), diagnostics }.
/// Returns { ok, stage, diagnostics, wasm, compiled, reused, notes }.
// Programs that can start threads are built for wasm32-wasip1-threads; everything else is unchanged.
const THREAD_HEADER = /^[ \t]*#[ \t]*include[ \t]*<(thread|future|pthread\.h|semaphore|semaphore\.h|latch|barrier|stop_token|execution)>/m;

export const usesThreads = (files) => Object.entries(files)
  .some(([p, text]) => (SOURCE.test(p) || HEADER.test(p)) && THREAD_HEADER.test(text.replace(COMMENT_OR_STRING, (_, s) => s ?? ' ')));

export async function buildProject(request, run, rewrite = (files) => files, loadLibraries, loadThreads) {
  const plan = planProject(request.project);
  if (!plan.error && usesThreads(request.project.files)) {
    const fail = (diagnostics) => ({ ok: false, stage: 'project', notes: plan.notes, compiled: [], reused: 0, profile: 'threads', diagnostics });
    if (plan.cpp && exceptionUse(request.project.files, plan.sources)) {
      return fail('C++ exceptions and threads cannot be used in the same program yet. Remove try/catch/throw, or the thread headers.');
    }
    let sysroot;
    try {
      sysroot = await loadThreads?.();
    } catch (error) {
      return fail('The thread libraries in this build are unusable: ' + error.message);
    }
    if (!sysroot) return fail('This program uses threads, but the thread libraries are not in this build.');
    const result = await buildProfile(request, plan, run, rewrite, undefined, sysroot);
    return { ...result, profile: 'threads', reason: 'a thread header is included' };
  }
  if (plan.error || !plan.cpp) return buildProfile(request, plan, run, rewrite);
  const reason = exceptionUse(request.project.files, plan.sources);
  if (!reason) {
    const result = await buildProfile(request, plan, run, rewrite);
    if (result.ok) return { ...result, profile: 'standard', reason: 'no exception syntax found' };
    // Only this diagnostic justifies a retry; every other error is reported as it is.
    if (!EH_DISABLED.test(result.diagnostics)) return { ...result, profile: 'standard' };
  }
  let libraries;
  try {
    libraries = await loadLibraries?.();
  } catch (error) {
    return { ok: false, stage: 'project', notes: plan.notes, compiled: [], reused: 0, profile: 'exceptions',
      diagnostics: 'The exception libraries in this build are unusable: ' + error.message };
  }
  if (!libraries) {
    return { ok: false, stage: 'project', notes: plan.notes, compiled: [], reused: 0, profile: 'exceptions',
      diagnostics: 'This program uses C++ exceptions, but the exception libraries are not in this build.' };
  }
  const result = await buildProfile(request, plan, run, rewrite, libraries);
  return { ...result, profile: 'exceptions', reason: reason ?? 'the standard profile reported that exceptions are disabled' };
}

async function buildProfile(request, plan, run, rewrite, libraries, sysroot) {
  const { project, output } = request;
  const notes = [...plan.notes];
  const done = (ok, stage, diagnostics, more = {}) => ({ ok, stage, diagnostics, notes, compiled: [], reused: 0, ...more });
  if (plan.error) return done(false, 'project', plan.error);

  const language = plan.cpp ? 'cpp' : 'c';
  const packages = project.packages[language];
  if (!packages) return done(false, 'project', project.packageError ?? 'The packages in brace.json could not be prepared.');

  // Precedence: built-in headers < package files < the project's own files; the console shim is ours.
  const shim = project.shimNames[language];
  const all = { ...project.support, ...packages.files, ...project.files, [shim]: project.shim };
  if (libraries) all['__brace_eh_main.cpp'] = EH_MAIN;
  const files = rewrite(Object.fromEntries(Object.entries(all).map(([k, v]) => ['work/' + k, v])));
  // Binary archives are added after rewrite(), which only handles source text.
  const archives = libraries
    ? Object.fromEntries(EH_LIBRARIES.map((n) => ['work/__eh/' + n, libraries[n]])) : {};

  const threadArgs = ['--sysroot=work/__mt', '-pthread'];
  const threadLibs = (cpp) => ['-nodefaultlibs', ...(cpp ? ['-lc++', '-lc++abi'] : []), '-lpthread', '-lm', '-lc', 'work/__mt/builtins.a'];
  const threaded = sysroot && {
    ...project.flags,
    target: '--target=wasm32-wasip1-threads',
    c: { ...project.flags.c, extra: [...project.flags.c.extra, ...threadArgs], libs: threadLibs(false) },
    cpp: { ...project.flags.cpp, extra: [...project.flags.cpp.extra, ...threadArgs, '-nostdinc++', '-isystem', 'work/__mt/include/wasm32-wasip1-threads/c++/v1'], libs: threadLibs(true) },
    // Shared memory is reserved up front by the runtime, so the ceiling is far below the single-thread one.
    link: [...project.flags.link.filter((a) => !/max-memory|stack-size/.test(a)), ...threadArgs,
      '-Wl,-z,stack-size=2097152', '-Wl,--max-memory=134217728',
      '-Wl,--import-memory,--export-memory,--shared-memory'],
  };

  const flags = threaded ? threaded : !libraries ? project.flags : {
    ...project.flags,
    cpp: {
      ...project.flags.cpp,
      extra: [...project.flags.cpp.extra.filter((a) => a !== '-fno-exceptions'), '-fwasm-exceptions'],
      libs: Object.keys(archives),
    },
    link: [...project.flags.link, '-nostdlib++', '-Wl,--wrap=__main_void'],
  };
  const isLinkArg = (a) => /^-(l|L|Wl,)/.test(a);
  const packageCompile = packages.args.filter((a) => !isLinkArg(a) && !(libraries && EH_OFF_DEFINE.test(a)));
  const packageArgs = libraries ? packages.args.filter((a) => !EH_OFF_DEFINE.test(a)) : packages.args;
  const packageLink = packages.args.filter(isLinkArg);
  // wasm-ld accepts a program without main() and it then crashes, so say so first. Not when main()
  // may come from elsewhere: a package source, or a macro such as DOCTEST_CONFIG_IMPLEMENT_WITH_MAIN.
  if (!plan.entryHasMain && plan.others.length
      && !plan.sources.some((p) => definesMain(project.files[p]) || /\w_MAIN|MAIN\w*\s*\(/.test(project.files[p]))
      && !packages.sources.some((p) => definesMain(packages.files[p] ?? ''))) {
    const choices = plan.others.length > 1 ? 'Multiple entry points were found' : 'An entry point was found';
    return done(false, 'project', `${project.entry} has no main(). ${choices}: ${plan.others.join(', ')}. Open the one to start and press Run.`);
  }
  // Added at the compiler call, so the sysroot stays out of the object cache's text comparison.
  if (sysroot) { const inner = run; run = (args, input) => inner(args, { ...input, ...sysroot }); }
  const units = [...plan.sources, shim, ...packages.sources, ...(libraries ? ['__brace_eh_main.cpp'] : [])];
  const compiled = [...plan.sources];
  const main = flags[language];

  // One source file and no package sources: the same single command as before.
  if (!libraries && plan.sources.length === 1 && packages.sources.length === 0) {
    const args = [main.driver, flags.target, main.std, flags.optimization, '-Iwork', ...plan.includeArgs,
      '-D_WASI_EMULATED_SIGNAL', '-o', output, ...main.extra, ...units.map((u) => 'work/' + u),
      ...packageArgs, ...flags.link, ...main.libs];
    const result = await run(args, files);
    const wasm = result.ok ? result.output(output) : null;
    if (wasm) return done(true, 'done', result.diagnostics, { wasm, compiled });
    const stage = result.diagnostics.includes('wasm-ld:') ? 'link' : 'compile';
    return done(false, stage, result.diagnostics + hint(stage, result.diagnostics, plan), { compiled });
  }

  // Everything a translation unit could #include; a change to any of it invalidates the cache.
  const texts = Object.entries(files).sort((a, b) => byPath(a[0], b[0]));
  const cacheable = !texts.some(([, t]) => /__(DATE|TIME|TIMESTAMP)__|#\s*embed\b|#\s*include\s*"[^"]*\.(c|cc|cpp|cxx)"/.test(t));
  const shared = JSON.stringify(texts.filter(([p]) => !SOURCE.test(p)));

  const objects = {};
  const names = [];
  let diagnostics = '';
  let failed = false;
  let reused = 0;
  for (const [index, unit] of units.entries()) {
    const own = flags[CPP.test(unit) ? 'cpp' : 'c'];
    // C files in a C++ build are compiled as C, without C++-only forced includes.
    const extra = own === main ? packageCompile
      : packageCompile.filter((a, i) => a !== '-include' && packageCompile[i - 1] !== '-include');
    const args = [own.driver, '-c', flags.target, own.std, flags.optimization, '-Iwork', ...plan.includeArgs,
      '-D_WASI_EMULATED_SIGNAL', ...own.extra, ...extra, 'work/' + unit];
    const object = `work/__obj${index}.o`;
    const key = JSON.stringify(args);
    const source = files['work/' + unit];
    let entry = cacheable ? cache.get(key) : undefined;
    if (entry && entry.source === source && entry.shared === shared) {
      reused++;
    } else {
      const result = await run([...args, '-o', object], files);
      const bytes = result.ok ? result.output(object) : null;
      if (!bytes) {
        failed = true;       // keep going, so every file's errors are reported
        diagnostics += result.diagnostics || `error: ${unit} produced no object file\n`;
        continue;
      }
      entry = { source, shared, object: bytes, diagnostics: result.diagnostics };
      if (cacheable) remember(key, entry);
    }
    diagnostics += entry.diagnostics;
    objects[object] = entry.object;
    names.push([object, 'work/' + unit]);
  }
  if (failed) return done(false, 'compile', diagnostics, { compiled, reused });

  const result = await run([main.driver, flags.target, flags.optimization, '-o', output, ...Object.keys(objects),
    // The compile flag is repeated so that the linker gets the exception-handling features.
    ...(libraries ? ['-fwasm-exceptions'] : []), ...packageLink, ...flags.link, ...main.libs], { ...objects, ...archives });
  let linkText = result.diagnostics;
  for (const [object, source] of names) linkText = linkText.split(object).join(source);
  const wasm = result.ok ? result.output(output) : null;
  if (wasm) return done(true, 'done', diagnostics + linkText, { wasm, compiled, reused });
  return done(false, 'link', diagnostics + linkText + hint('link', linkText, plan), { compiled, reused });
}

/// Extra explanation after the linker's own message, which is never replaced.
function hint(stage, diagnostics, plan) {
  if (stage !== 'link') return '';
  if (!plan.entryHasMain && /undefined symbol: (main|__main_argc_argv|__main_void)\b/.test(diagnostics)) {
    return `\nBrace: ${plan.sources[0]} has no main(). Open the file that has main() and press Run.\n`;
  }
  if (/duplicate symbol/.test(diagnostics)) return '\nBrace: the same name is defined in two of the files listed above.\n';
  if (/undefined symbol/.test(diagnostics)) {
    return '\nBrace: a definition is missing. Check that its source file is in the folder of the file you ran, or below it.\n';
  }
  return '';
}
