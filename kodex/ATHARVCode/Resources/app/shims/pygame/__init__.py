"""A small pygame-compatible layer for Brace: shapes, text, events and timing. No images or sound."""
import time as _t
import types as _ns
import brace_graphics as _g

QUIT, KEYDOWN, KEYUP, MOUSEBUTTONDOWN, MOUSEBUTTONUP, MOUSEMOTION = 256, 768, 769, 1025, 1026, 1024
K_SPACE, K_RETURN, K_ESCAPE = 32, 13, 27
K_RIGHT, K_LEFT, K_DOWN, K_UP = 1073741903, 1073741904, 1073741905, 1073741906
for _c in "abcdefghijklmnopqrstuvwxyz0123456789":
    globals()["K_" + _c] = ord(_c)
_keys, _mouse = set(), [0, 0]


def _hex(c):
    return c if isinstance(c, str) else "#%02x%02x%02x" % tuple(int(v) for v in c[:3])


class Rect:
    def __init__(self, x, y=None, w=None, h=None):
        if y is None: x, y, w, h = x
        elif w is None: (x, y), (w, h) = x, y
        self.x, self.y, self.width, self.height = x, y, w, h
    def __iter__(self): return iter((self.x, self.y, self.width, self.height))
    w = property(lambda s: s.width)
    h = property(lambda s: s.height)
    left = property(lambda s: s.x, lambda s, v: setattr(s, "x", v))
    top = property(lambda s: s.y, lambda s, v: setattr(s, "y", v))
    right = property(lambda s: s.x + s.width, lambda s, v: setattr(s, "x", v - s.width))
    bottom = property(lambda s: s.y + s.height, lambda s, v: setattr(s, "y", v - s.height))
    center = property(lambda s: (s.x + s.width // 2, s.y + s.height // 2),
                      lambda s, v: (setattr(s, "x", v[0] - s.width // 2), setattr(s, "y", v[1] - s.height // 2)))
    def move(self, dx, dy): return Rect(self.x + dx, self.y + dy, self.width, self.height)
    def colliderect(self, o):
        o = Rect(*o)
        return self.x < o.right and o.x < self.right and self.y < o.bottom and o.y < self.bottom
    def collidepoint(self, x, y=None):
        if y is None: x, y = x
        return self.x <= x < self.right and self.y <= y < self.bottom


class Surface:
    def __init__(self, size=(640, 480), *_): self.size = size
    def get_width(self): return self.size[0]
    def get_height(self): return self.size[1]
    def get_size(self): return self.size
    def get_rect(self, **kw):
        r = Rect(0, 0, *self.size)
        for k, v in kw.items(): setattr(r, k, v)
        return r
    def fill(self, color, rect=None):
        if rect is None: _g.clear(_hex(color))
        else: _g.rect(*Rect(*rect), color=_hex(color))
    def blit(self, source, position):
        if not isinstance(source, _Text): raise NotImplementedError("Brace pygame can only blit rendered text")
        _g.text(position[0], position[1], source.value, source.color, source.px)


_screen = Surface()


class _Text(Surface):
    def __init__(self, value, color, px):
        super().__init__((int(len(value) * px * 0.55), px))
        self.value, self.color, self.px = value, color, px


class _Font:
    def __init__(self, name=None, size=24, *_, **__): self.px = size
    def render(self, value, antialias, color, background=None): return _Text(str(value), _hex(color), self.px)


def _set_mode(size=(640, 480), *_):
    global _screen
    _screen = Surface(size)
    _g.open(*size)
    return _screen


def _events():
    kinds = {"quit": QUIT, "keydown": KEYDOWN, "keyup": KEYUP, "mousedown": MOUSEBUTTONDOWN,
             "touchstart": MOUSEBUTTONDOWN, "mouseup": MOUSEBUTTONUP, "touchend": MOUSEBUTTONUP,
             "mousemove": MOUSEMOTION, "touchmove": MOUSEMOTION}
    out = []
    for e in _g.events():
        kind = kinds.get(e["type"])
        if kind is None: continue
        if kind == KEYDOWN: _keys.add(e["key"])
        elif kind == KEYUP: _keys.discard(e["key"])
        elif kind != QUIT: _mouse[:] = [e["x"], e["y"]]
        out.append(_ns.SimpleNamespace(type=kind, key=e["key"], mod=e["mod"], unicode=e["text"],
                                       pos=(e["x"], e["y"]), button=1))
    return out


class _Pressed:
    def __getitem__(self, key): return key in _keys


class _Clock:
    def __init__(self): self.last = _t.monotonic()
    def tick(self, fps=0):
        if fps: _t.sleep(max(0, 1 / fps - (_t.monotonic() - self.last)))
        now = _t.monotonic()
        passed, self.last = int((now - self.last) * 1000), now
        return passed


def _rect(surface, color, rect, width=0, *_, **__): _g.rect(*Rect(*rect), color=_hex(color), fill=not width)
def _circle(surface, color, center, radius, width=0): _g.circle(center[0], center[1], radius, _hex(color), not width)
def _line(surface, color, a, b, width=1): _g.line(a[0], a[1], b[0], b[1], _hex(color), width)
def _polygon(surface, color, points, width=0):
    if width:
        for a, b in zip(points, list(points[1:]) + [points[0]]): _line(surface, color, a, b, width)
    else:
        _g.polygon([v for p in points for v in p], _hex(color))


_start = _t.monotonic()
init = lambda: (6, 0)
quit = lambda: None
Color = lambda r, g, b, a=255: (r, g, b)
display = _ns.SimpleNamespace(set_mode=_set_mode, set_caption=lambda *a: None, flip=_g.show,
                              update=lambda *a: _g.show(), get_surface=lambda: _screen)
draw = _ns.SimpleNamespace(rect=_rect, circle=_circle, line=_line, polygon=_polygon)
font = _ns.SimpleNamespace(init=lambda: None, Font=_Font, SysFont=_Font)
event = _ns.SimpleNamespace(get=_events, pump=_events)
key = _ns.SimpleNamespace(get_pressed=lambda: _Pressed())
mouse = _ns.SimpleNamespace(get_pos=lambda: tuple(_mouse))
time = _ns.SimpleNamespace(Clock=_Clock, delay=lambda ms: _t.sleep(ms / 1000), wait=lambda ms: _t.sleep(ms / 1000),
                           get_ticks=lambda: int((_t.monotonic() - _start) * 1000))
