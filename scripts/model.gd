class_name CityModel
## A friend's own 3D model of a building or an object, built from data: shapes, materials,
## groups that move (spin, swing, bob, orbit, pulse, blink), texts and lights.
## Nothing in it is ever run as code, and its size is capped so a city can't slow the app down.
##
## Coordinates are metres, y up, the front of the building facing +z. Part positions are in the
## model's own space (0,0,0 = the middle of the lot, on the ground). Angles are in degrees.

const SHAPES := ["box", "cylinder", "cone", "sphere", "hemisphere", "torus", "capsule", "plane", "quad", "prism", "lathe", "mesh", "tower", "text", "light"]
const MATS := ["plain", "glass", "windows", "brick", "stone", "plaster", "metal", "wood", "concrete", "paving", "plaza", "grass", "sand", "asphalt", "water", "light"]
const GROUND_KIND := {"brick": 7, "stone": 8, "plaster": 8, "metal": 9, "wood": 10, "concrete": 3, "paving": 2, "plaza": 4, "grass": 0, "sand": 5, "asphalt": 1}
const WATER := preload("res://shaders/water.gdshader")
static var _cache := {}
## How a city's model data is read. 1: as Agentropolis 1.4.0–1.4.1 drew it (cities made then keep
## looking exactly as their owners saw them). 2: three.js conventions (from 1.4.2 on).
static var rules := 2

static func _num(v, lo: float, hi: float, def: float) -> float:
	if v is float or v is int: return clampf(float(v), lo, hi)
	return def

static func _vec(v, def: Vector3, lim := 400.0) -> Vector3:
	if v is Array and v.size() >= 3: return Vector3(_num(v[0], -lim, lim, def.x), _num(v[1], -lim, lim, def.y), _num(v[2], -lim, lim, def.z))
	if (v is float or v is int) and def == Vector3.ONE: var f := _num(v, 0.001, 100, 1); return Vector3(f, f, f)
	return def

static func _col(v, def := Color(0.75, 0.77, 0.8)) -> Color:
	var s := str(v) if v != null else ""
	return Color.html(s) if s != "" and Color.html_is_valid(s) else def

## The material of a part. Same look = same material, so parts can be merged into one mesh.
static func material(p: Dictionary, size := Vector3.ZERO) -> Array:
	var kind := str(p.get("mat", "plain")).to_lower()
	if not MATS.has(kind): kind = "plain"
	# big plain walls get a fine plaster surface in their own colour, like the rest of the city
	if rules >= 2 and kind == "plain" and maxf(size.x, maxf(size.y, size.z)) >= 3.0 and minf(size.x, size.y) >= 0.6 and p.has("color"): kind = "plaster"
	var has_col := p.has("color")
	var col := _col(p.get("color"), Color.WHITE if GROUND_KIND.has(kind) else Color(0.75, 0.77, 0.8))
	var emit := _num(p.get("emit"), 0, 8, 0)
	var op := _num(p.get("opacity"), 0.05, 1, 1)
	# free-form meshes are always drawn from both sides: whichever way their triangles were listed
	# (three.js or not), no face goes missing, so every screen shows the whole shape
	var two := bool(p.get("two_sided", false)) or str(p.get("shape", "")) in ["plane", "quad", "mesh"]
	var key := "%d|%s|%s|%.2f|%.2f|%s" % [rules, kind, col.to_html(), emit, op, two]
	if _cache.has(key): return [key, _cache[key]]
	var m: Material
	if GROUND_KIND.has(kind) and emit == 0 and op == 1 and not two:
		m = Geo.ground(GROUND_KIND[kind], col if has_col else Color.WHITE)
	elif kind == "water":
		var w := ShaderMaterial.new(); w.shader = WATER; m = w
	else:
		var s := StandardMaterial3D.new()
		s.albedo_color = Color(col.r, col.g, col.b, op)
		match kind:
			"glass", "windows": s.metallic = 0.75; s.roughness = 0.06; s.albedo_color = Color(col.r * 0.45, col.g * 0.5, col.b * 0.6, op)
			"light": s.emission_enabled = true; s.emission = col; s.emission_energy_multiplier = clampf(emit, 0.8, 3.0) if rules >= 2 else maxf(emit, 1.5)
			_: s.roughness = 0.6; s.metallic = 0.1
		if emit > 0 and kind != "light":
			s.emission_enabled = true; s.emission = col; s.emission_energy_multiplier = minf(emit, 3.0) * 0.6 if rules >= 2 else emit
		if op < 1: s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if two: s.cull_mode = BaseMaterial3D.CULL_DISABLED
		m = s
	_cache[key] = m
	return [key, m]

