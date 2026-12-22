"""Turns the Sketchfab vehicle downloads (CC BY, see models/vehicles/CREDITS.md) into one GLB per vehicle
for the city: front along +Z, wheels on y=0, centred, scaled to the length the traffic uses.
python3 tools/vehicles_import.py <folder with agentropolis_*.glb> <out folder>"""
import sys, os, numpy as np, trimesh

SRC, OUT = sys.argv[1], sys.argv[2]
os.makedirs(OUT, exist_ok=True)
LEN = {"car": 3.7, "taxi": 3.7, "suv": 3.8, "van": 3.9, "bus": 7.6}

def flatten(path):
    sc = trimesh.load(path, force="scene")
    parts = []
    for node in sc.graph.nodes_geometry:
        T, g = sc.graph[node]
        m = sc.geometry[g].copy(); m.apply_transform(T)
        parts.append((node, m))
    return parts

# everyday paint colours (sRGB) instead of the pack's toy colours: the paint is re-tinted, shading kept
PAINT = {"sedan": (0.72, 0.74, 0.76), "hatchback": (0.92, 0.92, 0.9), "compact": (0.32, 0.34, 0.36), "coupe": (0.1, 0.16, 0.32),
         "wagon": (0.08, 0.08, 0.09), "sport": (0.62, 0.05, 0.06), "suv": (0.12, 0.12, 0.13), "offroad": (0.24, 0.27, 0.2),
         "pickup": (0.86, 0.86, 0.84), "minivan": (0.45, 0.5, 0.56)}

def repaint(mesh, rgb):
    import cv2
    vis = mesh.visual
    mat = getattr(vis, "material", None)
    img = getattr(mat, "baseColorTexture", None) if mat is not None else None
    if img is None: return
    a = np.asarray(img.convert("RGB")).astype(np.float32) / 255.0
    hsv = cv2.cvtColor(a, cv2.COLOR_RGB2HSV)
    paint = (hsv[..., 1] > 0.3) & (hsv[..., 2] > 0.15)
    v = hsv[..., 2]
    ref = np.median(v[paint]) if paint.any() else 1.0
    shade = np.clip(v / max(ref, 1e-3), 0, 1.6)[..., None]
    col = np.clip(np.array(rgb)[None, None, :] * shade, 0, 1)
    out = np.where(paint[..., None], col, a)
    from PIL import Image
    mat.baseColorTexture = Image.fromarray((out * 255).astype(np.uint8))

def finish(name, parts, length, rot=None, flip=False):
    """rot: 4x4 applied first; then the long axis is turned to Z, flipped if asked, scaled and seated."""
    ms = [m.copy() for _, m in parts]
    if name in PAINT:
        for (n, _), m in zip(parts, ms):
            if "Body_Body" in n or "body_Body" in n: repaint(m, PAINT[name])
    if rot is not None:
        for m in ms: m.apply_transform(rot)
    pts = np.vstack([m.vertices for m in ms])
    # long axis on the ground plane
    xz = pts[:, [0, 2]] - pts[:, [0, 2]].mean(0)
    w, v = np.linalg.eigh(np.cov(xz.T))
    ax = v[:, np.argmax(w)]
    ang = np.arctan2(ax[0], ax[1])            # angle of the long axis from +Z
    R = trimesh.transformations.rotation_matrix(-ang, [0, 1, 0])
    if flip: R = trimesh.transformations.rotation_matrix(np.pi, [0, 1, 0]) @ R
    for m in ms: m.apply_transform(R)
    pts = np.vstack([m.vertices for m in ms])
    lo, hi = pts.min(0), pts.max(0)
    s = length / (hi[2] - lo[2])
    c = (lo + hi) / 2
    T = trimesh.transformations.scale_matrix(s) @ trimesh.transformations.translation_matrix([-c[0], -lo[1], -c[2]])
    sc = trimesh.Scene()
    for i, m in enumerate(ms):
        m.apply_transform(T); sc.add_geometry(m, node_name=f"p{i}")
    sc.export(os.path.join(OUT, name + ".glb"))
    tris = sum(len(m.faces) for m in ms)
    print(name, "tris", tris, "size", np.round(sc.extents, 2))

# the car pack: ten cars round a turntable; each body takes the wheels nearest to it
pack = [(n, m) for n, m in flatten(os.path.join(SRC, "agentropolis_car_pack.glb")) if not n.startswith("Cylinder")]
bodies = {}
for n, m in pack:
    if "Body_Body" in n or "body_Body" in n:
        key = n.split(" ")[0].lower()
        bodies[key] = m.bounds.mean(0)
groups = {k: [] for k in bodies}
for n, m in pack:
    c = m.bounds.mean(0)
    k = min(bodies, key=lambda b: np.linalg.norm((bodies[b] - c)[[0, 2]]))
    groups[k].append((n, m))
KIND = {"sedan": "car", "hatchback": "car", "compact": "car", "coupe": "car", "wagon": "car", "sport": "car",
        "suv": "suv", "offroad": "suv", "pickup": "suv", "minivan": "suv"}
FLIP = set(os.environ.get("FLIP", "").split(","))
for k, parts in groups.items():
    finish(k, parts, LEN[KIND.get(k, "car")], flip=k in FLIP)

finish("van", flatten(os.path.join(SRC, "agentropolis_van.glb")), LEN["van"], flip="van" in FLIP)
zup = trimesh.transformations.rotation_matrix(-np.pi / 2, [1, 0, 0])
finish("taxi", flatten(os.path.join(SRC, "agentropolis_taxi.glb")), LEN["taxi"], rot=None, flip="taxi" in FLIP)
finish("bus", flatten(os.path.join(SRC, "agentropolis_bus.glb")), LEN["bus"], flip="bus" in FLIP)
