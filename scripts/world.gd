class_name World
## The ground of the city: lawns, streets, pavements, crossings, street lamps, traffic lights,
## the river with its bridges, the industrial park, parks and every tree.

const RW := 1.6
const BLOCK := 48

var root: Node3D
var data: Dictionary
var bld: Buildings
var rng := RandomNumberGenerator.new()
var R: int
var XMIN: int
var HALF: float
var RIVER_X: float
var occ := {}            # occupied 2 m cells (buildings, roads, water)
var tlights: Array = []  # [{mat_go, mat_stop, x, z, axis}]
var lamp_count := 0

func _init(r: Node3D, d: Dictionary, b: Buildings) -> void:
	root = r; data = d; bld = b
	R = int(d.R); XMIN = int(d.xMin); HALF = float(d.HALF); RIVER_X = float(d.RIVER_X)
	rng.seed = 11

func _cell(x: float, z: float) -> Vector2i: return Vector2i(floori(x / 2.0), floori(z / 2.0))
func mark(x: float, z: float, w: float, d: float) -> void:
	var a := _cell(x - w / 2 - 1, z - d / 2 - 1); var b := _cell(x + w / 2 + 1, z + d / 2 + 1)
	for i in range(a.x, b.x + 1):
		for j in range(a.y, b.y + 1): occ[Vector2i(i, j)] = true
func is_free(x: float, z: float) -> bool: return not occ.has(_cell(x, z))

func build() -> void:
	_ground()
	_roads()
	_river()
	for b in data.buildings:
		if b.get("retired", false): continue   # gone for good: its lot is ordinary city again
		if b.key != "aeroporto":
			mark(b.x, b.z, b.pad[0], b.pad[1])
		else:
			var ar: Rect2 = Airport.AREA
			mark(b.x + ar.get_center().x, b.z + ar.get_center().y, ar.size.x, ar.size.y)
	_pads()
	_fill_city()
	_industry()
	if not OS.has_feature("mobile"): _outskirts()
	_vegetation()

# ---------- ground ----------
func _ground() -> void:
	var X0 := XMIN - 10.0; var X1 := HALF + 64.0; var RG := 13.0
	for span in [[X0, RIVER_X - RG], [RIVER_X + RG, X1]]:
		var w: float = span[1] - span[0]
		Geo.add(root, Geo.box(w, 2, HALF * 2 + 8), Geo.ground(0), Vector3((span[0] + span[1]) / 2.0, -1, 0), Vector3.ZERO, false)
	# grass all the way to the horizon, under every city and between them
	var outer := PlaneMesh.new(); outer.size = Vector2(8000, 8000)
	Geo.add(root, outer, Geo.ground(0), Vector3(0, -0.6, 0), Vector3.ZERO, false)

func _pads() -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in data.buildings:
		if b.key in ["riftgate", "aeroporto", "agentropolis", "supabase", "monolith"] or b.y0 > 0 or b.get("retired", false): continue
		Geo.quad_at(st, Vector2(b.x, b.z), b.pad[0], b.pad[1], 0.04)
	Geo.add(root, Geo.commit(st), Geo.ground(3), Vector3.ZERO, Vector3.ZERO, false)

