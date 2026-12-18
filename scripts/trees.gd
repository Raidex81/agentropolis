class_name Trees
## Every tree, bush and flower is one instance of a shared mesh (MultiMesh), so thousands of
## them cost only a few draw calls. Leaves sway in the wind (foliage shader).

const FOLIAGE := preload("res://shaders/foliage.gdshader")

static func _merge(parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in parts:
		st.append_from(p[0], 0, p[1])
	return st.commit()

static func _frond() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 5
	for k in range(segs):
		var t0 := float(k) / segs; var t1 := float(k + 1) / segs
		var w0 := 0.32 * (1.0 - t0 * 0.85); var w1 := 0.32 * (1.0 - t1 * 0.85)
		var p0 := Vector3(0, -t0 * t0 * 1.1, t0 * 2.6); var p1 := Vector3(0, -t1 * t1 * 1.1, t1 * 2.6)
		var a := p0 + Vector3(-w0, 0, 0); var b := p0 + Vector3(w0, 0, 0); var c := p1 + Vector3(w1, 0, 0); var d := p1 + Vector3(-w1, 0, 0)
		for v in [a, b, c, a, c, d]:
			st.set_normal(Vector3.UP); st.add_vertex(v)
	return st.commit()

static func _mm(mesh: Mesh, n: int, colors: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	mm.instance_count = n
	return mm

static func _inst(root: Node3D, mm: MultiMesh, mat: Material, shadow := true) -> void:
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

## Bark from a CC0 photo (textures/), wrapped round the trunk; a plain colour when it is missing.
static func _bark(role: String, fallback: Color) -> Material:
	var m := StandardMaterial3D.new(); m.roughness = 0.95
	var base := "res://textures/%s_" % role
	if ResourceLoader.exists(base + "albedo.jpg"):
		m.albedo_texture = load(base + "albedo.jpg")
		if ResourceLoader.exists(base + "normal.jpg"):
			m.normal_enabled = true; m.normal_texture = load(base + "normal.jpg")
		m.uv1_triplanar = true; m.uv1_scale = Vector3(1.6, 1.6, 1.6)
	else:
		m.albedo_color = fallback * Color(0.6, 0.55, 0.5)
	return m

static func plant(root: Node3D, trees: Array, beds: Array, rng: RandomNumberGenerator) -> void:
	var mobile := OS.has_feature("mobile")
	var groups := {"broad": [], "pine": [], "cyp": [], "palm": [], "birch": [], "bush": []}
	for t in trees:
		var k: String = t[3]
		if k == "":
			var q := rng.randf()
			k = "broad" if q < 0.32 else ("pine" if q < 0.44 else ("cyp" if q < 0.52 else ("palm" if q < 0.64 else ("birch" if q < 0.78 else "bush"))))
		groups[k].append(t)
	var leaf := ShaderMaterial.new(); leaf.shader = FOLIAGE
	var frond_mat := ShaderMaterial.new(); frond_mat.shader = FOLIAGE; frond_mat.set_shader_parameter("ragged", 0.0)
	var bark := _bark("bark", Color(0.55, 0.48, 0.42))
	var blob := SphereMesh.new(); blob.radius = 1.0; blob.height = 1.7
	blob.radial_segments = 8 if mobile else 10; blob.rings = 5 if mobile else 6
	var trunk := _merge([[Geo.cyl(0.07, 0.14, 1.8, 7), Transform3D()], [Geo.cyl(0.025, 0.06, 1.0, 5), Transform3D(Basis(Vector3(0, 0, 1), -0.7), Vector3(0.25, 0.75, 0))],
		[Geo.cyl(0.025, 0.055, 0.9, 5), Transform3D(Basis(Vector3(1, 0, 0), 0.65), Vector3(0, 0.65, 0.22))], [Geo.cyl(0.02, 0.05, 0.85, 5), Transform3D(Basis(Vector3(0, 0, 1), 0.75), Vector3(-0.22, 0.7, -0.05))]])
	# broadleaf: a trunk and a crown of three blobs
	var crown := _merge([[blob, Transform3D(Basis().scaled(Vector3(1.0, 0.95, 1.0)), Vector3(0, 2.45, 0))], [blob, Transform3D(Basis().scaled(Vector3(0.75, 0.7, 0.75)), Vector3(0.7, 2.05, 0.3))],
		[blob, Transform3D(Basis().scaled(Vector3(0.7, 0.7, 0.7)), Vector3(-0.6, 2.15, -0.4))], [blob, Transform3D(Basis().scaled(Vector3(0.6, 0.6, 0.6)), Vector3(-0.2, 2.0, 0.75))],
		[blob, Transform3D(Basis().scaled(Vector3(0.55, 0.55, 0.55)), Vector3(0.4, 2.9, -0.4))], [blob, Transform3D(Basis().scaled(Vector3(0.5, 0.5, 0.5)), Vector3(-0.35, 3.0, 0.3))]]) if not mobile else \
		_merge([[blob, Transform3D(Basis().scaled(Vector3(1.1, 1, 1.1)), Vector3(0, 2.3, 0))], [blob, Transform3D(Basis().scaled(Vector3(0.8, 0.8, 0.8)), Vector3(0.6, 2.0, 0.3))], [blob, Transform3D(Basis().scaled(Vector3(0.75, 0.75, 0.75)), Vector3(-0.5, 2.1, -0.4))]])
	var pine := _merge([[Geo.cyl(0, 1.25, 1.4, 8), Transform3D(Basis(), Vector3(0, 1.7, 0))], [Geo.cyl(0, 0.95, 1.3, 8), Transform3D(Basis(), Vector3(0, 2.5, 0))], [Geo.cyl(0, 0.65, 1.2, 8), Transform3D(Basis(), Vector3(0, 3.3, 0))]])
	var cyp := _merge([[Geo.cyl(0, 0.55, 3.6, 8), Transform3D(Basis(), Vector3(0, 2.4, 0))]])
	var birch := _merge([[blob, Transform3D(Basis().scaled(Vector3(0.7, 1.0, 0.7)), Vector3(0, 2.9, 0))], [blob, Transform3D(Basis().scaled(Vector3(0.55, 0.8, 0.55)), Vector3(0.2, 3.8, 0.1))]])
	var bush := _merge([[blob, Transform3D(Basis().scaled(Vector3(1, 0.6, 1)), Vector3(0, 0.4, 0))], [blob, Transform3D(Basis().scaled(Vector3(0.7, 0.5, 0.7)), Vector3(0.6, 0.35, 0.3))]])
	var frond := _frond()
	var palm_trunk := Geo.cyl(0.1, 0.17, 4.6, 7)

	var all_trunks: Array = groups.broad + groups.pine + groups.cyp
	if all_trunks.size() > 0:
		var mm := _mm(trunk, all_trunks.size(), false)
		for i in range(all_trunks.size()):
			var t: Array = all_trunks[i]
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * t[2]), Vector3(t[0], 0.9 * t[2], t[1])))
		_inst(root, mm, bark, not mobile)
	for spec in [["broad", crown, 0.22, 0.55, 0.2], ["pine", pine, 0.3, 0.45, 0.13], ["cyp", cyp, 0.27, 0.4, 0.13], ["birch", birch, 0.18, 0.55, 0.32], ["bush", bush, 0.21, 0.5, 0.18]]:
		var list: Array = groups[spec[0]]
		if list.is_empty(): continue
		var mm2 := _mm(spec[1], list.size(), true)
		for i in range(list.size()):
			var t: Array = list[i]
			var s: float = t[2]
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * (0.9 + rng.randf() * 0.25), s))
			mm2.set_instance_transform(i, Transform3D(b, Vector3(t[0], 0, t[1])))
			mm2.set_instance_color(i, Color.from_hsv(spec[2] + rng.randf() * 0.06, spec[3] + rng.randf() * 0.15, spec[4] + rng.randf() * 0.12))
		_inst(root, mm2, leaf, not mobile)
	if groups.birch.size() > 0:
		var mb := _mm(Geo.cyl(0.07, 0.11, 3.2, 6), groups.birch.size(), false)
		for i in range(groups.birch.size()):
			var t: Array = groups.birch[i]
			mb.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * t[2]), Vector3(t[0], 1.6 * t[2], t[1])))
		_inst(root, mb, Geo.mat(0xe8e4da, 0, 0.8), not mobile)
	if groups.palm.size() > 0:
		var pt := _mm(palm_trunk, groups.palm.size(), false)
		var pf := _mm(frond, groups.palm.size() * 7, true)
		var fi := 0
		for i in range(groups.palm.size()):
			var t: Array = groups.palm[i]
			var s: float = t[2]
			var lean := (rng.randf() - 0.5) * 0.25
			var tb := Basis(Vector3(1, 0, 0), lean).scaled(Vector3.ONE * s)
			pt.set_instance_transform(i, Transform3D(tb, Vector3(t[0], 2.3 * s, t[1])))
			var top := Vector3(t[0], 0, t[1]) + tb * Vector3(0, 4.6, 0)
			var col := Color.from_hsv(0.28 + rng.randf() * 0.05, 0.5, 0.3 + rng.randf() * 0.08)
			for k in range(7):
				pf.set_instance_transform(fi, Transform3D(Basis(Vector3.UP, k / 7.0 * TAU + rng.randf() * 0.3).scaled(Vector3.ONE * s * (0.85 + rng.randf() * 0.3)), top))
				pf.set_instance_color(fi, col); fi += 1
		_inst(root, pt, _bark("palmbark", Color(0.8, 0.72, 0.62)), not mobile)
		_inst(root, pf, frond_mat, not mobile)
	if beds.size() > 0:
		var fm := _mm(Geo.sphere(0.16, 6), beds.size() * 9, true)
		var pal := [Color("#e53950"), Color("#f2c14e"), Color("#f4f1ea"), Color("#b05ad8"), Color("#ff8a3d"), Color("#e86aa8")]
		var j := 0
		for bd in beds:
			var c: Color = pal[rng.randi() % pal.size()]
			for k in range(9):
				var a := rng.randf() * TAU; var dd: float = rng.randf() * bd[2]
				fm.set_instance_transform(j, Transform3D(Basis().scaled(Vector3.ONE * (0.7 + rng.randf() * 0.6)), Vector3(bd[0] + cos(a) * dd, 0.18, bd[1] + sin(a) * dd)))
				fm.set_instance_color(j, c if rng.randf() < 0.8 else pal[rng.randi() % pal.size()]); j += 1
		var fl := StandardMaterial3D.new(); fl.vertex_color_use_as_albedo = true; fl.roughness = 0.6
		_inst(root, fm, fl, false)
