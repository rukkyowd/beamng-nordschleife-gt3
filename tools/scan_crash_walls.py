"""Ground-truth scan: what vertical surfaces is the crashing AI driving toward?

Crash telemetry: car slides west along y~-2113, x -230..-241, z~394, speed 47-53 kph,
body slip 25-40deg, ends 'staged_or_finished' at simTime 7.8 (mission fail).
We cast lateral rays from a grid of points along that path to find vertical
surfaces (walls) and measure their exact distance/position.
"""
import json, math
import numpy as np
import sys
sys.path.insert(0, r"C:\Users\Paul\AppData\Local\BeamNG\BeamNG.drive\current\mods\unpacked\scintillagt3races\tools")
from gt3_surface_model import load_collision, CollisionSurface, surface_directory

directory = surface_directory()
triangles, materials, sources = load_collision(directory)
surface = CollisionSurface(triangles, materials)
print("triangles:", len(triangles), "materials:", {m: int((materials == m).sum()) for m in set(materials)}, flush=True)

# vertical surfaces in a box around the crash path
path_pts = [(x, -2113.0, 394.2) for x in np.arange(-215, -246, -2.0)]
stripped = vertical = 0
rows = []
for p in path_pts:
    p = np.array(p, float)
    ids = surface.candidates(p + np.array([0, 0, 3.0]), 12.0)  # 12 m radius box, shifted up so z-tolerance sees walls
    if not len(ids):
        rows.append((p[0], "no triangles in radius")); continue
    tri = triangles[ids]
    centre = tri.mean(axis=1)
    n = surface.normals[ids]
    vertical_hits = []
    for j, i in enumerate(ids):
        # vertical face: normal's z small
        if abs(n[j, 2]) < 0.35:
            d = p - centre[j]
            dist = math.hypot(d[0], d[1])
            if dist < 10.0 and (d[0] * n[j, 0] + d[1] * n[j, 1]) < 0:  # facing the path
                vertical_hits.append((dist, bool(False), i, centre[j].tolist(), n[j].tolist(), str(materials[i])))
    h = sorted(vertical_hits)[:3]
    label = " | ".join(f"d={d:.2f} tri#{i} c={tuple(round(v,1) for v in c[:2])} n={tuple(round(v,2) for v in nn[:2])} mat={m}"
                        for d, _, i, c, nn, m in h) if h else "none within 10m"
    rows.append((p[0], label))
    print(f"x={p[0]:.1f}: {label}", flush=True)
