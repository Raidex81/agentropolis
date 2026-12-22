"""Seats the Sketchfab trees and street props (CC BY, see models/props/CREDITS.md) for the city:
the trunk or pole stands at the origin on y=0, the model is scaled to a set height, and turned when asked.
python3 tools/props_import.py <in.glb> <out.glb> <height> [yaw_degrees]"""
import sys, numpy as np, trimesh

inp, out, height = sys.argv[1], sys.argv[2], float(sys.argv[3])
yaw = float(sys.argv[4]) if len(sys.argv) > 4 else 0.0
sc = trimesh.load(inp, force="scene")
import os
skip = [w for w in os.environ.get("EXCLUDE", "").lower().split(",") if w]   # materials to leave out (ground, grass)
ms = []
for node in sc.graph.nodes_geometry:
    T, g = sc.graph[node]
    mat = getattr(getattr(sc.geometry[g], "visual", None), "material", None)
    if skip and mat is not None and any(w in str(getattr(mat, "name", "")).lower() for w in skip): continue
    m = sc.geometry[g].copy(); m.apply_transform(T); ms.append(m)
pts = np.vstack([m.vertices for m in ms])
lo, hi = pts.min(0), pts.max(0)
foot = pts[pts[:, 1] < lo[1] + (hi[1] - lo[1]) * 0.04]           # the bottom of the trunk or pole
cx, cz = np.median(foot[:, 0]), np.median(foot[:, 2])
s = height / (hi[1] - lo[1])
M = trimesh.transformations.rotation_matrix(np.radians(yaw), [0, 1, 0]) @ trimesh.transformations.scale_matrix(s) @ \
    trimesh.transformations.translation_matrix([-cx, -lo[1], -cz])
out_sc = trimesh.Scene()
for i, m in enumerate(ms):
    m.apply_transform(M); out_sc.add_geometry(m, node_name=f"p{i}")
out_sc.export(out)
print(out, "tris", sum(len(m.faces) for m in ms), "size", np.round(out_sc.extents, 2))
