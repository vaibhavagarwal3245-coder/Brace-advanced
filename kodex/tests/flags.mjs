// The C++ flags the app really uses, read from ClangToolchain.swift so tests cannot drift from it.
import fs from 'node:fs';

const swift = fs.readFileSync(new URL('../ATHARVCode/Runtime/ClangToolchain.swift', import.meta.url), 'utf8');
const match = swift.match(/"extra": \[("-[^\]]*)\], "libs": \["-lc\+\+"/);
if (!match) throw new Error('C++ flags not found in ClangToolchain.swift');
export const cppExtra = JSON.parse('[' + match[1] + ']');
