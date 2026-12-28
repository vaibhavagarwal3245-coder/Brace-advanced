"""Basic tkinter for Brace: Canvas shapes, Label, Button, after, bind and mainloop."""
import math
import time
import brace_graphics as g

END, BOTH, LEFT, RIGHT, TOP, BOTTOM, X, Y = "end", "both", "left", "right", "top", "bottom", "x", "y"
_root = None
_COLORS = {"white": "#ffffff", "black": "#000000"}


def _c(color): return _COLORS.get(color, color)


class Tk:
    def __init__(self):
        global _root
        _root = self
        self.width, self.height, self.widgets, self.timers, self.binds, self.alive = 480, 360, [], [], {}, True
    def title(self, *_): pass
    def resizable(self, *_): pass
    def geometry(self, spec): self.width, self.height = (int(v) for v in spec.split("+")[0].split("x"))
    def after(self, ms, fn=None, *args): self.timers.append((time.monotonic() + ms / 1000, fn, args))
    def bind(self, name, fn): self.binds[name] = fn
    bind_all = bind
    def destroy(self): self.alive = False
    quit = destroy
    def update(self):
        for event in g.events():
            if event["type"] == "quit": self.alive = False
            elif event["type"] in ("mousedown", "touchstart"): self._click(event)
            elif event["type"] == "keydown": self._key(event)
        now = time.monotonic()
        due = [t for t in self.timers if t[0] <= now]
        self.timers = [t for t in self.timers if t[0] > now]
        for _, fn, args in due:
            if fn: fn(*args)
        g.clear("#0e171d")
        y = 8
        for widget in self.widgets: y = widget._draw(y)
        g.show()
    def _click(self, e):
        for w in self.widgets:
            top, bottom = w.area
            if top <= e["y"] < bottom:
                if isinstance(w, Button) and w.options.get("command"): w.options["command"]()
                fn = w.binds.get("<Button-1>")
                if fn: fn(Event(e["x"], e["y"] - top))
        if "<Button-1>" in self.binds: self.binds["<Button-1>"](Event(e["x"], e["y"]))
    def _key(self, e):
        names = {1073741903: "Right", 1073741904: "Left", 1073741905: "Down", 1073741906: "Up", 32: "space", 13: "Return"}
        name = names.get(e["key"], e["text"] or (chr(e["key"]) if 32 < e["key"] < 127 else ""))
        for pattern in ("<Key>", "<KeyPress>", "<%s>" % name, name):
            if pattern in self.binds: self.binds[pattern](Event(keysym=name, char=e["text"]))
    def mainloop(self):
        g.open(self.width, self.height)
        while self.alive:
            self.update()
            time.sleep(1 / 30)


class Event:
    def __init__(self, x=0, y=0, keysym="", char=""): self.x, self.y, self.keysym, self.char = x, y, keysym, char


class Widget:
    def __init__(self, master=None, **options):
        self.root, self.options, self.binds, self.area = master or _root or Tk(), options, {}, (0, 0)
    def pack(self, **_):
        if self not in self.root.widgets: self.root.widgets.append(self)
    def grid(self, **_): self.pack()
    place = grid
    def config(self, **options): self.options.update(options)
    configure = config
    def bind(self, name, fn): self.binds[name] = fn
    def __setitem__(self, k, v): self.options[k] = v
    def __getitem__(self, k): return self.options.get(k)


class Label(Widget):
    def _draw(self, y):
        g.text(12, y, self.options.get("text", ""), _c(self.options.get("fg", "#ffffff")), 18)
        self.area = (y, y + 28)
        return y + 32


class Button(Widget):
    def _draw(self, y):
        label = str(self.options.get("text", ""))
        g.rect(12, y, max(90, len(label) * 11 + 24), 34, _c(self.options.get("bg", "#1f5f66")))
        g.text(24, y + 7, label, _c(self.options.get("fg", "#ffffff")), 18)
        self.area = (y, y + 34)
        return y + 42


class Frame(Widget):
    def _draw(self, y): return y


class Canvas(Widget):
    def __init__(self, master=None, width=400, height=300, **options):
        super().__init__(master, width=width, height=height, **options)
        self.items, self.next = {}, 1
    def _add(self, kind, coords, options):
        if len(coords) == 1: coords = coords[0]
        flat = []
        for v in coords: flat.extend(v if isinstance(v, (tuple, list)) else [v])
        self.items[self.next] = [kind, flat, options]
        self.next += 1
        return self.next - 1
    def create_line(self, *c, **o): return self._add("line", c, o)
    def create_rectangle(self, *c, **o): return self._add("rect", c, o)
    def create_oval(self, *c, **o): return self._add("oval", c, o)
    def create_polygon(self, *c, **o): return self._add("poly", c, o)
    def create_text(self, *c, **o): return self._add("text", c, o)
    def delete(self, item):
        if item == "all": self.items.clear()
        else: self.items.pop(item, None)
    def coords(self, item, *c):
        if c: self.items[item][1] = list(c[0] if len(c) == 1 else c)
        return list(self.items[item][1])
    def move(self, item, dx, dy):
        p = self.items[item][1]
        p[:] = [v + (dx if i % 2 == 0 else dy) for i, v in enumerate(p)]
    def itemconfig(self, item, **o): self.items[item][2].update(o)
    def _draw(self, top):
        g.rect(0, top, self.options["width"], self.options["height"], _c(self.options.get("bg", "#000000")))
        for kind, p, o in self.items.values():
            p = [v + (top if i % 2 else 0) for i, v in enumerate(p)]
            fill, edge, wide = _c(o.get("fill", "")), _c(o.get("outline", "#ffffff")), o.get("width", 1)
            if kind == "line":
                for i in range(0, len(p) - 2, 2): g.line(*p[i:i + 4], fill or "#ffffff", wide)
            elif kind == "text":
                g.text(p[0] - len(str(o.get("text", ""))) * 4, p[1] - 8, o.get("text", ""), fill or "#ffffff", 16)
            else:
                if kind == "rect": points = [p[0], p[1], p[2], p[1], p[2], p[3], p[0], p[3]]
                elif kind == "oval":
                    cx, cy, rx, ry = (p[0] + p[2]) / 2, (p[1] + p[3]) / 2, abs(p[2] - p[0]) / 2, abs(p[3] - p[1]) / 2
                    points = []
                    for i in range(36):
                        a = i * math.pi / 18
                        points += [cx + rx * math.cos(a), cy + ry * math.sin(a)]
                else: points = p
                if fill: g.polygon(points, fill)
                if edge:
                    loop = points + points[:2]
                    for i in range(0, len(points), 2): g.line(*loop[i:i + 4], edge, wide)
        self.area = (top, top + self.options["height"])
        return self.area[1] + 8


def mainloop(): (_root or Tk()).mainloop()
