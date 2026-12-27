// ATHARV CODE – offline Clang/LLD (WebAssembly) host. Runs inside a hidden WKWebView.
// Everything is loaded from the app bundle through the custom atharv:// scheme; no network.
// The compiler is the YoWASP Clang/LLD npm package (clang built for WASI, with a wasm32-wasip1 sysroot).

import { buildProject, EH_LIBRARIES, ehFileName } from './project.js';
import { libraryProblem } from './archive.js';

const BUNDLE_URL = './clang/gen/bundle.js';

let toolchain = null;
let initPromise = null;

function post(message) {
  try { window.webkit.messageHandlers.atharv.postMessage(message); } catch (_) { /* not in WKWebView */ }
}

export function toBase64(bytes) {
  let binary = '';
  const chunk = 0x8000;
  for (let i = 0; i < bytes.length; i += chunk) {
    binary += String.fromCharCode.apply(null, bytes.subarray(i, i + chunk));
  }
  return btoa(binary);
}

/// Builds the nested {dir: {file: contents}} tree the YoWASP runtime expects.
export function buildTree(files) {
  const root = {};
  for (const [path, contents] of Object.entries(files)) {
    const parts = path.split('/').filter((p) => p.length > 0);
    let node = root;
    for (let i = 0; i < parts.length - 1; i++) {
      if (typeof node[parts[i]] !== 'object' || node[parts[i]] === null) node[parts[i]] = {};
      node = node[parts[i]];
    }
    node[parts[parts.length - 1]] = contents;
  }
  return root;
}

/// The in-browser compiler cannot resolve `#include "../x.h"`. Rewrite such includes to the
/// normalised path from the virtual root (only when that file really is part of the build).
export function normalizeIncludes(files) {
  const out = {};
  for (const [path, contents] of Object.entries(files)) {
    const dir = path.split('/').slice(0, -1);
    out[path] = contents.replace(/^([ \t]*#[ \t]*include[ \t]*)"([^"\n]*\.\.\/[^"\n]*)"/gm, (line, head, target) => {
      const parts = [...dir];
      for (const part of target.split('/')) {
        if (part === '..') { if (!parts.length) return line; parts.pop(); }
        else if (part !== '.' && part !== '') parts.push(part);
      }
      const resolved = parts.join('/');
      return Object.prototype.hasOwnProperty.call(files, resolved) ? `${head}"/${resolved}"` : line;
    });
  }
  return out;
}

function lookup(tree, path) {
  let node = tree;
  for (const part of path.split('/').filter((p) => p.length > 0)) {
    if (node === null || typeof node !== 'object') return undefined;
    node = node[part];
  }
  return node;
}

/// Full text of a thrown value. WebKit's `stack` omits the name and message, so add them.
export function describeError(error) {
  if (!error || typeof error !== 'object') return String(error);
  const head = (error.name || 'Error') + ': ' + (error.message || '(no message)');
  const stack = error.stack ? String(error.stack) : '(no stack trace)';
  return stack.startsWith(head) ? stack : head + '\n' + stack;
}

/// Runs only after a load failure: shows how each compiler resource is being served.
async function probeResources() {
  const names = ['bundle.js', 'llvm.core.wasm', 'llvm.core2.wasm', 'llvm.core3.wasm', 'llvm.core4.wasm', 'llvm-resources.tar'];
  const lines = [];
  for (const name of names) {
    try {
      const response = await fetch('./clang/gen/' + name);
      lines.push(name + ': HTTP ' + response.status + ', type ' + response.headers.get('content-type')
        + ', length ' + response.headers.get('content-length'));
      if (response.body) await response.body.cancel();
    } catch (error) {
      lines.push(name + ': fetch failed: ' + ((error && error.message) || error));
    }
  }
  return lines.join('\n');
}

async function init(loader) {
  if (toolchain) return { ok: true };
  if (!initPromise) {
    initPromise = (async () => {
      const started = performance.now();
      let step = 'load (fetch and compile the compiler WebAssembly)';
      try {
        post({ type: 'log', line: 'Loading C/C++ toolchain (first use takes a few seconds)…' });
        const module = await (loader ? loader() : import(BUNDLE_URL));
        post({ type: 'log', line: 'stage: compiler loaded' });
        step = 'initialise (unpack the sysroot)';
        await module.runClang();               // fetches and prepares all toolchain resources
        toolchain = module;
        post({ type: 'log', line: 'Toolchain ready in ' + Math.round(performance.now() - started) + ' ms.' });
      } catch (error) {
        let report = 'Failed step: ' + step + '\n' + describeError(error);
        if (!loader) report += '\n' + await probeResources();
        throw new Error(report);
      }
    })();
  }
  try {
    await initPromise;
    return { ok: true };
  } catch (error) {
    initPromise = null;
    return { ok: false, error: String((error && error.message) || error) };
  }
}

function failure(stage, diagnostics, exitCode = null) {
  return { ok: false, stage, diagnostics, exitCode, wasm: '' };
}

let ehLibraries = null;