# ---------- streets ----------
func _roads() -> void:
	var deck := SurfaceTool.new(); deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pave := SurfaceTool.new(); pave.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paint := SurfaceTool.new(); paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xings: Array = data.xings; var mouths: Array = data.mouths
	var near_node := func(p: Vector2, r: float) -> bool:
		for x in xings:
			if p.distance_to(Vector2(x.x, x.z)) < r: return true
		for m in mouths:
			if p.distance_to(Vector2(m.x, m.z)) < r - 0.8: return true
		return false
	var nodes := {}
	var lamps: Array = []
	for r in data.roads:
		var pts: Array = r.pts
		for i in range(1, pts.size()):
			var a := Vector2(pts[i - 1][0], pts[i - 1][1]); var b := Vector2(pts[i][0], pts[i][1])
			Geo.strip(deck, a, b, RW * 2, 0.12)
			var d := (b - a).normalized(); var n := Vector2(-d.y, d.x)
			for sd in [-1, 1]:
				Geo.strip(pave, a + n * sd * (RW + 0.78), b + n * sd * (RW + 0.78), 1.36, 0.08, 0.0)
			var L := a.distance_to(b)
			# occupancy for trees
			var t := 0.0
			while t <= L:
				var p := a + d * t
				mark(p.x, p.y, (RW + 2.2) * 2, (RW + 2.2) * 2)
				t += 2.0
			# centre dashes and edge lines
			t = 1.0
			while t < L - 1.0:
				var p := a + d * t
				if not near_node.call(p, RW + 3.2):
					Geo.strip(paint, p, p + d * 1.4, 0.12, 0.14)
				t += 4.2
			for sd in [-1, 1]:
				t = 0.0
				while t < L:
					var p := a + d * t
					var q := a + d * minf(L, t + 2.0)
					if not near_node.call((p + q) / 2, RW + 2.4):
						Geo.strip(paint, p + n * sd * (RW - 0.12), q + n * sd * (RW - 0.12), 0.1, 0.14)
					t += 2.0
			# lamps every 13 m, alternating sides
			if not r.drive:
				t = 6.0
				var k := 0
				while t < L - 3.0:
					var p := a + d * t
					if not near_node.call(p, RW + 4.5):
						var sd2 := 1 if k % 2 == 0 else -1
						lamps.append([p + n * sd2 * (RW + 1.32), atan2(-n.y * sd2, -n.x * sd2)])
					t += 13.0; k += 1
		if not r.drive:
			for i in [0, pts.size() - 1]:
				nodes[r.ends[0 if i == 0 else 1]] = Vector2(pts[i][0], pts[i][1])
	# every street end is a joint: a square of road and the pavement corners around it
	for k in nodes:
		var c: Vector2 = nodes[k]
		Geo.quad_at(deck, c, RW * 2, RW * 2, 0.12)
		for sx in [-1, 1]:
			for sz in [-1, 1]:
				Geo.quad_at(pave, c + Vector2(sx, sz) * (RW + 0.78), 1.36, 1.36, 0.08)
	# zebra crossings on every arm of a crossroads and across driveways
	for x in xings:
		for ang in [0.0, PI / 2]:
			var u := Vector2(cos(ang), sin(ang)); var pp := Vector2(-u.y, u.x)
			for sd in [-1, 1]:
				for j in range(-2, 3):
					Geo.quad_at(paint, Vector2(x.x, x.z) + u * sd * (RW + 0.98) + pp * j * 0.62, 0.32, 1.25, 0.142, ang)
	for m in mouths:
		var u2 := Vector2(cos(m.ang), sin(m.ang)); var pp2 := Vector2(-u2.y, u2.x); var sd3 := 1 if m.ang == 0 else -1
		for j in range(-2, 3):
			Geo.quad_at(paint, Vector2(m.x, m.z) + u2 * sd3 * (RW + 0.98) + pp2 * j * 0.62, 0.32, 1.25, 0.142, m.ang)
	Geo.add(root, Geo.commit(deck), Geo.ground(1), Vector3.ZERO, Vector3.ZERO, false)
	Geo.add(root, Geo.commit(pave), Geo.ground(2), Vector3.ZERO, Vector3.ZERO, false)
	Geo.add(root, paint.commit(), Geo.mat(0xdedcd2, 0, 0.6, 0.15, 0x8a8a80), Vector3.ZERO, Vector3.ZERO, false)
	_lamps(lamps)
	_traffic_lights()

