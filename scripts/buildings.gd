class_name Buildings
## Every building of the city. What a building does decides how it looks (a cinema for
## film data, a library for books, a vault for private files...), and the more a source is
## used the bigger its office.

const CATS := {
	"app": {"name": "Apps", "color": Color("#a98bff"), "desc": "Your apps: the main building of each district."},
	"section": {"name": "App sections", "color": Color("#6fb8ff"), "desc": "A part of an app (a page or a feature)."},
	"version": {"name": "Versions (web, Android, Mac)", "color": Color("#3ddc9a"), "desc": "Another version of the same app."},
	"docs": {"name": "Documentation", "color": Color("#f4e3b0"), "desc": "Updates an app's documentation when you press its button."},
	"source": {"name": "Outside sources", "color": Color("#ffa64d"), "desc": "Where an app gets data from, outside your city (industrial park)."},
	"service": {"name": "City services", "color": Color("#ff6b8a"), "desc": "GitHub, Supabase, Security, Gmail, Claude Code, the Fire Station, the Promo Studio..."},
	"project": {"name": "Projects and friends", "color": Color("#f2c14e"), "desc": "Projects in progress and your friends' apps."},
	"hall": {"name": "Agentropolis", "color": Color("#ffe08a"), "desc": "This app's own city hall."},
}
const ARCH_NOTE := {"mall": "a store", "gift": "a giveaway centre", "hub": "a hub", "datacenter": "a data centre", "cinema": "a cinema",
	"broadcast": "a broadcasting tower", "dome": "a map observatory", "library": "a library", "post": "a post tower", "clock": "a clock tower",
	"hospital": "a hospital", "pyramid": "a desert ziggurat", "fortress": "a fortress", "twin": "twin towers", "cubes": "a stack of glass cubes",
	"vault": "a vault", "restaurant": "a restaurant", "factory": "a print works", "silos": "a farm with silos", "slab": "an office slab",
	"twist": "a twisted tower", "cityhall": "the city hall"}

static func category(b: Dictionary) -> String:
	if b.has("city_slot"): return str(b.category) if CATS.has(str(b.category)) else "app"
	if b.key == "agentropolis": return "hall"
	if b.ind: return "source"
	if b.plat != "": return "version"
	if b.docs: return "docs"
	if b.sec: return "section"
	if b.key in ["riftgate", "yliop", "urgencias", "dune", "dnd"]: return "app"
	if b.key in ["jogo", "pholdr", "escola"]: return "project"
	return "service"

var root: Node3D
var rng := RandomNumberGenerator.new()
var mats: Array = []          # facade materials of the building being built
var spinners: Array = []      # nodes that turn slowly
var blinkers: Array = []      # nodes that blink (beacons, sirens)
var chimneys: Array = []      # where smoke comes out of the factory (world positions)
var cranes: Array = []
var screens := {}
var poster: Texture2D

func _init(r: Node3D) -> void:
	root = r
	if ResourceLoader.exists("res://media/riftgate-promo-poster.jpg"):
		poster = load("res://media/riftgate-promo-poster.jpg")

# ---------- pieces ----------
func tower(g: Node3D, w: float, h: float, d: float, tint: Color, lit: float, pos: Vector3, o := {}, cat := Color.GRAY) -> ShaderMaterial:
	var m := Geo.facade(tint, lit, rng.randf() * 100.0, o.get("style", rng.randi_range(0, 2)), cat)
	var mi := Geo.add(g, Geo.prism(w, d, h, o), m, pos)
	mats.append(m)
	if not o.get("twist", 0.0) and not o.get("lean", 0.0) and not o.get("cut", 0.0) and o.get("taper", 1.0) == 1.0 and not o.get("noparapet", false):
		var par: Mesh = Geo.cyl(w / 2 + 0.06, w / 2 + 0.06, 0.35, 28) if o.get("round", false) else Geo.box(w + 0.12, 0.35, d + 0.12)
		Geo.add(g, par, Geo.mat(0x8a9098, 0.6, 0.35), pos + Vector3(0, h + 0.17, 0), Vector3.ZERO, false)
	return m

