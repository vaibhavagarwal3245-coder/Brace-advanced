"""Builds the intro reactor (points and lines in 3D) and optionally renders a preview: make_intro.py [preview_dir]"""
import math, struct, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

TEAL, DIM, ORANGE, PALE, GREY = range(5)
TAU = 2 * math.pi
rng = np.random.default_rng(7)
R_ = rng.random


class Part:
    def __init__(s, x, y, spin):
        s.x, s.y, s.spin, s.p, s.l = x, y, spin, {}, {}
    def pts(s, c, a): s.p.setdefault(c, []).append(np.asarray(a, float))
    def seg(s, c, a): s.l.setdefault(c, []).append(np.asarray(a, float))
    def arc(s, r, z, c, a0=0, a1=TAU, dash=0):
        n = max(8, int(r * (a1 - a0) / 3))
        a = np.linspace(a0, a1, n + 1)
        q = np.c_[r * np.cos(a), r * np.sin(a), np.full(n + 1, z)]
        i = np.arange(n)
        if dash: i = i[(i // dash) % 2 == 0]
        s.seg(c, np.stack([q[i], q[i + 1]], 1).reshape(-1, 3))
    def ticks(s, r0, r1, z, n, c):
        a = np.arange(n) / n * TAU
        u = np.c_[np.cos(a), np.sin(a), np.zeros(n)]
        s.seg(c, np.stack([u * r0, u * r1], 1).reshape(-1, 3) + [0, 0, z])
    def dust(s, r, z, n, c, jr=1.0, jz=1.0):
        a, rr = R_(n) * TAU, r + rng.normal(0, jr, n)
        s.pts(c, np.c_[rr * np.cos(a), rr * np.sin(a), z + rng.normal(0, jz, n)])
    def beads(s, r, z, n, c, size):
        t = np.linspace(0, TAU, 11)
        for a in np.arange(n) / n * TAU:
            q = np.c_[r * math.cos(a) + size * np.cos(t), r * math.sin(a) + size * np.sin(t), np.full(11, z)]
            s.seg(c, np.stack([q[:-1], q[1:]], 1).reshape(-1, 3))
    def struts(s, r, z0, z1, n, c):
        for a in np.arange(n) / n * TAU:
            x, y = r * math.cos(a), r * math.sin(a)
            s.seg(c, [[x, y, z0], [x, y, z1]])


def disc(x, y, R, depth, spin):
    p = Part(x, y, spin)
    for k, z in enumerate(np.linspace(-depth, depth, 4)):
        r = R * (1.0, 0.86, 0.68, 0.52)[k]
        c = ORANGE if k == 2 else TEAL
        for dr, col in ((0, c), (-7, DIM)):
            p.arc(r + dr, z, col)
        p.arc(r * 0.91, z + 3, ORANGE if k % 2 else c, dash=3)
        p.ticks(r, r * 1.05, z, int(r * 0.9), DIM)
        p.dust(r * 1.09, z, int(r * 4), PALE if k == 0 else TEAL, 0.8, 1.5)
        p.dust(r * 0.87, z, int(r * 6), ORANGE if k % 2 else TEAL, r * 0.025, 3)
        for _ in range(7):
            a, w, rr = R_() * TAU, 0.2 + R_() * 0.8, r * (0.76 + R_() * 0.38)
            col = (TEAL, PALE, ORANGE, DIM)[rng.integers(4)]
            zz = z + rng.normal() * 5
            for d in (0, 2.5, 5): p.arc(rr + d, zz, col, a, a + w, dash=int(rng.integers(0, 3)))
        p.beads(r * 0.97, z + 4, 8 + k * 3, PALE if k % 2 == 0 else ORANGE, R * 0.028)
    p.struts(R * 0.9, -depth, depth, 28, DIM)
    p.ticks(R * 1.15, R * 1.22, -depth, 96, TEAL)
    p.arc(R * 1.25, -depth, GREY, dash=2)
    p.arc(R * 1.13, depth * 0.4, DIM)
    p.dust(R * 1.19, 0, int(R * 6), DIM, R * 0.05, depth)
    return p


def coil(x, y, r, length, spin):
    p = Part(x, y, spin)
    for z in np.linspace(-length / 2, length / 2, 15):
        p.arc(r, z, ORANGE)
        p.dust(r * 1.08, z, 70, ORANGE, 0.6, 1)
    p.struts(r * 1.12, -length / 2, length / 2, 10, TEAL)
    for z in (-length / 2 - 5, length / 2 + 5):
        for f, c in ((1.35, TEAL), (1.6, PALE), (1.9, DIM)): p.arc(r * f, z, c)
        p.ticks(r * 1.35, r * 1.6, z, 30, TEAL)
    return p


def core(x, y, R):
    p = Part(x, y, 0.25)
    for c, n in ((ORANGE, 13000), (TEAL, 1800), (PALE, 900)):
        v = rng.normal(size=(n, 3))
        v /= np.linalg.norm(v, axis=1)[:, None]
        lump = 1 + 0.24 * np.sin(v[:, 0] * 7) * np.sin(v[:, 1] * 8) * np.sin(v[:, 2] * 6)
        p.pts(c, v * (R * lump * (0.55 + 0.45 * R_(n) ** 0.3))[:, None])
    for i in range(90):
        v = rng.normal(size=3)
        path = []
        for _ in range(16):
            v = v / np.linalg.norm(v) + rng.normal(0, 0.13, 3)
            path.append(v / np.linalg.norm(v) * R * 1.1)
        q = np.array(path)
        p.seg((ORANGE, ORANGE, TEAL, PALE)[i % 4], np.stack([q[:-1], q[1:]], 1).reshape(-1, 3))
    return p


parts = [
    disc(205, 645, 58, 14, 0.5), coil(258, 610, 21, 92, 1.2), disc(303, 577, 56, 16, -0.4),
    disc(372, 532, 152, 26, 0.12), disc(424, 496, 138, 34, -0.2), disc(450, 476, 82, 18, 0.35),
    disc(522, 458, 52, 10, -0.6), core(610, 420, 80), disc(680, 378, 52, 10, 0.6),
    disc(782, 327, 108, 22, -0.3), disc(818, 302, 172, 40, 0.14), disc(884, 270, 136, 28, -0.18),
    disc(952, 236, 74, 18, 0.4), coil(1012, 200, 25, 104, -1.2), disc(1066, 170, 46, 12, -0.5), disc(1114, 142, 40, 8, 0.7),
]


def export(path):
    with open(path, "wb") as f:
        f.write(struct.pack("<i", len(parts)))
        for p in parts:
            groups = [(c, 0, np.concatenate(v)) for c, v in p.p.items()] + [(c, 1, np.concatenate(v)) for c, v in p.l.items()]
            f.write(struct.pack("<iiii", int(p.x), int(p.y), int(p.spin * 1000), len(groups)))
            for c, kind, a in groups:
                f.write(struct.pack("<iii", c, kind, len(a)))
                f.write(a.astype("<f4").tobytes())


COLORS = [(105, 208, 212), (45, 108, 124), (242, 136, 54), (204, 222, 226), (88, 104, 116)]
ALPHA = [0.42, 0.45, 0.55, 0.28, 0.35]
A, K = math.radians(30), 0.62
D = np.array([math.sqrt(1 - K * K) * math.cos(A), math.sqrt(1 - K * K) * math.sin(A), -K])
E1 = np.array([-math.sin(A), math.cos(A), 0])
M = np.stack([E1, np.cross(D, E1), D])


def frame(t):
    masks = [Image.new("L", (1280, 800)) for _ in COLORS]
    draws = [ImageDraw.Draw(m) for m in masks]
    for p in parts:
        g = min(max((t - abs(p.x - 610) / 1000) / 1.8, 0), 1)
        g = g * g * (3 - 2 * g)
        if g == 0: continue
        ca, sa = math.cos(p.spin * t), math.sin(p.spin * t)
        origin = np.array([610 + (p.x - 610) * g, 420 + (p.y - 420) * g])
        for kind, groups in enumerate((p.p, p.l)):
            for c, v in groups.items():
                a = np.concatenate(v)
                q = np.c_[a[:, 0] * ca - a[:, 1] * sa, a[:, 0] * sa + a[:, 1] * ca, a[:, 2]] @ M
                xy = origin + q[:, :2] * [1, -1] * (0.35 + 0.65 * g)
                if kind == 0:
                    draws[c].point(xy.ravel().tolist(), fill=int(255 * g))
                else:
                    for s in xy.reshape(-1, 4).tolist(): draws[c].line(s, fill=int(140 * g))
    light = sum(np.asarray(m, float)[..., None] / 255 * np.array(col) * al for m, col, al in zip(masks, COLORS, ALPHA))
    glow = Image.fromarray(np.clip(light, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(4))
    return Image.fromarray(np.clip(light + np.asarray(glow, float) * 0.5 + [14, 23, 29], 0, 255).astype(np.uint8))


export("ATHARVCode/Resources/app/intro/reactor.bin")
if len(sys.argv) > 1:
    out = sys.argv[1]
    frame(6).save(out + "/reactor-preview.png")
    ff = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "1280x800", "-r", "15",
                           "-i", "-", "-pix_fmt", "yuv420p", out + "/reactor-preview.mp4"], stdin=subprocess.PIPE)
    for i in range(90): ff.stdin.write(frame(i / 15).tobytes())
    ff.stdin.close(); ff.wait()
