// Loads the real display.js against a minimal fake DOM; checks the ANSI screen, input routing and Python draw lists.
import assert from 'assert/strict';
const posts = [], calls = [], on = {}, els = {}; let focusCount = 0, blurCount = 0;
const ctx = new Proxy({}, {get: (t, k) => k in t ? t[k] : (...a) => calls.push([k, ...a]), set: (t, k, v) => (t[k] = v, true)});
const el = (id) => els[id] ??= {width: 640, height: 480, style: {}, value: '', h: {}, getContext: () => ctx, focus() { focusCount++; }, blur() { blurCount++; }, setPointerCapture() {},
  getBoundingClientRect: () => ({left: 0, top: 0, width: 360, height: 480}), addEventListener(n, f) { this.h[n] = f; }};
Object.assign(globalThis, {window: globalThis, innerWidth: 800, innerHeight: 600, document: {getElementById: el},
  addEventListener: (n, f) => on[n] = f, webkit: {messageHandlers: {brace: {postMessage: (m) => posts.push(m)}}}});
await import('../../ATHARVCode/Toolchain/display.js');
const {Terminal} = await import('../../ATHARVCode/Toolchain/terminal.js');
assert.equal(posts[0].k, 'ready');
braceReset();
assert.equal(blurCount, 1, 'starting a run must dismiss any previously open software keyboard');
const t = new Terminal(20, 3);
t.write('abc\x1b[2J\x1b[Hx=5\x1b['); t.write('32mok\x1b[0m\x1b[K\nnext');   // escape split across two writes
assert.equal(t.text(), 'x=5ok\nnext\n');
const key = (k) => on.keydown({key: k, preventDefault() {}});
braceOpen(360, 480, 't'); posts.length = 0; key('7');
assert.deepEqual(posts.map((p) => p.type), [2, 4]);
els.screen.h.pointerdown({clientX: 30, clientY: 150, button: 0, pointerId: 4, pointerType: 'touch', preventDefault() {}});
assert.deepEqual(posts.slice(2).map((p) => [p.type, p.x, p.y]), [[5, 30, 150]]);
braceShowTerminal(); posts.length = 0; key('d'); key('ArrowUp');
assert.equal(focusCount, 0, 'switching to terminal must not open the software keyboard');
assert.deepEqual(posts.map((p) => p.data), ['d', '\x1b[A']);
els.kbd.h.click();
assert.equal(focusCount, 1, 'keyboard opens only after the user taps Keyboard');
calls.length = 0; braceCommands(JSON.stringify([['rect', 1, 2, 3, 4, '#f00', true], ['text', 5, 6, 'hi', '#fff', 12]]));
assert.deepEqual(calls.map((c) => c[0]), ['fillRect', 'fillText']);
console.log('display.js: terminal, keyboard, touch and draw-list checks OK');
