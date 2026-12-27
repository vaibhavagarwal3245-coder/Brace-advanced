// Packs the wasm32-wasip1-threads sysroot (wasi-sdk 29, LLVM 21.1.4: same LLVM as the compiler) into
// ATHARVCode/Toolchain/mt/sysroot.bin: u32le header length, JSON [[path, size]], then the file bytes.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';

const root = new URL('..', import.meta.url).pathname;
const work = root + 'build/mt';
const BASE = 'https://github.com/WebAssembly/wasi-sdk/releases/download/wasi-sdk-29/';
const PINS = {
  'wasi-sysroot-29.0': 'd99d5c4b277a725b7b56bf9d591609972ecac3207520a66408927280f191f6c7',
  'libclang_rt-29.0': '6ad5dc16f16c6618a449f9f0c117b1a2cdbb47d188f31be9075b1a0b77a42baf',
};
fs.mkdirSync(work, { recursive: true });
for (const [name, sha] of Object.entries(PINS)) {
  const file = `${work}/${name}.tar.gz`;
  if (!fs.existsSync(file)) execFileSync('curl', ['-sSfL', '-o', file, BASE + name + '.tar.gz']);
  const got = crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');
  if (got !== sha) throw new Error(`${name}: sha256 ${got}, expected ${sha}`);
  execFileSync('tar', ['-xzf', file, '-C', work]);
}
const T = 'wasm32-wasip1-threads';
const sys = work + '/wasi-sysroot-29.0';
const files = [];
const add = (from, to) => files.push([to, fs.readFileSync(from)]);
const walk = (dir) => {
  for (const e of fs.readdirSync(`${sys}/${dir}`, { withFileTypes: true })) {
    const p = `${dir}/${e.name}`;
    if (e.isDirectory()) walk(p); else add(`${sys}/${p}`, p);
  }
};
walk('include/' + T);
for (const n of ['crt1.o', 'crt1-command.o', 'libc.a', 'libc++.a', 'libc++abi.a', 'libpthread.a', 'libm.a', 'libwasi-emulated-signal.a']) {
  add(`${sys}/lib/${T}/${n}`, `lib/${T}/${n}`);
}
add(`${work}/libclang_rt-29.0/wasm32-unknown-wasip1-threads/libclang_rt.builtins.a`, 'builtins.a');
const header = Buffer.from(JSON.stringify(files.map(([p, b]) => [p, b.length])));
const length = Buffer.alloc(4); length.writeUInt32LE(header.length);
const out = root + 'ATHARVCode/Toolchain/mt';
fs.mkdirSync(out, { recursive: true });
fs.writeFileSync(out + '/sysroot.bin', Buffer.concat([length, header, ...files.map(([, b]) => b)]));
console.log(`mt sysroot: ${files.length} files, ${(fs.statSync(out + '/sysroot.bin').size / 1e6).toFixed(1)} MB`);