func sign_text(g: Node3D, text: String, c: Color, pos: Vector3, size := 64, rot_y := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text; l.font_size = size; l.pixel_size = 0.012; l.outline_size = 12
	l.modulate = c.lerp(Color.WHITE, 0.35); l.outline_modulate = Color(0.03, 0.04, 0.07)
	l.position = pos; l.rotation.y = rot_y; l.double_sided = false
	g.add_child(l)
	return l

func screen(g: Node3D, w: float, h: float, pos: Vector3, tex: Texture2D = null, c := Color("#2a3e7a")) -> MeshInstance3D:
	var q := QuadMesh.new(); q.size = Vector2(w, h)
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if tex: m.albedo_texture = tex
	else: m.albedo_color = c
	var mi := Geo.add(g, q, m, pos, Vector3.ZERO, false)
	Geo.add(g, Geo.box(w + 0.4, h + 0.4, 0.25), Geo.mat(0x16181c, 0.6, 0.3), pos - Vector3(0, 0, 0.15))
	return mi

func beacon(g: Node3D, pos: Vector3, c := Color(1, 0.15, 0.15)) -> void:
	var b := Geo.add(g, Geo.sphere(0.22, 8), Geo.mat(c, 0, 0.5, 4.0, c), pos, Vector3.ZERO, false)
	blinkers.append(b)

## A glowing globe: a translucent sphere with meridians and parallels of light.
func _globe(g: Node3D, r: float, c: Color, pos: Vector3) -> Node3D:
	var n := Node3D.new(); n.position = pos; g.add_child(n)
	var m := StandardMaterial3D.new(); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = Color(c.r, c.g, c.b, 0.25); m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = 0.6
	Geo.add(n, Geo.sphere(r, 20), m, Vector3.ZERO, Vector3.ZERO, false)
	var lm := Geo.mat(c, 0, 0.5, 3.0, c)
	for k in range(3):
		Geo.add(n, Geo.torus(r, r * 0.03, 40), lm, Vector3.ZERO, Vector3(PI / 2, k * PI / 3, 0), false)
	for y in [-0.5, 0.0, 0.5]:
		var rr := r * sqrt(1.0 - y * y)
		Geo.add(n, Geo.torus(rr, r * 0.03, 40), lm, Vector3(0, y * r, 0), Vector3.ZERO, false)
	return n

# ---------- archetypes ----------
## Builds archetype a into g (footprint s, height h, colour c). Returns the top height.
func arch(g: Node3D, a: String, s: float, h: float, c: Color, label: String, y0: float, cat: Color) -> float:
	var tint := c.lerp(Color("#8d9aa8"), 0.4)
	var top := y0 + h
	var metal := func(cc): return Geo.mat(cc, 0.75, 0.3)
	match a:
		"mall":
			tower(g, s * 1.2, h * 0.42, s * 0.95, tint, 0.5, Vector3(0, y0, 0), {"style": 1}, cat)
			tower(g, s * 0.6, h * 0.58, s * 0.6, tint, 0.55, Vector3(0, y0 + h * 0.42, -s * 0.12), {"style": 0}, cat)
			screen(g, s * 1.05, h * 0.3, Vector3(0, y0 + h * 0.22, s * 0.48 + 0.2), null, c.darkened(0.2))
			sign_text(g, "SALE", Color.WHITE, Vector3(0, y0 + h * 0.24, s * 0.48 + 0.3), 90)
			Geo.add(g, Geo.box(s * 1.35, 0.25, s * 1.1), Geo.mat(0x30343a), Vector3(0, y0 + h * 0.42 + 0.12, 0))
		"gift":
			tower(g, s, h, s, tint, 0.5, Vector3(0, y0, 0), {"style": 0}, cat)
			var rib := Geo.mat(0xe0b040, 0.5, 0.4, 0.6, 0xe0a020)
			Geo.add(g, Geo.box(s + 0.14, h + 0.14, 0.8), rib, Vector3(0, y0 + h / 2, 0))
			Geo.add(g, Geo.box(0.8, h + 0.14, s + 0.14), rib, Vector3(0, y0 + h / 2, 0))
			for sd in [-1, 1]:
				Geo.add(g, Geo.torus(1.2, 0.28, 20), rib, Vector3(sd * 1.0, y0 + h + 1.0, 0), Vector3(sd * 0.5, PI / 2, PI / 2))
		"hub":
			tower(g, s, h, s, tint, 0.6, Vector3(0, y0, 0), {"round": true, "style": 1}, cat)
			for y in [h * 0.5, h + 0.2]:
				var ring := Geo.add(g, Geo.torus(s * 0.62, 0.2, 48), metal.call(0xc9ced4), Vector3(0, y0 + y, 0))
				spinners.append(ring)
			Geo.add(g, Geo.cyl(0.08, 0.3, h * 0.35, 8), metal.call(0xc9ced4), Vector3(0, y0 + h + h * 0.17, 0))
			beacon(g, Vector3(0, y0 + h * 1.35 + 0.2, 0))
			top = y0 + h * 1.35
		"datacenter":
			Geo.add(g, Geo.box(s * 1.25, h * 0.55, s), Geo.mat(0x2c3036, 0.4, 0.5), Vector3(0, y0 + h * 0.275, 0))
			for i in range(7):
				Geo.add(g, Geo.box(0.12, h * 0.45, 0.06), Geo.mat(c, 0, 0.5, 2.0, c), Vector3(-s * 0.55 + i * s * 0.18, y0 + h * 0.28, s / 2 + 0.04), Vector3.ZERO, false)
			for i in range(4):
				var fan := Geo.add(g, Geo.cyl(0.9, 0.9, 0.6, 16), metal.call(0x8a9098), Vector3(-s * 0.4 + (i % 2) * s * 0.8, y0 + h * 0.55 + 0.3, -s * 0.25 + (i / 2) * s * 0.5))
				spinners.append(fan)
			tower(g, s * 0.45, h, s * 0.45, tint, 0.55, Vector3(s * 0.4, y0, -s * 0.3), {"style": 2}, cat)
		"cinema":
			var wall := Geo.mat(0x3a2f3a, 0.1, 0.6)
			var cm := CylinderMesh.new(); cm.top_radius = s * 0.55; cm.bottom_radius = s * 0.55; cm.height = h * 0.5; cm.radial_segments = 32
			Geo.add(g, cm, wall, Vector3(0, y0 + h * 0.25, 0))
			Geo.add(g, Geo.box(s * 1.1, h * 0.5, s * 0.55), wall, Vector3(0, y0 + h * 0.25, -s * 0.27))
			Geo.add(g, Geo.box(s * 0.95, 1.1, 0.5), Geo.mat(0x111214, 0.2, 0.5, 0.6, 0xffd080), Vector3(0, y0 + h * 0.5 - 0.3, s * 0.55 + 0.2))
			for i in range(10):
				Geo.add(g, Geo.sphere(0.12, 6), Geo.mat(0xffe2a0, 0, 0.5, 4.0), Vector3(-s * 0.42 + i * s * 0.093, y0 + h * 0.5 + 0.32, s * 0.55 + 0.46), Vector3.ZERO, false)
			screen(g, s * 0.95, h * 0.42, Vector3(0, y0 + h * 0.74, -s * 0.05), null, c.darkened(0.3))
			sign_text(g, "▶ " + label, Color.WHITE, Vector3(0, y0 + h * 0.76, -s * 0.05 + 0.1), 60)
			top = y0 + h * 0.98
		"broadcast":
			tower(g, s * 0.55, h * 0.75, s * 0.55, tint, 0.55, Vector3(0, y0, 0), {"style": 2}, cat)
			var mast := Geo.mat(0xd04030, 0.6, 0.4)
			for k in range(3):
				Geo.add(g, Geo.cyl(0.08, 0.14, h * 0.5, 6), mast, Vector3(cos(k * 2.1) * 0.5, y0 + h, sin(k * 2.1) * 0.5))
			beacon(g, Vector3(0, y0 + h * 1.25 + 0.2, 0))
			screen(g, s * 0.9, h * 0.32, Vector3(0, y0 + h * 0.45, s * 0.28 + 0.2), null, c.darkened(0.3))
			sign_text(g, "● " + label, Color.WHITE, Vector3(0, y0 + h * 0.45, s * 0.28 + 0.3), 56)
			top = y0 + h * 1.25
		"dome":
			Geo.add(g, Geo.cyl(s * 0.6, s * 0.62, h * 0.45, 32), Geo.mat(0xd8d4cc, 0.05, 0.7), Vector3(0, y0 + h * 0.225, 0))
			Geo.add(g, Geo.sphere(s * 0.55, 32, true), Geo.mat(tint, 0.85, 0.15), Vector3(0, y0 + h * 0.45, 0))
			var globe := _globe(g, s * 0.3, c, Vector3(0, y0 + h * 0.45 + s * 0.85, 0))
			spinners.append(globe)
			top = y0 + h * 0.45 + s * 1.2
		"library":
			var stone := Geo.ground(8, Color(0.95, 0.93, 0.88))
			Geo.add(g, Geo.box(s * 1.15, 0.8, s), stone, Vector3(0, y0 + 0.4, 0))
			for i in range(5):
				Geo.add(g, Geo.cyl(0.3, 0.35, h * 0.3, 12), stone, Vector3(-s * 0.45 + i * s * 0.225, y0 + 0.8 + h * 0.15, s * 0.4))
			tower(g, s * 1.05, h * 0.3, s * 0.6, tint, 0.6, Vector3(0, y0 + 0.8, -s * 0.15), {"style": 1, "noparapet": true}, cat)
			Geo.add(g, Geo.box(s * 1.2, 0.5, s * 1.05), Geo.mat(0xbdb3a0, 0, 0.7), Vector3(0, y0 + 0.8 + h * 0.3 + 0.25, 0))
			var cols := [0x8a2f2f, 0x2f4f8a, 0x2f6a3a, 0x8a6a2f, 0x5a2f6a, 0x2f6a6a]
			var y := y0 + 1.55 + h * 0.3
			for k in range(5):
				var t := h * 0.7 / 5.0
				Geo.add(g, Geo.box(s * (0.9 - k * 0.08), t * 0.9, s * (0.62 - k * 0.04)), Geo.mat(cols[rng.randi() % cols.size()], 0.05, 0.7), Vector3((rng.randf() - 0.5) * 0.6, y + t * 0.45, 0), Vector3(0, (rng.randf() - 0.5) * 0.25, 0))
				y += t
			top = y
		"post":
			tower(g, s * 0.7, h, s * 0.7, tint, 0.55, Vector3(0, y0, 0), {"style": 0}, cat)
			Geo.add(g, Geo.box(s * 0.75, s * 0.5, 0.2), Geo.mat(0xf4f1ea, 0, 0.6, 0.2, 0xffffff), Vector3(0, y0 + h * 0.75, s * 0.35 + 0.15))
			for sd in [-1, 1]:
				Geo.add(g, Geo.box(s * 0.44, 0.12, 0.05), Geo.mat(0x9a2f2f), Vector3(sd * s * 0.17, y0 + h * 0.75 + s * 0.08, s * 0.35 + 0.27), Vector3(0, 0, sd * 0.55))
		"clock":
			Geo.add(g, Geo.box(s * 0.6, h, s * 0.6), Geo.ground(7), Vector3(0, y0 + h / 2, 0))
			for k in range(4):
				var a_ := k * PI / 2
				var f := Node3D.new(); f.position = Vector3(sin(a_) * (s * 0.3 + 0.03), y0 + h * 0.82, cos(a_) * (s * 0.3 + 0.03)); f.rotation.y = a_; g.add_child(f)
				var face := CylinderMesh.new(); face.top_radius = s * 0.22; face.bottom_radius = s * 0.22; face.height = 0.05; face.radial_segments = 28
				Geo.add(f, face, Geo.mat(0xfff6e0, 0, 0.5, 1.2), Vector3.ZERO, Vector3(PI / 2, 0, 0), false)
				Geo.add(f, Geo.box(0.12, s * 0.16, 0.05), Geo.mat(0x222222), Vector3(0, s * 0.07, 0.06), Vector3.ZERO, false)
				Geo.add(f, Geo.box(s * 0.12, 0.1, 0.05), Geo.mat(0x222222), Vector3(s * 0.05, 0, 0.06), Vector3.ZERO, false)
			var roof := Geo.cyl(0, s * 0.46, s * 0.6, 4)
			Geo.add(g, roof, Geo.mat(0x3a4a5a, 0.5, 0.4), Vector3(0, y0 + h + s * 0.3, 0), Vector3(0, PI / 4, 0))
			top = y0 + h + s * 0.6
		"hospital":
			tower(g, s * 1.25, h * 0.6, s * 0.9, Color("#e9ecef"), 0.55, Vector3(0, y0, 0), {"style": 1}, cat)
			tower(g, s * 0.6, h * 0.4, s * 0.6, Color("#e9ecef"), 0.55, Vector3(0, y0 + h * 0.6, -s * 0.1), {"style": 1}, cat)
			var red := Geo.mat(0xd02a2a, 0, 0.5, 1.5, 0xff2020)
			Geo.add(g, Geo.box(s * 0.3, 0.9, 0.2), red, Vector3(0, y0 + h * 0.45, s * 0.45 + 0.1), Vector3.ZERO, false)
			Geo.add(g, Geo.box(0.9, s * 0.3, 0.2), red, Vector3(0, y0 + h * 0.45, s * 0.45 + 0.1), Vector3.ZERO, false)
			Geo.add(g, Geo.cyl(s * 0.26, s * 0.26, 0.1, 24), Geo.mat(0x3a3e44), Vector3(0, y0 + h + 0.05, -s * 0.1))
		"pyramid":
			var sand := Geo.ground(5)
			var y2 := y0
			for k in range(5):
				var w := s * 1.2 * (1.0 - k * 0.17); var t := h / 5.0
				Geo.add(g, Geo.box(w, t, w), sand, Vector3(0, y2 + t / 2, 0)); y2 += t
			var gem := Geo.add(g, Geo.sphere(0.8, 4), Geo.mat(c, 0.2, 0.3, 2.5, c), Vector3(0, y0 + h + 1, 0))
			spinners.append(gem)
			top = y0 + h + 2
		"fortress":
			var st2 := Geo.ground(4, Color(0.75, 0.72, 0.68))
			Geo.add(g, Geo.cyl(s * 0.42, s * 0.48, h, 8), st2, Vector3(0, y0 + h / 2, 0))
			for k in range(8):
				var a2 := k / 8.0 * TAU
				Geo.add(g, Geo.box(0.9, 0.8, 0.9), st2, Vector3(sin(a2) * s * 0.38, y0 + h + 0.4, cos(a2) * s * 0.38))
			for p in [Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1)]:
				Geo.add(g, Geo.cyl(s * 0.13, s * 0.15, h * 0.75, 10), st2, Vector3(p.x * s * 0.48, y0 + h * 0.375, p.y * s * 0.4))
				Geo.add(g, Geo.cyl(0, s * 0.18, s * 0.3, 10), Geo.mat(c, 0.1, 0.6), Vector3(p.x * s * 0.48, y0 + h * 0.75 + s * 0.15, p.y * s * 0.4))
			Geo.add(g, Geo.box(s * 0.24, h * 0.3, 0.2), Geo.mat(0x2a1d14), Vector3(0, y0 + h * 0.15, s * 0.45))
		"twin":
			var w3 := s * 0.42
			for sd in [-1, 1]:
				tower(g, w3, h * (1.0 if sd < 0 else 0.86), w3, tint, 0.55, Vector3(sd * s * 0.3, y0, 0), {"taper": 0.85, "from": 0.6, "style": 2}, cat)
			Geo.add(g, Geo.box(s * 0.25, 1.4, w3 * 0.6), Geo.mat(0x9aa2aa, 0.7, 0.2, 0.3, 0xffe0b0), Vector3(0, y0 + h * 0.62, 0))
		"cubes":
			var pal := [0x7b54d6, 0x2f6ff0, 0x1f9e8a, 0xd88a3a, 0xd6336c, 0xe0b040, 0x3a86c8]
			var cc := s * 0.32; var mx := 0.0
			for ix in range(3):
				for iz in range(3):
					var n := 1 + rng.randi() % int(max(1.0, h / cc - 0.5))
					for k in range(n):
						Geo.add(g, Geo.box(cc * 0.94, cc * 0.94, cc * 0.94), Geo.mat(pal[rng.randi() % pal.size()], 0.6, 0.15, 0.25), Vector3((ix - 1) * cc, y0 + k * cc + cc / 2, (iz - 1) * cc))
						mx = max(mx, (k + 1) * cc)
			top = y0 + mx
		"vault":
			Geo.add(g, Geo.box(s * 1.15, h * 0.55, s * 0.95), Geo.ground(8, Color(0.9, 0.86, 0.78)), Vector3(0, y0 + h * 0.275, 0))
			for i in range(4):
				Geo.add(g, Geo.cyl(0.35, 0.4, h * 0.5, 12), Geo.mat(0xe2dccf, 0, 0.7), Vector3(-s * 0.42 + i * s * 0.28, y0 + h * 0.25, s * 0.5))
			Geo.add(g, Geo.box(s * 1.3, 0.6, s * 1.1), Geo.mat(0xd8d0be, 0, 0.7), Vector3(0, y0 + h * 0.55 + 0.3, 0))
			var door := Geo.add(g, Geo.cyl(h * 0.18, h * 0.18, 0.4, 32), Geo.mat(0xc9a64a, 0.9, 0.25), Vector3(0, y0 + h * 0.27, s * 0.48 + 0.2), Vector3(PI / 2, 0, 0))
			spinners.append(door)
			tower(g, s * 0.55, h * 0.45, s * 0.55, tint, 0.5, Vector3(0, y0 + h * 0.55 + 0.6, -s * 0.15), {"style": 2}, cat)
			top = y0 + h + 0.6
		"restaurant":
			Geo.add(g, Geo.box(s * 1.1, h * 0.45, s * 0.8), Geo.mat(0x9a5a3a, 0, 0.8), Vector3(0, y0 + h * 0.225, 0))
			Geo.add(g, Geo.box(s * 1.05, 0.15, 1.6), Geo.mat(0xb5432f, 0, 0.7), Vector3(0, y0 + h * 0.33, s * 0.4 + 0.8))
			Geo.add(g, Geo.box(s * 0.95, h * 0.22, 0.05), Geo.mat(0xffe2b8, 0, 0.5, 1.2), Vector3(0, y0 + h * 0.16, s * 0.4 + 0.03), Vector3.ZERO, false)
			for i in range(3):
				var x := -s * 0.35 + i * s * 0.35
				Geo.add(g, Geo.cyl(0.05, 0.05, 2.2, 6), Geo.mat(0xdddddd), Vector3(x, y0 + 1.1, s * 0.4 + 3))
				Geo.add(g, Geo.cyl(0, 1.2, 0.5, 10), Geo.mat([0xe8e0d0, 0x1f8a4c, 0xb5432f][i]), Vector3(x, y0 + 2.3, s * 0.4 + 3))
			tower(g, s * 0.6, h * 0.55, s * 0.5, tint, 0.5, Vector3(-s * 0.2, y0 + h * 0.45, -s * 0.1), {"style": 1}, cat)
		"factory":
			Geo.add(g, Geo.box(s * 1.2, h * 0.45, s * 0.9), Geo.mat(0x7a6a5e, 0.5, 0.5), Vector3(0, y0 + h * 0.225, 0))
			for i in range(3):
				var saw := Geo.cyl(1.0, 1.0, s * 0.9, 3)
				Geo.add(g, saw, Geo.mat(0x9aa3b1, 0.6, 0.4), Vector3(-s * 0.4 + i * s * 0.4, y0 + h * 0.45 + 0.5, 0), Vector3(PI / 2, 0, 0))
			Geo.add(g, Geo.cyl(0.5, 0.7, h, 14), Geo.mat(0xd8d8d8), Vector3(s * 0.45, y0 + h * 0.5, -s * 0.3))
		"silos":
			var sm := Geo.mat(0xc8ccd0, 0.6, 0.4)
			for i in range(3):
				Geo.add(g, Geo.cyl(s * 0.17, s * 0.17, h, 18), sm, Vector3(-s * 0.38 + i * s * 0.38, y0 + h / 2, -s * 0.1))
				Geo.add(g, Geo.cyl(0, s * 0.18, 1.2, 18), sm, Vector3(-s * 0.38 + i * s * 0.38, y0 + h + 0.6, -s * 0.1))
			Geo.add(g, Geo.box(s * 0.9, h * 0.3, s * 0.35), Geo.mat(0x8a5a3a), Vector3(0, y0 + h * 0.15, s * 0.35))
			top = y0 + h + 1.2
		"slab":
			tower(g, s * 1.1, h, s * 0.55, tint, 0.55, Vector3(0, y0, 0), {"cut": h * 0.25, "style": 1}, cat)
		"twist":
			tower(g, s * 0.8, h, s * 0.8, tint, 0.55, Vector3(0, y0, 0), {"twist": 1.0, "taper": 0.85, "style": 0}, cat)
		_:
			tower(g, s, h, s * 0.85, tint, 0.55, Vector3(0, y0, 0), {"style": 1}, cat)
	return top

