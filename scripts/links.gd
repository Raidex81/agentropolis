class_name Links
## The lines of light above the city: what is connected to what. Tap a building and only its
## connections stay lit.

const TYPES := {
	"apps": ["Riftgate Applications", Color("#b18cff")], "code": ["Code on GitHub", Color("#9fb7ff")], "release": ["Releases", Color("#eef3ff")],
	"data": ["Data on Supabase", Color("#3ecf8e")], "mail": ["Email and calendar", Color("#ff8a7a")], "sec": ["Security", Color("#ff5a7a")],
	"source": ["Outside sources", Color("#ffd38a")], "agents": ["Claude's agents", Color("#e07a4f")], "section": ["App sections", Color("#c9d3ea")],
	"platform": ["Versions", Color("#7fe3c4")], "docs": ["Documentation", Color("#f4e3b0")], "promo": ["Promo videos", Color("#ff9ad5")], "fire": ["Bug fixes", Color("#ff5a3a")],
	"shared": ["Shared projects", Color("#ffd84a")]}

var root: Node3D
var list: Array = []
var by_key := {}
var visible := true
var focus := ""
var node: Node3D
var hidden_keys := {}     # buildings not shown (a project that now stands in a friend's city)
var pulses: MultiMesh
var pulse_state: Array = []
var rng := RandomNumberGenerator.new()

func _init(r: Node3D) -> void:
	root = r

func _end(e: String, idx: Dictionary) -> Vector3:
	var parts := e.split(":")
	var b: Dictionary = idx.get(parts[0], {})
	if b.is_empty(): return Vector3.ZERO
	var y := clampf(float(b.get("top", 10.0)) * 0.55, 5.0, 20.0)
	var z: float = b.z + (10.0 if parts.size() > 1 and parts[1] == "a" else (-10.0 if parts.size() > 1 and parts[1] == "b" else 0.0))
	if b.key == "aeroporto": return Vector3(b.x - 22.0, y + b.y0, z - 40.0)
	return Vector3(b.x, y + b.y0, z)

func build(data: Dictionary, idx: Dictionary) -> void:
	var G := Node3D.new(); G.name = "Links"; root.add_child(G); node = G
	for l in data.links:
		var ka: String = l.a.split(":")[0]; var kb: String = l.b.split(":")[0]
		if not idx.has(ka) or not idx.has(kb): continue
		var A := _end(l.a, idx); var C := _end(l.b, idx)
		var d := A.distance_to(C)
		var lift := minf(34.0, d * 0.28 + 7.0)
		var p1 := A.lerp(C, 0.15) + Vector3(0, lift, 0); var p2 := C.lerp(A, 0.15) + Vector3(0, lift, 0)
		var detail: bool = l.type in ["section", "platform", "docs"] or idx[ka].sub or idx[kb].sub
		var segs := 20 if d < 60 else 44
		var pts: Array = []
		for i in range(segs + 1):
			var t := float(i) / segs; var u := 1.0 - t
			pts.append(A * u * u * u + p1 * 3 * u * u * t + p2 * 3 * u * t * t + C * t * t * t)
		var mesh := _tube(pts, 0.1 if detail else 0.17)
		var col: Color = TYPES.get(l.type, ["", Color.WHITE])[1]
		var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(col.r, col.g, col.b, 0.4); m.no_depth_test = false
		var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		G.add_child(mi)
		var rec := {"a": ka, "b": kb, "type": l.type, "note": l.note, "pts": pts, "mat": m, "mi": mi, "detail": detail, "base": (0.1 if l.type == "source" and detail else (0.2 if detail else 0.42))}
		list.append(rec)
		for k in [ka, kb]:
			if not by_key.has(k): by_key[k] = []
			by_key[k].append(rec)
	# pulses: little lights travelling along the connections
	if list.is_empty(): apply(); return
	var n := 30 if OS.has_feature("mobile") else 60
	pulses = MultiMesh.new(); pulses.transform_format = MultiMesh.TRANSFORM_3D; pulses.use_colors = true
	pulses.mesh = Geo.sphere(0.32, 8); pulses.instance_count = n
	var pm := StandardMaterial3D.new(); pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; pm.vertex_color_use_as_albedo = true
	var pmi := MultiMeshInstance3D.new(); pmi.multimesh = pulses; pmi.material_override = pm; pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	G.add_child(pmi)
	for i in range(n):
		pulse_state.append({"l": list[rng.randi() % list.size()], "t": rng.randf(), "v": 0.15 + rng.randf() * 0.2})
	apply()

func _tube(pts: Array, r: float) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 5
	var rings: Array = []
	for i in range(pts.size()):
		var p: Vector3 = pts[i]
		var tg: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var n := tg.cross(Vector3.UP).normalized()
		if n.length() < 0.1: n = Vector3.RIGHT
		var bn := tg.cross(n).normalized()
		var ring: Array = []
		for s in range(sides):
			var a := TAU * s / sides
			ring.append(p + (n * cos(a) + bn * sin(a)) * r)
		rings.append(ring)
	for i in range(pts.size() - 1):
		for s in range(sides):
			var s2 := (s + 1) % sides
			for v in [rings[i][s], rings[i + 1][s], rings[i + 1][s2], rings[i][s], rings[i + 1][s2], rings[i][s2]]:
				st.add_vertex(v)
	return st.commit()

func lit(rec: Dictionary, focus_set: Dictionary) -> bool:
	if focus == "": return true
	return focus_set.has(rec.a) or focus_set.has(rec.b)

func apply(focus_set := {}) -> void:
	for rec in list:
		var off: bool = hidden_keys.has(rec.a) or hidden_keys.has(rec.b)
		var on := lit(rec, focus_set) and not off
		rec.mi.visible = visible and not off
		rec.mat.albedo_color.a = (0.95 if focus != "" else rec.base) if on else 0.03

func connected(key: String) -> Array:
	if hidden_keys.is_empty(): return by_key.get(key, [])
	return by_key.get(key, []).filter(func(r): return not (hidden_keys.has(r.a) or hidden_keys.has(r.b)))

func step(dt: float) -> void:
	if pulses == null or list.is_empty(): return
	if not visible:
		for i in range(pulse_state.size()): pulses.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3.ZERO))
		return
	for i in range(pulse_state.size()):
		var p: Dictionary = pulse_state[i]
		p.t += dt * p.v
		if p.t > 1.0:
			p.t = 0.0; p.l = list[rng.randi() % list.size()]
		var rec: Dictionary = p.l
		var on: bool = rec.mat.albedo_color.a > 0.08
		var pts: Array = rec.pts
		var f: float = p.t * (pts.size() - 1); var k := int(f)
		var pos: Vector3 = pts[k].lerp(pts[mini(k + 1, pts.size() - 1)], f - k)
		pulses.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * (1.0 if on else 0.001)), pos))
		pulses.set_instance_color(i, TYPES.get(rec.type, ["", Color.WHITE])[1].lightened(0.3))