/// Reads a file from Toolchain/eh.
async function readEhFile(name) {
  const url = new URL('./eh/' + name, import.meta.url);
  if (url.protocol === 'file:') {   // tests under Node
    const { readFile } = await import('node:fs/promises');
    return new Uint8Array(await readFile(url));
  }
  const response = await fetch(url);
  if (!response.ok) throw new Error('eh/' + name + ': HTTP ' + response.status);
  return new Uint8Array(await response.arrayBuffer());
}

/// The exception-enabled runtime libraries. Throws, naming the file, if one is missing or damaged.
async function loadEhLibraries() {
  if (ehLibraries) return ehLibraries;
  const manifest = JSON.parse(new TextDecoder().decode(await readEhFile('manifest.json')));
  const entries = await Promise.all(EH_LIBRARIES.map(async (name) => {
    const bytes = await readEhFile(ehFileName(name));
    const problem = await libraryProblem(bytes, manifest[name]);
    if (problem) throw new Error('eh/' + ehFileName(name) + ': ' + problem);
    return [name, bytes];
  }));
  ehLibraries = Object.fromEntries(entries);
  return ehLibraries;
}

let mtSysroot = null;

/// The threaded sysroot (scripts/build_mt_runtime.mjs) as { 'work/__mt/<path>': bytes }.
async function loadMtSysroot() {
  if (mtSysroot) return mtSysroot;
  const url = new URL('./mt/sysroot.bin', import.meta.url);
  let data;
  if (url.protocol === 'file:') {
    const { readFile } = await import('node:fs/promises');
    data = new Uint8Array(await readFile(url));
  } else {
    const response = await fetch(url);
    if (!response.ok) throw new Error('mt/sysroot.bin: HTTP ' + response.status);
    data = new Uint8Array(await response.arrayBuffer());
  }
  const size = new DataView(data.buffer, data.byteOffset).getUint32(0, true);
  let at = 4 + size;
  const files = {};
  for (const [path, length] of JSON.parse(new TextDecoder().decode(data.subarray(4, at)))) {
    if (at + length > data.length) throw new Error('mt/sysroot.bin is truncated');
    files['work/__mt/' + path] = data.subarray(at, at += length);
  }
  return (mtSysroot = files);
}

// Project builds run the compiler several times (see project.js).
async function compileProject(request) {
  const run = async (args, files) => {
    let diagnostics = '';
    const decoder = new TextDecoder();
    const sink = (bytes) => { if (bytes) diagnostics += decoder.decode(bytes, { stream: true }); };
    try {
      const tree = await toolchain.runClang(args, buildTree(files), { stdout: sink, stderr: sink, decodeASCII: false });
      return { ok: true, diagnostics, output: (path) => {
        const bytes = lookup(tree, path);
        return bytes instanceof Uint8Array && bytes.length ? bytes : null;
      } };
    } catch (error) {
      // As below: only a numeric exit code means the compiler itself rejected the program.
      if (error && typeof error.code === 'number') return { ok: false, diagnostics: diagnostics || String(error.message) };
      throw new Error(diagnostics + '\n' + describeError(error));
    }
  };
  // normalizeIncludes rewrites source text; every value here is text.
  const result = await buildProject(request, run, normalizeIncludes, loadEhLibraries, loadMtSysroot);
  if (result.ok) post({ type: 'log', line: 'stage: output is ' + result.wasm.length + ' bytes' });
  return { ...result, wasm: result.ok ? toBase64(result.wasm) : '' };
}

export async function compile(request, loader) {
  let stage = 'prepare';
  let diagnostics = '';
  try {
    const tree = request.project ? null : buildTree(normalizeIncludes(request.files));

    stage = 'init';
    const ready = await init(loader);
    if (!ready.ok) return failure('init', 'Toolchain failed to load:\n' + ready.error);

    stage = 'compile';
    post({ type: 'log', line: 'stage: compile and link' });
    if (request.project) return await compileProject(request);
    const decoder = new TextDecoder();
    const sink = (bytes) => { if (bytes) diagnostics += decoder.decode(bytes, { stream: true }); };
    const output = await toolchain.runClang(request.args, tree, { stdout: sink, stderr: sink, decodeASCII: false });

    stage = 'output';
    const wasm = lookup(output, request.output);
    if (!(wasm instanceof Uint8Array) || wasm.length === 0) {
      return failure('link', diagnostics + '\nThe compiler produced no output file.');
    }
    post({ type: 'log', line: 'stage: output is ' + wasm.length + ' bytes' });
    return { ok: true, stage: 'done', diagnostics, wasm: toBase64(wasm) };
  } catch (error) {
    // A numeric exit code means clang or wasm-ld ran and rejected the program. Anything else is a crash.
    if (stage === 'compile' && error && typeof error.code === 'number') {
      const kind = diagnostics.includes('wasm-ld:') ? 'link' : 'compile';
      return failure(kind, diagnostics || String(error.message), error.code);
    }
    return failure(stage === 'compile' ? 'compiler-crash' : stage, diagnostics + '\n' + describeError(error));
  }
}

if (typeof window !== 'undefined') {
  window.atharvCompile = (request) => compile(request);
  window.atharvInit = () => init();
  window.atharvHostReady = true;
}