static func _shape(p: Dictionary) -> Mesh:
	var sides := int(_num(p.get("sides"), 3, 64, 16))
	match str(p.get("shape", "box")):
		"box":
			var b := BoxMesh.new(); b.size = _vec(p.get("size"), Vector3.ONE * 2, 300).abs(); return b
		"cylinder", "cone":
			var c := CylinderMesh.new(); var r := _num(p.get("radius"), 0.01, 150, 1)
			c.bottom_radius = r; c.top_radius = 0.0 if p.shape == "cone" else _num(p.get("radius_top"), 0, 150, r)
			c.height = _num(p.get("height"), 0.01, 300, 2); c.radial_segments = sides; c.rings = 1; return c
		"sphere", "hemisphere":
			var s := SphereMesh.new(); var r2 := _num(p.get("radius"), 0.01, 150, 1)
			s.radius = r2; s.height = r2 * (1.0 if p.shape == "hemisphere" else 2.0); s.is_hemisphere = p.shape == "hemisphere"
			s.radial_segments = maxi(sides, 8); s.rings = maxi(4, sides / 2); return s
		"torus":
			var t := TorusMesh.new(); var R := _num(p.get("radius"), 0.05, 150, 1); var tb := _num(p.get("tube"), 0.01, 50, 0.1)
			t.inner_radius = maxf(0.001, R - tb); t.outer_radius = R + tb; t.rings = maxi(sides, 12); t.ring_segments = 8; return t
		"capsule":
			var cp := CapsuleMesh.new(); cp.radius = _num(p.get("radius"), 0.01, 50, 0.5); cp.height = maxf(cp.radius * 2, _num(p.get("height"), 0.02, 200, 2)); return cp
		"plane":
			var pl := PlaneMesh.new(); var sz = p.get("size", [2, 2]); pl.size = Vector2(_num(sz[0] if sz is Array else 2, 0.01, 400, 2), _num(sz[1] if sz is Array and sz.size() > 1 else 2, 0.01, 400, 2)); return pl
		"quad":
			var q := QuadMesh.new(); var qs = p.get("size", [2, 2]); q.size = Vector2(_num(qs[0] if qs is Array else 2, 0.01, 400, 2), _num(qs[1] if qs is Array and qs.size() > 1 else 2, 0.01, 400, 2)); return q
		"prism", "lathe", "mesh":
			# the costly shapes are kept once made: a friend's city redrawn after an edit reuses them
			var key := hash([p.shape, p.get("points"), p.get("profile"), p.get("vertices"), p.get("triangles"), p.get("height"), sides, rules])
			if _mesh_cache.has(key): return _mesh_cache[key]
			var m: Mesh = _prism(p) if p.shape == "prism" else (_lathe(p, sides) if p.shape == "lathe" else _raw(p))
			if _mesh_cache.size() > 3000: _mesh_cache.clear()
			_mesh_cache[key] = m
			return m
	return null

static var _mesh_cache := {}

