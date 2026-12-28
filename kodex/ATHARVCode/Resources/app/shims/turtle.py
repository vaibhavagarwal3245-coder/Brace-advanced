"""Basic turtle graphics for Brace."""
import math
import time
import brace_graphics as g

_W, _H = 600, 500
_opened = False


class Turtle:
    def __init__(self):
        global _opened
        if not _opened:
            g.open(_W, _H); g.clear("#0e171d"); g.show()
            _opened = True
        self.x = self.y = self.angle = 0.0
        self.down, self.ink, self.wide = True, "#73d9db", 2
    def goto(self, x, y=None):
        if y is None: x, y = x
        if self.down:
            g.line(_W / 2 + self.x, _H / 2 - self.y, _W / 2 + x, _H / 2 - y, self.ink, self.wide)
            g.show()
            time.sleep(0.005)
        self.x, self.y = x, y
    setpos = setposition = goto
    def forward(self, d):
        a = math.radians(self.angle)
        self.goto(self.x + d * math.cos(a), self.y + d * math.sin(a))
    fd = forward
    def backward(self, d): self.forward(-d)
    bk = back = backward
    def left(self, a): self.angle = (self.angle + a) % 360
    lt = left
    def right(self, a): self.left(-a)
    rt = right
    def setheading(self, a): self.angle = a
    seth = setheading
    def penup(self): self.down = False
    pu = up = penup
    def pendown(self): self.down = True
    pd = down = pendown
    def color(self, c, *_): self.ink = c
    pencolor = color
    def pensize(self, w): self.wide = w
    width = pensize
    def circle(self, r, extent=360):
        steps = max(12, int(abs(extent) / 8))
        turn = extent / steps
        side = 2 * r * math.sin(math.radians(abs(turn) / 2)) * (1 if r > 0 else -1)
        for _ in range(steps):
            self.left(turn / 2 if r > 0 else -turn / 2); self.forward(abs(side))
            self.left(turn / 2 if r > 0 else -turn / 2)
    def speed(self, *_): pass
    def hideturtle(self): pass
    ht = hideturtle
    def home(self): self.goto(0, 0); self.angle = 0


_default = None


def _pen():
    global _default
    _default = _default or Turtle()
    return _default


def __getattr__(name):
    if name in ("done", "mainloop", "exitonclick", "bye"): return lambda: g.show()
    if hasattr(Turtle, name): return lambda *a: getattr(_pen(), name)(*a)
    raise AttributeError(name)