# ---------- the buildings of the data ----------
## Builds one building. Returns {node, top, mats, cat}.
func build(b: Dictionary) -> Dictionary:
	mats = []
	rng.seed = hash(b.key)
	var cat := category(b)
	var cc: Color = CATS[cat].color
	var g := Node3D.new()
	g.name = b.key
	g.position = Vector3(b.x, b.y0 + 0.3, b.z)
	root.add_child(g)
	var c := Geo.col(b.color)
	var top := 10.0
	if b.has("city_slot"):
		top = _guest(g, b, c, cc)
	elif b.ind:
		var n := maxi(1, int(b.conn))
		var h := minf(36.0, 7.0 + n * 3.6)
		var s := minf(13.5, 7.0 + n * 0.95)
		var inner := Node3D.new(); inner.position.z = -1.6; g.add_child(inner)
		top = arch(inner, b.arch if b.arch != "" else "twist", s, h, c, b.sign, 0.0, cc)
		sign_text(g, b.name, c, Vector3(0, top + 1.8, -1.6), 72)
		_car_park(g)
	elif b.sec:
		Geo.add(g, Geo.box(10, 2.4, 9), Geo.mat(0x5d6168, 0.3, 0.6), Vector3(0, 1.2, 0))
		Geo.add(g, Geo.box(8.6, 1.5, 0.08), Geo.mat(0xffe9c8, 0, 0.5, 1.3, 0xffd9a0), Vector3(0, 1.05, 4.55), Vector3.ZERO, false)
		sign_text(g, b.name, c, Vector3(0, 2.95, 4.62), 56)
		top = arch(g, b.arch if b.arch != "" else "twist", 7.6, float(b.h), c, b.name, 2.4, cc)
	elif b.plat != "":
		var w := 5.6 if b.y0 > 0 else 6.6
		var col := Color("#d9dee8") if b.plat == "mac" else (Color("#2f7d4f") if b.plat == "apk" else Color("#2a4a7a"))
		tower(g, w, float(b.h), w, col, 0.5, Vector3.ZERO, {"style": 1 if b.plat == "mac" else 0}, cc)
		top = float(b.h)
		if b.plat == "web":
			spinners.append(_globe(g, w * 0.42, Color("#38e1ff"), Vector3(0, top + 0.6 + w * 0.42, 0)))
			top += 0.6 + w * 0.84
		elif b.plat == "apk":
			Geo.add(g, Geo.box(w * 0.62, top * 0.45, 0.08), Geo.mat(0x0b1424, 0, 0.5, 1.2, 0x3ddc84), Vector3(0, top * 0.5, w / 2 + 0.05), Vector3.ZERO, false)
			for sd in [-1, 1]:
				Geo.add(g, Geo.cyl(0.05, 0.05, 1.1, 6), Geo.mat(0x3ddc84, 0, 0.5, 1.0), Vector3(sd * w * 0.22, top + 0.5, 0), Vector3(0, 0, -sd * 0.35))
			top += 1
		else:
			for k in range(3):
				Geo.add(g, Geo.box(w + 0.08, 0.16, w + 0.08), Geo.mat(0x9fdcff, 0, 0.4, 1.6, 0x6fb8ff), Vector3(0, top * (0.28 + k * 0.24), 0), Vector3.ZERO, false)
		sign_text(g, b.name, cc, Vector3(0, 2.2, w / 2 + 0.06), 48)
	elif b.docs:
		var stone := Geo.ground(8, Color(0.95, 0.93, 0.88))
		Geo.add(g, Geo.box(13, 0.9, 10), stone, Vector3(0, 0.45, 0))
		tower(g, 11, 4.8, 5.5, c, 0.6, Vector3(0, 0.9, -1.6), {"style": 1, "noparapet": true}, cc)
		for i in range(6):
			Geo.add(g, Geo.cyl(0.32, 0.38, 4.8, 14), stone, Vector3(-5 + i * 2, 3.3, 3.4))
		Geo.add(g, Geo.box(13.4, 0.7, 10.4), stone, Vector3(0, 6.05, 0))
		var paper := Geo.mat(0xfff6e0, 0, 0.5, 1.2, 0xffe2a8)
		for sd in [-1, 1]:
			Geo.add(g, Geo.box(2.6, 0.08, 3.4), paper, Vector3(sd * 1.25, 8.2, -1.4), Vector3(0, 0, sd * 0.32))
		Geo.add(g, Geo.box(0.18, 0.5, 3.5), Geo.mat(0x6b4a2a), Vector3(0, 7.85, -1.4))
		sign_text(g, "DOCS", Color("#f4e3b0"), Vector3(0, 6.05, 5.25), 72)
		top = 9.5
	else:
		top = _main(g, b, c, cc)
	return {"node": g, "top": top, "mats": mats.duplicate(), "cat": cat}