## A flat outline pushed up into a solid (walls and a flat top), like a building's footprint.
static func _prism(p: Dictionary) -> Mesh:
	var raw = p.get("points", [])
	if not (raw is Array) or raw.size() < 3 or raw.size() > 256: return null
	var poly := PackedVector2Array()
	for q in raw:
		if q is Array and q.size() >= 2: poly.append(Vector2(_num(q[0], -200, 200, 0), _num(q[1], -200, 200, 0)))
	var h := _num(p.get("height"), 0.01, 300, 3)
	var tri := Geometry2D.triangulate_polygon(poly)
	if tri.is_empty(): return null
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in [h, 0.0]:
		var order := range(tri.size()) if y > 0 else range(tri.size() - 1, -1, -1)
		for i in order:
			var v: Vector2 = poly[tri[i]]
			st.set_normal(Vector3.UP if y > 0 else Vector3.DOWN); st.set_uv(v); st.add_vertex(Vector3(v.x, y, v.y))
	var ccw := Geometry2D.is_polygon_clockwise(poly) == false
	var L := 0.0
	for i in range(poly.size()):
		var a := poly[i]; var b := poly[(i + 1) % poly.size()]
		if not ccw: var tmp := a; a = b; b = tmp
		var n := Vector3(b.y - a.y, 0, -(b.x - a.x)).normalized()
		var d := a.distance_to(b)
		for v in [[a, 0.0, L], [b, h, L + d], [b, 0.0, L + d], [a, 0.0, L], [a, h, L], [b, h, L + d]]:
			st.set_normal(n); st.set_uv(Vector2(v[2], v[1])); st.add_vertex(Vector3(v[0].x, v[1], v[0].y))
		L += d
	st.generate_tangents()
	return st.commit()

## A profile turned around the vertical axis (vases, domes, towers, columns...): [[radius, y], ...].
static func _lathe(p: Dictionary, sides: int) -> Mesh:
	var raw = p.get("profile", [])
	if not (raw is Array) or raw.size() < 2 or raw.size() > 128: return null
	var prof: Array = []
	for q in raw:
		if q is Array and q.size() >= 2: prof.append(Vector2(_num(q[0], 0, 150, 0), _num(q[1], -300, 300, 0)))
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(prof.size() - 1):
		var a: Vector2 = prof[i]; var b: Vector2 = prof[i + 1]
		for s in range(sides):
			var t0 := TAU * s / sides; var t1 := TAU * (s + 1) / sides
			var p00 := Vector3(cos(t0) * a.x, a.y, sin(t0) * a.x); var p01 := Vector3(cos(t1) * a.x, a.y, sin(t1) * a.x)
			var p10 := Vector3(cos(t0) * b.x, b.y, sin(t0) * b.x); var p11 := Vector3(cos(t1) * b.x, b.y, sin(t1) * b.x)
			for v in [p00, p11, p10, p00, p01, p11]:
				st.set_uv(Vector2(atan2(v.z, v.x) * maxf(a.x, b.x), v.y)); st.add_vertex(v)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()

## Any shape at all: a list of corner points [x, y, z, x, y, z, ...] and triangles [i, j, k, ...].
static func _raw(p: Dictionary) -> Mesh:
	var vs = p.get("vertices", []); var ts = p.get("triangles", [])
	if not (vs is Array) or not (ts is Array) or vs.size() < 9 or vs.size() > 60000 or ts.size() < 3 or ts.size() > 120000: return null
	var n: int = vs.size() / 3
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, ts.size() - 2, 3):
		var ok := true
		for j in range(3):
			var k = ts[i + j]
			if not (k is float or k is int) or int(k) < 0 or int(k) >= n: ok = false
		if not ok: continue
		for j in ([0, 2, 1] if rules >= 2 else [0, 1, 2]):
			var k := int(ts[i + j])
			var v := Vector3(_num(vs[k * 3], -300, 300, 0), _num(vs[k * 3 + 1], -300, 300, 0), _num(vs[k * 3 + 2], -300, 300, 0))
			st.set_uv(Vector2(v.x + v.z, v.y)); st.add_vertex(v)
	st.generate_normals()
	return st.commit()

