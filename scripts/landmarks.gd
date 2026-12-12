class_name Landmark
extends Node3D
## The capital's landmark buildings, each one shaped by what its app or service does:
## Riftgate is a dimensional gate, Yliop a tower of diaries, Urgências Agora a hospital with a
## helicopter and ambulances, Dune Companion a desert citadel with a sandworm, Agentropolis a city
## hall with a hologram of the city, the Fire Station a working station with a ladder truck, and
## Security a fortress under a shield of light. Movements follow the real clock (same on every screen).
## The front of every landmark faces south (+z), towards the camera's usual side.

var bld: Buildings
var anims: Array = []     # [kind, node, a, b, c, base]
var calls: Array = []     # Callable(now) for one-off movements

func _init(b: Buildings) -> void:
	bld = b

static func _now() -> float:
	return fmod(Time.get_unix_time_from_system(), 86400.0)

# ---------- materials ----------
static var _shaders := {}
static func _shader(code: String) -> Shader:
	if not _shaders.has(code):
		var s := Shader.new(); s.code = code; _shaders[code] = s
	return _shaders[code]

## Light that adds to what is behind it (energy, beams, holograms).
static func glow(c: Color, k := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.albedo_color = Color(c.r * k, c.g * k, c.b * k)
	return m

const PORTAL := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 c1 : source_color = vec3(0.45, 0.2, 1.0);
uniform vec3 c2 : source_color = vec3(1.0, 0.25, 0.65);
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) discard;
	float a = atan(p.y, p.x);
	float t = TIME;
	float s1 = sin(a * 3.0 + r * 11.0 - t * 2.4) * 0.5 + 0.5;
	float s2 = sin(a * 5.0 - r * 16.0 + t * 1.6) * 0.5 + 0.5;
	float core = smoothstep(0.55, 0.0, r);
	float rim = smoothstep(0.78, 0.98, r) * smoothstep(1.0, 0.94, r);
	vec3 col = mix(c1, c2, s1) * (0.25 + 0.75 * s2) * (1.1 - r * 0.5);
	col += vec3(1.0, 0.85, 1.0) * core * 0.7 + c2 * rim * 2.5;
	ALBEDO = col * (0.85 + 0.25 * sin(t * 2.7));
}
"""

const SHIELD := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 col : source_color = vec3(0.2, 0.75, 1.0);
float hexd(vec2 p) { p = abs(p); return max(dot(p, normalize(vec2(1.0, 1.732))), p.x); }
void fragment() {
	vec2 uv = UV * vec2(36.0, 14.0);
	vec2 r = vec2(1.0, 1.732);
	vec2 h = r * 0.5;
	vec2 a = mod(uv, r) - h;
	vec2 b = mod(uv - h, r) - h;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	float edge = smoothstep(0.40, 0.5, hexd(g));
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.2);
	float s = fract(TIME * 0.18);
	float band = 1.0 - smoothstep(0.0, 0.05, abs(UV.y - s));
	float pulse = 0.75 + 0.25 * sin(TIME * 1.7);
	ALBEDO = col * (edge * 0.22 * pulse + fres * 0.45 + band * 0.5 * edge + band * 0.12);
}
"""