func _lamps(lamps: Array) -> void:
	lamp_count = lamps.size()
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(Geo.cyl(0.06, 0.09, 3.6, 6), 0, Transform3D(Basis(), Vector3(0, 1.8, 0)))
	st.append_from(Geo.box(0.9, 0.07, 0.07), 0, Transform3D(Basis(), Vector3(0.45, 3.55, 0)))
	var pole := st.commit()
	var head := Geo.box(0.5, 0.08, 0.22)
	# the real street lamp (models/props/lamp.glb, CC BY): its lens glows at night; the pools of light move under it
	var real: ArrayMesh = null if (OS.has_feature("mobile") and Settings.level() == 0) else Models.mesh("res://models/props/lamp.glb")
	var pool_x := 1.6
	if real != null:
		real = real.duplicate() as ArrayMesh
		var li := Models.surface_named(real, "light")
		var hm0 := ShaderMaterial.new(); hm0.shader = preload("res://shaders/lamphead.gdshader")
		if li >= 0: real.surface_set_material(li, hm0)
		pole = real
		pool_x = 0.9
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = pole; mm.instance_count = lamps.size()
	var mh := MultiMesh.new(); mh.transform_format = MultiMesh.TRANSFORM_3D; mh.mesh = head; mh.instance_count = lamps.size()
	for i in range(lamps.size()):
		var p: Vector2 = lamps[i][0]; var a: float = lamps[i][1]
		var tr := Transform3D(Basis(Vector3.UP, -a), Vector3(p.x, 0, p.y))
		mm.set_instance_transform(i, tr)
		mh.set_instance_transform(i, tr * Transform3D(Basis(), Vector3(0.85, 3.5, 0)))
	var a1 := MultiMeshInstance3D.new(); a1.multimesh = mm; a1.material_override = Geo.mat(0x26303f, 0.6, 0.4); root.add_child(a1)
	var hm := ShaderMaterial.new(); hm.shader = preload("res://shaders/lamphead.gdshader")
	if real != null:
		a1.material_override = null
	else:
		var a2 := MultiMeshInstance3D.new(); a2.multimesh = mh; a2.material_override = hm; a2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; root.add_child(a2)
	# the pool of light each lamp throws on the ground at night
	var pool := QuadMesh.new(); pool.size = Vector2(11.0, 11.0); pool.orientation = PlaneMesh.FACE_Y
	var mp := MultiMesh.new(); mp.transform_format = MultiMesh.TRANSFORM_3D; mp.mesh = pool; mp.instance_count = lamps.size()
	for i in range(lamps.size()):
		var p: Vector2 = lamps[i][0]; var a: float = lamps[i][1]
		var tr := Transform3D(Basis(Vector3.UP, -a), Vector3(p.x, 0, p.y))
		mp.set_instance_transform(i, tr * Transform3D(Basis(), Vector3(pool_x, 0.14, 0)))
	var pm := ShaderMaterial.new(); pm.shader = preload("res://shaders/lightpool.gdshader")
	var a3 := MultiMeshInstance3D.new(); a3.multimesh = mp; a3.material_override = pm; a3.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	a3.visibility_range_end = 700.0
	root.add_child(a3)

func _traffic_lights() -> void:
	for x in data.xings:
		var c := Vector2(x.x, x.z)
		for k in [[1, 1, 0], [-1, -1, 1]]:
			var p := c + Vector2(k[0], k[1]) * (RW + 1.1)
			Geo.add(root, Geo.box(0.12, 3.2, 0.12), Geo.mat(0x26303f), Vector3(p.x, 1.6, p.y))
			Geo.add(root, Geo.box(0.34, 0.9, 0.3), Geo.mat(0x11151d), Vector3(p.x, 3.3, p.y))
			var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = Color(0.17, 1, 0.53)
			Geo.add(root, Geo.sphere(0.21, 10), m, Vector3(p.x, 3.45, p.y), Vector3.ZERO, false)
			tlights.append({"mat": m, "x": x.x, "z": x.z, "axis": k[2]})