static func _verts(m: Mesh) -> int:
	var n := 0
	for s in range(m.get_surface_count()):
		var a := m.surface_get_arrays(s)
		if a.size() > 0 and a[Mesh.ARRAY_VERTEX] != null: n += (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	return n

## Builds a model into g. budget: {"verts": int, "lights": int} left for this city.
## Returns {top, anims, size (Vector2 footprint), ok}.
static func build(g: Node3D, model: Dictionary, bld: Buildings, budget: Dictionary, model_rules := 2) -> Dictionary:
	rules = model_rules
	var order := EULER_ORDER_XYZ if rules >= 2 else EULER_ORDER_YXZ
	var parts = model.get("parts", [])
	if not (parts is Array) or parts.is_empty(): return {"ok": false}
	var groups_def = model.get("groups", {})
	if not (groups_def is Dictionary): groups_def = {}
	# groups: a node at its pivot, inside its parent group
	var gnodes := {"": g}
	var pivots := {"": Vector3.ZERO}
	var anims: Array = []
	var pending: Array = groups_def.keys().slice(0, 200)
	var guard := 0
	while not pending.is_empty() and guard < 400:
		guard += 1
		var name = pending.pop_front()
		var gd = groups_def[name]
		if not (gd is Dictionary): continue
		var par := str(gd.get("parent", ""))
		if par != "" and not groups_def.has(par): par = ""
		if not gnodes.has(par): pending.append(name); continue
		var piv := _vec(gd.get("pivot"), Vector3.ZERO)
		var n := Node3D.new(); n.position = piv - (pivots[par] as Vector3)
		n.basis = Basis.from_euler(_vec(gd.get("rot"), Vector3.ZERO, 360) * (PI / 180.0), order)
		gnodes[par].add_child(n); gnodes[str(name)] = n; pivots[str(name)] = piv
		var an = gd.get("anim")
		if an is Dictionary: anims.append(_anim(n, an))
	# parts: the ones that don't move are merged per material, so a big model is still a few draw calls
	var merge := {}   # "group|matkey" -> [SurfaceTool, material, node]
	var top := 0.0
	var box := AABB()
	var first := true
	var lights := 0
	for p in parts.slice(0, 4000):
		if not (p is Dictionary): continue
		var grp := str(p.get("group", ""))
		if not gnodes.has(grp): grp = ""
		var node: Node3D = gnodes[grp]
		var xf := Transform3D(Basis.from_euler(_vec(p.get("rot"), Vector3.ZERO, 360) * (PI / 180.0), order).scaled(_vec(p.get("scale"), Vector3.ONE)), _vec(p.get("pos"), Vector3.ZERO) - pivots[grp])
		var shape := str(p.get("shape", "box"))
		if shape == "text":
			var l := Label3D.new(); l.text = str(p.get("text", "")).left(200); l.font_size = int(_num(p.get("size"), 8, 256, 64)); l.pixel_size = 0.01
			l.modulate = _col(p.get("color"), Color.WHITE); l.outline_size = 8; l.transform = xf; l.double_sided = true
			if bool(p.get("billboard", false)): l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			node.add_child(l); continue
		if shape == "light":
			if lights >= 4 or int(budget.get("lights", 0)) <= 0: continue
			var o := OmniLight3D.new(); o.light_color = _col(p.get("color"), Color(1, 0.85, 0.6)); o.light_energy = _num(p.get("energy"), 0, 16, 2)
			o.omni_range = _num(p.get("range"), 1, 60, 10); o.transform = xf; node.add_child(o); lights += 1; budget.lights -= 1; continue
		if shape == "tower":
			if bld == null: continue
			var hold := Node3D.new(); hold.transform = xf; node.add_child(hold)
			var w := _num(p.get("width"), 1, 120, 10); var h := _num(p.get("height"), 1, 300, 30); var d := _num(p.get("depth"), 1, 120, w)
			var o2 := {"style": int(_num(p.get("style"), 0, 3, 0)), "twist": _num(p.get("twist"), -3, 3, 0), "taper": _num(p.get("taper"), 0.1, 1, 1), "round": bool(p.get("round", false)), "neon": false}
			bld.tower(hold, w, h, d, _col(p.get("color"), Color("#8d9aa8")), _num(p.get("lit"), 0, 1, 0.6), Vector3.ZERO, o2)
			budget.verts -= 400
			top = maxf(top, xf.origin.y + h); continue
		if rules >= 2 and shape == "box" and str(p.get("mat", "")) == "windows":
			# real windows, like the city's own towers
			var sz := _vec(p.get("size"), Vector3.ONE * 2, 300).abs()
			var hold2 := Node3D.new(); hold2.transform = xf.translated_local(Vector3(0, -sz.y / 2, 0)); node.add_child(hold2)
			var fm := Geo.facade(_col(p.get("color"), Color("#8d9aa8")), _num(p.get("lit"), 0, 1, 0.55), float(hash(str(p.get("pos"))) % 100), int(_num(p.get("style"), 0, 3, 0)), Color.GRAY)
			var mi2 := MeshInstance3D.new(); mi2.mesh = Geo.prism(sz.x, sz.z, sz.y, {"noparapet": true}); mi2.material_override = fm; hold2.add_child(mi2)
			budget.verts -= 200
			top = maxf(top, xf.origin.y + sz.y / 2); continue
		var mesh := _shape(p)
		if mesh == null: continue
		if shape == "torus" and rules >= 2: xf = xf * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO)   # a torus stands up, facing +z (like three.js)
		var nv := _verts(mesh)
		if nv > int(budget.get("verts", 0)):
			budget["skipped"] = int(budget.get("skipped", 0)) + 1
			continue
		budget.verts -= nv
		var mk: Array = material(p, mesh.get_aabb().size)
		var key := "%s|%s" % [grp, mk[0]]
		if not merge.has(key):
			var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); merge[key] = [st, mk[1], node]
		(merge[key][0] as SurfaceTool).append_from(mesh, 0, xf)
		var bb: AABB = (node.transform * xf) * mesh.get_aabb() if node != g else xf * mesh.get_aabb()
		box = bb if first else box.merge(bb); first = false
	for key in merge:
		var rec: Array = merge[key]
		var mi := MeshInstance3D.new(); mi.mesh = (rec[0] as SurfaceTool).commit(); mi.material_override = rec[1]
		(rec[2] as Node3D).add_child(mi)
	if not first: top = maxf(top, box.end.y)
	return {"ok": true, "top": maxf(top, 2.0), "anims": anims, "size": Vector2(box.size.x, box.size.z) if not first else Vector2.ZERO}