func _car_park(g: Node3D) -> void:
	var lot := SurfaceTool.new(); lot.begin(Mesh.PRIMITIVE_TRIANGLES)
	Geo.quad_at(lot, Vector2(0, 6.6), 15, 3.6, 0.02)
	Geo.add(g, Geo.commit(lot), Geo.ground(1), Vector3.ZERO, Vector3.ZERO, false)
	var cols := [0xe9ecef, 0x111317, 0x9aa1a8, 0x1f2f4f, 0x8c1c1c]
	for i in range(5):
		Geo.add(g, Geo.box(0.08, 0.02, 3.2), Geo.mat(0xdedcd2), Vector3(-6 + i * 3, 0.04, 6.6), Vector3.ZERO, false)
		if rng.randf() < 0.7:
			Geo.add(g, Geo.box(1.5, 0.7, 3.0), Geo.mat(cols[rng.randi() % 5], 0.6, 0.3), Vector3(-4.5 + i * 3, 0.45, 6.6))
			Geo.add(g, Geo.box(1.3, 0.5, 1.6), Geo.mat(0x0c0f13, 0.9, 0.1), Vector3(-4.5 + i * 3, 1.0, 6.4))

## Forgets nodes of buildings that were taken away (a friend's city that changed).
func prune() -> void:
	spinners = spinners.filter(func(n): return is_instance_valid(n))
	blinkers = blinkers.filter(func(n): return is_instance_valid(n))
	cranes = cranes.filter(func(n): return is_instance_valid(n))