# ---------- the river, between the city and the industrial park ----------
func _river() -> void:
	var W := 26.0; var L := HALF * 2 + 8; var x := RIVER_X
	var water := ShaderMaterial.new(); water.shader = load("res://shaders/water.gdshader")
	var pm := PlaneMesh.new(); pm.size = Vector2(W, 8000); pm.subdivide_width = 4; pm.subdivide_depth = 200   # it runs on to the horizon, through the plots north and south
	Geo.add(root, pm, water, Vector3(x, -0.42, 0), Vector3.ZERO, false)
	Geo.add(root, Geo.box(W, 1, L), Geo.ground(6), Vector3(x, -1.4, 0), Vector3.ZERO, false)
	for sd in [-1, 1]:
		Geo.add(root, Geo.box(0.8, 1.6, L), Geo.ground(4), Vector3(x + sd * (W / 2 - 0.4), -0.8, 0), Vector3.ZERO, false)
	var rail := Geo.mat(0xb8bec6, 0.8, 0.3)
	var z := -float(R)
	while z <= R + 0.1:
		var span := W + 1.6; var half := RW + 1.32 + 0.95
		Geo.add(root, Geo.box(span, 0.7, half * 2), Geo.ground(3), Vector3(x, -0.34, z), Vector3.ZERO, false)
		for sd in [-1, 1]:
			var arch := Geo.torus(W * 0.42, 0.45, 40)
			var am := Geo.add(root, arch, Geo.mat(0x9a958c, 0, 0.8), Vector3(x, -0.7, z + sd * (half - 0.3)), Vector3(PI / 2, 0, 0))
			am.scale = Vector3(1, 1, 0.28)
			Geo.add(root, Geo.box(span, 0.35, 0.35), Geo.ground(4), Vector3(x, 0.17, z + sd * (half - 0.17)))
			Geo.add(root, Geo.box(span, 0.1, 0.1), rail, Vector3(x, 1.15, z + sd * (half - 0.17)))
			var k := -span / 2
			while k <= span / 2 + 0.01:
				Geo.add(root, Geo.box(0.1, 1.0, 0.1), rail, Vector3(x + k, 0.7, z + sd * (half - 0.17)), Vector3.ZERO, false)
				k += 1.8
			for e in [-1, 1]:
				Geo.add(root, Geo.box(0.9, 2.6, 0.9), Geo.ground(4), Vector3(x + e * (span / 2 - 0.2), 1, z + sd * (half - 0.17)))
				Geo.add(root, Geo.sphere(0.28, 10), Geo.mat(0xffe2b0, 0, 0.5, 4.0), Vector3(x + e * (span / 2 - 0.2), 2.5, z + sd * (half - 0.17)), Vector3.ZERO, false)
		z += BLOCK
	for i in range(floori((x - W / 2 - 1) / 2.0), floori((x + W / 2 + 1) / 2.0) + 1):
		for j in range(-int(HALF / 2) - 4, int(HALF / 2) + 5): occ[Vector2i(i, j)] = true

# ---------- the rest of the city ----------
var park_trees: Array = []
var flower_beds: Array = []

func _has_building(bx: float, bz: float) -> bool:
	for b in data.buildings:
		if b.key != "aeroporto" and absf(b.x - bx) < 20 and absf(b.z - bz) < 20: return true
	return false

