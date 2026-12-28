"""3D engine checks on host Python, with the native display replaced by a recorder."""
import json
import os
import sys
import types

frames = []
sys.modules["_atharv"] = types.SimpleNamespace(gfx=lambda s: frames.append(json.loads(s)), event=lambda: None, reset_events=lambda: None)
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "..", "ATHARVCode", "Resources", "app"))
sys.dont_write_bytecode = True
import brace3d as b3

# Closed shapes are wound outwards: seen head-on, a cube shows one face.
assert len(b3.project(b3.cube(), 0, 0, 800, 600)) == 1
assert len(b3.project(b3.cube(), 0.6, 0.4, 800, 600)) == 3
for mesh in (b3.sphere(), b3.torus()):
    visible = b3.project(mesh, 0.6, 0.4, 800, 600)
    assert 0 < len(visible) < len(mesh.faces)
    assert [f[0] for f in visible] == sorted(f[0] for f in visible)
for face in b3.sphere().faces:
    pts = [b3.sphere().vertices[i] for i in face]
    u = [pts[1][i] - pts[0][i] for i in range(3)]
    w = [pts[2][i] - pts[0][i] for i in range(3)]
    n = (u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0])
    assert sum(n[i] * sum(p[i] for p in pts) for i in range(3)) > 0, "face wound inwards"
plot = b3.surface(lambda x, z: x * z, steps=6)
assert len(b3.project(plot, 0.6, 0.4, 800, 600)) == 36
frames.clear()
b3.view(b3.cube(), seconds=0.1)
assert frames[0] == [["open", 800, 600]]
assert any(op[0] == "poly" for op in frames[-1])
print("PASS: brace3d")