static func _anim(n: Node3D, a: Dictionary) -> Dictionary:
	var ax := str(a.get("axis", "y")).to_lower()
	var ty := str(a.get("type", "spin"))
	var def_amount: float = {"swing": 15.0, "bob": 0.5, "pulse": 0.1}.get(ty, 15.0)
	return {"n": n, "type": str(a.get("type", "spin")), "axis": Vector3.RIGHT if ax == "x" else (Vector3.BACK if ax == "z" else Vector3.UP),
		"speed": _num(a.get("speed"), -720, 720, 30.0 if str(a.get("type", "spin")) in ["spin", "orbit"] else 0.5),
		"amount": _num(a.get("amount"), -360, 360, def_amount), "radius": _num(a.get("radius"), 0, 200, 5), "phase": _num(a.get("phase"), -100, 100, 0),
		"pos": n.position, "rot": n.rotation, "scale": n.scale}

## Moves every animated group of a city: t is the time in seconds.
static func step(anims: Array, t: float) -> void:
	for a in anims:
		var n: Node3D = a.n
		if not is_instance_valid(n): continue
		var w: float = TAU * float(a.speed) * t + float(a.phase)
		match a.type:
			"spin": n.rotation = a.rot; n.rotate_object_local(a.axis, deg_to_rad(a.speed * t + a.phase * 57.3))
			"swing": n.rotation = a.rot; n.rotate_object_local(a.axis, deg_to_rad(a.amount) * sin(w))
			"bob": n.position = a.pos + a.axis * a.amount * sin(w)
			"pulse": n.scale = a.scale * (1.0 + clampf(a.amount, -0.9, 3.0) * sin(w))
			"blink": n.visible = sin(w) > 0.0
			"orbit":
				var ang: float = deg_to_rad(a.speed * t) + a.phase
				n.position = a.pos + Vector3(cos(ang), 0, sin(ang)) * a.radius