func _fill_city() -> void:
	var G := Node3D.new(); G.name = "City"; root.add_child(G)
	var kinds := ["twist", "taper", "round", "setback", "lean", "twin", "slab", "box", "twist", "taper", "box"]
	var bx := -R + BLOCK / 2.0
	while bx <= R - BLOCK / 2.0 + 0.1:
		var bz := -R + BLOCK / 2.0
		while bz <= R - BLOCK / 2.0 + 0.1:
			if not _has_building(bx, bz):
				if rng.randf() < 0.28:
					_park(G, bx, bz)
				else:
					var ring := maxf(absf(bx), absf(bz)); var hi := 22.0 if ring < 50 else (32.0 if ring < 100 else 44.0)
					for q in [Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1)]:
						var mid := rng.randf() < 0.3
						var kind: String = "box" if mid else kinds[rng.randi() % kinds.size()]
						var fw := 11 + rng.randf() * 4; var fd := 10 + rng.randf() * 4
						var h := (6 + rng.randf() * 7) if mid else hi * (0.55 + rng.randf() * 0.45)
						var p := Vector3(bx + q.x * (10.6 + (rng.randf() - 0.5) * 1.5), 0, bz + q.y * (10.6 + (rng.randf() - 0.5) * 1.5))
						bld.filler_tower(G, p, fw, fd, h, kind, rng.randf() < 0.45)
						mark(p.x, p.z, fw, fd)
			bz += BLOCK
		bx += BLOCK
	# low buildings in the free corners of the smaller app lots
	for b in data.buildings:
		if b.sub or b.key == "aeroporto" or b.pad[0] > 22 or b.pad[1] > 22 or b.get("retired", false): continue
		for q in [Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1)]:
			var p := Vector2(b.x + q.x * 15.8, b.z + q.y * 15.8)
			var taken := false
			for o in data.buildings:
				if o.plat != "" and absf(o.x - p.x) < 3.5 and absf(o.z - p.y) < 3.5: taken = true
			if taken or rng.randf() < 0.25: continue
			bld.filler_tower(G, Vector3(p.x, 0, p.y), 5.6, 5.6, 3.5 + rng.randf() * 3, "slab" if rng.randf() < 0.4 else "box", false)
			mark(p.x, p.y, 6, 6)

func _park(G: Node3D, bx: float, bz: float) -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	Geo.quad_at(st, Vector2(bx, bz), BLOCK - 8, 3, 0.035)
	Geo.quad_at(st, Vector2(bx, bz), 3, BLOCK - 8, 0.036)
	Geo.add(G, Geo.commit(st), Geo.ground(4), Vector3.ZERO, Vector3.ZERO, false)
	var water := ShaderMaterial.new(); water.shader = load("res://shaders/water.gdshader")
	var pond := CylinderMesh.new(); pond.top_radius = 6.5; pond.bottom_radius = 6.5; pond.height = 0.05; pond.radial_segments = 40
	Geo.add(G, pond, water, Vector3(bx + 9, 0.04, bz - 9), Vector3.ZERO, false)
	var rim := Geo.torus(6.85, 0.35, 40)
	Geo.add(G, rim, Geo.ground(4), Vector3(bx + 9, 0.05, bz - 9), Vector3.ZERO, false)
	Geo.add(G, Geo.cyl(0.6, 0.9, 1.2, 14), Geo.mat(0xd8d0be), Vector3(bx + 9, 0.6, bz - 9))
	for k in range(6):
		Geo.add(G, Geo.box(1.8, 0.45, 0.6), Geo.ground(10), Vector3(bx + (3 if k % 2 else -3), 0.45, bz - 16 + k * 6.5))
	mark(bx + 9, bz - 9, 15, 15)
	for k in range(30):
		var x := bx + (rng.randf() - 0.5) * (BLOCK - 10); var z := bz + (rng.randf() - 0.5) * (BLOCK - 10)
		if absf(x - bx) < 2.5 or absf(z - bz) < 2.5 or Vector2(x - bx - 9, z - bz + 9).length() < 8.5: continue
		park_trees.append([x, z, 0.7 + rng.randf() * 0.6, ""])
	for k in range(8):
		var x := bx + (rng.randf() - 0.5) * (BLOCK - 12); var z := bz + (rng.randf() - 0.5) * (BLOCK - 12)
		if absf(x - bx) < 3 or absf(z - bz) < 3 or Vector2(x - bx - 9, z - bz + 9).length() < 8.5: continue
		flower_beds.append([x, z, 1.2 + rng.randf()])
	mark(bx, bz, BLOCK - 8, 3); mark(bx, bz, 3, BLOCK - 8)

