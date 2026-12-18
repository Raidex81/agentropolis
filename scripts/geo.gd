class_name Geo
## Mesh and material helpers. Buildings are built from extruded footprints whose UVs are in
## metres, so the facade shader can draw windows of the right size on any shape.

const FACADE := preload("res://shaders/facade.gdshader")
const GROUND := preload("res://shaders/ground.gdshader")

static var _mats := {}

static func col(c) -> Color:
	if c is Color:
		return c
	return Color.hex((int(c) << 8) | 0xff)

## A cached plain material.
static func mat(c, metal := 0.1, rough := 0.7, emis := 0.0, emis_col = null) -> StandardMaterial3D:
	var key := "%s|%s|%s|%s|%s" % [str(c), metal, rough, emis, str(emis_col)]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col(c)
	m.metallic = metal
	m.roughness = rough
	if emis > 0.0:
		m.emission_enabled = true
		m.emission = col(emis_col if emis_col != null else c)
		m.emission_energy_multiplier = emis
	_mats[key] = m
	return m

static func unlit(c, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col(c)
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = alpha
	return m

## Ground and wall materials: real photo textures (textures/, CC0) when present, drawn ones otherwise.
## 0 grass, 1 asphalt, 2 paving, 3 concrete, 4 stone plaza, 5 sand, 6 river bed, 7 brick, 8 plaster, 9 metal, 10 wood
const TEX_ROLE := {0: ["grass", 14.0, Color(0.6, 0.78, 0.52)], 1: ["asphalt", 7.0, Color(0.82, 0.82, 0.84)], 2: ["paving", 2.6, Color(1, 1, 1)],
	3: ["concrete", 6.0, Color(1, 1, 1)], 4: ["plaza", 3.2, Color(1, 0.98, 0.95)], 5: ["sand", 6.0, Color(1, 0.95, 0.85)], 6: ["riverbed", 10.0, Color(0.8, 0.85, 0.8)],
	7: ["brick", 3.0, Color(1, 1, 1)], 8: ["plaster", 4.0, Color(1, 1, 1)], 9: ["metal", 4.0, Color(1, 1, 1)], 10: ["wood", 2.0, Color(1, 1, 1)]}
const TERRAIN := preload("res://shaders/terrain.gdshader")

static func ground(kind: int, tint := Color(1, 1, 1)) -> ShaderMaterial:
	var key := "ground%d|%s" % [kind, tint.to_html()]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	var role: Array = TEX_ROLE.get(kind, ["concrete", 6.0, Color.WHITE])
	var base := "res://textures/%s_" % role[0]
	if ResourceLoader.exists(base + "albedo.jpg"):
		m.shader = TERRAIN
		m.set_shader_parameter("albedo_tex", load(base + "albedo.jpg"))
		if ResourceLoader.exists(base + "normal.jpg"): m.set_shader_parameter("normal_tex", load(base + "normal.jpg"))
		if ResourceLoader.exists(base + "rough.jpg"): m.set_shader_parameter("rough_tex", load(base + "rough.jpg"))
		m.set_shader_parameter("tile", role[1])
		m.set_shader_parameter("tint", role[2] * tint)
		m.set_shader_parameter("wettable", 1.0 if kind in [1, 2, 3, 4] else 0.0)
	else:
		m.shader = GROUND
		m.set_shader_parameter("kind", mini(kind, 5))
	_mats[key] = m
	return m

## Commit a ground mesh with tangents (needed by the photo materials' bumps).
static func commit(st: SurfaceTool) -> ArrayMesh:
	st.generate_tangents()
	return st.commit()

static func facade(tint: Color, lit: float, seed: float, style: int, cat: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FACADE
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("lit", lit)
	m.set_shader_parameter("seed", seed)
	m.set_shader_parameter("style", float(style))
	m.set_shader_parameter("cat_color", cat)
	if _roof == null and ResourceLoader.exists("res://textures/concrete_albedo.jpg"):
		_roof = load("res://textures/concrete_albedo.jpg")
	if _roof != null:
		m.set_shader_parameter("roof_tex", _roof); m.set_shader_parameter("has_roof_tex", true)
	# real facades: photo-based glass curtain walls, ribbon windows, metal fins, brick and plaster
	var brick := int(seed * 7.0) % 3 == 0
	var fset: String = ["glass", "ribbon", "fins", "brick" if brick else "plaster"][clampi(style, 0, 3)]
	if style == 0 and int(seed * 13.0) % 4 == 0: fset = "ribbon"
	var fbase := "res://textures/facade_%s_" % fset
	if ResourceLoader.exists(fbase + "albedo.jpg"):
		m.set_shader_parameter("f_alb", load(fbase + "albedo.jpg"))
		m.set_shader_parameter("f_nrm", load(fbase + "normal.jpg"))
		m.set_shader_parameter("f_orm", load(fbase + "orm.jpg"))
		m.set_shader_parameter("f_tile", {"glass": Vector2(6.2, 5.8), "ribbon": Vector2(8.0, 5.8), "fins": Vector2(5.0, 5.8), "brick": Vector2(7.6, 6.4), "plaster": Vector2(7.6, 6.4)}[fset])
		m.set_shader_parameter("has_photo", true)
		m.set_shader_parameter("photo_tint", Color(1, 1, 1) if fset != "plaster" else tint.lightened(0.3))
	if style == 3:
		# a brick or plaster building: plaster takes the building's colour, like Lisbon's painted facades
		var path := "res://textures/%s_albedo.jpg" % ("brick" if brick else "plaster")
		if ResourceLoader.exists(path):
			m.set_shader_parameter("wall_tex", load(path)); m.set_shader_parameter("has_wall_tex", true)
		m.set_shader_parameter("wall_tint", Color(1, 1, 1) if brick else tint.lightened(0.25))
	return m

static var _roof: Texture2D = null

## Vertical extrusion of a rectangle (or a circle when o.round) with optional twist, taper
## and lean that start at height fraction o.from, and a sloped roof cut (o.cut metres).
static func prism(w: float, d: float, h: float, o := {}) -> ArrayMesh:
	var round_: bool = o.get("round", false)
	var twist: float = o.get("twist", 0.0)
	var taper: float = o.get("taper", 1.0)
	var lean: float = o.get("lean", 0.0)
	var from: float = o.get("from", 0.0)
	var cut: float = o.get("cut", 0.0)
	var foot: Array = []
	if round_:
		var n := 28
		for i in range(n):
			var a := -TAU * i / n
			foot.append(Vector2(cos(a) * w * 0.5, sin(a) * d * 0.5))
	else:
		foot = [Vector2(-w / 2, -d / 2), Vector2(-w / 2, d / 2), Vector2(w / 2, d / 2), Vector2(w / 2, -d / 2)]
	var segs: int = clampi(int(h / 1.5), 1, 40) if (twist != 0.0 or taper != 1.0 or lean != 0.0) else 1
	var rings: Array = []
	for k in range(segs + 1):
		var t := float(k) / segs
		var kk: float = maxf(0.0, (t - from) / maxf(0.001, 1.0 - from))
		var ks := kk * kk * (3.0 - 2.0 * kk)
		var s := 1.0 - (1.0 - taper) * ks
		var ang := twist * kk
		var ring: Array = []
		for p in foot:
			var q: Vector2 = (p * s).rotated(ang) + Vector2(lean * ks, 0)
			var y := t * h
			if k == segs and cut != 0.0:
				y -= cut * (p.x / w + 0.5)
			ring.append(Vector3(q.x, y, q.y))
		rings.append(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nf := foot.size()
	var per := 0.0
	for i in range(nf):
		var j := (i + 1) % nf
		var elen: float = (foot[j] - foot[i]).length()
		for k in range(segs):
			var a: Vector3 = rings[k][i]; var b: Vector3 = rings[k][j]
			var c: Vector3 = rings[k + 1][j]; var dd: Vector3 = rings[k + 1][i]
			var v0 := h * k / segs; var v1 := h * (k + 1) / segs
			var na: Vector3; var nb: Vector3
			if round_:
				na = Vector3(a.x, 0, a.z).normalized(); nb = Vector3(b.x, 0, b.z).normalized()
			else:
				var fn := (b - a).cross(dd - a).normalized()
				if fn.dot(Vector3(a.x + b.x, 0, a.z + b.z)) < 0: fn = -fn
				na = fn; nb = fn
			_tri(st, a, na, Vector2(per, v0), b, nb, Vector2(per + elen, v0), c, nb, Vector2(per + elen, v1))
			_tri(st, a, na, Vector2(per, v0), c, nb, Vector2(per + elen, v1), dd, na, Vector2(per, v1))
		per += elen
	# roof
	var top: Array = rings[segs]
	var cen := Vector3.ZERO
	for p in top: cen += p
	cen /= top.size()
	for i in range(nf):
		var j := (i + 1) % nf
		var p0: Vector3 = top[i]; var p1: Vector3 = top[j]
		_tri(st, cen, Vector3.UP, Vector2(cen.x, cen.z), p0, Vector3.UP, Vector2(p0.x, p0.z), p1, Vector3.UP, Vector2(p1.x, p1.z))
	st.generate_tangents()
	return st.commit()

static func _tri(st: SurfaceTool, a: Vector3, na: Vector3, ua: Vector2, b: Vector3, nb: Vector3, ub: Vector2, c: Vector3, nc: Vector3, uc: Vector2) -> void:
	st.set_normal(na); st.set_uv(ua); st.add_vertex(a)
	st.set_normal(nb); st.set_uv(ub); st.add_vertex(b)
	st.set_normal(nc); st.set_uv(uc); st.add_vertex(c)

static func box(w: float, h: float, d: float) -> BoxMesh:
	var m := BoxMesh.new(); m.size = Vector3(w, h, d); return m

static func cyl(rt: float, rb: float, h: float, seg := 16) -> CylinderMesh:
	var m := CylinderMesh.new(); m.top_radius = rt; m.bottom_radius = rb; m.height = h; m.radial_segments = seg; m.rings = 1; return m

static func sphere(r: float, seg := 16, hemi := false) -> SphereMesh:
	var m := SphereMesh.new(); m.radius = r; m.height = r * 2.0; m.radial_segments = seg; m.rings = seg / 2
	if hemi:
		m.is_hemisphere = true; m.height = r
	return m

static func torus(r: float, tube: float, seg := 32) -> TorusMesh:
	var m := TorusMesh.new(); m.inner_radius = r - tube; m.outer_radius = r + tube; m.rings = seg; m.ring_segments = 8; return m

## On a phone, small things far from the camera are not drawn at all (each one costs a draw call):
## the smaller it is, the sooner it goes. Big buildings and whole-city layers always stay.
static func cull_small(n: Node) -> void:
	if not (OS.has_feature("mobile") or OS.get_environment("CULL_TEST") != "") or n == null: return
	for c in n.find_children("*", "GeometryInstance3D", true, false):
		var g := c as GeometryInstance3D
		if g is MultiMeshInstance3D or g.visibility_range_end > 0.0: continue
		if g is Label3D:
			if g.visibility_range_begin <= 0.0: g.visibility_range_end = 420.0
			continue
		var sz := g.get_aabb().size * g.global_transform.basis.get_scale()
		var m := maxf(sz.x, maxf(sz.y, sz.z))
		if m < 2.5: g.visibility_range_end = 120.0
		elif m < 7.0: g.visibility_range_end = 240.0
		elif m < 18.0: g.visibility_range_end = 420.0

static func add(parent: Node3D, mesh: Mesh, material: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if material != null:
		mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## A flat quad strip from a to b (on the ground), width w, at height y; appended to st.
static func strip(st: SurfaceTool, a: Vector2, b: Vector2, w: float, y: float, ext := 0.0) -> void:
	var d := b - a
	var L := d.length()
	if L < 0.01: return
	var u := d / L
	var n := Vector2(-u.y, u.x) * (w * 0.5)
	var a2 := a - u * ext; var b2 := b + u * ext
	var p0 := Vector3(a2.x - n.x, y, a2.y - n.y); var p1 := Vector3(b2.x - n.x, y, b2.y - n.y)
	var p2 := Vector3(b2.x + n.x, y, b2.y + n.y); var p3 := Vector3(a2.x + n.x, y, a2.y + n.y)
	for p in [p0, p2, p1, p0, p3, p2]:
		st.set_normal(Vector3.UP); st.set_uv(Vector2(p.x, p.z)); st.add_vertex(p)

static func quad_at(st: SurfaceTool, c: Vector2, sx: float, sz: float, y: float, ang := 0.0) -> void:
	var u := Vector2(cos(ang), sin(ang))
	strip(st, c - u * sx * 0.5, c + u * sx * 0.5, sz, y)

## A text label floating in the world.
static func label(text: String, color: Color, size := 42, outline := 10) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.outline_size = outline
	l.modulate = color
	l.outline_modulate = Color(0.02, 0.03, 0.06, 0.92)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.pixel_size = 0.004
	l.fixed_size = true
	l.double_sided = true
	l.no_depth_test = false
	return l