## A building of a friend's city: drawn in this city's own style, with the look its owner picked.
func _guest(g: Node3D, b: Dictionary, c: Color, cc: Color) -> float:
	g.rotation.y = deg_to_rad(float(b.get("rot", 0.0)))
	var md = b.data.get("model") if b.get("data") is Dictionary else null
	if md is Dictionary:
		# the city's own model of it: exactly as its owner (or their Claude) made it
		var r := CityModel.build(g, md, self, b.get("budget", {"verts": 100000, "lights": 4}), int(b.get("rules", 2)))
		if r.ok:
			b["anims"] = r.anims
			return r.top
	var w: float = b.pad[0]; var d: float = b.pad[1]; var h := float(b.h)
	var s := clampf(minf(w, d) * 0.62, 4.0, 22.0)
	var tint := c.lerp(Color("#8d9aa8"), 0.35)
	match str(b.arch):
		"tower":
			tower(g, s, h, s * 0.9, tint, 0.6, Vector3.ZERO, {"style": rng.randi_range(0, 3)}, cc)
			sign_text(g, b.name, c, Vector3(0, minf(3.2, h * 0.4), s * 0.45 + 0.08), 48)
			return h
		"house":
			var wall := Geo.ground(7) if rng.randf() < 0.5 else Geo.ground(8, c.lerp(Color.WHITE, 0.55))
			var hh := minf(h, 9.0)
			Geo.add(g, Geo.box(s, hh, s * 0.8), wall, Vector3(0, hh / 2, 0))
			var roof := Geo.mat(0x8a3b2a, 0.1, 0.8)
			for sd in [-1, 1]:
				Geo.add(g, Geo.box(s + 0.6, 0.3, s * 0.48), roof, Vector3(0, hh + s * 0.16, sd * s * 0.19), Vector3(sd * 0.62, 0, 0))
			Geo.add(g, Geo.box(s * 0.16, 2.2, 0.1), Geo.mat(0x4a3020), Vector3(0, 1.1, s * 0.4 + 0.05), Vector3.ZERO, false)
			sign_text(g, b.name, c, Vector3(0, 2.8, s * 0.4 + 0.08), 44)
			return hh + s * 0.35
	return arch(g, str(b.arch), s, h, c, b.name, 0.0, cc)

## The main buildings: each looks like what it is.
func _main(g: Node3D, b: Dictionary, c: Color, cc: Color) -> float:
	var tint := c.lerp(Color("#8d9aa8"), 0.15)
	match b.key:
		"riftgate":
			Geo.add(g, Geo.box(30, 1.2, 30), Geo.ground(4), Vector3(0, 0.3, 0))
			var base := Node3D.new(); base.position.y = 0.9; g.add_child(base)
			tower(base, 9, 28, 9, tint, 0.7, Vector3.ZERO, {"twist": 0.32, "taper": 0.72, "from": 0.74, "style": 2}, cc)
			for sd in [-1, 1]:
				tower(base, 5, 9, 7, Color("#3d2a73"), 0.6, Vector3(sd * 7.2, 0, 0), {"style": 0}, cc)
			Geo.add(base, Geo.box(6.4, 2, 6.4), Geo.mat(0x3d2a73, 0.4, 0.4, 0.8, 0x7b54d6), Vector3(0, 29, 0))
			Geo.add(base, Geo.cyl(0.14, 0.36, 3.4, 8), Geo.mat(0xcbb8ff, 0.8, 0.3), Vector3(0, 31.6, 0))
			spinners.append(Geo.add(base, Geo.sphere(1.7, 4), Geo.mat(0xd6336c, 0.3, 0.3, 2.0, 0xb1124f), Vector3(0, 34.6, 0)))
			spinners.append(Geo.add(base, Geo.torus(4.0, 0.1, 64), Geo.mat(0xb18cff, 0, 0.5, 3.0), Vector3(0, 31, 0), Vector3(1.25, 0, 0), false))
			screen(base, 7.6, 4.1, Vector3(0, 18.5, 4.75), poster)
			return 37.0
		"yliop":
			tower(g, 11, 15, 7, tint, 0.6, Vector3.ZERO, {"taper": 0.8, "from": 0.45, "style": 1}, cc)
			tower(g, 5, 9, 5, Color("#24489c"), 0.5, Vector3(-7.2, 0, 0.5), {"style": 0}, cc)
			spinners.append(Geo.add(g, Geo.torus(1.4, 0.2, 32), Geo.mat(0x7fd0ff, 0.2, 0.3, 2.5, 0x3aa0ff), Vector3(0, 17.2, 0), Vector3(PI / 2, 0, 0)))
			return 19.0
		"urgencias":
			return arch(g, "hospital", 12, 12, c, b.name, 0, cc)
		"dune":
			Geo.add(g, Geo.cyl(7.6, 8, 0.3, 48), Geo.ground(5), Vector3(0, 0.15, 0))
			Geo.add(g, Geo.sphere(5, 40, true), Geo.mat(0xd88a3a, 0.4, 0.3, 0.3, 0xff9a40), Vector3(0, 0.3, 0))
			Geo.add(g, Geo.torus(5.3, 0.12, 64), Geo.mat(0xff9a40, 0, 0.5, 3.0), Vector3(0, 0.4, 0), Vector3.ZERO, false)
			Geo.add(g, Geo.sphere(0.7, 16), Geo.mat(0xffe7b0, 0, 0.5, 3.0), Vector3(0, 8.5, 0), Vector3.ZERO, false)
			return 10.0
		"dnd":
			var t := arch(g, "fortress", 10, 9, c, b.name, 0, cc)
			spinners.append(Geo.add(g, Geo.sphere(1.5, 5), Geo.mat(0xe23a54, 0.3, 0.3, 1.5, 0xb1123a), Vector3(0, t + 3, 0)))
			if b.handsOff:   # the friend's own security post
				Geo.add(g, Geo.box(1.6, 2.2, 1.6), Geo.mat(0x14202e, 0.5, 0.4), Vector3(-7.2, 1.1, 5))
				spinners.append(Geo.add(g, Geo.cyl(0.75, 0.75, 0.12, 6), Geo.mat(0x5fd39a, 0, 0.5, 2.0, 0x2fa36a), Vector3(-7.2, 3, 5), Vector3(PI / 2, 0, 0)))
			return t + 5
		"jogo":   # a building site: foundations, a steel frame, a crane and materials
			Geo.add(g, Geo.box(12, 0.6, 10), Geo.ground(3), Vector3(0, 0.3, 0))
			var steel := Geo.mat(0x9aa3b1, 0.7, 0.4)
			for x in [-5.0, -1.7, 1.7, 5.0]:
				for z in [-4.0, 0.0, 4.0]:
					Geo.add(g, Geo.box(0.3, 9, 0.3), steel, Vector3(x, 5.1, z))
			for y in [3.6, 6.6, 9.6]:
				for z in [-4.0, 0.0, 4.0]:
					Geo.add(g, Geo.box(10.6, 0.3, 0.3), steel, Vector3(0, y, z))
			_crane(g, Vector3(8, 0, -6), 20, 14)
			for i in range(3):
				Geo.add(g, Geo.box(3, 0.6, 1.2), Geo.mat(0x8a6a3a), Vector3(-6 + i * 3.4, 0.9, 7))
			return 14.0
		"pholdr":
			tower(g, 7, 14, 7, tint, 0.6, Vector3.ZERO, {"twist": 0.6, "from": 0.15}, cc)
			return 16.0
		"github":
			var t2 := arch(g, "datacenter", 11, 13, c.lightened(0.15), b.name, 0, cc)
			spinners.append(Geo.add(g, Geo.torus(3.2, 0.12, 48), Geo.mat(0x9fb7ff, 0, 0.5, 2.5), Vector3(0, 15, 0), Vector3(1.2, 0, 0), false))
			return t2 + 3
		"supabase":
			Geo.add(g, Geo.box(18, 1, 38), Geo.ground(3), Vector3(0, 0.5, 0))
			var tank := Geo.mat(0x1e3b30, 0.6, 0.35, 0.25, 0x3ecf8e)
			for z in [10.0, -10.0]:
				Geo.add(g, Geo.cyl(5, 5.6, 11, 32), tank, Vector3(0, 6.5, z))
				for y in [4.0, 7.0, 10.0]:
					Geo.add(g, Geo.torus(5.3, 0.13, 48), Geo.mat(0x3ecf8e, 0, 0.5, 2.0), Vector3(0, y, z), Vector3.ZERO, false)
				Geo.add(g, Geo.sphere(5, 32, true), Geo.mat(0x2a4a3d, 0.5, 0.3), Vector3(0, 12, z))
			for p in [Vector2(4, 1.5), Vector2(8, -1.5)]:
				Geo.add(g, Geo.cyl(0.5, 0.5, 10, 12), Geo.mat(0x6f7a8c, 0.7, 0.4), Vector3(p.y, p.x, 0), Vector3(PI / 2, 0, 0))
			return 17.0
		"seguranca":
			var t3 := arch(g, "hub", 9, 9, Color("#2b4a9e"), b.name, 0, cc)
			for i in range(2):
				var col := Color(0.2, 0.4, 1) if i == 0 else Color(1, 0.15, 0.15)
				beacon(g, Vector3(-0.8 + i * 1.6, t3 + 0.6, 0), col)
			return t3 + 2
		"correios":
			return arch(g, "post", 10, 12, Color("#b8322f"), b.name, 0, cc)
		"fabrica":
			var t4 := arch(g, "factory", 12, 9, Color("#7d8796"), b.name, 0, cc)
			for i in range(2):
				var x := 2.5 + i * 2.2
				Geo.add(g, Geo.cyl(0.55, 0.75, 9, 14), Geo.mat(0x5b6372, 0.5, 0.5), Vector3(x, 8, -3.5))
				chimneys.append(g.position + Vector3(x, 12.7, -3.5))
			return t4 + 4
		"escola":
			tower(g, 13.2, 5, 6.2, Color("#f2c14e"), 0.7, Vector3(0, 0, -1), {"style": 1, "noparapet": true}, cc)
			return _school(g, c, cc)
		"ideas":
			var t5 := arch(g, "dome", 11, 9, Color("#2a2350"), b.name, 0, cc)
			Geo.add(g, Geo.sphere(1.8, 24), Geo.mat(0xfff2b0, 0.1, 0.2, 3.0, 0xffd84a), Vector3(0, t5 + 1.2, 0), Vector3.ZERO, false)
			return t5 + 3.5
		"studio":
			tower(g, 22, 9, 14, Color("#4a505c"), 0.35, Vector3(0, 0, -2), {"style": 1}, cc)
			screen(g, 16, 9, Vector3(0, 14.2, 3.55), poster)
			for sd in [-1, 1]:
				Geo.add(g, Geo.box(0.5, 9.2, 0.5), Geo.mat(0x2a2e35, 0.7, 0.3), Vector3(sd * 7, 9.2, 2.4))
			sign_text(g, "PROMO STUDIO", Color("#ff9ad5"), Vector3(0, 7.9, 5.1), 80)
			var reel := Node3D.new(); reel.position = Vector3(-8.5, 11.5, -4); g.add_child(reel)
			Geo.add(reel, Geo.cyl(2.4, 2.4, 0.35, 32), Geo.mat(0xc9ced4, 0.9, 0.25), Vector3.ZERO, Vector3(PI / 2, 0, 0))
			spinners.append(reel)
			return 20.0
		"fire":
			var brick := Geo.ground(7)
			Geo.add(g, Geo.box(16, 7, 10), brick, Vector3(0, 3.5, 0))
			Geo.add(g, Geo.box(16.4, 0.5, 10.4), Geo.mat(0xd6d0c4, 0, 0.7), Vector3(0, 7.2, 0))
			for i in range(3):
				Geo.add(g, Geo.box(3.8, 4.4, 0.12), Geo.mat(0xffe2b0, 0, 0.5, 0.9, 0xffc88a), Vector3(-5 + i * 5, 2.2, 5.06), Vector3.ZERO, false)
			Geo.add(g, Geo.box(3.4, 14, 3.4), brick, Vector3(6.2, 7, -3.2))
			Geo.add(g, Geo.box(4, 0.6, 4), Geo.mat(0xd6d0c4), Vector3(6.2, 14.3, -3.2))
			beacon(g, Vector3(6.2, 15.1, -3.2))
			sign_text(g, "FIRE STATION", Color("#ff5a3a"), Vector3(0, 6.2, 5.13), 80)
			return 17.0
		"agentropolis":
			return _city_hall(g, c, cc)
		"aeroporto":
			return _airport(g, b)
	return arch(g, "twist", 8, 12, c, b.name, 0, cc)

