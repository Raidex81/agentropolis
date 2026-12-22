class_name Vehicles
## Realistic vehicle bodies built from real proportions: a lofted body (rounded sides, sloped
## windscreen, roof, boot), tinted glass, wheels with tyres and alloy rims, bumpers, grille,
## mirrors, number plates, head and tail lights. Paint comes from the MultiMesh instance colour.
## Surfaces: 0 paint, 1 glass, 2 rubber and trim, 3 headlights, 4 tail lights, 5 chrome / alloy, 6 neon.

## Side profiles: [u along the length (-0.5 rear .. 0.5 front), belt / bonnet height, roof height, width factor]
## A station whose roof is above its belt line is part of the cabin.
const PROFILES := {
	"car": {"L": 3.7, "W": 1.55, "y0": 0.2, "wheel": 0.29, "axle": 0.32, "roofw": 0.76, "st": [
		[-0.5, 0.56, 0.56, 0.84], [-0.48, 0.74, 0.74, 0.93], [-0.42, 0.8, 0.8, 0.98], [-0.3, 0.82, 0.82, 1.0],
		[-0.14, 0.84, 1.22, 1.0], [0.1, 0.84, 1.24, 1.0], [0.26, 0.8, 0.8, 1.0], [0.4, 0.74, 0.74, 0.98],
		[0.47, 0.66, 0.66, 0.94], [0.5, 0.5, 0.5, 0.86]]},
	"taxi": {"L": 3.7, "W": 1.55, "y0": 0.2, "wheel": 0.29, "axle": 0.32, "roofw": 0.76, "st": [
		[-0.5, 0.56, 0.56, 0.84], [-0.48, 0.74, 0.74, 0.93], [-0.42, 0.8, 0.8, 0.98], [-0.3, 0.82, 0.82, 1.0],
		[-0.14, 0.84, 1.22, 1.0], [0.1, 0.84, 1.24, 1.0], [0.26, 0.8, 0.8, 1.0], [0.4, 0.74, 0.74, 0.98],
		[0.47, 0.66, 0.66, 0.94], [0.5, 0.5, 0.5, 0.86]]},
	"suv": {"L": 3.8, "W": 1.62, "y0": 0.3, "wheel": 0.34, "axle": 0.31, "roofw": 0.84, "st": [
		[-0.5, 0.72, 0.72, 0.9], [-0.49, 0.9, 1.5, 0.95], [-0.44, 0.96, 1.56, 0.99], [0.06, 0.98, 1.58, 1.0],
		[0.22, 0.96, 0.96, 1.0], [0.4, 0.92, 0.92, 0.99], [0.47, 0.84, 0.84, 0.95], [0.5, 0.64, 0.64, 0.88]]},
	"van": {"L": 3.9, "W": 1.62, "y0": 0.26, "wheel": 0.31, "axle": 0.33, "roofw": 0.92, "glass_from": 0.05, "st": [
		[-0.5, 0.9, 1.78, 0.97], [-0.49, 0.95, 1.84, 1.0], [0.08, 0.97, 1.85, 1.0], [0.24, 0.98, 1.86, 1.0], [0.36, 0.96, 0.96, 1.0],
		[0.45, 0.9, 0.9, 0.97], [0.5, 0.7, 0.7, 0.9]]},
	"bus": {"L": 7.6, "W": 2.0, "y0": 0.3, "wheel": 0.42, "axle": 0.34, "roofw": 0.95, "st": [
		[-0.5, 1.0, 2.62, 0.96], [-0.495, 1.02, 2.68, 1.0], [0.47, 1.02, 2.7, 1.0], [0.497, 1.0, 2.66, 0.97], [0.5, 0.95, 0.95, 0.93]]},
}

static var _cache := {}

## Real vehicle models (models/vehicles, CC BY from Sketchfab): which ones each kind of traffic uses.
const MODELS := {"car": ["sedan", "hatchback", "compact", "coupe", "wagon", "sedan", "hatchback", "sport"],
	"suv": ["suv", "offroad", "pickup", "minivan"], "taxi": ["taxi"], "van": ["van"], "bus": ["bus"]}
