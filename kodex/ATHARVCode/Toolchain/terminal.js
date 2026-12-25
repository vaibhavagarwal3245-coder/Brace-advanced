// Small ANSI/VT100 screen: cursor movement, erase, SGR colours, hidden cursor.
const COLORS = ['#000', '#c44', '#4c4', '#cc4', '#66f', '#c4c', '#4cc', '#ddd', '#777', '#f66', '#6f6', '#ff6', '#99f', '#f6f', '#6ff', '#fff'];
export class Terminal {
  constructor(cols = 80, rows = 24) { this.cols = cols; this.rows = rows; this.reset(); }
  blank() { return Array.from({ length: this.cols }, () => ({ c: ' ', fg: null, bg: null })); }
  reset() { this.lines = Array.from({ length: this.rows }, () => this.blank()); this.x = 0; this.y = 0; this.fg = null; this.bg = null; this.cursor = true; this.pending = ''; }
  newline() { if (++this.y >= this.rows) { this.lines.shift(); this.lines.push(this.blank()); this.y = this.rows - 1; } }
  write(input) {
    const s = this.pending + input; this.pending = '';
    for (let i = 0; i < s.length; i++) {
      const c = s[i];
      if (c === '\x1b') {
        const m = /^\x1b\[(\??)([0-9;]*)([A-Za-z])/.exec(s.slice(i, i + 40));
        if (m) { this.csi(m[1], m[2].split(';').map(Number), m[3]); i += m[0].length - 1; continue; }
        if (/^\x1b(\[\??[0-9;]*)?$/.test(s.slice(i))) { this.pending = s.slice(i); return; } // split across writes
        continue;
      }
      if (c === '\n') { this.x = 0; this.newline(); }
      else if (c === '\r') this.x = 0;
      else if (c === '\b') this.x = Math.max(0, this.x - 1);
      else if (c === '\t') this.x = Math.min(this.cols - 1, (this.x + 8) & ~7);
      else if (c >= ' ') {
        if (this.x >= this.cols) { this.x = 0; this.newline(); }
        this.lines[this.y][this.x++] = { c, fg: this.fg, bg: this.bg };
      }
    }
  }
  csi(priv, p, cmd) {
    const n = p[0] || 1, clamp = (v, max) => Math.max(0, Math.min(max - 1, v));
    if (priv) { if (p[0] === 25) this.cursor = cmd === 'h'; return; }
    if (cmd === 'H' || cmd === 'f') { this.y = clamp((p[0] || 1) - 1, this.rows); this.x = clamp((p[1] || 1) - 1, this.cols); }
    else if (cmd === 'A') this.y = clamp(this.y - n, this.rows);
    else if (cmd === 'B') this.y = clamp(this.y + n, this.rows);
    else if (cmd === 'C') this.x = clamp(this.x + n, this.cols);
    else if (cmd === 'D') this.x = clamp(this.x - n, this.cols);
    else if (cmd === 'J') {
      if (p[0] >= 2) this.lines = this.lines.map(() => this.blank());
      else { this.csi('', [0], 'K'); for (let r = this.y + 1; r < this.rows; r++) this.lines[r] = this.blank(); }
    } else if (cmd === 'K') {
      const from = p[0] === 0 || !p[0] ? this.x : 0, to = p[0] === 1 ? this.x + 1 : this.cols;
      for (let k = from; k < Math.min(to, this.cols); k++) this.lines[this.y][k] = { c: ' ', fg: null, bg: this.bg };
    } else if (cmd === 'm') {
      for (const v of p) {
        if (v === 0) { this.fg = null; this.bg = null; }
        else if (v >= 30 && v <= 37) this.fg = COLORS[v - 30];
        else if (v >= 90 && v <= 97) this.fg = COLORS[v - 82];
        else if (v >= 40 && v <= 47) this.bg = COLORS[v - 40];
        else if (v === 39) this.fg = null;
        else if (v === 49) this.bg = null;
      }
    }
  }
  text() { return this.lines.map((l) => l.map((c) => c.c).join('').trimEnd()).join('\n'); }
}