func _school(g: Node3D, c: Color, cc: Color) -> float:
	var t := arch(g, "clock", 5, 9, c, "", 0, cc)
	for i in range(3):
		Geo.add(g, Geo.box(2.4, 1.2, 0.1), Geo.mat(0xfff6e0, 0, 0.5, 0.6), Vector3(-4 + i * 4, 2.5, 2.06), Vector3.ZERO, false)
	return t

## Agentropolis's own building: a city hall with a colonnade, a drum and a glass dome.
func _city_hall(g: Node3D, c: Color, cc: Color) -> float:
	var stone := Geo.ground(8, Color(1, 0.97, 0.9))
	Geo.add(g, Geo.box(26, 1.2, 20), Geo.ground(4), Vector3(0, 0.3, 0))
	for k in range(3):
		Geo.add(g, Geo.box(20 - k * 0.0, 0.35, 2.2 - k * 0.6), stone, Vector3(0, 1.05 + k * 0.35, 9 - k * 0.6))
	Geo.add(g, Geo.box(22, 8, 13), stone, Vector3(0, 5.2, -1.5))
	tower(g, 22.2, 6, 13.2, Color("#a89a7c"), 0.7, Vector3(0, 1.6, -1.5), {"style": 1, "noparapet": true}, cc)
	for i in range(8):
		Geo.add(g, Geo.cyl(0.45, 0.55, 7, 16), stone, Vector3(-8.75 + i * 2.5, 5.1, 6.2))
	Geo.add(g, Geo.box(23, 1.2, 15.5), stone, Vector3(0, 9.6, -0.6))
	var ped := Geo.cyl(3.2, 3.2, 21, 3)
	var pedi := Geo.add(g, ped, stone, Vector3(0, 10.9, 6.3), Vector3(0, 0, PI / 2))
	pedi.scale = Vector3(1, 1, 0.45)
	Geo.add(g, Geo.cyl(5.2, 5.6, 4.5, 40), stone, Vector3(0, 12.4, -2))
	for i in range(16):
		var a := i / 16.0 * TAU
		Geo.add(g, Geo.box(0.6, 3.2, 0.3), Geo.mat(0xfff0c8, 0, 0.5, 1.4, 0xffd28a), Vector3(sin(a) * 5.62, 12.4, -2 + cos(a) * 5.62), Vector3(0, a, 0), false)
	Geo.add(g, Geo.sphere(5.2, 40, true), Geo.mat(0xd9c27a, 0.9, 0.18), Vector3(0, 14.6, -2))
	Geo.add(g, Geo.cyl(0.6, 0.9, 2.2, 16), stone, Vector3(0, 20.4, -2))
	Geo.add(g, Geo.cyl(0.05, 0.08, 5, 8), Geo.mat(0xcfd3d8, 0.9, 0.3), Vector3(0, 24, -2))
	var flag := Geo.add(g, Geo.box(2.2, 1.3, 0.04), Geo.mat(0xe07a4f, 0, 0.6, 0.4), Vector3(1.15, 25.6, -2), Vector3.ZERO, false)
	spinners.append(flag)
	beacon(g, Vector3(0, 26.6, -2), Color(1, 0.85, 0.5))
	sign_text(g, "AGENTROPOLIS", Color("#ffe08a"), Vector3(0, 9.6, 7.2), 110)
	return 27.0