static func shader_mat(code: String, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = _shader(code)
	for k in params: m.set_shader_parameter(k, params[k])
	return m

# ---------- building blocks ----------
func add(mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, parent: Node3D = null, shadow := true) -> MeshInstance3D:
	return Geo.add(parent if parent else self, mesh, mat, pos, rot, shadow)

func node(pos: Vector3, parent: Node3D = null) -> Node3D:
	var n := Node3D.new(); n.position = pos; (parent if parent else self).add_child(n); return n

func spin(n: Node3D, axis: Vector3, speed: float) -> void: anims.append(["spin", n, axis.normalized(), speed, 0.0, n.transform.basis])
func bob(n: Node3D, amp: float, speed: float, phase := 0.0) -> void: anims.append(["bob", n, amp, speed, phase, n.position])
func swing(n: Node3D, axis: Vector3, amp: float, speed: float, phase := 0.0) -> void: anims.append(["swing", n, axis.normalized(), amp, Vector2(speed, phase), n.transform.basis])
func blink(n: Node3D, period: float, duty := 0.5, phase := 0.0) -> void: anims.append(["blink", n, period, duty, phase, null])
func pulse(n: Node3D, amp: float, speed: float) -> void: anims.append(["pulse", n, amp, speed, 0.0, n.scale])

func _process(_dt: float) -> void:
	if not is_visible_in_tree(): return
	var now := _now()
	for a in anims:
		var n: Node3D = a[1]
		match a[0]:
			"spin": n.transform.basis = Basis(a[2], now * float(a[3])) * (a[5] as Basis)
			"bob": n.position = (a[5] as Vector3) + Vector3(0, sin(now * float(a[3]) + float(a[4])) * float(a[2]), 0)
			"swing":
				var sp: Vector2 = a[4]
				n.transform.basis = Basis(a[2], sin(now * sp.x + sp.y) * float(a[3])) * (a[5] as Basis)
			"blink": n.visible = fmod(now + float(a[4]), float(a[2])) < float(a[2]) * float(a[3])
			"pulse":
				var k := 1.0 + maxf(0.0, sin(now * float(a[3]))) * float(a[2])
				n.scale = (a[5] as Vector3) * k
	for c in calls: c.call(now)

static func smooth(x: float) -> float:
	x = clampf(x, 0, 1); return x * x * (3.0 - 2.0 * x)

## A plain little person (a box body and a head), for crews that stand or work in one place.
func figure(pos: Vector3, body: Color, parent: Node3D = null, yaw := 0.0) -> Node3D:
	var f := node(pos, parent); f.rotation.y = yaw
	add(Geo.box(0.5, 0.75, 0.32), Geo.mat(body, 0.1, 0.7), Vector3(0, 0.9, 0), Vector3.ZERO, f)
	add(Geo.box(0.42, 0.75, 0.28), Geo.mat(0x2a2f3a, 0.1, 0.8), Vector3(0, 0.38, 0), Vector3.ZERO, f)
	add(Geo.sphere(0.19, 10), Geo.mat(0xe0b48c, 0, 0.7), Vector3(0, 1.5, 0), Vector3.ZERO, f)
	return f

# =====================================================================
# RIFTGATE — the entertainment hub: a gate to other worlds
# =====================================================================
func riftgate(c: Color, cc: Color) -> float:
	var obs := Geo.mat(0x1a1530, 0.6, 0.25)
	var vio := Color("#8a5cff"); var mag := Color("#ff3fa0")
	add(Geo.box(30, 1.2, 30), Geo.ground(4), Vector3(0, 0.3, 0))
	# an octagonal obsidian dais with glowing seams, and steps to the gate
	add(Geo.cyl(12.5, 13.5, 2.2, 8), obs, Vector3(0, 2.0, -1), Vector3(0, PI / 8, 0))
	add(Geo.torus(12.6, 0.12, 64), Geo.mat(vio, 0, 0.4, 3.5), Vector3(0, 3.12, -1), Vector3.ZERO, null, false)
	add(Geo.torus(13.4, 0.1, 64), Geo.mat(mag, 0, 0.4, 3.0), Vector3(0, 0.95, -1), Vector3.ZERO, null, false)
	for k in range(4):
		add(Geo.box(10 - k * 1.2, 0.5, 1.3), obs, Vector3(0, 1.15 + k * 0.5, 13.2 - k * 1.2))
	# twin pylons (lit windows: they colour with the info view), crowned with floating crystals
	for sd in [-1, 1]:
		bld.tower(self, 5.2, 26, 5.2, Color("#3d2a73"), 0.75, Vector3(sd * 10.5, 3.1, -2.5), {"taper": 0.62, "style": 2}, cc)
		add(Geo.box(4.4, 0.3, 4.4), Geo.mat(vio, 0, 0.4, 2.5), Vector3(sd * 10.5, 10, -2.5), Vector3.ZERO, null, false)
		var cr := node(Vector3(sd * 10.5, 34.5, -2.5))
		add(Geo.cyl(0.0, 1.5, 4.2, 6), Geo.mat(0xc9a8ff, 0.2, 0.1, 2.8, vio), Vector3(0, 2.1, 0), Vector3.ZERO, cr, false)
		add(Geo.cyl(1.5, 0.0, 2.2, 6), Geo.mat(0xc9a8ff, 0.2, 0.1, 2.8, vio), Vector3(0, -1.1, 0), Vector3.ZERO, cr, false)
		spin(cr, Vector3.UP, 0.6 * sd); bob(cr, 0.6, 1.1, sd)
	# the rift: a standing ring of dark metal, an inner ring of runes turning, and the swirling portal
	var gate := node(Vector3(0, 16, -2))
	add(Geo.torus(8.4, 1.05, 96), Geo.mat(0x2a2342, 0.8, 0.25), Vector3.ZERO, Vector3(PI / 2, 0, 0), gate)
	add(Geo.torus(9.5, 0.14, 96), Geo.mat(vio, 0, 0.4, 3.5), Vector3.ZERO, Vector3(PI / 2, 0, 0), gate, false)
	var runes := node(Vector3.ZERO, gate)
	for i in range(12):
		var a := i * TAU / 12.0
		add(Geo.box(0.7, 1.1, 0.25), Geo.mat(0xffd1f0, 0, 0.3, 4.0, mag), Vector3(cos(a) * 7.2, sin(a) * 7.2, 0.55), Vector3(0, 0, a), runes, false)
	spin(runes, Vector3(0, 0, 1), 0.35)
	var q := QuadMesh.new(); q.size = Vector2(14.6, 14.6)
	add(q, shader_mat(PORTAL, {"c1": vio, "c2": mag}), Vector3.ZERO, Vector3.ZERO, gate, false)
	# shards of other worlds circling the gate
	var orbit := node(Vector3.ZERO, gate)
	for i in range(8):
		var a := i * TAU / 8.0
		var sh := add(Geo.sphere(0.55 + (i % 3) * 0.2, 4), Geo.mat([0x7fe8ff, 0xffb84a, 0x9dff8a, 0xff6ad5][i % 4], 0.3, 0.2, 2.2), Vector3(cos(a) * 11.5, sin(a) * 11.5, 0), Vector3.ZERO, orbit, false)
		spin(sh, Vector3(1, 1, 0), 1.3)
	spin(orbit, Vector3(0, 0, 1), -0.18)
	# a beam of light rising from the top of the gate, and a halo of runes above it
	add(Geo.cyl(0.55, 1.1, 60, 16), glow(vio, 0.35), Vector3(0, 55, -2), Vector3.ZERO, null, false)
	var halo := node(Vector3(0, 28.5, -2))
	add(Geo.torus(4.6, 0.12, 64), Geo.mat(0xb18cff, 0, 0.5, 3.0), Vector3.ZERO, Vector3.ZERO, halo, false)
	add(Geo.torus(3.4, 0.08, 64), Geo.mat(mag, 0, 0.5, 3.0), Vector3.ZERO, Vector3(0.35, 0, 0), halo, false)
	spin(halo, Vector3.UP, 0.5)
	# the promo video on big screens on both pylons, and the name on the dais
	for sd in [-1, 1]: bld.promo_screen(self, 8.6, 4.62, Vector3(sd * 10.5, 15.5, 0.6), "riftgate", -sd * 0.12)
	bld.sign_text(self, "RIFTGATE", Color("#c9a8ff"), Vector3(0, 3.35, 12.6), 120)
	# floodlights on the corners of the plaza, pointing up
	for p in [Vector3(-13.5, 0.9, 13.5), Vector3(13.5, 0.9, 13.5), Vector3(-13.5, 0.9, -13.5), Vector3(13.5, 0.9, -13.5)]:
		add(Geo.cyl(0.35, 0.6, 0.7, 10), Geo.mat(0x2a2342, 0.7, 0.3), p + Vector3(0, 0.35, 0))
		add(Geo.cyl(0.2, 1.6, 9, 12), glow(vio, 0.12), p + Vector3(0, 5.2, 0), Vector3.ZERO, null, false)
	return 39.0

# =====================================================================
# YLIOP — the diary: planner, expenses, lists
# =====================================================================
func _book(pos: Vector3, w: float, h: float, d: float, cover: Color, yaw: float) -> void:
	var b := node(pos); b.rotation.y = yaw
	add(Geo.box(w, h, d), Geo.mat(cover, 0.1, 0.55), Vector3(0, h / 2, 0), Vector3.ZERO, b)
	add(Geo.box(w - 0.5, h - 0.5, d + 0.02), Geo.mat(0xf4ecd8, 0, 0.9), Vector3(0.25, h / 2, 0), Vector3.ZERO, b)   # page block
	add(Geo.box(0.6, h + 0.02, d + 0.04), Geo.mat(cover.darkened(0.25), 0.2, 0.5), Vector3(-w / 2 + 0.3, h / 2, 0), Vector3.ZERO, b)  # spine
	for k in [-0.3, 0.3]: add(Geo.box(0.62, 0.16, d + 0.06), Geo.mat(0xd9b45a, 0.8, 0.3), Vector3(-w / 2 + 0.3, h / 2 + k * h, 0), Vector3.ZERO, b)

func yliop(c: Color, cc: Color) -> float:
	var blue := Color("#24489c")
	add(Geo.box(20, 0.6, 20), Geo.ground(2), Vector3(0, 0.3, 0))
	# three giant diaries stacked
	_book(Vector3(0, 0.6, -0.5), 16, 3.0, 12, blue, 0.0)
	_book(Vector3(0.4, 3.6, -0.6), 14, 2.6, 10.6, Color("#1f8a7a"), 0.12)
	_book(Vector3(-0.3, 6.2, -0.5), 12.4, 2.4, 9.6, Color("#c98a2a"), -0.09)
	# the planner tower rising from them
	bld.tower(self, 8, 13, 6.4, blue.lightened(0.15), 0.7, Vector3(0, 8.6, -0.8), {"style": 1}, cc)
	bld.sign_text(self, "YLIOP", Color("#9fd0ff"), Vector3(0, 6.0, 5.4), 110)
	# an open diary on the roof, a page turning over and over
	var top := node(Vector3(0, 21.8, -0.8))
	for sd in [-1, 1]:
		add(Geo.box(5.2, 0.35, 6.6), Geo.mat(blue, 0.1, 0.5), Vector3(sd * 2.55, 0.5, 0), Vector3(0, 0, sd * 0.2), top)
		add(Geo.box(5.0, 0.2, 6.3), Geo.mat(0xfaf3e2, 0, 0.9), Vector3(sd * 2.5, 0.78, 0), Vector3(0, 0, sd * 0.2), top)
		for k in range(5): add(Geo.box(3.8, 0.02, 0.12), Geo.mat(0x7a8fb8, 0, 0.8), Vector3(sd * 2.5, 0.9 + 0.01 * k + (0.0), -2.2 + k * 1.1), Vector3(0, 0, sd * 0.2), top, false)
	var hinge := node(Vector3(0, 0.9, 0), top)
	var page := add(Geo.box(4.9, 0.05, 6.2), Geo.mat(0xfffaf0, 0, 0.9), Vector3(2.45, 0, 0), Vector3.ZERO, hinge, false)
	page.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	calls.append(func(now: float):
		var u := fmod(now, 6.0) / 6.0
		hinge.rotation.z = lerpf(0.2, PI - 0.2, smooth(u * 1.6)) if u < 0.75 else PI - 0.2)
	# the red bookmark ribbon down the front of the tower
	bld.promo_screen(self, 6.4, 3.44, Vector3(0, 16.2, 2.75), "daybook")
	var rib := node(Vector3(3.3, 22.4, 2.6))
	add(Geo.box(0.6, 7, 0.06), Geo.mat(0xc8232c, 0, 0.6), Vector3(0, -3.5, 0), Vector3.ZERO, rib)
	swing(rib, Vector3(1, 0, 0), 0.06, 1.3)
	# a giant fountain pen leaning on the tower, writing
	var pen := node(Vector3(-6.2, 9.0, 3.2)); pen.rotation = Vector3(0.25, 0, -0.35)
	add(Geo.cyl(0.55, 0.55, 9, 20), Geo.mat(0x101a33, 0.5, 0.2), Vector3(0, 4.5, 0), Vector3.ZERO, pen)
	add(Geo.cyl(0.58, 0.58, 0.5, 20), Geo.mat(0xd9b45a, 0.9, 0.25), Vector3(0, 6.5, 0), Vector3.ZERO, pen)
	add(Geo.cyl(0.55, 0.12, 1.8, 16), Geo.mat(0xd9b45a, 0.9, 0.25), Vector3(0, -0.9, 0), Vector3.ZERO, pen)
	add(Geo.box(0.06, 1.4, 1.0), Geo.mat(0xd9b45a, 0.9, 0.25), Vector3(0.6, 7.6, 0), Vector3.ZERO, pen)
	swing(pen, Vector3(0, 0, 1), 0.04, 2.2)
	# what a diary holds, floating around it: calendar pages, coins (expenses) and ticked lists
	var ring := node(Vector3(0, 15.5, -0.8))
	for i in range(9):
		var a := i * TAU / 9.0
		var it := node(Vector3(cos(a) * 9.5, (i % 3) * 1.2, sin(a) * 9.5), ring); it.rotation.y = -a + PI / 2
		match i % 3:
			0:
				add(Geo.box(1.8, 1.8, 0.1), Geo.mat(0xffffff, 0, 0.7), Vector3.ZERO, Vector3.ZERO, it)
				add(Geo.box(1.8, 0.45, 0.12), Geo.mat(0xd8343c, 0, 0.6, 0.6), Vector3(0, 0.68, 0), Vector3.ZERO, it)
				for k in range(4): add(Geo.box(0.25, 0.22, 0.13), Geo.mat(0x6b7a99), Vector3(-0.6 + k * 0.4, 0.05, 0), Vector3.ZERO, it)
			1:
				add(Geo.cyl(0.8, 0.8, 0.16, 28), Geo.mat(0xf2c14e, 0.9, 0.25, 0.4), Vector3.ZERO, Vector3(PI / 2, 0, 0), it)
				add(Geo.torus(0.62, 0.05, 28), Geo.mat(0xc99a2e, 0.9, 0.3), Vector3.ZERO, Vector3(PI / 2, 0, 0), it)
			2:
				add(Geo.box(1.5, 2.0, 0.1), Geo.mat(0xfffbe6, 0, 0.8), Vector3.ZERO, Vector3.ZERO, it)
				for k in range(3):
					add(Geo.box(0.25, 0.25, 0.13), Geo.mat(0x3ddc9a, 0, 0.5, 1.0), Vector3(-0.45, 0.55 - k * 0.5, 0), Vector3.ZERO, it)
					add(Geo.box(0.7, 0.08, 0.13), Geo.mat(0x6b7a99), Vector3(0.2, 0.55 - k * 0.5, 0), Vector3.ZERO, it)
		bob(it, 0.4, 1.2, i)
	spin(ring, Vector3.UP, 0.22)
	return 27.0

# =====================================================================
# URGÊNCIAS AGORA — emergency-room waiting times: a hospital that never stops
# =====================================================================
func _ambulance() -> Node3D:
	var n := Node3D.new()
	add(Geo.box(2.2, 2.4, 4.6), Geo.mat(0xf6f7f8, 0.2, 0.4), Vector3(0, 1.5, -0.6), Vector3.ZERO, n)
	add(Geo.box(2.2, 1.6, 1.8), Geo.mat(0xf6f7f8, 0.2, 0.4), Vector3(0, 1.1, 2.4), Vector3.ZERO, n)
	add(Geo.box(2.0, 0.7, 0.1), Geo.mat(0x14202e, 0.8, 0.1), Vector3(0, 1.55, 3.32), Vector3.ZERO, n)
	add(Geo.box(2.24, 0.35, 6.42), Geo.mat(0xf2c14e, 0.1, 0.5), Vector3(0, 0.95, 0.3), Vector3.ZERO, n)
	add(Geo.box(2.25, 0.3, 4.62), Geo.mat(0x2e6fd0, 0.1, 0.5), Vector3(0, 2.2, -0.6), Vector3.ZERO, n)
	for k in [-0.55, 0.55]:
		var l := add(Geo.box(0.45, 0.25, 0.4), Geo.mat(0x3a7bff if k < 0 else 0xff3030, 0, 0.4, 6.0), Vector3(k, 2.85, 1.2), Vector3.ZERO, n, false)
		blink(l, 0.6, 0.5, 0.3 if k > 0 else 0.0)
	for z in [-2.0, 2.2]:
		for sd in [-1, 1]: add(Geo.cyl(0.42, 0.42, 0.3, 12), Geo.mat(0x14171c, 0.5, 0.6), Vector3(sd * 1.1, 0.42, z), Vector3(0, 0, PI / 2), n)
	return n

func urgencias(c: Color, cc: Color) -> float:
	var white := Color("#eef1f4")
	add(Geo.box(20, 0.6, 20), Geo.ground(3), Vector3(0, 0.3, 0))
	bld.tower(self, 17, 10, 11, white, 0.7, Vector3(0, 0.6, -3.5), {"style": 1}, cc)
	bld.tower(self, 11, 15, 8.5, white, 0.7, Vector3(0, 10.6, -4.3), {"style": 1}, cc)
	add(Geo.box(17.4, 0.5, 11.4), Geo.mat(0xd02a2a, 0.2, 0.5), Vector3(0, 10.85, -3.5))
	# the glowing red cross, beating like a heart
	var cross := node(Vector3(0, 19.5, 0.0))
	var red := Geo.mat(0xff2a2a, 0, 0.4, 4.0, 0xff2020)
	add(Geo.box(5.4, 1.7, 0.4), red, Vector3.ZERO, Vector3.ZERO, cross, false)
	add(Geo.box(1.7, 5.4, 0.4), red, Vector3.ZERO, Vector3.ZERO, cross, false)
	calls.append(func(now: float):
		var t := fmod(now, 1.1)
		var k := 1.0 + 0.12 * exp(-pow((t - 0.1) * 14.0, 2.0)) + 0.07 * exp(-pow((t - 0.32) * 14.0, 2.0))
		cross.scale = Vector3(k, k, 1))
	# a heartbeat line in green neon across the front, with a bright pulse running along it
	var ecg := [Vector2(-8, 0), Vector2(-3, 0), Vector2(-2, 1.4), Vector2(-1.2, -1.6), Vector2(-0.3, 2.6), Vector2(0.6, -0.8), Vector2(1.3, 0), Vector2(8, 0)]
	var gm := Geo.mat(0x3dff8a, 0, 0.4, 3.0)
	for i in range(1, ecg.size()):
		var a: Vector2 = ecg[i - 1]; var b: Vector2 = ecg[i]
		var mid := (a + b) / 2.0; var L := a.distance_to(b)
		add(Geo.box(L + 0.12, 0.16, 0.1), gm, Vector3(mid.x, 6.2 + mid.y * 0.8, 2.08), Vector3(0, 0, atan2((b.y - a.y) * 0.8, b.x - a.x)), null, false)
	var blip := add(Geo.sphere(0.32, 10), Geo.mat(0xeaffef, 0, 0.3, 8.0, 0x3dff8a), Vector3(-8, 6.2, 2.2), Vector3.ZERO, null, false)
	calls.append(func(now: float):
		var s := fmod(now * 6.0, 16.0 + 6.0) - 6.0 + 0.0
		var x := clampf(s - 8.0 + 6.0, -8.0, 8.0) if s > -2.0 else -8.0
		var y := 0.0
		for i in range(1, ecg.size()):
			var a: Vector2 = ecg[i - 1]; var b: Vector2 = ecg[i]
			if x >= a.x and x <= b.x: y = lerpf(a.y, b.y, (x - a.x) / maxf(0.001, b.x - a.x))
		blip.position = Vector3(x, 6.2 + y * 0.8, 2.2))
	bld.promo_screen(self, 7.2, 3.9, Vector3(5.7, 18.5, -4.3), "urgencias-agora", PI / 2)
	# the waiting-time board with a clock showing the real time
	add(Geo.box(6.2, 3.4, 0.3), Geo.mat(0x0b0e14, 0.3, 0.4), Vector3(-5.6, 15.5, 0.0))
	var bt := Airport._sign("URGÊNCIAS\nTEMPO DE ESPERA", Color("#ffd75e"), 40, 0.011); bt.position = Vector3(-6.4, 15.5, 0.17); add_child(bt)
	var clock := node(Vector3(-3.7, 15.5, 0.2))
	add(Geo.cyl(1.25, 1.25, 0.12, 28), Geo.mat(0xf4f4f0, 0, 0.5, 0.6), Vector3.ZERO, Vector3(PI / 2, 0, 0), clock)
	var hh := node(Vector3(0, 0, 0.1), clock); add(Geo.box(0.14, 0.7, 0.05), Geo.mat(0x111111), Vector3(0, 0.33, 0), Vector3.ZERO, hh, false)
	var mh := node(Vector3(0, 0, 0.13), clock); add(Geo.box(0.1, 1.05, 0.05), Geo.mat(0x111111), Vector3(0, 0.5, 0), Vector3.ZERO, mh, false)
	calls.append(func(now: float):
		var tz := float(Time.get_time_zone_from_system().get("bias", 0)) * 60.0
		var lt := fmod(now + tz + 86400.0, 86400.0)
		mh.rotation.z = -fmod(lt, 3600.0) / 3600.0 * TAU
		hh.rotation.z = -fmod(lt, 43200.0) / 43200.0 * TAU)
	# the ambulance bay: a canopy, one ambulance waiting and one coming and going
	add(Geo.box(9, 0.4, 5), Geo.mat(0xd7dde6, 0.3, 0.5), Vector3(4.5, 4.2, 4.6))
	for p in [Vector3(0.4, 2.1, 6.8), Vector3(8.6, 2.1, 6.8)]: add(Geo.cyl(0.2, 0.2, 4.2, 8), Geo.mat(0x9aa1a8, 0.7, 0.4), p)
	var es := Airport._sign("URGÊNCIA", Color("#ff4040"), 60, 0.012); es.position = Vector3(4.5, 4.75, 7.12); add_child(es)
	var amb1 := _ambulance(); amb1.position = Vector3(2.4, 0.6, 3.6); add_child(amb1)
	var amb2 := _ambulance(); add_child(amb2)
	calls.append(func(now: float):
		var t := fmod(now, 40.0)
		var z := 3.6
		if t < 8.0: z = lerpf(16.0, 3.6, smooth(t / 8.0))
		elif t > 26.0 and t < 34.0: z = lerpf(3.6, 16.0, smooth((t - 26.0) / 8.0))
		elif t >= 34.0: z = 16.0
		amb2.position = Vector3(6.6, 0.6, z); amb2.rotation.y = PI if (t < 8.0 or t >= 34.0) else 0.0
		amb2.visible = z < 15.5)
	# the rooftop helipad and the medical helicopter: it waits, takes off, circles the city and lands
	var pad := Vector3(0, 25.75, -4.3)
	add(Geo.cyl(4.6, 4.6, 0.2, 32), Geo.mat(0x2b3036, 0.3, 0.7), pad)
	add(Geo.torus(4.2, 0.1, 40), Geo.mat(0xf2c14e, 0, 0.5, 1.2), pad + Vector3(0, 0.12, 0), Vector3.ZERO, null, false)
	for x in [-1.1, 1.1]: add(Geo.box(0.45, 0.04, 3.2), Geo.mat(0xffffff, 0, 0.6), pad + Vector3(x, 0.12, 0), Vector3.ZERO, null, false)
	add(Geo.box(1.8, 0.04, 0.45), Geo.mat(0xffffff, 0, 0.6), pad + Vector3(0, 0.12, 0), Vector3.ZERO, null, false)
	for i in range(8):
		var a := i * TAU / 8.0
		blink(add(Geo.sphere(0.14, 8), Geo.mat(0x3dff8a, 0, 0.4, 5.0), pad + Vector3(cos(a) * 4.5, 0.2, sin(a) * 4.5), Vector3.ZERO, null, false), 1.6, 0.4, i * 0.2)
	var heli := node(pad)
	var _s1 := add(Geo.sphere(1.25, 18), Geo.mat(0xd02a2a, 0.4, 0.3), Vector3(0, 1.4, 0.4), Vector3.ZERO, heli)
	_s1.scale = Vector3(1, 0.95, 1.7)
	var _s2 := add(Geo.sphere(0.9, 14), Geo.mat(0x1d3550, 0.9, 0.08), Vector3(0, 1.6, 1.6), Vector3.ZERO, heli)
	_s2.scale = Vector3(1, 0.8, 1)
	add(Geo.cyl(0.18, 0.35, 4.2, 10), Geo.mat(0xd02a2a, 0.4, 0.3), Vector3(0, 1.7, -2.8), Vector3(PI / 2, 0, 0), heli)
	add(Geo.box(0.12, 1.2, 0.7), Geo.mat(0xd02a2a, 0.4, 0.3), Vector3(0, 2.2, -4.7), Vector3.ZERO, heli)
	add(Geo.box(1.6, 0.4, 0.5), Geo.mat(0xffffff, 0, 0.5), Vector3(0, 1.4, 0.4), Vector3.ZERO, heli)
	for sd in [-1, 1]: add(Geo.box(0.12, 0.12, 3.4), Geo.mat(0x3a3e44, 0.6, 0.5), Vector3(sd * 0.9, 0.1, 0.3), Vector3.ZERO, heli)
	var rotor := node(Vector3(0, 2.75, 0.3), heli)
	for k in range(2): add(Geo.box(9.0, 0.06, 0.35), Geo.mat(0x22262c, 0.5, 0.5), Vector3.ZERO, Vector3(0, k * PI / 2, 0), rotor, false)
	var tail := node(Vector3(0.2, 2.2, -4.7), heli)
	add(Geo.box(0.05, 1.5, 0.18), Geo.mat(0x22262c), Vector3.ZERO, Vector3.ZERO, tail, false)
	calls.append(func(now: float):
		var t := fmod(now, 90.0)
		var p := Vector3.ZERO; var yaw := 0.0; var spinning := 0.0
		if t < 30.0: spinning = 0.15 if t > 25.0 else 0.0
		elif t < 36.0:
			spinning = 1.0; p.y = smooth((t - 30.0) / 6.0) * 14.0
		elif t < 78.0:
			spinning = 1.0
			var u := (t - 36.0) / 42.0
			var a := u * TAU
			var R := 46.0 * sin(u * PI)
			p = Vector3(sin(a) * R, 14.0 + sin(u * PI) * 16.0, (1.0 - cos(a)) * R * 0.5)
			yaw = a + PI / 2
		elif t < 84.0:
			spinning = 1.0; p.y = (1.0 - smooth((t - 78.0) / 6.0)) * 14.0
		else: spinning = 1.0 - (t - 84.0) / 6.0
		heli.position = pad + p
		heli.rotation.y = lerp_angle(heli.rotation.y, yaw, 0.05)
		rotor.rotation.y = now * 28.0 * spinning
		tail.rotation.x = now * 40.0 * spinning)
	bld.sign_text(self, "URGÊNCIAS AGORA", Color("#ff6b6b"), Vector3(0, 9.0, 2.1), 76)
	return 30.0

# =====================================================================
# DUNE COMPANION — builds, weapons and dungeons of a desert planet
# =====================================================================
func dune(c: Color, cc: Color) -> float:
	var sand := Geo.ground(5)
	var stone := Color("#b98a52")
	add(Geo.box(20, 0.6, 20), sand, Vector3(0, 0.3, 0))
	for d in [[Vector3(-6.5, 0.4, 6.5), 4.2, 0.35], [Vector3(7.5, 0.4, -7), 3.6, 0.4], [Vector3(-7.5, 0.4, -6.5), 3.4, 0.3], [Vector3(6, 0.4, 7.5), 3, 0.35]]:
		var m := add(Geo.sphere(float(d[1]), 24, true), sand, d[0]); m.scale = Vector3(1.6, float(d[2]), 1)
	# the citadel: a tapering sandstone keep with a wall and towers around it
	bld.tower(self, 6, 16, 6, stone, 0.5, Vector3(-3.2, 0.6, -3.2), {"taper": 0.55, "style": 0}, cc)
	add(Geo.cyl(0.0, 1.5, 4, 6), Geo.mat(0x8a5a2a, 0.3, 0.5), Vector3(-3.2, 18.6, -3.2))
	add(Geo.sphere(0.55, 12), Geo.mat(0xffb04a, 0, 0.4, 4.0), Vector3(-3.2, 20.9, -3.2), Vector3.ZERO, null, false)
	for p in [Vector3(-8, 0.6, -8), Vector3(1.6, 0.6, -8), Vector3(-8, 0.6, 1.6)]:
		add(Geo.cyl(1.3, 1.6, 6.5, 8), Geo.mat(stone, 0.1, 0.85), p + Vector3(0, 3.25, 0))
		add(Geo.cyl(1.8, 1.4, 0.8, 8), Geo.mat(stone.darkened(0.15), 0.1, 0.85), p + Vector3(0, 6.9, 0))
	for seg in [[Vector3(-8, 0, -3.2), 0.0, 9.6], [Vector3(-3.2, 0, -8), PI / 2, 9.6]]:
		add(Geo.box(0.9, 3.4, seg[2]), Geo.mat(stone, 0.1, 0.85), (seg[0] as Vector3) + Vector3(0, 2.3, 0), Vector3(0, seg[1], 0))
	bld.promo_screen(self, 5.4, 2.9, Vector3(-3.2, 9.5, 0.4), "dune-companion")
	# the sandworm swimming through the sand: a ring of segments rolling, only its back above the dunes
	var worm := node(Vector3(4.5, -3.2, 3.0))
	worm.rotation.y = 0.6
	var wheel := node(Vector3.ZERO, worm)
	var skin := Geo.mat(0x8c6a4a, 0.2, 0.75)
	var N := 22
	for i in range(N):
		var a := i * TAU / N
		var r := 0.95 + 0.25 * sin(i * 0.9)
		add(Geo.cyl(r * 1.1, r, 2.2, 14), skin, Vector3(0, sin(a) * 7.0, cos(a) * 7.0), Vector3(-a, 0, 0), wheel)
		add(Geo.torus(r * 1.12, 0.1, 18), Geo.mat(0x5e4630, 0.2, 0.8), Vector3(0, sin(a) * 7.0, cos(a) * 7.0), Vector3(-a, 0, 0), wheel)
	spin(wheel, Vector3(1, 0, 0), 0.45)
	# its open mouth breaking the surface now and then, glowing with spice
	var maw := node(Vector3(5.5, -4, -0.5))
	add(Geo.cyl(2.2, 1.6, 4, 16), skin, Vector3(0, 2, 0), Vector3.ZERO, maw)
	add(Geo.cyl(1.7, 1.7, 0.2, 16), Geo.mat(0xff8a2a, 0, 0.4, 3.5), Vector3(0, 4.02, 0), Vector3.ZERO, maw, false)
	for i in range(14):
		var a := i * TAU / 14.0
		add(Geo.cyl(0.0, 0.22, 0.9, 6), Geo.mat(0xf2ead8, 0, 0.5), Vector3(cos(a) * 1.85, 4.3, sin(a) * 1.85), Vector3(sin(a) * -0.5, 0, cos(a) * 0.5), maw)
	calls.append(func(now: float):
		var t := fmod(now, 24.0)
		var k := 0.0
		if t > 14.0: k = sin((t - 14.0) / 10.0 * PI)
		maw.position.y = -4.6 + k * 4.4
		maw.visible = k > 0.02)
	# spice drifting in the air
	for i in range(10):
		var m := add(Geo.sphere(0.12, 6), Geo.mat(0xffa040, 0, 0.4, 2.0), Vector3(-8 + fmod(i * 7.3, 16.0), 1.5 + fmod(i * 2.7, 6.0), -8 + fmod(i * 5.1, 16.0)), Vector3.ZERO, null, false)
		bob(m, 0.8, 0.6 + i * 0.07, i)
	# an ornithopter circling the citadel, wings beating
	var orbit := node(Vector3(-3.2, 23, -3.2))
	var th := node(Vector3(12, 0, 0), orbit); th.rotation.y = 0.0
	var _s3 := add(Geo.sphere(0.8, 14), Geo.mat(0x6b737e, 0.7, 0.35), Vector3.ZERO, Vector3.ZERO, th)
	_s3.scale = Vector3(1, 0.8, 2.2)
	add(Geo.cyl(0.12, 0.25, 2.6, 8), Geo.mat(0x6b737e, 0.7, 0.35), Vector3(0, 0.1, -2.6), Vector3(PI / 2, 0, 0), th)
	for z in [0.8, -0.6]:
		for sd in [-1, 1]:
			var hw := node(Vector3(sd * 0.6, 0.35, z), th)
			add(Geo.box(3.6, 0.05, 0.7), Geo.mat(0xc9b48a, 0.3, 0.5), Vector3(sd * 1.8, 0, 0), Vector3.ZERO, hw, false)
			swing(hw, Vector3(0, 0, 1), 0.45 * sd, 12.0, z)
	spin(orbit, Vector3.UP, 0.35)
	bld.sign_text(self, "DUNE COMPANION", Color("#ffb04a"), Vector3(0, 2.2, 9.4), 76)
	return 24.0

# =====================================================================
# AGENTROPOLIS — the city hall, with a hologram of the city above its dome
# =====================================================================
func city_hall(c: Color, cc: Color) -> float:
	var stone := Geo.ground(8, Color(1, 0.97, 0.9))
	var gold := Geo.mat(0xd9c27a, 0.9, 0.18)
	add(Geo.box(26, 1.2, 22), Geo.ground(4), Vector3(0, 0.3, 0))
	for k in range(4):
		add(Geo.box(20, 0.35, 2.4 - k * 0.5), stone, Vector3(0, 1.05 + k * 0.35, 9.6 - k * 0.5))
	add(Geo.box(22, 8, 13), stone, Vector3(0, 5.2, -2))
	bld.tower(self, 22.2, 6, 13.2, Color("#a89a7c"), 0.7, Vector3(0, 1.6, -2), {"style": 1, "noparapet": true}, cc)
	for i in range(8):
		add(Geo.cyl(0.45, 0.55, 7, 16), stone, Vector3(-8.75 + i * 2.5, 5.1, 5.7))
		add(Geo.box(1.3, 0.4, 1.3), stone, Vector3(-8.75 + i * 2.5, 8.8, 5.7))
	add(Geo.box(23, 1.2, 15.5), stone, Vector3(0, 9.6, -1.1))
	var ped := add(Geo.cyl(3.2, 3.2, 21, 3), stone, Vector3(0, 10.9, 5.8), Vector3(0, 0, PI / 2)); ped.scale = Vector3(1, 1, 0.45)
	# two wings with clock-like agent towers
	for sd in [-1, 1]:
		add(Geo.box(3.6, 16, 3.6), stone, Vector3(sd * 10.2, 8, -6.6))
		add(Geo.box(4.0, 0.5, 4.0), gold, Vector3(sd * 10.2, 16.2, -6.6))
		add(Geo.cyl(0.0, 2.4, 4.5, 4), Geo.mat(0x3c5a7a, 0.6, 0.3), Vector3(sd * 10.2, 18.7, -6.6), Vector3(0, PI / 4, 0))
		var eye := add(Geo.sphere(0.55, 14), Geo.mat(0x7fd8ff, 0, 0.3, 4.0), Vector3(sd * 10.2, 13.5, -4.75), Vector3.ZERO, null, false)
		pulse(eye, 0.25, 2.0 + sd * 0.3)
		var banner := node(Vector3(sd * 10.2, 12.5, -4.7))
		add(Geo.box(2.2, 4.5, 0.05), Geo.mat(0xe07a4f, 0, 0.6, 0.3), Vector3(0, -2.3, 0), Vector3.ZERO, banner)
		add(Geo.box(0.9, 0.9, 0.06), Geo.mat(0xffe08a, 0.5, 0.3, 1.2), Vector3(0, -1.5, 0.02), Vector3(0, 0, PI / 4), banner, false)
		swing(banner, Vector3(1, 0, 0), 0.05, 1.1, sd)
	# the drum, the golden dome and the lantern
	add(Geo.cyl(5.4, 5.8, 5.5, 40), stone, Vector3(0, 13.0, -2.5))
	for i in range(20):
		var a := i / 20.0 * TAU
		add(Geo.cyl(0.25, 0.25, 4.6, 8), stone, Vector3(sin(a) * 5.95, 13.0, -2.5 + cos(a) * 5.95))
		add(Geo.box(0.6, 3.0, 0.3), Geo.mat(0xfff0c8, 0, 0.5, 1.4, 0xffd28a), Vector3(sin(a) * 5.45, 13.0, -2.5 + cos(a) * 5.45), Vector3(0, a, 0), null, false)
	add(Geo.sphere(5.6, 48, true), gold, Vector3(0, 15.75, -2.5))
	add(Geo.cyl(1.2, 1.5, 2.4, 16), stone, Vector3(0, 22.4, -2.5))
	add(Geo.cyl(1.6, 1.6, 0.3, 16), gold, Vector3(0, 23.75, -2.5))
	# the hologram of the city: a globe of light with tiny towers turning inside, and agents orbiting it
	var holo := node(Vector3(0, 28.6, -2.5))
	var g := bld._globe(holo, 3.6, Color("#38e1ff"), Vector3.ZERO)
	spin(g, Vector3.UP, 0.4)
	var mini := node(Vector3(0, -1.2, 0), holo)
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	for i in range(16):
		var p := Vector2(rng.randf_range(-1.8, 1.8), rng.randf_range(-1.8, 1.8))
		var h := rng.randf_range(0.4, 2.2)
		add(Geo.box(0.42, h, 0.42), glow(Color("#7fe8ff"), 0.6), Vector3(p.x, h / 2, p.y), Vector3.ZERO, mini, false)
	spin(mini, Vector3.UP, -0.25)
	add(Geo.cyl(0.4, 1.4, 3.6, 16), glow(Color("#38e1ff"), 0.25), Vector3(0, 25.8, -2.5), Vector3.ZERO, null, false)
	for k in range(3):
		var orb := node(Vector3(0, 28.6, -2.5)); orb.rotation = Vector3(0.4 * (k - 1), k * 1.1, 0)
		var drone := add(Geo.sphere(0.35, 10), Geo.mat([0xffe08a, 0x7fe8ff, 0xff9ad5][k], 0, 0.3, 4.0), Vector3(6.5 + k, 0, 0), Vector3.ZERO, orb, false)
		blink(drone, 1.0 + k * 0.3, 0.8)
		spin(orb, Vector3.UP, 0.7 - k * 0.15)
	bld.sign_text(self, "AGENTROPOLIS", Color("#ffe08a"), Vector3(0, 9.55, 7.45), 110)
	return 34.0

# =====================================================================
# FIRE STATION — where the trucks leave for every bug Claude fixes
# =====================================================================
func _engine() -> Node3D:
	var n := Node3D.new()
	var red := Geo.mat(0xc8231c, 0.4, 0.35)
	add(Geo.box(2.6, 2.3, 8.6), red, Vector3(0, 1.75, -0.4), Vector3.ZERO, n)
	add(Geo.box(2.6, 1.8, 2.2), red, Vector3(0, 1.6, 4.2), Vector3.ZERO, n)
	add(Geo.box(2.4, 0.8, 0.1), Geo.mat(0x14202e, 0.8, 0.1), Vector3(0, 2.1, 5.31), Vector3.ZERO, n)
	add(Geo.box(2.64, 0.25, 10.8), Geo.mat(0xf2f2f2, 0.3, 0.4), Vector3(0, 1.0, 0.7), Vector3.ZERO, n)
	for k in [-0.6, 0.6]:
		blink(add(Geo.box(0.5, 0.25, 0.4), Geo.mat(0xff2020 if k < 0 else 0x3a7bff, 0, 0.4, 6.0), Vector3(k, 2.65, 4.4), Vector3.ZERO, n, false), 0.5, 0.5, 0.25 if k > 0 else 0.0)
	for z in [-3.4, -1.6, 3.9]:
		for sd in [-1, 1]: add(Geo.cyl(0.5, 0.5, 0.35, 12), Geo.mat(0x14171c, 0.5, 0.6), Vector3(sd * 1.25, 0.5, z), Vector3(0, 0, PI / 2), n)
	return n

func fire(c: Color, cc: Color) -> float:
	var brick := Geo.ground(7)
	var trim := Geo.mat(0xece6da, 0, 0.7)
	add(Geo.box(24, 0.6, 18), Geo.ground(3), Vector3(0, 0.3, 0))
	# the engine hall: red brick, white cornices, three tall doors
	add(Geo.box(18, 8.5, 10), brick, Vector3(-2, 4.85, -3.5))
	add(Geo.box(18.5, 0.6, 10.5), trim, Vector3(-2, 9.3, -3.5))
	add(Geo.box(18.6, 0.35, 10.6), trim, Vector3(-2, 5.9, -3.5))
	bld.tower(self, 18.1, 2.8, 10.1, Color("#9a4a3a"), 0.6, Vector3(-2, 6.1, -3.5), {"style": 1, "noparapet": true}, cc)
	var doors: Array = []
	for i in range(3):
		var x := -8.0 + i * 6.0
		for sd in [-1, 1]: add(Geo.box(0.35, 5.4, 0.3), trim, Vector3(x + sd * 2.37, 3.3, 1.6))
		add(Geo.box(5.1, 0.4, 0.3), trim, Vector3(x, 5.8, 1.6))
		add(Geo.box(4.4, 5.0, 0.06), Geo.mat(0x1b1d22, 0.2, 0.8), Vector3(x, 3.1, 1.53))          # the dark inside
		var d := node(Vector3(x, 0.6, 1.6))
		add(Geo.box(4.4, 5.0, 0.12), Geo.mat(0xb3261e, 0.4, 0.4), Vector3(0, 2.5, 0), Vector3.ZERO, d)
		for k in range(5): add(Geo.box(4.4, 0.06, 0.14), Geo.mat(0x8a1c16), Vector3(0, 0.5 + k, 0.02), Vector3.ZERO, d, false)
		doors.append(d)
		add(Geo.box(1.6, 0.9, 0.1), Geo.mat(0xffe2b0, 0, 0.5, 1.5, 0xffc88a), Vector3(x, 6.8, 1.6), Vector3.ZERO, null, false)
	# a fire engine inside the middle bay, and one on the apron with its ladder going up and down
	var e1 := _engine(); e1.position = Vector3(-2, 0.6, -1.5); add_child(e1)
	var e2 := _engine(); e2.position = Vector3(4, 0.6, 5.6); e2.rotation.y = PI / 2; add_child(e2)
	var lad := node(Vector3(0, 3.0, -3.6), e2)
	var steel := Geo.mat(0xd9dde2, 0.8, 0.3)
	add(Geo.box(0.9, 0.5, 0.9), Geo.mat(0x5b6372, 0.6, 0.4), Vector3.ZERO, Vector3.ZERO, lad)
	var boom := node(Vector3(0, 0.3, 0), lad)
	for sd in [-0.45, 0.45]: add(Geo.box(0.12, 0.25, 9), steel, Vector3(sd, 0, 4.5), Vector3.ZERO, boom)
	for k in range(14): add(Geo.box(0.9, 0.06, 0.06), steel, Vector3(0, 0, 0.4 + k * 0.62), Vector3.ZERO, boom, false)
	var basket := add(Geo.box(1.2, 0.8, 0.9), Geo.mat(0xc8231c, 0.4, 0.4), Vector3(0, 0.3, 9.2), Vector3.ZERO, boom)
	calls.append(func(now: float):
		var t := fmod(now, 50.0)
		var up := 0.0
		if t < 6.0: up = smooth(t / 6.0)
		elif t < 22.0: up = 1.0
		elif t < 28.0: up = 1.0 - smooth((t - 22.0) / 6.0)
		boom.rotation.x = -up * 1.05
		lad.rotation.y = up * 0.6
		# the doors roll up while the ladder is high, as if a crew were heading out
		for i in range(doors.size()):
			var dd: Node3D = doors[i]
			var open := clampf(up * 1.4 - i * 0.2, 0.0, 1.0)
			dd.position.y = 0.6 + open * 4.6
			dd.scale.y = 1.0 - open * 0.85)
	# the hose tower, with its lookout and a turning siren light
	add(Geo.box(4.4, 19, 4.4), brick, Vector3(8.8, 9.6, -6))
	for y in [7.0, 13.0, 18.5]: add(Geo.box(4.7, 0.35, 4.7), trim, Vector3(8.8, y, -6))
	add(Geo.box(5.4, 2.4, 5.4), Geo.mat(0x1d3550, 0.8, 0.1, 0.4, 0x6fa8d8), Vector3(8.8, 20.3, -6))
	add(Geo.cyl(0.0, 3.9, 2.4, 4), Geo.mat(0x8a1c16, 0.3, 0.5), Vector3(8.8, 22.7, -6), Vector3(0, PI / 4, 0))
	var siren := node(Vector3(8.8, 24.4, -6))
	add(Geo.cyl(0.4, 0.4, 0.5, 12), Geo.mat(0xff2020, 0, 0.3, 3.0), Vector3.ZERO, Vector3.ZERO, siren, false)
	add(Geo.box(0.12, 0.4, 3.2), glow(Color("#ff3030"), 0.8), Vector3(0, 0, 1.7), Vector3.ZERO, siren, false)
	spin(siren, Vector3.UP, 4.0)
	add(Geo.cyl(0.05, 0.06, 4, 6), Geo.mat(0xcfd3d8, 0.9, 0.3), Vector3(7.2, 22.5, -4.4))
	var flag := node(Vector3(7.2, 24.1, -4.4))
	add(Geo.box(1.8, 1.0, 0.04), Geo.mat(0xc8231c, 0, 0.6, 0.3), Vector3(0.9, 0, 0), Vector3.ZERO, flag, false)
	swing(flag, Vector3.UP, 0.35, 1.4)
	# the crew, a hydrant and a hose reel
	for p in [[Vector3(1.0, 0.6, 7.6), 0.3], [Vector3(2.0, 0.6, 8.2), -0.4], [Vector3(-6.0, 0.6, 4.0), 0.0]]:
		var f := figure(p[0], Color("#c9a24a"), null, p[1])
		add(Geo.cyl(0.24, 0.27, 0.22, 12), Geo.mat(0xf2c14e, 0.3, 0.5), Vector3(0, 1.72, 0), Vector3.ZERO, f)
	add(Geo.cyl(0.28, 0.32, 1.0, 12), Geo.mat(0xd02a2a, 0.3, 0.5), Vector3(-10.5, 1.1, 7.5))
	add(Geo.sphere(0.3, 10, true), Geo.mat(0xd02a2a, 0.3, 0.5), Vector3(-10.5, 1.6, 7.5))
	add(Geo.cyl(0.9, 0.9, 0.5, 20), Geo.mat(0xc8231c, 0.4, 0.4), Vector3(-9.5, 1.5, 2.4), Vector3(0, 0, PI / 2))
	bld.sign_text(self, "FIRE STATION", Color("#ff5a3a"), Vector3(-2, 7.75, 1.72), 90)
	return 26.0

# =====================================================================
# SECURITY — watches for threats and fixes security flaws, under a shield of light
# =====================================================================
func security(c: Color, cc: Color) -> float:
	var steel := Geo.mat(0x1a2433, 0.75, 0.3)
	var cyan := Color("#38c8ff")
	add(Geo.box(20, 0.6, 20), Geo.ground(3), Vector3(0, 0.3, 0))
	# an armoured hexagonal bunker with lit seams
	add(Geo.cyl(6.8, 8.2, 4.4, 6), steel, Vector3(0, 2.8, 0), Vector3(0, PI / 6, 0))
	add(Geo.torus(7.0, 0.1, 6), Geo.mat(cyan, 0, 0.4, 3.0), Vector3(0, 5.02, 0), Vector3(0, PI / 6, 0), null, false)
	add(Geo.torus(7.9, 0.08, 6), Geo.mat(cyan, 0, 0.4, 2.0), Vector3(0, 1.4, 0), Vector3(0, PI / 6, 0), null, false)
	add(Geo.box(3.4, 2.8, 0.4), Geo.mat(0x0b0f16, 0.6, 0.3), Vector3(0, 2.0, 7.0))
	add(Geo.box(3.6, 0.15, 0.45), Geo.mat(cyan, 0, 0.4, 3.0), Vector3(0, 3.5, 7.05), Vector3.ZERO, null, false)
	# the command tower (its windows colour with the info view)
	bld.tower(self, 5, 13, 5, Color("#2b4a9e"), 0.8, Vector3(0, 5.0, 0), {"round": true, "style": 2}, cc)
	add(Geo.cyl(3.2, 2.6, 1.6, 24), Geo.mat(0x0d2238, 0.9, 0.08, 0.6, cyan), Vector3(0, 18.8, 0))
	for i in range(2):
		var col := Color(0.2, 0.4, 1) if i == 0 else Color(1, 0.15, 0.15)
		bld.beacon(self, Vector3(-0.8 + i * 1.6, 19.9, 0), col)
	# the emblem above it all: a shield with a padlock, turning
	var emb := node(Vector3(0, 24.5, 0))
	var sm := Geo.mat(0x2e7dff, 0.4, 0.2, 2.2, cyan)
	add(Geo.box(3.6, 2.6, 0.35), sm, Vector3(0, 0.6, 0), Vector3.ZERO, emb, false)
	var _s4 := add(Geo.cyl(0.0, 1.8, 2.4, 4), sm, Vector3(0, -1.9, 0), Vector3(PI, PI / 4, 0), emb, false)
	_s4.scale = Vector3(1.4, 1, 0.14)
	add(Geo.box(1.4, 1.1, 0.5), Geo.mat(0xffe08a, 0.8, 0.25, 1.5), Vector3(0, 0.1, 0.1), Vector3.ZERO, emb, false)
	add(Geo.torus(0.48, 0.13, 20), Geo.mat(0xffe08a, 0.8, 0.25, 1.5), Vector3(0, 0.75, 0.1), Vector3(PI / 2, 0, 0), emb, false)
	spin(emb, Vector3.UP, 0.6); bob(emb, 0.4, 1.0)
	# the shield of light over the base, a scan rising through it
	var dome := add(Geo.sphere(9.6, 48, true), shader_mat(SHIELD, {"col": cyan}), Vector3(0, 0.6, 0), Vector3.ZERO, null, false)
	dome.scale = Vector3(1, 1.15, 1)
	# a radar sweeping, a laser scanning the district, cameras on the corners
	var mast := node(Vector3(5.5, 5.0, -4.5))
	add(Geo.cyl(0.2, 0.3, 3.5, 8), Geo.mat(0x9aa1a8, 0.8, 0.4), Vector3(0, 1.75, 0), Vector3.ZERO, mast)
	var dish := node(Vector3(0, 3.7, 0), mast)
	add(Geo.sphere(1.4, 18, true), Geo.mat(0xdfe5ec, 0.6, 0.3), Vector3(0, 0, 0.3), Vector3(-1.2, 0, 0), dish)
	spin(dish, Vector3.UP, 1.2)
	var scan := node(Vector3(0, 0.7, 0))
	add(Geo.box(0.06, 6, 18), glow(Color("#3dff8a"), 0.25), Vector3(0, 3, 9), Vector3.ZERO, scan, false)
	spin(scan, Vector3.UP, 0.8)
	for p in [Vector3(-9, 0, -9), Vector3(9, 0, -9), Vector3(-9, 0, 9), Vector3(9, 0, 9)]:
		add(Geo.cyl(0.12, 0.15, 3.2, 8), Geo.mat(0x5b6372, 0.7, 0.4), p + Vector3(0, 2.2, 0))
		var cam := node(p + Vector3(0, 3.9, 0))
		cam.rotation.y = atan2(-p.x, -p.z) + PI
		add(Geo.box(0.45, 0.4, 1.0), Geo.mat(0xe4e8ee, 0.4, 0.4), Vector3(0, 0, -0.35), Vector3.ZERO, cam)
		blink(add(Geo.sphere(0.08, 6), Geo.mat(0xff2020, 0, 0.4, 6.0), Vector3(0.15, 0.12, -0.88), Vector3.ZERO, cam, false), 1.0, 0.5)
		swing(cam, Vector3.UP, 0.6, 0.5, p.x * 0.1)
	# patrol drones around the shield
	for k in range(2):
		var orb := node(Vector3(0, 12 + k * 4, 0))
		var dr := node(Vector3(11, 0, 0), orb)
		add(Geo.box(0.9, 0.25, 0.9), Geo.mat(0x2a2f3a, 0.6, 0.3), Vector3.ZERO, Vector3.ZERO, dr)
		for r in [Vector3(0.6, 0.18, 0.6), Vector3(-0.6, 0.18, 0.6), Vector3(0.6, 0.18, -0.6), Vector3(-0.6, 0.18, -0.6)]:
			add(Geo.cyl(0.32, 0.32, 0.03, 12), glow(Color("#aab4c4"), 0.3), r, Vector3.ZERO, dr, false)
		blink(add(Geo.sphere(0.1, 6), Geo.mat(0x3dff8a if k == 0 else 0xff3030, 0, 0.4, 6.0), Vector3(0, -0.2, 0), Vector3.ZERO, dr, false), 0.8, 0.5, k * 0.4)
		spin(orb, Vector3.UP, 0.5 if k == 0 else -0.4)
	bld.sign_text(self, "SECURITY", Color("#7fd8ff"), Vector3(0, 4.3, 7.3), 90)
	return 27.0

# =====================================================================
# THE MONOLITH — restricted. A black slab under a golden shield, guarded day and night.
# =====================================================================
## A guard in black tactical gear with a rifle (the muzzle points along -z).
func _guard(pos: Vector3, parent: Node3D = null, yaw := 0.0) -> Node3D:
	var f := node(pos, parent); f.rotation.y = yaw
	var suit := Geo.mat(0x15171c, 0.25, 0.6)
	add(Geo.box(0.36, 0.8, 0.26), Geo.mat(0x1d2027, 0.2, 0.7), Vector3(0, 0.4, 0), Vector3.ZERO, f)          # legs
	add(Geo.box(0.56, 0.72, 0.36), suit, Vector3(0, 1.15, 0), Vector3.ZERO, f)                                 # body armour
	add(Geo.box(0.6, 0.3, 0.4), Geo.mat(0x2a2d33, 0.4, 0.5), Vector3(0, 1.3, 0), Vector3.ZERO, f)              # vest
	add(Geo.sphere(0.2, 10), Geo.mat(0x0c0d10, 0.5, 0.35), Vector3(0, 1.72, 0), Vector3.ZERO, f)               # helmet
	add(Geo.box(0.3, 0.07, 0.05), Geo.mat(0xffc24a, 0, 0.3, 3.5), Vector3(0, 1.72, -0.18), Vector3.ZERO, f, false)  # visor
	add(Geo.box(0.09, 0.12, 1.0), Geo.mat(0x0a0b0d, 0.8, 0.3), Vector3(0.18, 1.18, -0.45), Vector3(-0.08, 0, 0), f)  # rifle
	add(Geo.box(0.07, 0.2, 0.12), Geo.mat(0x0a0b0d, 0.8, 0.3), Vector3(0.18, 1.05, -0.3), Vector3.ZERO, f)
	add(Geo.box(0.12, 0.12, 0.5), Geo.mat(0x14161a, 0.3, 0.6), Vector3(0.2, 1.2, -0.1), Vector3.ZERO, f)        # arms on the rifle
	return f

func _suv(pos: Vector3, yaw: float) -> void:
	var v := node(pos); v.rotation.y = yaw
	add(Geo.box(2.1, 1.1, 4.8), Geo.mat(0x08090b, 0.85, 0.15), Vector3(0, 0.95, 0), Vector3.ZERO, v)
	add(Geo.box(1.95, 0.75, 2.9), Geo.mat(0x050608, 0.9, 0.05), Vector3(0, 1.85, 0.2), Vector3.ZERO, v)
	for x in [-0.95, 0.95]:
		for z in [-1.5, 1.6]:
			add(Geo.cyl(0.42, 0.42, 0.3, 14), Geo.mat(0x111111, 0.2, 0.8), Vector3(x, 0.42, z), Vector3(0, 0, PI / 2), v)
	for x in [-0.7, 0.7]:
		add(Geo.box(0.35, 0.12, 0.05), Geo.mat(0xffffff, 0, 0.3, 3.0), Vector3(x, 1.15, -2.42), Vector3.ZERO, v, false)
	blink(add(Geo.box(0.9, 0.12, 0.25), Geo.mat(0x3a7bff, 0, 0.3, 5.0), Vector3(0, 2.28, 0.6), Vector3.ZERO, v, false), 0.7, 0.5)

func monolith(_c: Color, cc: Color) -> float:
	var black := Geo.mat(0x050507, 0.95, 0.05)
	var gold := Color("#e8c46a")
	var goldm := Geo.mat(gold, 0.9, 0.15, 2.2, gold)
	var granite := Geo.mat(0x0d0e12, 0.6, 0.22)
	var wall := Geo.mat(0x16181d, 0.5, 0.45)
	var red := Color("#ff2a2a")
	# a black granite compound with gold inlays
	add(Geo.box(36, 0.6, 36), granite, Vector3(0, 0.3, 0))
	for k in range(3):
		add(Geo.torus(9.5 + k * 3.2, 0.06, 64), Geo.mat(gold, 0.9, 0.2, 1.6, gold), Vector3(0, 0.62, 0), Vector3.ZERO, null, false)
	# perimeter wall with a red laser line on top, open at the gate (front, +z)
	for side in [[Vector3(0, 0, -17), Vector3(34, 0, 0)], [Vector3(-17, 0, 0), Vector3(0, 0, 34)], [Vector3(17, 0, 0), Vector3(0, 0, 34)]]:
		var p: Vector3 = side[0]; var len: Vector3 = side[1]
		var sz := Vector3(maxf(len.x, 0.8), 2.6, maxf(len.z, 0.8))
		add(Geo.box(sz.x, sz.y, sz.z), wall, p + Vector3(0, 1.9, 0))
		add(Geo.box(sz.x, 0.06, sz.z), glow(red, 0.9), p + Vector3(0, 3.35, 0), Vector3.ZERO, null, false)
	for sd in [-1, 1]:
		add(Geo.box(12.5, 2.6, 0.8), wall, Vector3(sd * 10.75, 1.9, 17))
		add(Geo.box(12.5, 0.06, 0.8), glow(red, 0.9), Vector3(sd * 10.75, 3.35, 17), Vector3.ZERO, null, false)
	# the gate: two pylons, a barrier arm that lifts now and then, a guard booth and the warning
	for sd in [-1, 1]:
		add(Geo.box(1.4, 5.5, 1.4), black, Vector3(sd * 4.3, 3.3, 17))
		add(Geo.box(1.5, 0.12, 1.5), goldm, Vector3(sd * 4.3, 6.1, 17), Vector3.ZERO, null, false)
		blink(add(Geo.sphere(0.18, 8), Geo.mat(red, 0, 0.3, 6.0), Vector3(sd * 4.3, 6.4, 17), Vector3.ZERO, null, false), 1.2, 0.5, sd * 0.3)
	var arm := node(Vector3(-3.4, 1.4, 17.6))
	add(Geo.box(6.6, 0.18, 0.18), Geo.mat(0xd8d8d8, 0.2, 0.5), Vector3(3.3, 0, 0), Vector3.ZERO, arm)
	for i in range(3): add(Geo.box(0.7, 0.2, 0.2), Geo.mat(red, 0, 0.5, 1.5), Vector3(1.2 + i * 2.0, 0, 0), Vector3.ZERO, arm, false)
	swing(arm, Vector3(0, 0, 1), 0.55, 0.12)
	add(Geo.box(2.4, 2.8, 2.4), Geo.mat(0x1a1c22, 0.6, 0.3), Vector3(7.8, 2.0, 14.4))
	add(Geo.box(2.42, 0.7, 2.42), Geo.mat(0x0d1a26, 0.9, 0.05, 0.8, Color("#2a6aff")), Vector3(7.8, 2.6, 14.4), Vector3.ZERO, null, false)
	bld.sign_text(self, "RESTRICTED AREA", Color("#ff4a3a"), Vector3(0, 6.9, 17.8), 70)
	bld.sign_text(self, "AUTHORISED PERSONNEL ONLY", Color("#e8c46a"), Vector3(0, 6.0, 17.8), 44)
	# watchtowers on the four corners, searchlights sweeping the grounds
	for p in [Vector3(-16, 0, -16), Vector3(16, 0, -16), Vector3(-16, 0, 16), Vector3(16, 0, 16)]:
		add(Geo.cyl(0.55, 0.8, 9, 8), black, p + Vector3(0, 4.8, 0))
		add(Geo.box(3.0, 2.0, 3.0), Geo.mat(0x101216, 0.7, 0.25), p + Vector3(0, 10.2, 0))
		add(Geo.box(3.05, 0.6, 3.05), Geo.mat(0x0d1a26, 0.9, 0.05, 0.6, gold), p + Vector3(0, 10.4, 0), Vector3.ZERO, null, false)
		add(Geo.box(3.4, 0.2, 3.4), goldm, p + Vector3(0, 11.3, 0), Vector3.ZERO, null, false)
		_guard(p + Vector3(0, 11.4, 0), null, atan2(p.x, p.z))
		var sl := node(p + Vector3(0, 11.6, 0)); sl.rotation.y = atan2(p.x, p.z)
		add(Geo.cyl(0.25, 0.4, 0.6, 10), Geo.mat(0x22252b, 0.8, 0.3), Vector3(0, 0, 0), Vector3(PI / 2, 0, 0), sl)
		var beam := add(Geo.cyl(0.3, 3.2, 22, 16), glow(Color("#fff2c8"), 0.09), Vector3(0, -6.5, -10), Vector3(-1.05, 0, 0), sl, false)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		swing(sl, Vector3.UP, 0.75, 0.35, p.x * 0.07 + p.z * 0.03)
	# the stepped plinth
	for k in range(4):
		add(Geo.box(16 - k * 2.6, 0.7, 10 - k * 1.6), black, Vector3(0, 0.95 + k * 0.7, -1))
		add(Geo.box(16 - k * 2.6 + 0.04, 0.05, 10 - k * 1.6 + 0.04), Geo.mat(gold, 0.9, 0.2, 1.8, gold), Vector3(0, 1.3 + k * 0.7, -1), Vector3.ZERO, null, false)
	# THE MONOLITH: a mirror-black slab, gold light running up its edges
	var H := 66.0; var W := 11.0; var D := 2.8; var base := 3.6
	add(Geo.box(W, H, D), black, Vector3(0, base + H / 2, -1))
	for x in [-W / 2, W / 2]:
		for z in [-D / 2, D / 2]:
			add(Geo.box(0.16, H, 0.16), Geo.mat(gold, 0.9, 0.2, 2.6, gold), Vector3(x, base + H / 2, -1 + z), Vector3.ZERO, null, false)
	add(Geo.box(W + 0.3, 0.16, D + 0.3), Geo.mat(gold, 0.9, 0.2, 2.6, gold), Vector3(0, base + H, -1), Vector3.ZERO, null, false)
	var seam := add(Geo.box(0.08, H - 4, D + 0.04), Geo.mat(gold, 0, 0.3, 1.2, gold), Vector3(0, base + H / 2, -1), Vector3.ZERO, null, false)
	pulse(seam, 0.0, 1.0)
	# a light scan sliding up the faces, again and again
	var scan := add(Geo.box(W + 0.12, 0.5, D + 0.12), glow(gold, 0.55), Vector3(0, base, -1), Vector3.ZERO, null, false)
	calls.append(func(now: float) -> void: scan.position.y = base + fmod(now * 6.0, H))
	# three golden rings turning around it at different angles
	for k in range(3):
		var ring := node(Vector3(0, base + 16 + k * 19, -1)); ring.rotation = Vector3(0.28 * (k - 1), 0, 0.18 * (1 - k))
		add(Geo.torus(10.5 - k * 1.2, 0.22, 96), goldm, Vector3.ZERO, Vector3.ZERO, ring, false)
		for i in range(6):
			var a := i * TAU / 6.0
			add(Geo.box(0.9, 0.35, 0.35), Geo.mat(0xfff1c2, 0, 0.3, 4.0, gold), Vector3(cos(a) * (10.5 - k * 1.2), 0, sin(a) * (10.5 - k * 1.2)), Vector3(0, -a, 0), ring, false)
		spin(ring, Vector3.UP, 0.35 * (1 if k % 2 == 0 else -1) * (1.0 + k * 0.25))
	# the crown: a golden octahedron hovering above, and a beam into the sky
	var crown := node(Vector3(0, base + H + 6.5, -1))
	add(Geo.cyl(0.0, 2.6, 3.4, 4), goldm, Vector3(0, 1.7, 0), Vector3.ZERO, crown, false)
	add(Geo.cyl(2.6, 0.0, 3.4, 4), goldm, Vector3(0, -1.7, 0), Vector3.ZERO, crown, false)
	spin(crown, Vector3.UP, 0.8); bob(crown, 0.8, 0.9)
	add(Geo.cyl(0.35, 0.9, 90, 16), glow(gold, 0.3), Vector3(0, base + H + 52, -1), Vector3.ZERO, null, false)
	var light := OmniLight3D.new(); light.light_color = gold; light.light_energy = 3.0; light.omni_range = 26.0; light.position = Vector3(0, base + H + 6.5, -1); add_child(light)
	# the shield of light over everything
	var dome := add(Geo.sphere(17.5, 48, true), shader_mat(SHIELD, {"col": gold}), Vector3(0, 0.6, -0.5), Vector3.ZERO, null, false)
	dome.scale = Vector3(1, 4.9, 1)
	# armed agents: a patrol walking the inside of the wall, two at the gate, two by the slab
	for k in range(2):
		var patrol := node(Vector3(0, 0.6, 0))
		for i in range(3):
			var a := i * TAU / 3.0 + k * 0.6
			var g := node(Vector3(cos(a) * (12.5 + k * 1.6), 0, sin(a) * (12.5 + k * 1.6)), patrol); g.rotation.y = -a
			_guard(Vector3.ZERO, g, 0.0 if k == 0 else PI)
		spin(patrol, Vector3.UP, 0.12 if k == 0 else -0.1)
	for sd in [-1, 1]:
		_guard(Vector3(sd * 2.6, 0.6, 18.6), null, PI)
		_guard(Vector3(sd * 7.2, 3.4, 4.5), null, PI + sd * 0.4)
	_suv(Vector3(-11.5, 0.6, 12.5), 0.0)
	_suv(Vector3(11.5, 0.6, 9.5), 0.15)
	# drones circling high, red lights blinking
	for k in range(3):
		var orb := node(Vector3(0, 28 + k * 14, -1)); orb.rotation = Vector3(0.2 * (k - 1), k, 0)
		var dr := node(Vector3(15.5, 0, 0), orb)
		add(Geo.box(1.0, 0.28, 1.0), Geo.mat(0x0c0d10, 0.7, 0.25), Vector3.ZERO, Vector3.ZERO, dr)
		for r in [Vector3(0.65, 0.2, 0.65), Vector3(-0.65, 0.2, 0.65), Vector3(0.65, 0.2, -0.65), Vector3(-0.65, 0.2, -0.65)]:
			add(Geo.cyl(0.36, 0.36, 0.03, 12), glow(Color("#9aa3b0"), 0.3), r, Vector3.ZERO, dr, false)
		blink(add(Geo.sphere(0.11, 6), Geo.mat(red, 0, 0.4, 6.0), Vector3(0, -0.22, 0), Vector3.ZERO, dr, false), 0.6, 0.5, k * 0.2)
		spin(orb, Vector3.UP, 0.45 - k * 0.12)
	return base + H + 10.0
