"""Small 3D engine for Brace's graphics window. Pure Python: flat shading, painter's algorithm.

    import brace3d as b3
    b3.view(b3.torus())          # drag to rotate, press Stop to finish
"""
import colorsys
import math
import time

import brace_graphics as g


class Mesh:
    def __init__(self, vertices, faces, color="#9e6bff", double_sided=False):
        self.vertices = [tuple(map(float, v)) for v in vertices]
        self.faces = [tuple(f) for f in faces]     # counter-clockwise seen from outside
        self.color = color                          # "#rrggbb" or one colour per face
        self.double_sided = double_sided


def cube(size=2.0, color="#9e6bff"):
    s = size / 2
    v = [(x, y, z) for x in (-s, s) for y in (-s, s) for z in (-s, s)]
    f = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    return Mesh(v, f, color)


def sphere(radius=1.3, rows=14, columns=20, color="#57dbff"):
    v = [(0.0, radius, 0.0)]
    for i in range(1, rows):
        a = math.pi * i / rows
        for j in range(columns):
            b = 2 * math.pi * j / columns
            v.append((radius * math.sin(a) * math.cos(b), radius * math.cos(a), radius * math.sin(a) * math.sin(b)))
    bottom = len(v)
    v.append((0.0, -radius, 0.0))

    def at(i, j):
        return 1 + (i - 1) * columns + j % columns

    f = [(0, at(1, j + 1), at(1, j)) for j in range(columns)]
    f += [(at(i, j), at(i, j + 1), at(i + 1, j + 1), at(i + 1, j)) for i in range(1, rows - 1) for j in range(columns)]
    f += [(bottom, at(rows - 1, j), at(rows - 1, j + 1)) for j in range(columns)]
    return Mesh(v, f, color)


def torus(radius=1.2, tube=0.45, rows=24, columns=14, color="#ff66bd"):
    v = []
    for i in range(rows):
        a = 2 * math.pi * i / rows
        for j in range(columns):
            b = 2 * math.pi * j / columns
            r = radius + tube * math.cos(b)
            v.append((r * math.cos(a), tube * math.sin(b), r * math.sin(a)))

    def at(i, j):
        return (i % rows) * columns + j % columns

    f = [(at(i, j), at(i, j + 1), at(i + 1, j + 1), at(i + 1, j)) for i in range(rows) for j in range(columns)]
    return Mesh(v, f, color)


def surface(function, span=3.0, steps=28):
    """Plot y = function(x, z), coloured by height."""
    half = span / 2
    coords = [-half + span * i / steps for i in range(steps + 1)]
    v = [(x, float(function(x, z)), z) for x in coords for z in coords]
    n = steps + 1
    f = [(i * n + j, i * n + j + 1, (i + 1) * n + j + 1, (i + 1) * n + j) for i in range(steps) for j in range(steps)]
    low = min(p[1] for p in v)
    height = (max(p[1] for p in v) - low) or 1.0
    colors = []
    for face in f:
        t = (sum(v[k][1] for k in face) / 4 - low) / height
        r, gr, b = colorsys.hsv_to_rgb(0.75 - 0.6 * t, 0.7, 1.0)
        colors.append("#%02x%02x%02x" % (int(r * 255), int(gr * 255), int(b * 255)))
    return Mesh(v, f, colors, double_sided=True)


def _rotate(point, yaw, pitch):
    x, y, z = point
    x, z = x * math.cos(yaw) + z * math.sin(yaw), -x * math.sin(yaw) + z * math.cos(yaw)
    y, z = y * math.cos(pitch) - z * math.sin(pitch), y * math.sin(pitch) + z * math.cos(pitch)
    return x, y, z


def project(mesh, yaw, pitch, width, height, distance=5.0):
    """Return the visible faces as (depth, screen points, colour), farthest first."""
    points = [_rotate(v, yaw, pitch) for v in mesh.vertices]
    camera = (0.0, 0.0, distance)
    focal = min(width, height) * 1.1
    light = (0.35, 0.55, 0.76)
    result = []
    for index, face in enumerate(mesh.faces):
        p = [points[i] for i in face]
        if any(q[2] >= distance - 0.1 for q in p):
            continue
        # Newell's method: works for quads and for triangles.
        nx = ny = nz = 0.0
        for a, b in zip(p, p[1:] + p[:1]):
            nx += (a[1] - b[1]) * (a[2] + b[2])
            ny += (a[2] - b[2]) * (a[0] + b[0])
            nz += (a[0] - b[0]) * (a[1] + b[1])
        length = math.sqrt(nx * nx + ny * ny + nz * nz)
        if length == 0:
            continue
        nx, ny, nz = nx / length, ny / length, nz / length
        centre = [sum(c) / len(p) for c in zip(*p)]
        facing = sum(n * (c - m) for n, c, m in zip((nx, ny, nz), camera, centre))
        if facing <= 0:
            if not mesh.double_sided:
                continue
            nx, ny, nz = -nx, -ny, -nz
        shade = 0.28 + 0.72 * max(0.0, nx * light[0] + ny * light[1] + nz * light[2])
        base = mesh.color[index] if isinstance(mesh.color, list) else mesh.color
        rgb = [min(255, int(int(base[i:i + 2], 16) * shade)) for i in (1, 3, 5)]
        screen = []
        for x, y, z in p:
            scale = focal / (distance - z)
            screen += [round(width / 2 + x * scale, 1), round(height / 2 - y * scale, 1)]
        result.append((centre[2], screen, "#%02x%02x%02x" % tuple(rgb)))
    result.sort(key=lambda item: item[0])
    return result


def draw(mesh, yaw=0.6, pitch=0.4, width=800, height=600, distance=5.0, background="#0b0914"):
    """Draw one frame. Call brace_graphics.open(width, height) first."""
    g.clear(background)
    for _, points, color in project(mesh, yaw, pitch, width, height, distance):
        g.polygon(points, color)
    g.show()


def view(mesh, width=800, height=600, spin=0.6, seconds=None):
    """Spin the mesh; drag to rotate it. Runs until Stop, or for `seconds`."""
    g.open(width, height)
    yaw, pitch, last = 0.6, 0.4, None
    start = previous = time.monotonic()
    while seconds is None or time.monotonic() - start < seconds:
        for event in g.events():
            if event["type"] == "mousedown":
                last = (event["x"], event["y"])
            elif event["type"] == "mouseup":
                last = None
            elif event["type"] == "mousemove" and last:
                yaw += (event["x"] - last[0]) * 0.01
                pitch = max(-1.5, min(1.5, pitch + (event["y"] - last[1]) * 0.01))
                last = (event["x"], event["y"])
        now = time.monotonic()
        if last is None:
            yaw += spin * (now - previous)
        previous = now
        draw(mesh, yaw, pitch, width, height)
        g.wait(1 / 30)