func _crane(g: Node3D, p: Vector3, h: float, jib: float) -> void:
	var y := Geo.mat(0xf2c14e, 0.5, 0.4)
	Geo.add(g, Geo.box(0.9, h, 0.9), y, p + Vector3(0, h / 2, 0))
	var arm := Node3D.new(); arm.position = p + Vector3(0, h, 0); g.add_child(arm)
	Geo.add(arm, Geo.box(jib, 0.6, 0.6), y, Vector3(jib * 0.35, 0.3, 0))
	Geo.add(arm, Geo.box(2, 1.4, 1.4), Geo.mat(0x6b737e), Vector3(-jib * 0.2, 0.2, 0))
	Geo.add(arm, Geo.cyl(0.02, 0.02, h * 0.6, 4), Geo.mat(0x222222), Vector3(jib * 0.6, -h * 0.3, 0))
	cranes.append(arm)

func _airport(g: Node3D, b: Dictionary) -> float:
	var apron := SurfaceTool.new(); apron.begin(Mesh.PRIMITIVE_TRIANGLES)
	Geo.quad_at(apron, Vector2(0, 0), 50, 84, 0.02, PI / 2)
	Geo.add(g, Geo.commit(apron), Geo.ground(3), Vector3.ZERO, Vector3.ZERO, false)
	var rw := SurfaceTool.new(); rw.begin(Mesh.PRIMITIVE_TRIANGLES)
	Geo.quad_at(rw, Vector2(15, 0), 80, 9, 0.04, PI / 2)
	Geo.add(g, Geo.commit(rw), Geo.ground(1), Vector3.ZERO, Vector3.ZERO, false)
	for i in range(14):
		Geo.add(g, Geo.box(0.3, 0.02, 3), Geo.mat(0xf2f2f2, 0, 0.5, 0.4), Vector3(15, 0.06, -38 + i * 5.8), Vector3.ZERO, false)
	tower(g, 8, 6, 40, Color("#cfd8e8"), 0.85, Vector3(-15, 0, 0), {"style": 1}, Color("#ff6b8a"))
	Geo.add(g, Geo.cyl(1.2, 1.6, 16, 18), Geo.mat(0xdfe5ef, 0.2, 0.5), Vector3(-6, 8, -30))
	Geo.add(g, Geo.cyl(2.6, 2.2, 2.4, 18), Geo.mat(0x1a2a3a, 0.9, 0.08, 0.4, 0x6fb8ff), Vector3(-6, 17.2, -30))
	var radar := Geo.add(g, Geo.box(3, 0.6, 0.3), Geo.mat(0xcfd3d8, 0.8, 0.3), Vector3(-6, 19.2, -30))
	spinners.append(radar)
	var hg := CylinderMesh.new(); hg.top_radius = 7; hg.bottom_radius = 7; hg.height = 13; hg.radial_segments = 28
	Geo.add(g, hg, Geo.mat(0x9aa6ba, 0.6, 0.4), Vector3(-12, 0, -31), Vector3(0, 0, PI / 2))
	for z in [-13.0, 0.0, 13.0]:
		_plane(g, Vector3(-4, 0, z), Color("#e8eef8"), 1.3)
	return 22.0

## The airliner: a one-piece fuselage (rounded nose, tail cone that sweeps up), swept wings with
## engines, tail wings and a fin in the app's colour (also used for take-offs).
static func _fuse_r(z: float) -> float:
	if z > 3.0: return 0.62 * sqrt(maxf(0.0, 1.0 - pow((z - 3.0) / 1.4, 2.0)))
	if z < -2.6: return 0.62 - (-2.6 - z) / 3.0 * 0.5
	return 0.62
static func _fuse_y(z: float) -> float:
	if z < -2.6: return (-2.6 - z) / 3.0 * 0.42
	if z > 3.0: return -(z - 3.0) / 1.4 * 0.12
	return 0.0

static var _plane_meshes := {}

static func _fuselage() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nz := 60; var na := 24
	var z0 := -5.6; var z1 := 4.4
	var ring := func(k: int) -> Array:
		var z := z0 + (z1 - z0) * k / nz
		var r := _fuse_r(z); var yc := _fuse_y(z)
		var pts: Array = []
		for i in range(na + 1):
			var a := TAU * i / na
			pts.append(Vector3(cos(a) * r, yc + sin(a) * r, z))
		return pts
	var prev: Array = ring.call(0)
	for k in range(1, nz + 1):
		var cur: Array = ring.call(k)
		for i in range(na):
			for v in [prev[i], cur[i], cur[i + 1], prev[i], cur[i + 1], prev[i + 1]]:
				st.add_vertex(v)
		prev = cur
	st.generate_normals()
	return st.commit()

## A flat, swept wing in the x/z plane: span along +x, chord along z (sweeps back to -z).
static func _wing(span: float, root_: float, tip: float, sweep: float, th := 0.12) -> ArrayMesh:
	var p := [Vector2(0, root_ / 2), Vector2(span, root_ / 2 - sweep), Vector2(span, root_ / 2 - sweep - tip), Vector2(0, -root_ / 2)]
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in [0.0, th]:
		for t in [[0, 1, 2], [0, 2, 3]]:
			for i in t: st.add_vertex(Vector3(p[i].x, y, p[i].y))
	for i in range(4):
		var j := (i + 1) % 4
		var a: Vector2 = p[i]; var b: Vector2 = p[j]
		for v in [Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), Vector3(b.x, th, b.y), Vector3(a.x, 0, a.y), Vector3(b.x, th, b.y), Vector3(a.x, th, a.y)]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()

static func _fin() -> ArrayMesh:
	# a fin in the y/z plane: leading edge sweeps back and up
	var p := [Vector2(0, 0), Vector2(-1.6, 0), Vector2(-2.3, 2.1), Vector2(-1.6, 2.1)]
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in [-0.05, 0.05]:
		for t in [[0, 1, 2], [0, 2, 3]]:
			for i in t: st.add_vertex(Vector3(x, p[i].y, p[i].x))
	st.generate_normals()
	return st.commit()

func _plane(g: Node3D, pos: Vector3, tail: Color, sc := 1.0) -> Node3D:
	if _plane_meshes.is_empty():
		_plane_meshes = {"body": _fuselage(), "wing": _wing(4.2, 2.0, 0.7, 1.7), "stab": _wing(1.7, 1.1, 0.45, 0.8, 0.08), "fin": _fin()}
	var n := Node3D.new(); n.position = pos; n.scale = Vector3.ONE * sc; g.add_child(n)
	var white := StandardMaterial3D.new(); white.albedo_color = Color("#f4f6fb"); white.metallic = 0.35; white.roughness = 0.3; white.cull_mode = BaseMaterial3D.CULL_DISABLED
	var paint := StandardMaterial3D.new(); paint.albedo_color = tail; paint.metallic = 0.4; paint.roughness = 0.35; paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var body := Node3D.new(); body.position.y = 1.45; n.add_child(body)
	Geo.add(body, _plane_meshes.body, white)
	for sd in [-1, 1]:
		var w := Geo.add(body, _plane_meshes.wing, white, Vector3(sd * 0.4, -0.3, 0.6)); w.scale.x = sd
		Geo.add(body, Geo.cyl(0.32, 0.27, 1.3, 16), Geo.mat(0x1a2030, 0.5, 0.4), Vector3(sd * 1.9, -0.62, 0.9), Vector3(PI / 2, 0, 0))
		var st := Geo.add(body, _plane_meshes.stab, white, Vector3(sd * 0.12, _fuse_y(-4.7) - 0.02, -4.55)); st.scale.x = sd
		Geo.add(body, Geo.box(0.03, 0.14, 5.2), Geo.mat(0x9fdcff, 0.2, 0.2, 1.2), Vector3(sd * 0.61, 0.18, 0.4), Vector3.ZERO, false)
		Geo.add(body, Geo.box(0.02, 0.16, 7.5), paint, Vector3(sd * 0.625, -0.12, 0.3), Vector3.ZERO, false)
	Geo.add(body, _plane_meshes.fin, paint, Vector3(0, _fuse_y(-4.3) + _fuse_r(-4.3) - 0.08, -3.55))
	for gx in [-1.9, 1.9]:
		Geo.add(n, Geo.cyl(0.05, 0.05, 0.8, 6), Geo.mat(0x333333), Vector3(gx * 0.55, 0.5, 0.9))
	Geo.add(n, Geo.cyl(0.05, 0.05, 0.8, 6), Geo.mat(0x333333), Vector3(0, 0.6, 3.6))
	beacon(body, Vector3(0, 0.62, 0))
	return n

