"""Brace graphics for Python. Draws on the same display that C/C++ programs use.

    import brace_graphics as g
    g.open(400, 300); g.clear("#102"); g.text(20, 20, "Hello"); g.show()
    for event in g.events(): ...
"""
import json
import time
import _atharv

_ops = []
_NAMES = {1: "quit", 2: "keydown", 3: "keyup", 4: "text", 5: "mousedown", 6: "mouseup", 7: "mousemove",
          8: "touchstart", 9: "touchend", 10: "touchmove"}


def open(width=640, height=480):
    _atharv.reset_events()
    _ops.append(["open", int(width), int(height)])
    show()


def clear(color="#000"):
    _ops.append(["clear", color])


def rect(x, y, w, h, color="#fff", fill=True):
    _ops.append(["rect", x, y, w, h, color, fill])


def line(x1, y1, x2, y2, color="#fff", width=1):
    _ops.append(["line", x1, y1, x2, y2, color, width])


def circle(x, y, radius, color="#fff", fill=True):
    _ops.append(["circle", x, y, radius, color, fill])


def polygon(points, color="#fff"):
    """Filled polygon; points is a flat list [x1, y1, x2, y2, ...]."""
    _ops.append(["poly", points, color])


def text(x, y, value, color="#fff", size=20):
    _ops.append(["text", x, y, str(value), color, size])


def show():
    """Send everything drawn since the last show()."""
    if _ops:
        _atharv.gfx(json.dumps(_ops))
        _ops.clear()


def events():
    """Yield queued events as dictionaries."""
    while True:
        e = _atharv.event()
        if e is None:
            return
        kind, code, x, y, mod, typed = e
        yield {"type": _NAMES.get(kind, "unknown"), "key": code, "x": x, "y": y, "mod": mod, "text": typed}


def wait(seconds=1 / 60):
    time.sleep(seconds)