static var _models := {}

## The real model for a name, merged into one mesh (one surface per material) for a MultiMesh;
## null when the model is missing.
static func model(name: String) -> ArrayMesh:
	if _models.has(name): return _models[name]
	var path := "res://models/vehicles/%s.glb" % name
	var out: ArrayMesh = null
	if ResourceLoader.exists(path):
		var ps = load(path)
		if ps is PackedScene:
			var root: Node3D = ps.instantiate()
			var groups := {}   # material -> SurfaceTool
			var order: Array = []
			for mi in root.find_children("*", "MeshInstance3D", true, false):
				var m: MeshInstance3D = mi
				if m.mesh == null: continue
				var xf := _rel_xform(m, root)
				for si in range(m.mesh.get_surface_count()):
					var mat: Material = m.get_active_material(si)
					if not groups.has(mat):
						var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
						groups[mat] = st; order.append(mat)
					groups[mat].append_from(m.mesh, si, xf)
			out = ArrayMesh.new()
			for mat in order:
				var st: SurfaceTool = groups[mat]
				st.commit(out)
				var mm: Material = mat
				if mm is BaseMaterial3D:
					mm = (mm as BaseMaterial3D).duplicate()
					(mm as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
				out.surface_set_material(out.get_surface_count() - 1, mm)
			root.free()
	_models[name] = out
	return out

static func _rel_xform(n: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D()
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D: t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t

static func mesh(kind: String) -> ArrayMesh:
	if _cache.has(kind): return _cache[kind]
	var p: Dictionary = PROFILES.get(kind, PROFILES["car"])
	var L: float = p.L; var W: float = p.W; var y0: float = p.y0; var rw: float = p.roofw
	var st: Array = p.st
	var S := []
	var LF := []
	for k in range(7):
		var s := SurfaceTool.new(); s.begin(Mesh.PRIMITIVE_TRIANGLES); S.append(s)
		var lf := SurfaceTool.new(); lf.begin(Mesh.PRIMITIVE_TRIANGLES); LF.append(lf)
	var used_lf := {}
	# ---- lofted body ----
	var rings: Array = []
	var cab: Array = []
	for row in st:
		var z: float = row[0] * L
		var belt: float = row[1]; var roof: float = row[2]; var wb: float = W * 0.5 * row[3]
		var is_cab: bool = roof > belt + 0.05
		var wr: float = wb * rw if is_cab else wb * 0.9
		var top: float = roof if is_cab else belt + 0.02
		var bot: float = y0 + (0.06 if absf(row[0]) > 0.46 else 0.0)
		rings.append([
			Vector3(-wb * 0.9, bot, z), Vector3(-wb, bot + 0.14, z), Vector3(-wb, belt - 0.07, z), Vector3(-wb * 0.97, belt, z),
			Vector3(-wr, top, z), Vector3(-wr * 0.86, top + 0.025, z), Vector3(wr * 0.86, top + 0.025, z), Vector3(wr, top, z),
			Vector3(wb * 0.97, belt, z), Vector3(wb, belt - 0.07, z), Vector3(wb, bot + 0.14, z), Vector3(wb * 0.9, bot, z)])
		cab.append(is_cab)
	var n: int = rings[0].size()
	for i in range(rings.size() - 1):
		var a: Array = rings[i]; var b: Array = rings[i + 1]
		var both: bool = cab[i] and cab[i + 1]
		var one: bool = cab[i] != cab[i + 1]
		for j in range(n):
			var j1 := (j + 1) % n
			var surf := 0
			if j == 3 or j == 7:
				surf = 1 if (cab[i] or cab[i + 1]) and float(st[i][0]) >= float(p.get("glass_from", -1.0)) else 0
			elif j >= 4 and j <= 6:
				surf = 1 if one else 0
			elif j == 11:
				surf = 2
			elif j == 0 or j == 10:
				surf = 2 if kind != "bus" else 0
			_quad(LF[surf], a[j], a[j1], b[j], b[j1]); used_lf[surf] = true
	# end caps: rear (first ring) and front (last ring), fanned from the middle
	_cap(LF, rings[0], false, kind)
	_cap(LF, rings[-1], true, kind)
	used_lf[0] = true
	for k in used_lf:
		var lf: SurfaceTool = LF[k]
		lf.index(); lf.generate_normals()
		S[k].append_from(lf.commit(), 0, Transform3D())
	var front: float = L * 0.5; var rear: float = -L * 0.5
	var fb: float = st[-1][1]   # front belt height
	var wbf: float = W * 0.5 * float(st[-1][3])
	# ---- wheels: tyre, alloy rim, hub ----
	var R: float = p.wheel
	var axles: Array = [L * float(p.axle), -L * float(p.axle)]
	if kind == "bus": axles = [L * 0.3, -L * 0.28]
	var tyre := Geo.cyl(R, R, 0.24, 18)
	var rim := Geo.cyl(R * 0.64, R * 0.64, 0.25, 12)
	var hub := Geo.cyl(R * 0.2, R * 0.2, 0.27, 8)
	for z in axles:
		for sd in [-1, 1]:
			var xf := Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3(sd * (W * 0.5 - 0.1), R, z))
			S[2].append_from(tyre, 0, xf)
			S[5].append_from(rim, 0, xf.translated(Vector3(sd * 0.006, 0, 0)))
			S[2].append_from(hub, 0, xf.translated(Vector3(sd * 0.012, 0, 0)))
	# ---- body detail: wheel-arch openings, door shut lines, window pillars ----
	var belt_at := func(u: float) -> Vector2:
		# belt and roof heights at u along the length (linear between stations)
		for i in range(st.size() - 1):
			var a: Array = st[i]; var b: Array = st[i + 1]
			if u >= float(a[0]) and u <= float(b[0]):
				var t := (u - float(a[0])) / maxf(0.0001, float(b[0]) - float(a[0]))
				return Vector2(lerpf(float(a[1]), float(b[1]), t), lerpf(float(a[2]), float(b[2]), t))
		return Vector2(float(st[0][1]), float(st[0][2]))
	var arch := Geo.cyl(R + 0.08, R + 0.08, 0.05, 16)
	for z in axles:
		for sd in [-1, 1]:
			S[2].append_from(arch, 0, Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3(sd * (W * 0.5 + 0.004), R, z)))
	if kind != "bus":
		var doors: Array = [0.17, -0.03, -0.24] if kind in ["car", "taxi", "suv"] else [0.24, 0.05]
		for u in doors:
			var bt: Vector2 = belt_at.call(u)
			var y_lo: float = y0 + 0.16; var y_hi: float = bt.x - 0.04
			for sd in [-1, 1]:
				S[2].append_from(Geo.box(0.012, y_hi - y_lo, 0.018), 0, Transform3D(Basis(), Vector3(sd * (W * 0.5 + 0.002), (y_lo + y_hi) * 0.5, u * L)))
				# door handle
				S[5].append_from(Geo.box(0.02, 0.03, 0.12), 0, Transform3D(Basis(), Vector3(sd * (W * 0.5 + 0.01), bt.x - 0.12, u * L - 0.18)))
		# the B pillar between the side windows
		var bp: Vector2 = belt_at.call(-0.03)
		if bp.y > bp.x + 0.1:
			for sd in [-1, 1]:
				var xw: float = W * 0.5 * (0.97 + float(p.roofw)) * 0.5
				S[2].append_from(Geo.box(0.03, bp.y - bp.x, 0.09), 0, Transform3D(Basis(Vector3.FORWARD, -sd * 0.18), Vector3(sd * xw, (bp.x + bp.y) * 0.5, -0.03 * L)))
	# ---- bumpers, grille, plates ----
	var bh := y0 + 0.2
	S[2].append_from(Geo.box(W * 0.9, 0.15, 0.1), 0, Transform3D(Basis(), Vector3(0, bh, front)))
	S[2].append_from(Geo.box(W * 0.9, 0.15, 0.1), 0, Transform3D(Basis(), Vector3(0, bh, rear)))
	if kind != "bus":
		S[2].append_from(Geo.box(W * 0.46, 0.12, 0.04), 0, Transform3D(Basis(), Vector3(0, bh + 0.15, front + 0.01)))
		S[5].append_from(Geo.box(W * 0.48, 0.02, 0.05), 0, Transform3D(Basis(), Vector3(0, bh + 0.22, front + 0.01)))
	S[5].append_from(Geo.box(0.42, 0.11, 0.02), 0, Transform3D(Basis(), Vector3(0, bh + 0.02, front + 0.09)))
	S[5].append_from(Geo.box(0.42, 0.11, 0.02), 0, Transform3D(Basis(), Vector3(0, float(st[0][1]) - 0.22, rear - 0.03)))
	# ---- lights: on the nose and the tail, just proud of the bodywork ----
	var hy: float = (float(st[-2][1]) + float(st[-1][1])) * 0.5 - 0.03 if kind != "bus" else 0.72
	var ty: float = (float(st[0][1]) + float(st[1][1])) * 0.5 - 0.02 if kind != "bus" else 1.3
	if kind in ["suv", "van"]: ty = float(st[1][1]) + 0.05
	for sd in [-1, 1]:
		S[3].append_from(Geo.box(0.32, 0.1, 0.14), 0, Transform3D(Basis(), Vector3(sd * (wbf - 0.24), hy, front - 0.03)))
		var tw := 0.36 if kind in ["car", "taxi"] else 0.14
		var th := 0.09 if kind in ["car", "taxi"] else (0.35 if kind == "bus" else 0.34)
		S[4].append_from(Geo.box(tw, th, 0.14), 0, Transform3D(Basis(), Vector3(sd * (W * 0.5 * float(st[0][3]) - tw * 0.5 - 0.02), ty, rear + 0.03)))
		# door mirrors
		if kind != "bus":
			var mz: float = L * 0.17 if kind in ["car", "taxi"] else L * 0.2
			var mb: float = 0.0
			for row in st:
				if absf(float(row[0]) * L - mz) < L * 0.2: mb = maxf(mb, float(row[1]))
			S[0].append_from(Geo.box(0.16, 0.1, 0.14), 0, Transform3D(Basis(), Vector3(sd * (W * 0.5 + 0.05), mb + 0.08, mz)))
	# ---- kind details ----
	match kind:
		"taxi":
			S[3].append_from(Geo.box(0.62, 0.16, 0.24), 0, Transform3D(Basis(), Vector3(0, 1.33, -0.1)))
		"bus":
			# front and rear screens, destination sign, side window posts, doors
			S[1].append_from(Geo.box(W * 0.9, 1.45, 0.04), 0, Transform3D(Basis(), Vector3(0, 1.75, front + 0.02)))
			S[3].append_from(Geo.box(W * 0.7, 0.22, 0.05), 0, Transform3D(Basis(), Vector3(0, 2.5, front + 0.03)))
			S[1].append_from(Geo.box(W * 0.8, 0.9, 0.04), 0, Transform3D(Basis(), Vector3(0, 1.9, rear - 0.02)))
			for k in range(9):
				var z: float = rear + 0.6 + k * (L - 1.4) / 8.0
				for sd in [-1, 1]:
					S[0].append_from(Geo.box(0.04, 1.62, 0.12), 0, Transform3D(Basis(), Vector3(sd * W * 0.5, 1.84, z)))
			for z in [front - 0.75, -0.2]:
				S[1].append_from(Geo.box(0.04, 2.1, 1.0), 0, Transform3D(Basis(), Vector3(W * 0.5 + 0.01, 1.4, z)))
			S[2].append_from(Geo.box(W * 0.7, 0.18, 1.6), 0, Transform3D(Basis(), Vector3(0, 2.78, -0.6)))
		"van":
			# sliding door line and rear doors split
			S[2].append_from(Geo.box(0.02, 0.9, 0.03), 0, Transform3D(Basis(), Vector3(W * 0.5 + 0.005, 1.35, 0.1)))
			S[2].append_from(Geo.box(0.03, 0.9, 0.02), 0, Transform3D(Basis(), Vector3(0, 1.3, rear - 0.01)))
		"suv":
			for sd in [-0.32, 0.32]:
				S[5].append_from(Geo.box(0.05, 0.05, L * 0.55), 0, Transform3D(Basis(), Vector3(sd * W, 1.6, -0.15)))
	if kind == "bus":
		# a painted band above the windows and a darker skirt, like a real city bus
		for sd in [-1, 1]:
			S[0].append_from(Geo.box(0.04, 0.34, L - 0.2), 0, Transform3D(Basis(), Vector3(sd * W * 0.475, 2.45, 0)))
			S[2].append_from(Geo.box(0.03, 0.22, L - 1.0), 0, Transform3D(Basis(), Vector3(sd * (W * 0.5 + 0.01), 0.5, 0)))
	# ---- commit ----
	var m := ArrayMesh.new()
	var mats := _mats()
	var used := 0
	for k in range(7):
		var s: SurfaceTool = S[k]
		var arr := s.commit_to_arrays()
		var verts = arr[Mesh.ARRAY_VERTEX]
		if verts == null or (verts as PackedVector3Array).is_empty():
			# keep surface numbering stable with a degenerate triangle
			var e := SurfaceTool.new(); e.begin(Mesh.PRIMITIVE_TRIANGLES)
			e.append_from(Geo.box(0.001, 0.001, 0.001), 0, Transform3D(Basis(), Vector3(0, -5, 0)))
			arr = e.commit_to_arrays()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.surface_set_material(used, mats[k]); used += 1
	_cache[kind] = m
	return m

