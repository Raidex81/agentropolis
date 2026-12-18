class_name Neon
## The cyberpunk look of the capital: neon tubes along towers' edges and roofs, holographic
## billboards with the apps' names. Every tube of one building is one mesh (one draw call).

const COLORS := [Color(1.0, 0.1, 0.65), Color(0.1, 0.9, 1.0), Color(1.0, 0.85, 0.1), Color(0.55, 0.25, 1.0), Color(1.0, 0.3, 0.15), Color(0.2, 1.0, 0.5)]
const WORDS := ["RIFTGATE", "YLIOP", "DUNE", "URGÊNCIAS", "NEXUS", "AGENTROPOLIS", "PASSO A PASSO", "CLAUDE", "MONOLITH", "NIGHT CITY LIVE", "OPEN 24H", "DATA", "SKYLINE", "NEON", "SYNTH", "HOTEL", "RAMEN", "CLINIC", "ARCADE", "METRO"]

static var _mat: ShaderMaterial
static var _holo := {}

static func mat() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new(); _mat.shader = preload("res://shaders/neon.gdshader")
	return _mat

## Neon outline for a box-shaped tower (w × h × d) standing at pos in g.
static func outline(g: Node3D, w: float, h: float, d: float, pos: Vector3, rng: RandomNumberGenerator, round_ := false) -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c: Color = COLORS[rng.randi() % COLORS.size()]
	var c2: Color = COLORS[rng.randi() % COLORS.size()]
	var t := 0.14
	var mode := rng.randi() % 3
	if round_:
		# rings of light up the cylinder
		var n := 3 + rng.randi() % 4
		for k in range(n):
			var y := h * (0.25 + 0.7 * float(k) / maxf(1.0, n - 1))
			_ring(st, w * 0.5 + 0.08, d * 0.5 + 0.08, pos.y + y, pos, c if k % 2 == 0 else c2, float(k))
	else:
		var hw := w * 0.5 + 0.05; var hd := d * 0.5 + 0.05
		if mode != 1:
			for p in [Vector2(-hw, -hd), Vector2(hw, -hd), Vector2(hw, hd), Vector2(-hw, hd)]:
				_box(st, Vector3(t, h, t), pos + Vector3(p.x, h * 0.5, p.y), c, 0.1)
		# roof outline
		_box(st, Vector3(w + 0.2, t, t), pos + Vector3(0, h + 0.2, hd), c2, 0.3)
		_box(st, Vector3(w + 0.2, t, t), pos + Vector3(0, h + 0.2, -hd), c2, 0.3)
		_box(st, Vector3(t, t, d + 0.2), pos + Vector3(hw, h + 0.2, 0), c2, 0.3)
		_box(st, Vector3(t, t, d + 0.2), pos + Vector3(-hw, h + 0.2, 0), c2, 0.3)
		if mode >= 1:
			# horizontal bands every few floors on the front
			var every := 2.9 * (2 + rng.randi() % 3)
			var y := every
			while y < h - 1.0:
				_box(st, Vector3(w + 0.1, 0.1, 0.1), pos + Vector3(0, y, hd + 0.02), c if mode == 1 else c2, y)
				y += every
		if mode == 2 and h > 14:
			# a vertical sign blade on the corner
			var bh := minf(h * 0.45, 14.0)
			_box(st, Vector3(0.18, bh, 1.4), pos + Vector3(hw + 0.6, h * 0.55, hd - 0.9), c2, 0.7)
	var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.material_override = mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(mi)

static func _box(st: SurfaceTool, s: Vector3, p: Vector3, c: Color, ph: float) -> void:
	st.set_color(Color(c.r, c.g, c.b, fmod(ph * 0.37, 1.0)))
	st.append_from(Geo.box(s.x, s.y, s.z), 0, Transform3D(Basis(), p))

static func _ring(st: SurfaceTool, rx: float, rz: float, y: float, pos: Vector3, c: Color, ph: float) -> void:
	st.set_color(Color(c.r, c.g, c.b, fmod(ph * 0.37, 1.0)))
	var n := 28
	for i in range(n):
		var a0 := TAU * i / n; var a1 := TAU * (i + 1) / n
		var p0 := Vector3(cos(a0) * rx, y - pos.y, sin(a0) * rz) + Vector3(pos.x, pos.y, pos.z)
		var p1 := Vector3(cos(a1) * rx, y - pos.y, sin(a1) * rz) + Vector3(pos.x, pos.y, pos.z)
		var mid := (p0 + p1) * 0.5
		var L := p0.distance_to(p1)
		var xf := Transform3D(Basis(Vector3.UP, -(a0 + a1) * 0.5 + PI / 2), mid)
		st.append_from(Geo.box(L, 0.14, 0.14), 0, xf)

## A holographic billboard with a word, facing +z of g, its bottom centre at pos.
static func holo(g: Node3D, w: float, h: float, pos: Vector3, word: String, c: Color, seed: float) -> void:
	var key := c.to_html()
	if not _holo.has(key):
		var m := ShaderMaterial.new(); m.shader = preload("res://shaders/holo.gdshader"); m.set_shader_parameter("color", c); m.set_shader_parameter("seed", seed)
		_holo[key] = m
	var q := QuadMesh.new(); q.size = Vector2(w, h)
	var mi := MeshInstance3D.new(); mi.mesh = q; mi.material_override = _holo[key]; mi.position = pos + Vector3(0, h * 0.5, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(mi)
	var l := Label3D.new(); l.text = word; l.font_size = 96; l.pixel_size = minf(0.03, w / maxf(1.0, word.length()) / 70.0)
	l.modulate = Color(c.r * 2.2, c.g * 2.2, c.b * 2.2); l.outline_size = 0; l.double_sided = true; l.shaded = false
	l.position = pos + Vector3(0, h * 0.5, 0.06); l.name = "holo_word"
	l.add_to_group("cyber_only"); l.visible = Settings.cyber()
	g.add_child(l)