# ---------- ordinary city buildings ----------
func filler_tower(G: Node3D, pos: Vector3, fw: float, fd: float, h: float, kind: String, podium: bool) -> void:
	mats = []
	var g := Node3D.new(); g.position = pos; G.add_child(g)
	var tints := [Color("#6f8799"), Color("#7e8c96"), Color("#5d7282"), Color("#8f7b66"), Color("#9aa2aa"), Color("#56707a")]
	var tint: Color = tints[rng.randi() % tints.size()]
	var walls := [Color("#e8d6b0"), Color("#f0e6d6"), Color("#e7b98f"), Color("#d9a38a"), Color("#c9d6c8"), Color("#f2e1a6"), Color("#d4dfe8")]
	if kind == "box" and rng.randf() < 0.6 or (h < 16 and rng.randf() < 0.5):
		tint = walls[rng.randi() % walls.size()]; kind = "masonry"
	var lit := 0.3 + rng.randf() * 0.45
	var gray := Color("#5a5e66")
	var yb := 0.0
	if podium:
		tower(g, fw, 3.4, fd, Color("#6b6560"), 0.15, Vector3.ZERO, {"style": 1}, gray)
		Geo.add(g, Geo.box(fw * 0.9, 1.4, 0.08), Geo.mat(0xffe6c0, 0, 0.5, 1.2, 0xffcc88), Vector3(0, 0.95, fd / 2 + 0.05), Vector3.ZERO, false)
		yb = 3.4
	var s := minf(fw, fd) * (0.72 if podium else 0.9)
	match kind:
		"twist": tower(g, s, h, s, tint, lit, Vector3(0, yb, 0), {"twist": 0.6 + rng.randf(), "taper": 0.85, "style": 0}, gray)
		"taper": tower(g, s, h, s, tint, lit, Vector3(0, yb, 0), {"taper": 0.45 + rng.randf() * 0.2, "from": 0.08, "style": 2}, gray)
		"round": tower(g, s, h, s, tint, lit, Vector3(0, yb, 0), {"round": true, "taper": 0.8 + rng.randf() * 0.2, "from": 0.35}, gray)
		"setback":
			var yy := yb; var ww := s
			for f in [0.5, 0.3, 0.2]:
				tower(g, ww, h * f, ww, tint, lit, Vector3(0, yy, 0), {"style": 2}, gray); yy += h * f; ww *= 0.72
			Geo.add(g, Geo.cyl(0.06, 0.3, h * 0.2, 8), Geo.mat(0xb9c0c8, 0.8, 0.3), Vector3(0, yy + h * 0.1, 0))
			beacon(g, Vector3(0, yy + h * 0.2 + 0.1, 0))
		"lean": tower(g, s * 0.8, h, s * 0.8, tint, lit, Vector3(-s * 0.12, yb, 0), {"lean": s * 0.35, "from": 0.05, "style": 0}, gray)
		"twin":
			for sd in [-1, 1]:
				tower(g, s * 0.42, h, s * 0.42, tint, lit, Vector3(sd * s * 0.3, yb, 0), {"taper": 0.85, "from": 0.6, "style": 2}, gray)
			Geo.add(g, Geo.box(s * 0.25, 1.6, s * 0.25), Geo.mat(0x9aa2aa, 0.7, 0.2, 0.3, 0xffe0b0), Vector3(0, yb + h * 0.62, 0))
		"slab": tower(g, fw * 0.9, h, s * 0.6, tint, lit, Vector3(0, yb, 0), {"cut": h * 0.3, "style": 1}, gray)
		"masonry":
			tower(g, s, h, s * 0.9, tint, lit, Vector3(0, yb, 0), {"style": 3}, gray)
			Geo.add(g, Geo.box(s + 0.3, 0.3, s * 0.9 + 0.3), Geo.mat(0x8a8580, 0, 0.8), Vector3(0, yb + h + 0.1, 0))
		_: tower(g, s, h, s, tint, lit, Vector3(0, yb, 0), {}, gray)
	filler_mats.append_array(mats)

var filler_mats: Array = []

func industry(G: Node3D, pos: Vector3, kind: String) -> void:
	var g := Node3D.new(); g.position = pos; G.add_child(g)
	var metal := func(c): return Geo.mat(c, 0.55, 0.5)
	match kind:
		"warehouse":
			var h := 5 + rng.randf() * 2
			Geo.add(g, Geo.box(16, h, 11), metal.call([0x8e959c, 0x6d8aa3, 0xa39a88, 0x7f8a7a][rng.randi() % 4]), Vector3(0, h / 2, 0))
			for i in range(5): Geo.add(g, Geo.box(0.18, 0.3, 11.2), Geo.mat(0x5d6268), Vector3(-6.5 + i * 3.25, h + 0.1, 0))
			for i in range(3): Geo.add(g, Geo.box(2.6, 3, 0.1), Geo.mat(0x1d2024), Vector3(-5 + i * 5, 1.5, 5.56), Vector3.ZERO, false)
			Geo.add(g, Geo.box(2.2, 2.2, 6), metal.call([0xe8e8e8, 0xb5432f, 0x2f6ff0][rng.randi() % 3]), Vector3(4.5, 1.4, 9.5))
			Geo.add(g, Geo.box(2.2, 1.9, 1.8), Geo.mat(0x2a2e35), Vector3(4.5, 1.2, 13.4))
		"silos":
			for i in range(4):
				Geo.add(g, Geo.cyl(1.7, 1.7, 11, 20), metal.call(0xc8ccd0), Vector3(-5.4 + i * 3.6, 5.5, 0))
				Geo.add(g, Geo.cyl(0, 1.75, 1.2, 20), metal.call(0xa8adb3), Vector3(-5.4 + i * 3.6, 11.6, 0))
			Geo.add(g, Geo.box(14, 0.6, 0.9), Geo.mat(0x6d737a), Vector3(0, 12.4, 0))
		"containers":
			var cols := [0xb5432f, 0x2f6ff0, 0x1f8a4c, 0xe0a030, 0x6a6f78, 0x8a2f6a]
			for ix in range(3):
				for iz in range(4):
					for k in range(1 + rng.randi() % 3):
						Geo.add(g, Geo.box(6.1, 2.6, 2.5), metal.call(cols[rng.randi() % cols.size()]), Vector3(-4.2 + ix * 4.2, 1.3 + k * 2.65, -6 + iz * 4))
			var yel := Geo.mat(0xf2c14e, 0.5, 0.4)
			for z in [-8.0, 8.0]:
				for sd in [-1, 1]: Geo.add(g, Geo.box(0.5, 12, 0.5), yel, Vector3(sd * 7.5, 6, z))
				Geo.add(g, Geo.box(16, 0.8, 0.8), yel, Vector3(0, 12, z))
		"factory":
			Geo.add(g, Geo.box(14, 7, 10), metal.call(0x7a6a5e), Vector3(0, 3.5, 0))
			for i in range(2):
				Geo.add(g, Geo.cyl(0.6, 0.85, 14, 16), Geo.mat(0xd8d8d8), Vector3(4 + i * 2, 7, -3.5))
				for y in [11.5, 13.3]: Geo.add(g, Geo.cyl(0.66, 0.66, 0.6, 16), Geo.mat(0xc23a2f), Vector3(4 + i * 2, y, -3.5))
		_:
			for i in range(3):
				Geo.add(g, Geo.cyl(3, 3, 3.4, 28), metal.call(0xe9ecef), Vector3(-6 + i * 6, 1.7, -1))
				var cap := Geo.add(g, Geo.sphere(3, 24, true), metal.call(0xd0d4d8), Vector3(-6 + i * 6, 3.4, -1))
				cap.scale = Vector3(1, 0.25, 1)
			Geo.add(g, Geo.cyl(0.25, 0.25, 16, 8), metal.call(0x8a8f96), Vector3(0, 0.8, 4), Vector3(0, 0, PI / 2))