static func _quad(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	# a,b on the rear ring; c,d on the next ring forward (clockwise seen from outside)
	s.add_vertex(a); s.add_vertex(b); s.add_vertex(c)
	s.add_vertex(b); s.add_vertex(d); s.add_vertex(c)

static func _cap(S: Array, ring: Array, front: bool, kind: String) -> void:
	var c := Vector3.ZERO
	for v in ring: c += v
	c /= ring.size()
	for j in range(ring.size()):
		var a: Vector3 = ring[j]; var b: Vector3 = ring[(j + 1) % ring.size()]
		var s: SurfaceTool = S[0]
		if kind == "bus" and j >= 3 and j <= 7: s = S[0]
		if front: s.add_vertex(c); s.add_vertex(a); s.add_vertex(b)
		else: s.add_vertex(c); s.add_vertex(b); s.add_vertex(a)

static var _mat_list: Array = []

static func _mats() -> Array:
	if not _mat_list.is_empty(): return _mat_list
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true; paint.metallic = 0.45; paint.roughness = 0.35
	paint.clearcoat_enabled = true; paint.clearcoat = 1.0; paint.clearcoat_roughness = 0.06
	paint.metallic_specular = 0.7
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.08, 0.1, 0.13); glass.metallic = 0.9; glass.roughness = 0.04; glass.metallic_specular = 1.0
	var rubber := StandardMaterial3D.new(); rubber.albedo_color = Color(0.045, 0.047, 0.05); rubber.roughness = 0.85
	var head := Geo.mat(0xf4f8ff, 0, 0.2, 5.0, 0xeaf6ff)
	var tail := Geo.mat(0xff1830, 0, 0.3, 4.0, 0xff1830)
	var alloy := StandardMaterial3D.new(); alloy.albedo_color = Color(0.78, 0.8, 0.83); alloy.metallic = 1.0; alloy.roughness = 0.22
	var neon := Geo.mat(0x18f0ff, 0, 0.4, 5.0, 0x18f0ff)
	_mat_list = [paint, glass, rubber, head, tail, alloy, neon]
	return _mat_list
