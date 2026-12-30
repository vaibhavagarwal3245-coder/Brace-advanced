"""Paints seamless planet, sun, ring and glow textures plus the intro backdrop. make_space.py [preview_dir]"""
import sys
import numpy as np
from PIL import Image

rng = np.random.default_rng(11)
T, P = rng.random(256), rng.permutation(256)


def noise(p):
    i = np.floor(p).astype(int); f = p - i; u = f * f * (3 - 2 * f); out = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                h = T[(P[(P[(i[..., 0] + dx) & 255] + i[..., 1] + dy) & 255] + i[..., 2] + dz) & 255]
                out = out + h * np.abs(1 - dx - u[..., 0]) * np.abs(1 - dy - u[..., 1]) * np.abs(1 - dz - u[..., 2])
    return out


def fbm(p, n=6):
    return sum(noise(p * 2 ** k + k * 17.3) * 0.5 ** (k + 1) for k in range(n))


W, H = 1024, 512
lon, lat = np.meshgrid(np.arange(W) / W * 2 * np.pi, (0.5 - (np.arange(H) + 0.5) / H) * np.pi)
S = np.stack([np.cos(lat) * np.cos(lon), np.sin(lat), np.cos(lat) * np.sin(lon)], -1)


def ramp(t, colors):
    stops = np.linspace(0, 1, len(colors))
    return np.stack([np.interp(t, stops, [c[k] for c in colors]) for k in range(3)], -1)


def rocky(colors, craters):
    img = ramp(np.clip((fbm(S * 3) - 0.3) * 2.4, 0, 1), colors) * (0.8 + 0.4 * fbm(S * 24, 4))[..., None]
    for _ in range(craters):
        c = rng.normal(size=3); c /= np.linalg.norm(c); r = 0.02 + rng.random() ** 3 * 0.2
        d = np.arccos(np.clip(S @ c, -1, 1)) / r
        img *= (1 - 0.3 * np.clip(1 - d, 0, 1) ** 0.5 + 0.35 * np.exp(-((d - 1) / 0.12) ** 2))[..., None]
    return img


def gas(colors, bands, turb, storm=False):
    y = S[..., 1] + turb * (fbm(S * np.array([2, 6, 2])) - 0.5)
    t = 0.5 + 0.3 * np.sin(y * bands) + 0.2 * np.sin(y * bands * 2.7 + 1)
    img = ramp(np.clip(t + (fbm(S * np.array([5, 22, 5])) - 0.5) * 0.7, 0, 1), colors)
    if storm:
        c = np.array([0.1, -0.35, 0.93]); c /= np.linalg.norm(c)
        d = np.sqrt((((S - c) * np.array([1, 2, 1])) ** 2).sum(-1)) / 0.28
        swirl = 0.5 + 0.5 * np.sin(d * 16 + fbm(S * 14) * 8)
        m = np.clip(1.3 - d, 0, 1)[..., None]
        img = img * (1 - m) + ramp(swirl, [(150, 60, 35), (235, 170, 110)]) * m
    return img


def marble(colors, scale):
    w = np.stack([fbm(S * scale + k * 5) for k in range(3)], -1)
    return ramp(np.clip((fbm(S * scale + w * 3) - 0.3) * 2.3, 0, 1), colors)


planets = {
    "c": rocky([(45, 60, 75), (95, 120, 135), (170, 190, 198)], 160),
    "cpp": gas([(55, 20, 105), (130, 60, 190), (205, 150, 240), (100, 45, 160)], 11, 0.35),
    "python": gas([(120, 70, 30), (210, 150, 65), (250, 222, 160), (170, 105, 45)], 17, 0.18, True),
    "sql": gas([(125, 65, 30), (200, 120, 55), (240, 195, 135), (160, 90, 45)], 24, 0.08),
    "html": marble([(95, 10, 30), (200, 35, 65), (245, 110, 120), (255, 205, 200)], 2.2),
    "javascript": gas([(15, 80, 55), (40, 165, 100), (170, 235, 160), (30, 120, 90)], 19, 0.14),
    "swift": rocky([(95, 28, 15), (190, 65, 35), (235, 135, 80)], 60),
    "lua": gas([(30, 90, 165), (70, 165, 225), (185, 232, 250), (50, 130, 200)], 9, 0.22),
}
fire = fbm(S * 4 + fbm(S * 16)[..., None] * 2.5); grain = fbm(S * 34, 4)
planets["sun"] = ramp(np.clip((fire * 0.65 + grain * 0.35 - 0.34) * 3, 0, 1),
                      [(150, 30, 0), (235, 85, 0), (255, 160, 20), (255, 235, 140)])
