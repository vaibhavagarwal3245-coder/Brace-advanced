import { Terminal } from './terminal.js';
const canvas = document.getElementById('screen'), ctx = canvas.getContext('2d'), keys = document.getElementById('keys');
const term = new Terminal();
let mode = 'gfx';
const post = (m) => { try { window.webkit.messageHandlers.brace.postMessage(m); } catch (_) { /* preview outside the app */ } };
const send = (type, f = {}) => post({ k: 'event', type, code: 0, x: 0, y: 0, mod: 0, text: '', ...f });

function fit() {
  const viewport = window.visualViewport;
  const width = viewport ? viewport.width : innerWidth;
  const height = viewport ? viewport.height : innerHeight;
  const s = Math.min(width / canvas.width, height / canvas.height);
  canvas.style.width = canvas.width * s + 'px';
  canvas.style.height = canvas.height * s + 'px';
  canvas.style.left = '50%';
  canvas.style.top = '50%';
}
function size(w, h) { if (canvas.width !== w || canvas.height !== h) { canvas.width = w; canvas.height = h; } fit(); }
function drawTerminal() {
  size(800, 480); ctx.fillStyle = '#111'; ctx.fillRect(0, 0, 800, 480); ctx.font = '16px ui-monospace, Menlo, monospace'; ctx.textBaseline = 'top';
  term.lines.forEach((line, y) => line.forEach((cell, x) => {
    if (cell.bg) { ctx.fillStyle = cell.bg; ctx.fillRect(x * 10, y * 20, 10, 20); }
    if (cell.c !== ' ') { ctx.fillStyle = cell.fg || '#ddd'; ctx.fillText(cell.c, x * 10, y * 20 + 2); }
  }));
  if (term.cursor) { ctx.fillStyle = '#ddd'; ctx.fillRect(term.x * 10, term.y * 20 + 17, 10, 2); }
}
window.braceReset = () => { mode = 'gfx'; keys.blur(); keys.value = ''; term.reset(); ctx.clearRect(0, 0, canvas.width, canvas.height); };
window.braceOpen = (w, h, title) => { mode = 'gfx'; size(w, h); document.title = title; };
window.braceFrame = (data, w, h) => {
  const bin = atob(data), px = new Uint8ClampedArray(bin.length);
  for (let i = 0; i < bin.length; i++) px[i] = bin.charCodeAt(i);
  for (let i = 3; i < px.length; i += 4) px[i] = 255;
  size(w, h); ctx.putImageData(new ImageData(px, w, h), 0, 0);
};
window.braceCommands = (json) => {
  for (const c of JSON.parse(json)) {
    const [op, ...a] = c;
    if (op === 'open') size(a[0], a[1]);
    else if (op === 'clear') { ctx.fillStyle = a[0]; ctx.fillRect(0, 0, canvas.width, canvas.height); }
    else if (op === 'rect') { ctx.fillStyle = ctx.strokeStyle = a[4]; if (a[5]) ctx.fillRect(a[0], a[1], a[2], a[3]); else ctx.strokeRect(a[0] + 0.5, a[1] + 0.5, a[2] - 1, a[3] - 1); }
    else if (op === 'line') { ctx.strokeStyle = a[4]; ctx.lineWidth = a[5]; ctx.beginPath(); ctx.moveTo(a[0], a[1]); ctx.lineTo(a[2], a[3]); ctx.stroke(); ctx.lineWidth = 1; }
    else if (op === 'poly') {
      const p = a[0]; ctx.fillStyle = ctx.strokeStyle = a[1]; ctx.beginPath(); ctx.moveTo(p[0], p[1]);
      for (let i = 2; i < p.length; i += 2) ctx.lineTo(p[i], p[i + 1]);
      ctx.closePath(); ctx.fill(); ctx.stroke();
    }
    else if (op === 'circle') { ctx.fillStyle = ctx.strokeStyle = a[3]; ctx.beginPath(); ctx.arc(a[0], a[1], a[2], 0, 2 * Math.PI); if (a[4]) ctx.fill(); else ctx.stroke(); }
    else if (op === 'text') { ctx.fillStyle = a[3]; ctx.font = a[4] + 'px sans-serif'; ctx.textBaseline = 'top'; ctx.fillText(a[2], a[0], a[1]); }
  }
};
window.braceShowTerminal = () => { mode = 'term'; drawTerminal(); };
window.braceTerminal = (text) => { term.write(text); drawTerminal(); };
window.braceRaw = () => {};

// Keyboard. A hidden text field also brings up the iPad on-screen keyboard.
const SPECIAL = { Enter: [13, '\n'], Backspace: [8, '\x7f'], Tab: [9, '\t'], Escape: [27, '\x1b'], Delete: [127, '\x1b[3~'],
  ArrowUp: [0x40000052, '\x1b[A'], ArrowDown: [0x40000051, '\x1b[B'], ArrowRight: [0x4000004f, '\x1b[C'], ArrowLeft: [0x40000050, '\x1b[D'] };
const mods = (e) => (e.shiftKey ? 1 : 0) | (e.ctrlKey ? 0x40 : 0) | (e.altKey ? 0x100 : 0);
function typed(ch) {
  if (mode === 'term') post({ k: 'stdin', data: ch });
  else { const code = ch.toLowerCase().codePointAt(0); send(2, { code }); send(4, { text: ch }); send(3, { code }); }
}
addEventListener('keydown', (e) => {
  const sp = SPECIAL[e.key];
  if (sp) { e.preventDefault(); if (mode === 'term') post({ k: 'stdin', data: sp[1] }); else send(2, { code: sp[0], mod: mods(e) }); }
  else if (e.key.length === 1) {
    e.preventDefault();
    if (mode === 'term') post({ k: 'stdin', data: e.ctrlKey ? String.fromCharCode(e.key.toUpperCase().charCodeAt(0) & 31) : e.key });
    else { send(2, { code: e.key.toLowerCase().codePointAt(0), mod: mods(e) }); if (!e.ctrlKey && !e.metaKey) send(4, { text: e.key }); }
  }
});
addEventListener('keyup', (e) => { if (mode === 'gfx') { const sp = SPECIAL[e.key]; if (sp || e.key.length === 1) send(3, { code: sp ? sp[0] : e.key.toLowerCase().codePointAt(0), mod: mods(e) }); } });
keys.addEventListener('input', () => { for (const ch of keys.value) typed(ch); keys.value = ''; }); // on-screen keyboard
document.getElementById('kbd').addEventListener('click', () => keys.focus());

// Pointer and touch. Touch also produces mouse events, as SDL does by default.
const pos = (e) => { const r = canvas.getBoundingClientRect(); return { x: Math.round((e.clientX - r.left) * canvas.width / r.width), y: Math.round((e.clientY - r.top) * canvas.height / r.height) }; };
function pointer(e, mouseType) {
  e.preventDefault();
  const p = pos(e), button = e.button === 2 ? 3 : e.button === 1 ? 2 : 1;
  // Treat a finger tap as one SDL mouse action. Sending both finger and mouse
  // events made apps that handled both APIs process a single tap twice.
  send(mouseType, { code: button, ...p });
}
canvas.addEventListener('pointerdown', (e) => { canvas.setPointerCapture(e.pointerId); pointer(e, 5); });
canvas.addEventListener('pointerup', (e) => pointer(e, 6));
canvas.addEventListener('pointermove', (e) => {
  const p = pos(e);
  send(7, { code: 0, ...p });
});
addEventListener('resize', fit);
post({ k: 'ready' });
