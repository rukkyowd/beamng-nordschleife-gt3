"""Fill barrier-survey misses with collision-mesh-derived walls.

The live lateral barrier survey only tightens bounds where its ray returns a
vertical hit. At junction merges (start/finish pit exit, pit entry) the survey
ray returns nothing, so both the racing-line bounds and the road-edge bounds
stay open across real Armco - and crashing AI cars recorded there
([-220..-253,-2100..-2125] and [-665..-734,-2141..-2146]) prove walls exist.

Reads barriers.jsonl, casts horizontal rays through the collision mesh for
every side lacking a vertical hit, and writes barriers_with_mesh.jsonl
(original rows unchanged, synthetic hits appended) with the same ray
convention: leftDirectionXYZ = left of lap travel, side 1 along left,
side -1 opposite; distance is expressed so distanceM * horizontal(recovered
2D scale) returns the true lateral distance.
"""
import json
import numpy as np
from gt3_surface_model import load_collision, CollisionSurface, surface_directory

MAX_RAY_M = 30.0
MIN_HIT_M = .05  # retain real intrusions; do not hide an infeasible corridor
HEIGHTS = (0.25, 0.7, 1.3)
MAX_NZ = 0.5

def cast_ray(surface, ids, triangle_ids, origin, direction):
    """Moller-Trumbore horizontal ray, all candidate triangles, several heights."""
    d = np.array(direction, float); d[2] = 0.0
    dnorm = np.linalg.norm(d)
    if dnorm < 1e-9: return None
    d = d / dnorm
    best = None
    for h in HEIGHTS:
        o = np.array(origin, float); o[2] += h
        tri = surface.triangles[triangle_ids]
        a = tri[:, 0] - o
        v1 = tri[:, 1] - tri[:, 0]; v2 = tri[:, 2] - tri[:, 0]
        pvec = np.cross(d, v2)
        det = np.einsum('ij,ij->i', v1, pvec)
        ok = np.abs(det) > 1e-10
        inv = np.where(ok, 1.0 / np.where(ok, det, 1.0), 0.0)
        tvec = -a
        u = np.einsum('ij,ij->i', tvec, pvec) * inv
        qvec = np.cross(tvec, v1)
        v = qvec @ d * inv
        t = np.einsum('ij,ij->i', v2, qvec) * inv
        valid = ok & (u >= -1e-9) & (v >= -1e-9) & (u + v <= 1 + 1e-9) \
            & (t > 1e-6) & (t < MAX_RAY_M) & (np.abs(surface.normals[triangle_ids][:, 2]) < MAX_NZ)
        good = np.flatnonzero(valid)
        if len(good):
            j = good[np.argmin(t[good])]
            cand = (float(t[j]), float(h), int(triangle_ids[j]))
            if best is None or cand[0] < best[0]: best = cand
    return best

def main():
    directory = surface_directory()
    src = directory / 'barriers.jsonl'
    dst = directory / 'barriers_with_mesh.jsonl'
    rows = []
    for l in src.open():
        if l.strip():
            rows.append(json.loads(l))
    triangles, materials, _ = load_collision(directory)
    surface = CollisionSurface(triangles, materials)
    del triangles
    filled = 0
    out = dst.open('w')
    for row in rows:
        if row.get('type') != 'sample':
            out.write(json.dumps(row, separators=(',', ':')) + '\n'); continue
        left = np.array(row['leftDirectionXYZ'], float)
        horizontal = float(np.linalg.norm(left[:2]))
        if not isinstance(row['hits'], list): row['hits'] = []
        for side, direction in ((1, left), (-1, -left)):
            existing = [h for h in row['hits'] if h['side'] == side and h.get('verticalObstacle')]
            if existing: continue  # survey already bounded this side; never widen
            ids = surface.candidates(row['posXYZ'], MAX_RAY_M)
            dirunit = direction / np.linalg.norm(direction)
            hit = cast_ray(surface, ids, ids, row['posXYZ'], dirunit)
            if hit and hit[0] >= MIN_HIT_M:
                tri_id = hit[2]
                n = surface.normals[tri_id]
                direction_xy=np.array(direction,dtype=float);direction_xy[2]=0
                direction_xy/=np.linalg.norm(direction_xy)
                point=np.array(row['posXYZ'],dtype=float)+direction_xy*hit[0]
                point[2]+=hit[1]
                row['hits'].append(dict(
                    side=side, distanceM=float(hit[0] / horizontal), verticalObstacle=True,
                    normalXYZ=[float(n[0]), float(n[1]), float(n[2])],
                    material=str(surface.materials[tri_id]),
                    heightM=hit[1], posXYZ=point.tolist(),worldHitPositionVerified=True,
                    synthetic='mesh-fallback'))
                filled += 1
        out.write(json.dumps(row, separators=(',', ':')) + '\n')
    out.close()
    print(f'rows={len(rows)} synthetic hits added={filled} -> {dst}')

if __name__ == '__main__':
    main()