func _industry() -> void:
	var G := Node3D.new(); G.name = "IndustrialPark"; root.add_child(G)
	var lot := SurfaceTool.new(); lot.begin(Mesh.PRIMITIVE_TRIANGLES)
	var kinds := ["warehouse", "silos", "containers", "factory", "tanks", "warehouse"]
	for blk in data.indBlocks:
		var bx: float = blk[0]; var bz: float = blk[1]
		Geo.quad_at(lot, Vector2(bx, bz), BLOCK - 7, BLOCK - 7, 0.02)
		var here: Array = []
		for b in data.buildings:
			if b.ind and absf(b.x - bx) < 24 and absf(b.z - bz) < 24: here.append(b)
		for q in [Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1)]:
			var x: float = bx + q.x * 11; var z: float = bz + q.y * 11
			var taken := false
			for b in here:
				if absf(b.x - x) < 3 and absf(b.z - z) < 3: taken = true
			if taken or (here.size() > 0 and rng.randf() < 0.5): continue
			bld.industry(G, Vector3(x, 0, z), kinds[rng.randi() % kinds.size()])
			mark(x, z, 18, 18)
	Geo.add(G, Geo.commit(lot), Geo.ground(3), Vector3.ZERO, Vector3.ZERO, false)

## A skyline of towers beyond the edges, for depth.
func _outskirts() -> void:
	var G := Node3D.new(); G.name = "Outskirts"; root.add_child(G)
	var n := 0
	for ring in range(3):
		var d := HALF + 22 + ring * 26
		var t := -d
		while t < d:
			for p in [Vector2(t, -d), Vector2(t, d), Vector2(XMIN - 26 - ring * 26, t), Vector2(HALF + 120 + ring * 26, t)]:
				if rng.randf() < 0.45: continue
				var h := 10 + rng.randf() * (18 + ring * 10)
				bld.filler_tower(G, Vector3(p.x, -0.6, p.y), 7 + rng.randf() * 4, 7 + rng.randf() * 4, h, ["box", "twist", "taper", "round"][rng.randi() % 4], false)
				n += 1
			t += 26

# ---------- trees, bushes and flowers ----------
func _vegetation() -> void:
	var trees: Array = park_trees.duplicate()
	# along the streets, on the verge beyond the pavement
	for r in data.roads:
		if r.drive: continue
		var a := Vector2(r.pts[0][0], r.pts[0][1]); var b := Vector2(r.pts[-1][0], r.pts[-1][1])
		var d := (b - a).normalized(); var n := Vector2(-d.y, d.x); var L := a.distance_to(b)
		var t := 6.0
		while t < L - 6:
			var p := a + d * t
			var near := false
			for x in data.xings:
				if p.distance_to(Vector2(x.x, x.z)) < 9: near = true
			if not near:
				for sd in [-1, 1]:
					var q: Vector2 = p + n * sd * (RW + 2.35)
					if q.x < RIVER_X + 16 and q.x > XMIN - 20: continue
					var c := _cell(q.x, q.y)
					var blocked := false
					for b2 in data.buildings:
						if absf(b2.x - q.x) < b2.pad[0] / 2 + 0.5 and absf(b2.z - q.y) < b2.pad[1] / 2 + 0.5: blocked = true
					if not blocked:
						var k := absi(roundi(q.x / BLOCK)) + absi(roundi(q.y / BLOCK))
						trees.append([q.x, q.y, 0.65 + rng.randf() * 0.2, ["palm", "broad", "birch"][k % 3]])
			t += 9.0
	# lawns
	for i in range(300 if OS.has_feature("mobile") else 700):
		var x := XMIN + 4 + rng.randf() * (HALF - XMIN - 8); var z := (rng.randf() * 2 - 1) * (HALF - 4)
		if not is_free(x, z): continue
		var q := rng.randf()
		if q < 0.22: flower_beds.append([x, z, 0.9 + rng.randf() * 0.8])
		else: trees.append([x, z, 0.7 + rng.randf() * 0.6, "bush" if q < 0.4 else ""])
		occ[_cell(x, z)] = true
	# the river banks
	var zz := -HALF + 6
	while zz < HALF - 6:
		for sd in [-1, 1]:
			trees.append([RIVER_X + sd * (15 + rng.randf() * 3), zz + (rng.randf() - 0.5) * 3, 0.8 + rng.randf() * 0.4, "birch" if sd < 0 else ("broad" if rng.randf() < 0.5 else "cyp")])
		zz += 7
	Trees.plant(root, trees, flower_beds, rng)