OUT = "ATHARVCode/Resources/app/space/"
tex = {k: np.clip(v, 0, 255).astype(np.uint8) for k, v in planets.items()}
for k, v in tex.items():
    Image.fromarray(v).save(OUT + k + ".png", optimize=True)

y, x = (np.mgrid[0:1024, 0:1024] - 511.5) / 511.5
r = np.hypot(x, y)
stripes = np.interp(r, np.linspace(0, 1, 260), rng.random(260))
alpha = ((r > 0.62) & (r < 0.99)) * (0.25 + 0.75 * stripes) * ((r < 0.8) | (r > 0.83))
ring = np.dstack([np.full((1024, 1024, 3), 255) * (0.65 + 0.35 * stripes)[..., None], alpha * 235]).astype(np.uint8)
Image.fromarray(ring, "RGBA").save(OUT + "ring.png")
glow = np.where(r < 0.5, 0.9, 0.9 * np.exp(-((r - 0.5) / 0.13) ** 2)) * (r < 0.98)
Image.fromarray((glow * 255).astype(np.uint8)).convert("RGB").save(OUT + "glow.png")

by, bx = np.mgrid[0:800, 0:1280]
d = np.hypot((bx - 700) / 900, (by - 380) / 640)
bg = ramp(np.clip(d, 0, 1), [(24, 38, 49), (15, 25, 33), (7, 11, 16)])
bg += (((bx % 64 == 0) | (by % 64 == 0)) * 5)[..., None] + ((bx % 213 < 90) * 2)[..., None]
bg += rng.normal(0, 1.2, (800, 1280, 1))
Image.fromarray(np.clip(bg, 0, 255).astype(np.uint8)).save("ATHARVCode/Resources/app/intro/backdrop.png")


def ball(name, ringed, size=300, R=82):
    y, x = np.mgrid[0:size, 0:size] - size / 2
    nx, ny = x / R, -y / R
    nz = np.sqrt(np.clip(1 - nx * nx - ny * ny, 0, 1)); inside = nx * nx + ny * ny <= 1
    u = ((np.arctan2(nx, nz) / (2 * np.pi)) + 0.2) % 1
    v = 0.5 - np.arcsin(np.clip(ny, -1, 1)) / np.pi
    col = tex[name][(v * (H - 1)).astype(int), (u * (W - 1)).astype(int)].astype(float)
    light = 1.1 if name == "sun" else np.clip(-0.45 * nx + 0.4 * ny + 0.8 * nz, 0.12, 1)[..., None]
    halo = (np.exp(-((np.hypot(nx, ny) - 1) / 0.16) ** 2) * 0.5)[..., None] * col.mean((0, 1))
    img = np.where(inside[..., None], col * light, halo + [12, 18, 28])
    if ringed:
        px, py = x / (R * 2.0), y / (R * 2.0 * 0.32)
        rr = np.hypot(px, py)
        a = ((rr < 1) * ring[((py.clip(-1, 1) + 1) * 511).astype(int), ((px.clip(-1, 1) + 1) * 511).astype(int), 3] / 255)
        a = (a * (~inside | (y > 0)))[..., None]
        img = img * (1 - a) + np.array([220, 225, 230]) * a
    return np.clip(img, 0, 255).astype(np.uint8)


if len(sys.argv) > 1:
    names = ["sun", "c", "cpp", "python", "sql", "html", "javascript", "swift", "lua"]
    cells = [ball(n, n in ("sql", "javascript", "lua")) for n in names]
    sheet = np.vstack([np.hstack(cells[i:i + 3]) for i in (0, 3, 6)])
    Image.fromarray(sheet).save(sys.argv[1] + "/planets-preview.png")
