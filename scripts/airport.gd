class_name Airport
extends Node3D
## The capital's airport (the Releases building): a long runway, a taxiway, a terminal with jet
## bridges and a departures board, a control tower with a turning radar, a hangar, a fuel farm,
## a fire station and a car park. Life on it: planes push back, taxi, take off, land and park;
## tugs with baggage carts, fuel and catering trucks, a follow-me car, a shuttle bus and ground
## crew go about their work. Everything follows the real clock, so every screen shows the same moment.
## Local coordinates: the building's point (210, 0) is the origin; +x is east, +z is south.

const AREA := Rect2(-34, -150, 80, 258)        # the whole airport, around its point
const RWY_X := 35.0; const RWY_W := 14.0; const RWY_N := -146.0; const RWY_S := 104.0
const TWY_X := 19.0
const STAND_X := 3.0
const GATES := [-82.0, -54.0, -26.0]
const CYCLE := 180.0

var bld: Buildings
var main: Node3D
var low := false
var planes: Array = []      # {node, path, off}
var movers: Array = []      # {node, pts, len, speed, off, lag}
var crew: MultiMesh
var crew_paths: Array = []  # {pts, len, speed, off, walk}
var spin: Array = []        # [node, speed]
var blink: Array = []       # [node, period, phase]
var sock: Node3D
var lift: Node3D
var board: Label3D
var board_t := 0.0

func _init(b: Buildings, m: Node3D, low_detail := false) -> void:
	bld = b; main = m; low = low_detail

## A sign on a wall: real size in the world (not a floating label).
static func _sign(text: String, col: Color, size: int, px: float) -> Label3D:
	var l := Geo.label(text, col, size, 8)
	l.fixed_size = false; l.billboard = BaseMaterial3D.BILLBOARD_DISABLED; l.pixel_size = px
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; l.double_sided = false
	return l

static func _now() -> float:
	return fmod(Time.get_unix_time_from_system(), 86400.0)

# ---------- ground ----------
func _flat(st: SurfaceTool, x0: float, z0: float, x1: float, z1: float, y: float) -> void:
	# clockwise seen from above: the face looks up, so the sun lights it
	var a := Vector3(x0, y, z0); var b := Vector3(x1, y, z0); var c := Vector3(x1, y, z1); var d := Vector3(x0, y, z1)
	for v in [a, b, c, a, c, d]:
		st.set_normal(Vector3.UP); st.set_uv(Vector2(v.x, v.z)); st.add_vertex(v)

func _ground() -> void:
	var grass := SurfaceTool.new(); grass.begin(Mesh.PRIMITIVE_TRIANGLES)
	_flat(grass, AREA.position.x, AREA.position.y, AREA.end.x, AREA.end.y, 0.015)
	Geo.add(self, Geo.commit(grass), Geo.ground(0), Vector3.ZERO, Vector3.ZERO, false)
	var asph := SurfaceTool.new(); asph.begin(Mesh.PRIMITIVE_TRIANGLES)
	_flat(asph, RWY_X - RWY_W / 2, RWY_N, RWY_X + RWY_W / 2, RWY_S, 0.05)                     # runway
	_flat(asph, TWY_X - 3.5, -140, TWY_X + 3.5, 98, 0.045)                                     # taxiway
	for z in [-140.0, -30.0, 96.0]: _flat(asph, TWY_X - 3.5, z - 3.5, RWY_X - RWY_W / 2 + 0.5, z + 3.5, 0.046)
	_flat(asph, -34, -6, -10, 8, 0.045)                                                        # forecourt from the street
	_flat(asph, -34, 30, -8, 104, 0.045)                                                       # car park
	Geo.add(self, Geo.commit(asph), Geo.ground(1), Vector3.ZERO, Vector3.ZERO, false)
	var conc := SurfaceTool.new(); conc.begin(Mesh.PRIMITIVE_TRIANGLES)
	_flat(conc, -10, -100, TWY_X - 3.5, 22, 0.05)                                              # apron
	_flat(conc, -32, -148, 6, -104, 0.05)                                                      # hangar apron
	_flat(conc, -4, 40, 14, 104, 0.05)                                                         # fuel farm and fire station
	_flat(conc, -10, -4, -6, 22, 0.05)
	Geo.add(self, Geo.commit(conc), Geo.ground(3), Vector3.ZERO, Vector3.ZERO, false)
	# paint: runway centre line, edges, thresholds, touchdown zones; taxiway and stand lines in yellow
	var white := SurfaceTool.new(); white.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := RWY_N + 14
	while z < RWY_S - 14:
		_flat(white, RWY_X - 0.2, z, RWY_X + 0.2, z + 5, 0.07); z += 9
	for sd in [-1, 1]: _flat(white, RWY_X + sd * (RWY_W / 2 - 0.5) - 0.15, RWY_N + 1, RWY_X + sd * (RWY_W / 2 - 0.5) + 0.15, RWY_S - 1, 0.07)
	for end in [[RWY_N + 2, 1.0], [RWY_S - 8, -1.0]]:
		for i in range(8):
			var x := RWY_X - RWY_W / 2 + 1.4 + i * 1.6
			if absf(x - RWY_X) < 0.8: continue
			_flat(white, x - 0.45, end[0], x + 0.45, end[0] + 6, 0.07)
		for k in range(3):
			var zz: float = end[0] + end[1] * (22 + k * 12)
			for sd in [-1, 1]: _flat(white, RWY_X + sd * 2.6 - 0.6, zz, RWY_X + sd * 2.6 + 0.6, zz + 4, 0.07)
	for g in GATES: _flat(white, -10, g - 12.5, TWY_X - 4, g - 12.3, 0.07)
	Geo.add(self, white.commit(), Geo.mat(0xf2f2ee, 0, 0.6), Vector3.ZERO, Vector3.ZERO, false)
	var yel := SurfaceTool.new(); yel.begin(Mesh.PRIMITIVE_TRIANGLES)
	_flat(yel, TWY_X - 0.12, -140, TWY_X + 0.12, 98, 0.075)
	for zc in [-140.0, -30.0, 96.0]: _flat(yel, TWY_X, zc - 0.12, RWY_X - 3, zc + 0.12, 0.075)
	for g in GATES:
		_flat(yel, STAND_X - 6, g - 0.12, TWY_X, g + 0.12, 0.075)                             # lead-in line
		_flat(yel, STAND_X - 6.2, g - 3, STAND_X - 5.9, g + 3, 0.075)                         # stop bar
	for i in range(12): _flat(yel, -32 + (i % 6) * 4.3, 34 + int(i / 6) * 40, -31.85 + (i % 6) * 4.3, 34 + int(i / 6) * 40 + 0.1, 0.075)
	Geo.add(self, yel.commit(), Geo.mat(0xf0c419, 0, 0.6), Vector3.ZERO, Vector3.ZERO, false)
	# lights: runway edges (white), runway ends (green and red), taxiway edges (blue) — merged, they glow at night
	var lw := SurfaceTool.new(); lw.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lg := SurfaceTool.new(); lg.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lr := SurfaceTool.new(); lr.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lb := SurfaceTool.new(); lb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bulb := Geo.box(0.35, 0.3, 0.35)
	z = RWY_N
	while z <= RWY_S:
		for sd in [-1, 1]: lw.append_from(bulb, 0, Transform3D(Basis(), Vector3(RWY_X + sd * (RWY_W / 2 + 0.6), 0.15, z)))
		z += 10
	for i in range(9):
		var x := RWY_X - RWY_W / 2 + 0.8 + i * 1.55
		lg.append_from(bulb, 0, Transform3D(Basis(), Vector3(x, 0.15, RWY_S + 0.8)))
		lr.append_from(bulb, 0, Transform3D(Basis(), Vector3(x, 0.15, RWY_N - 0.8)))
	z = -136
	while z <= 94:
		for sd in [-1, 1]: lb.append_from(bulb, 0, Transform3D(Basis(), Vector3(TWY_X + sd * 4.2, 0.15, z)))
		z += 12
	Geo.add(self, lw.commit(), Geo.mat(0xfff6e0, 0, 0.4, 3.0), Vector3.ZERO, Vector3.ZERO, false)
	Geo.add(self, lg.commit(), Geo.mat(0x3cff6a, 0, 0.4, 3.0), Vector3.ZERO, Vector3.ZERO, false)
	Geo.add(self, lr.commit(), Geo.mat(0xff3030, 0, 0.4, 3.0), Vector3.ZERO, Vector3.ZERO, false)
	Geo.add(self, lb.commit(), Geo.mat(0x3a7bff, 0, 0.4, 3.0), Vector3.ZERO, Vector3.ZERO, false)
	# approach strobes at the south end: a light that runs towards the runway
	for i in range(4):
		var s := Geo.add(self, Geo.sphere(0.35, 8), Geo.mat(0xffffff, 0, 0.3, 6.0), Vector3(RWY_X - 4.5 + i * 3.0, 0.5, RWY_S + 2.0), Vector3.ZERO, false)
		blink.append([s, 1.2, i * 0.15])

# ---------- buildings ----------
func _terminal() -> void:
	var glass := Geo.mat(0x2b4a66, 0.8, 0.08, 0.25, 0x6fa8d8)
	var wall := Geo.mat(0xe4e8ee, 0.1, 0.55)
	var roof := Geo.mat(0xc9d0da, 0.7, 0.35)
	var T := Node3D.new(); T.position = Vector3(-22, 0, -52); add_child(T)
	Geo.add(T, Geo.box(20, 1, 92), wall, Vector3(0, 0.5, 0))
	Geo.add(T, Geo.box(19.4, 9, 91), glass, Vector3(0, 5.5, 0))
	for z in range(-45, 46, 6): Geo.add(T, Geo.box(20.2, 9, 0.35), wall, Vector3(0, 5.5, z))
	Geo.add(T, Geo.box(19.6, 0.3, 91.2), wall, Vector3(0, 5.2, 0))
	# a wave roof with a long skylight
	var r := CylinderMesh.new(); r.top_radius = 14; r.bottom_radius = 14; r.height = 96; r.radial_segments = 40
	var rm := Geo.add(T, r, roof, Vector3(0, 10.0, 0), Vector3(PI / 2, 0, 0))
	rm.scale = Vector3(1, 1, 0.12)
	Geo.add(T, Geo.box(3, 0.3, 90), Geo.mat(0x9fd4ff, 0.6, 0.1, 0.4), Vector3(0, 11.7, 0))
	# landside canopy over the kerb, with the airport's name
	Geo.add(T, Geo.box(3.4, 0.35, 70), roof, Vector3(-11.5, 6.2, 0))
	for z in range(-33, 34, 11): Geo.add(T, Geo.cyl(0.2, 0.2, 6.2, 8), wall, Vector3(-12.8, 3.1, z))
	var nm := _sign("AGENTROPOLIS INTERNATIONAL", Color("#ffe8b0"), 90, 0.012); nm.position = Vector3(-10.4, 11.6, 0); nm.rotation.y = -PI / 2; T.add_child(nm)
	var nm2: Label3D = nm.duplicate(); nm2.position = Vector3(10.4, 11.6, 0); nm2.rotation.y = PI / 2; T.add_child(nm2)
	# departures board, on the kerb side and the apron side
	board = _sign("", Color("#ffd75e"), 40, 0.009); board.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; board.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	board.position = Vector3(-10.0, 8.6, 30); board.rotation.y = -PI / 2; T.add_child(board)
	Geo.add(T, Geo.box(0.2, 5.2, 14), Geo.mat(0x0b0e14, 0.2, 0.4), Vector3(-9.95, 6.3, 30 + 0.0))
	_board_text()
	# jet bridges to the stands, with a rotunda at the end
	for g in GATES:
		var gz: float = g - (-52.0)
		# beside the fuselage (its door), high enough for the service lane underneath
		Geo.add(T, Geo.box(12.5, 2.6, 2.6), Geo.mat(0xd2d8e0, 0.5, 0.4), Vector3(16.2, 5.0, gz - 3.4))
		Geo.add(T, Geo.cyl(1.8, 1.8, 3.2, 14), Geo.mat(0xb7c0cc, 0.5, 0.4), Vector3(22.6, 5.0, gz - 3.4))
		Geo.add(T, Geo.cyl(0.35, 0.35, 3.8, 8), Geo.mat(0x59606a, 0.6, 0.5), Vector3(22.6, 1.9, gz - 3.4))
		for sd in [-1, 1]: Geo.add(T, Geo.box(0.2, 0.2, 0.2), Geo.mat(0xff4040, 0, 0.5, 3), Vector3(10.2, 6.1, gz + sd * 1.2), Vector3.ZERO, false)

func _tower() -> void:
	var T := Node3D.new(); T.position = Vector3(-24, 0, 16); add_child(T)
	var white := Geo.mat(0xeef1f5, 0.15, 0.5)
	Geo.add(T, Geo.box(9, 4, 9), Geo.mat(0xd7dde6, 0.1, 0.6), Vector3(0, 2, 0))
	Geo.add(T, Geo.cyl(1.9, 2.5, 30, 20), white, Vector3(0, 19, 0))
	Geo.add(T, Geo.cyl(4.2, 3.0, 1.2, 24), white, Vector3(0, 34.6, 0))
	Geo.add(T, Geo.cyl(4.6, 4.0, 3.6, 24), Geo.mat(0x1d3550, 0.9, 0.06, 0.5, 0x7cc4ff), Vector3(0, 37, 0))
	Geo.add(T, Geo.cyl(4.9, 4.9, 0.6, 24), white, Vector3(0, 39.1, 0))
	Geo.add(T, Geo.cyl(0.08, 0.12, 6, 6), Geo.mat(0x888888, 0.8, 0.4), Vector3(1.5, 42.4, 0))
	var red := Geo.add(T, Geo.sphere(0.28, 10), Geo.mat(0xff2020, 0, 0.4, 6), Vector3(1.5, 45.5, 0), Vector3.ZERO, false)
	blink.append([red, 1.6, 0.0])
	# the rotating beacon (white and green) and the radar on its own mast
	var bea := Node3D.new(); bea.position = Vector3(-1.5, 40.2, 0); T.add_child(bea)
	Geo.add(bea, Geo.box(0.5, 0.5, 0.9), Geo.mat(0xffffff, 0, 0.3, 5), Vector3(0, 0, 0.5), Vector3.ZERO, false)
	Geo.add(bea, Geo.box(0.5, 0.5, 0.9), Geo.mat(0x34ff6a, 0, 0.3, 5), Vector3(0, 0, -0.5), Vector3.ZERO, false)
	spin.append([bea, 2.4])
	var mast := Node3D.new(); mast.position = Vector3(-30, 0, 24); add_child(mast)
	Geo.add(mast, Geo.cyl(0.4, 0.6, 14, 10), Geo.mat(0xb8bec6, 0.7, 0.4), Vector3(0, 7, 0))
	var radar := Node3D.new(); radar.position = Vector3(0, 14.6, 0); mast.add_child(radar)
	Geo.add(radar, Geo.box(6, 1.4, 0.3), Geo.mat(0xe8ecf2, 0.6, 0.3), Vector3(0, 0.4, 0.3), Vector3(0.25, 0, 0))
	Geo.add(radar, Geo.box(0.6, 0.8, 0.6), Geo.mat(0x6b737e, 0.6, 0.4))
	spin.append([radar, 1.1])

func _hangar() -> void:
	var H := Node3D.new(); H.position = Vector3(-16, 0, -128); add_child(H)
	var shell := Geo.mat(0xa9b4c4, 0.65, 0.35)
	# half a cylinder, open towards the apron (east): the walls and roof as a curved shell
	var arch := Node3D.new(); H.add_child(arch)
	for i in range(12):
		var a := PI * (i + 0.5) / 12.0
		Geo.add(arch, Geo.box(30, 0.5, 4.1), shell, Vector3(0, sin(a) * 15, cos(a) * 15), Vector3(PI / 2 - a, 0, 0))
	Geo.add(H, Geo.box(0.6, 15, 30), Geo.mat(0x8792a3, 0.5, 0.5), Vector3(-15, 7.5, 0))
	Geo.add(H, Geo.box(6, 0.2, 30), Geo.mat(0xffe9b0, 0, 0.5, 2.5), Vector3(0, 14.6, 0), Vector3.ZERO, false)
	var lbl := _sign("MAINTENANCE", Color("#ffffff"), 60, 0.01)
	lbl.position = Vector3(15.3, 16.2, 0); lbl.rotation.y = PI / 2; H.add_child(lbl)
	var p := bld._plane(H, Vector3(2, 0, 0), Color("#7a8aa0"), 1.15)
	p.rotation.y = PI / 2
	# a work platform beside the plane, going up and down
	lift = Node3D.new(); lift.position = Vector3(2, 0, 6.5); H.add_child(lift)
	Geo.add(lift, Geo.box(3, 0.25, 2), Geo.mat(0xf0c419, 0.3, 0.5), Vector3(0, 0, 0))
	Geo.add(lift, Geo.box(3, 1, 0.08), Geo.mat(0xf0c419, 0.3, 0.5), Vector3(0, 0.6, 1))

func _service() -> void:
	# fuel farm: three tanks and pipes
	for i in range(3):
		var p := Vector3(4 + (i % 2) * 7, 0, 52 + i * 14)
		Geo.add(self, Geo.cyl(3.2, 3.2, 6, 24), Geo.mat(0xeef0f2, 0.4, 0.4), p + Vector3(0, 3, 0))
		Geo.add(self, Geo.cyl(3.3, 3.3, 0.4, 24), Geo.mat(0xc23b3b, 0.3, 0.5), p + Vector3(0, 6.1, 0))
	Geo.add(self, Geo.box(0.3, 0.3, 30), Geo.mat(0x9aa1a8, 0.8, 0.4), Vector3(0.5, 0.4, 66))
	# fire station: red doors and a truck waiting
	Geo.add(self, Geo.box(12, 6, 10), Geo.mat(0xd9d4ca, 0.1, 0.7), Vector3(6, 3, 96))
	for k in [-1, 1]: Geo.add(self, Geo.box(0.2, 4, 3.6), Geo.mat(0xb3261e, 0.3, 0.5), Vector3(12.1, 2, 96 + k * 2.2))
	var ft := _vehicle("fire")
	ft.position = Vector3(16, 0, 96); ft.rotation.y = PI / 2; add_child(ft)
	# floodlight masts on the apron
	for z in [-98.0, -40.0, -68.0]:
		Geo.add(self, Geo.cyl(0.25, 0.35, 16, 8), Geo.mat(0x9aa1a8, 0.8, 0.4), Vector3(-12.8, 8, z))
		Geo.add(self, Geo.box(1.2, 0.7, 2.6), Geo.mat(0xfff2d0, 0.2, 0.4, 3.5), Vector3(-12.2, 16.2, z), Vector3.ZERO, false)
	# windsocks
	for p in [Vector3(24.8, 0, -120), Vector3(24.8, 0, 80)]:
		Geo.add(self, Geo.cyl(0.1, 0.12, 6, 6), Geo.mat(0xdddddd, 0.6, 0.4), p + Vector3(0, 3, 0))
		var s := Node3D.new(); s.position = p + Vector3(0, 5.8, 0); add_child(s)
		var cone := Geo.add(s, Geo.cyl(0.25, 0.55, 3, 10), Geo.mat(0xff7a1a, 0, 0.7), Vector3(0, 0, -1.5), Vector3(PI / 2, 0, 0))
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if sock == null: sock = s
		else: spin.append([s, 0.0])
	# parked cars in the car park
	var cols := [Color("#e9ecef"), Color("#111317"), Color("#9aa1a8"), Color("#55595e"), Color("#1f2f4f"), Color("#8c1c1c"), Color("#2a3d33"), Color("#b8a98c")]
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.mesh = main.traffic._car_mesh("car")
	var spots: Array = []
	var rng := RandomNumberGenerator.new(); rng.seed = 41
	for row in range(4):
		for i in range(6):
			if i < 4 and rng.randf() < 0.82: spots.append(Transform3D(Basis(Vector3.UP, PI if row % 2 == 0 else 0.0), Vector3(-27 + i * 3.2, 0.02, 38 + row * 9 + (row / 2) * 22)))
	mm.instance_count = spots.size()
	for i in range(spots.size()):
		mm.set_instance_transform(i, spots[i]); mm.set_instance_color(i, cols[rng.randi() % cols.size()])
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; add_child(mi)

# ---------- vehicles ----------
func _vehicle(kind: String) -> Node3D:
	var n := Node3D.new()
	var dark := Geo.mat(0x14171c, 0.6, 0.3)
	var wheel := Geo.cyl(0.32, 0.32, 0.25, 10)
	var L := 3.0; var W := 1.7
	match kind:
		"tug":
			Geo.add(n, Geo.box(1.6, 0.8, 2.6), Geo.mat(0xf0c419, 0.3, 0.5), Vector3(0, 0.7, 0))
			Geo.add(n, Geo.box(1.3, 0.7, 1.0), dark, Vector3(0, 1.4, -0.5))
			Geo.add(n, Geo.box(0.3, 0.2, 0.3), Geo.mat(0xff8a1a, 0, 0.4, 5), Vector3(0, 1.85, -0.5), Vector3.ZERO, false)
			L = 2.6; W = 1.6
		"cart":
			Geo.add(n, Geo.box(1.5, 0.12, 2.4), Geo.mat(0x6b737e, 0.6, 0.5), Vector3(0, 0.55, 0))
			var bag_cols := [0x2e5c9e, 0xb3261e, 0x2a6b3d, 0x5a4636, 0xd9a21e]
			for i in range(4): Geo.add(n, Geo.box(0.55, 0.4, 0.75), Geo.mat(bag_cols[i % 5], 0.1, 0.7), Vector3(-0.35 + (i % 2) * 0.7, 0.82, -0.5 + int(i / 2) * 1.0))
			L = 2.4; W = 1.5
		"fuel":
			Geo.add(n, Geo.box(2.2, 1.8, 2.0), Geo.mat(0xe7e9ec, 0.3, 0.5), Vector3(0, 1.3, 2.6))
			Geo.add(n, Geo.box(1.9, 0.6, 1.4), dark, Vector3(0, 1.8, 3.1))
			var tank := Geo.cyl(1.05, 1.05, 4.4, 16)
			Geo.add(n, tank, Geo.mat(0xf2f3f5, 0.6, 0.3), Vector3(0, 1.55, -0.9), Vector3(PI / 2, 0, 0))
			Geo.add(n, Geo.box(2.3, 0.18, 4.6), Geo.mat(0xc23b3b, 0.3, 0.5), Vector3(0, 0.6, -0.9))
			L = 7.0; W = 2.3
		"catering":
			Geo.add(n, Geo.box(2.2, 1.6, 2.0), Geo.mat(0xe7e9ec, 0.3, 0.5), Vector3(0, 1.2, 2.4))
			Geo.add(n, Geo.box(1.9, 0.6, 1.4), dark, Vector3(0, 1.7, 2.9))
			Geo.add(n, Geo.box(2.3, 0.3, 4.4), dark, Vector3(0, 0.6, -0.8))
			var box := Node3D.new(); box.name = "Box"; box.position = Vector3(0, 0.75, -0.8); n.add_child(box)
			Geo.add(box, Geo.box(2.3, 2.4, 4.2), Geo.mat(0xf5f6f8, 0.1, 0.6), Vector3(0, 1.2, 0))
			Geo.add(box, Geo.box(2.32, 0.4, 4.22), Geo.mat(0x2e7dd8, 0.3, 0.5), Vector3(0, 0.6, 0))
			L = 6.6; W = 2.3
		"follow":
			Geo.add(n, Geo.box(1.7, 0.7, 3.8), Geo.mat(0xf0c419, 0.4, 0.4), Vector3(0, 0.75, 0))
			Geo.add(n, Geo.box(1.5, 0.6, 1.8), dark, Vector3(0, 1.4, -0.3))
			Geo.add(n, Geo.box(1.4, 0.5, 0.1), Geo.mat(0x111111, 0, 0.5, 0.0), Vector3(0, 2.0, -0.3))
			var f := _sign("FOLLOW ME", Color("#ffd75e"), 40, 0.006)
			f.position = Vector3(0, 2.0, -0.23); n.add_child(f)
			for k in [-0.5, 0.5]: blink.append([Geo.add(n, Geo.sphere(0.12, 8), Geo.mat(0xff8a1a, 0, 0.4, 6), Vector3(k, 1.78, -0.3), Vector3.ZERO, false), 0.7, 0.35 if k > 0 else 0.0])
			L = 3.8
		"bus":
			Geo.add(n, Geo.box(2.5, 2.6, 11), Geo.mat(0x2e7dd8, 0.3, 0.4), Vector3(0, 1.7, 0))
			Geo.add(n, Geo.box(2.54, 1.0, 10.2), Geo.mat(0x0c1218, 0.8, 0.1), Vector3(0, 2.2, 0))
			Geo.add(n, Geo.box(2.56, 0.2, 11.02), Geo.mat(0xffffff, 0.1, 0.5), Vector3(0, 0.7, 0))
			L = 11.0; W = 2.5
		"fire":
			Geo.add(n, Geo.box(2.5, 2.2, 8), Geo.mat(0xc8231c, 0.4, 0.35), Vector3(0, 1.6, 0))
			Geo.add(n, Geo.box(2.3, 0.8, 1.6), dark, Vector3(0, 2.2, 3.3))
			Geo.add(n, Geo.box(0.6, 0.6, 2), Geo.mat(0xdddddd, 0.7, 0.4), Vector3(0, 2.9, -0.5))
			L = 8.0; W = 2.5
	for x in [-L / 2 + 0.6, L / 2 - 0.6]:
		for sd in [-1, 1]: Geo.add(n, wheel, dark, Vector3(sd * W / 2, 0.32, x), Vector3(0, 0, PI / 2))
	return n

## Rounds the corners of a path (Chaikin), so whatever follows it turns smoothly.
static func smooth_path(pts: Array, closed: bool, passes := 3, corner := 5.0) -> PackedVector3Array:
	var raw: Array = []
	for p in pts: raw.append(Vector3(p.x, 0, p.y) if p is Vector2 else p)
	# long straight stretches get a point near each end, so the rounding stays at the corners
	var cur: Array = []
	var n0 := raw.size()
	for i in range(n0 if closed else n0 - 1):
		var a: Vector3 = raw[i]; var b: Vector3 = raw[(i + 1) % n0]
		cur.append(a)
		var L := a.distance_to(b)
		if L > corner * 2.5:
			cur.append(a.lerp(b, corner / L)); cur.append(a.lerp(b, 1.0 - corner / L))
	if not closed: cur.append(raw[n0 - 1])
	for k in range(passes):
		var out: Array = []
		var n := cur.size()
		if not closed: out.append(cur[0])
		for i in range(n if closed else n - 1):
			var a: Vector3 = cur[i]; var b: Vector3 = cur[(i + 1) % n]
			out.append(a.lerp(b, 0.25)); out.append(a.lerp(b, 0.75))
		if not closed: out.append(cur[n - 1])
		cur = out
	var res := PackedVector3Array(cur)
	if closed: res.append(cur[0])
	return res

static func path_len(p: PackedVector3Array) -> PackedFloat32Array:
	var acc := PackedFloat32Array([0.0])
	for i in range(1, p.size()): acc.append(acc[i - 1] + p[i - 1].distance_to(p[i]))
	return acc

## Point and direction at distance s along a path.
static func at(p: PackedVector3Array, acc: PackedFloat32Array, s: float) -> Array:
	s = clampf(s, 0.0, acc[acc.size() - 1])
	var lo := 0; var hi := acc.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if acc[mid] <= s: lo = mid
		else: hi = mid
	var d := maxf(0.0001, acc[hi] - acc[lo])
	var pos := p[lo].lerp(p[hi], (s - acc[lo]) / d)
	return [pos, (p[hi] - p[lo]).normalized()]

# ---------- ground vehicles: they keep to their lanes and stop for anything in front of them ----------
## A vehicle (with trailers) going round a closed loop of lanes, forever.
func _loop(kind: String, pts: Array, speed: float, start: float, trailer := "", n_trail := 0) -> Node3D:
	var path := smooth_path(pts, true)
	var acc := path_len(path)
	var v := _vehicle(kind); add_child(v)
	var m := {"node": v, "path": path, "acc": acc, "len": acc[acc.size() - 1], "vmax": speed, "v": 0.0, "s": fmod(start * speed, acc[acc.size() - 1]), "r": 2.2 if kind in ["tug", "follow"] else 3.4, "trail": []}
	for k in range(n_trail):
		var c := _vehicle(trailer); add_child(c)
		m.trail.append(c)
	movers.append(m)
	return v

## Everything a vehicle must not drive into: the planes (nose, tail, body and wings) and the other vehicles.
func _obstacles() -> Array:
	var out: Array = []
	for pl in planes:
		var n: Node3D = pl.node
		if not n.visible or n.position.y > 3.0: continue
		var b := Basis(Vector3.UP, n.rotation.y)
		for c in [[Vector3(0, 0, 5.6), 1.8], [Vector3(0, 0, 1), 2.1], [Vector3(0, 0, -5.4), 2.0], [Vector3(5.0, 0, 0.6), 1.8], [Vector3(-5.0, 0, 0.6), 1.8], [Vector3(2.5, 0, 0.9), 1.8], [Vector3(-2.5, 0, 0.9), 1.8]]:
			out.append([n.position + b * (c[0] as Vector3), float(c[1]), pl])
		var tug: Node3D = pl.tug
		out.append([tug.position, 1.3, tug])
	for m in movers:
		out.append([(m.node as Node3D).position, 1.5, m])
		for c in m.trail: out.append([(c as Node3D).position, 1.2, m])
	return out

func _step_movers(dt: float) -> void:
	var obs := _obstacles()
	for m in movers:
		var n: Node3D = m.node
		var a: Array = at(m.path, m.acc, m.s)
		var dir: Vector3 = a[1]
		# look ahead: is anything in the way within the braking distance?
		var look: float = 2.0 + float(m.v) * 1.0 + float(m.r) * 0.5
		var blocked := false
		var mi := movers.find(m)
		for o in obs:
			if is_same(o[2], m): continue
			var d: Vector3 = (o[0] as Vector3) - n.position; d.y = 0
			var ahead := d.dot(dir)
			if ahead <= 0.0 or ahead > look + float(o[1]): continue
			var side := absf(d.cross(dir).y)
			if side >= float(o[1]) + 1.15: continue
			# where two lanes cross, the vehicle listed first goes first; one behind another always waits
			if o[2] is Dictionary and (o[2] as Dictionary).has("trail"):
				var oi := movers.find(o[2])
				var odir: Vector3 = at((o[2] as Dictionary).path, (o[2] as Dictionary).acc, (o[2] as Dictionary).s)[1]
				if oi > mi and odir.dot(dir) < 0.5: continue
			blocked = true
			if OS.get_environment("AP_DEBUG") != "" and float(m.get("stuck", 0.0)) > 15.0 and Engine.get_process_frames() % 60 == 0:
				print("AP mover ", mi, " at ", n.position, " blocked by ", (o[0] as Vector3), " r=", o[1], " ", (o[2] as Object).get_class() if o[2] is Object else ("mover %d" % movers.find(o[2]) if (o[2] as Dictionary).has("trail") else "plane"))
			break
		# never stuck for good: after a long wait it creeps on (two vehicles waiting for each other)
		m["stuck"] = float(m.get("stuck", 0.0)) + dt if blocked else 0.0
		if float(m.stuck) > 18.0: blocked = false
		if float(m.stuck) > 22.0: m.stuck = 0.0
		m["max_stuck"] = maxf(float(m.get("max_stuck", 0.0)), float(m.stuck))
		var target: float = 0.0 if blocked else float(m.vmax)
		m.v = move_toward(float(m.v), target, (6.0 if blocked else 1.6) * dt)
		m.s = fmod(float(m.s) + float(m.v) * dt, float(m.len))
		a = at(m.path, m.acc, m.s)
		n.position = a[0]
		var yaw := atan2((a[1] as Vector3).x, (a[1] as Vector3).z)
		n.rotation.y = lerp_angle(n.rotation.y, yaw, minf(1.0, dt * 5.0))
		# the trailers follow the same lane, one behind the other
		var lag := 3.0
		for c in m.trail:
			var sc := fposmod(float(m.s) - lag, float(m.len))
			var ac: Array = at(m.path, m.acc, sc)
			(c as Node3D).position = ac[0]
			(c as Node3D).rotation.y = lerp_angle((c as Node3D).rotation.y, atan2((ac[1] as Vector3).x, (ac[1] as Vector3).z), minf(1.0, dt * 5.0))
			lag += 2.8

# ---------- planes: push back, taxi, take off, fly away, come back, land, taxi in, park ----------
## A plane's day as moves along rounded paths. Each move speeds up and slows down smoothly (no jumps in
## speed), the nose follows the path (backwards when pushed back). Same clock on every screen.
func _move(pts: Array, v0: float, vmax: float, v1: float, acc: float, reverse := false) -> Dictionary:
	var path := smooth_path(pts, false)
	var ac := path_len(path)
	var L: float = ac[ac.size() - 1]
	var vm := vmax
	var d1 := (vm * vm - v0 * v0) / (2.0 * acc); var d3 := (vm * vm - v1 * v1) / (2.0 * acc)
	if d1 + d3 > L:
		vm = sqrt(maxf(0.0, (2.0 * acc * L + v0 * v0 + v1 * v1) / 2.0))
		d1 = (vm * vm - v0 * v0) / (2.0 * acc); d3 = (vm * vm - v1 * v1) / (2.0 * acc)
	var t1 := (vm - v0) / acc; var t3 := (vm - v1) / acc; var t2 := (L - d1 - d3) / maxf(vm, 0.01)
	return {"kind": "move", "path": path, "acc": ac, "L": L, "v0": v0, "vm": vm, "v1": v1, "a": acc, "t1": t1, "t2": t2, "t3": t3, "d1": d1, "dur": t1 + t2 + t3, "rev": reverse}

func _dist(m: Dictionary, t: float) -> float:
	var a: float = m.a
	if t < m.t1: return m.v0 * t + 0.5 * a * t * t
	t -= m.t1
	if t < m.t2: return m.d1 + m.vm * t
	t -= m.t2
	return m.d1 + m.vm * m.t2 + m.vm * t - 0.5 * a * t * t

func _route(gz: float, total: float) -> Array:
	var segs: Array = []
	var V2 := func(x, z): return Vector3(x, 0, z)
	segs.append({"kind": "hold", "dur": 20.0, "pos": V2.call(STAND_X, gz), "yaw": -PI / 2})
	# pushed back by the tug, tail first, turning so the nose ends up facing south
	segs.append(_move([V2.call(STAND_X, gz), V2.call(10, gz), V2.call(15, gz - 2), V2.call(17.6, gz - 6), V2.call(TWY_X, gz - 11)], 0.0, 1.6, 0.0, 0.35, true))
	segs.append({"kind": "hold", "dur": 7.0})
	# taxi south to the runway's end and line up facing north
	segs.append(_move([V2.call(TWY_X, gz - 11), V2.call(TWY_X, 86), V2.call(TWY_X + 1.5, 94), V2.call(24, 99.5), V2.call(30, 101), V2.call(34.2, 99), V2.call(RWY_X, 94), V2.call(RWY_X, 92)], 0.0, 7.0, 0.0, 0.7))
	segs.append({"kind": "hold", "dur": 5.0})
	# take-off: speeding up along the runway, lifting off, climbing away to the north
	segs.append(_move([Vector3(RWY_X, 0, 92), Vector3(RWY_X, 0, -20), Vector3(RWY_X, 0.5, -45), Vector3(RWY_X, 9, -110), Vector3(RWY_X, 45, -320), Vector3(RWY_X, 150, -900), Vector3(RWY_X, 210, -1500)], 0.0, 75.0, 75.0, 3.0))
	segs.append({"kind": "hide", "dur": 12.0})
	# back from the south: a long straight approach, touchdown, braking
	segs.append(_move([Vector3(RWY_X, 160, 1600), Vector3(RWY_X, 60, 620), Vector3(RWY_X, 14, 220), Vector3(RWY_X, 3, 120), Vector3(RWY_X, 0, 86), Vector3(RWY_X, 0, 80)], 60.0, 60.0, 30.0, 1.2))
	segs.append(_move([Vector3(RWY_X, 0, 80), Vector3(RWY_X, 0, -14)], 30.0, 30.0, 7.0, 4.6))
	# off the runway and to the gate, nose in
	var tin: Array = [V2.call(RWY_X, -14), V2.call(34.2, -24), V2.call(30, -29.5), V2.call(24, -30.6), V2.call(20, -30)]
	if gz > -40.0:
		tin.append_array([V2.call(15, -28.5), V2.call(10, gz - 0.5), V2.call(STAND_X + 3, gz), V2.call(STAND_X, gz)])
	else:
		tin.append_array([V2.call(TWY_X, -36), V2.call(TWY_X, gz + 12), V2.call(17, gz + 5), V2.call(13, gz + 0.8), V2.call(8, gz), V2.call(STAND_X, gz)])
	segs.append(_move(tin, 7.0, 7.0, 0.0, 0.7))
	# resting at the gate until the day starts over
	var used := 0.0
	for sg in segs: used += float(sg.dur)
	segs.append({"kind": "hold", "dur": maxf(5.0, total - used)})
	# when each move starts, and the heading a hold keeps
	var t := 0.0; var last_yaw := -PI / 2; var last_pos: Vector3 = segs[0].pos
	for sg in segs:
		sg["t0"] = t; t += float(sg.dur)
		if sg.kind == "move":
			var e: Array = at(sg.path, sg.acc, sg.L)
			last_pos = e[0]; var d: Vector3 = e[1]
			last_yaw = atan2(d.x, d.z) + (PI if sg.rev else 0.0)
		elif sg.kind == "hold" and not sg.has("pos"):
			sg["pos"] = last_pos; sg["yaw"] = last_yaw
		elif sg.kind == "hold":
			last_pos = sg.pos; last_yaw = sg.yaw
	return segs

func _cycle_of(segs: Array) -> float:
	var t := 0.0
	for sg in segs: t += float(sg.dur)
	return t

## Where the plane is at time t of its day: [position, heading, pitch, hidden, segment index, distance].
func _sample(segs: Array, t: float) -> Array:
	for i in range(segs.size()):
		var sg: Dictionary = segs[i]
		if t > float(sg.t0) + float(sg.dur) and i < segs.size() - 1: continue
		var lt := t - float(sg.t0)
		if sg.kind == "hide": return [Vector3(RWY_X, 300, 2000), 0.0, 0.0, true, i, 0.0]
		if sg.kind == "hold":
			# the hold before the moves keeps the previous move's last heading
			return [sg.pos, float(sg.yaw), 0.0, false, i, 0.0]
		var s := _dist(sg, clampf(lt, 0.0, float(sg.dur)))
		var a: Array = at(sg.path, sg.acc, s)
		var b: Array = at(sg.path, sg.acc, s + 4.0)
		var pos: Vector3 = a[0]
		var d: Vector3 = (b[0] as Vector3) - pos
		if d.length() < 0.01: d = a[1]
		var yaw := atan2(d.x, d.z) + (PI if sg.rev else 0.0)
		var pitch := atan2(d.y, Vector2(d.x, d.z).length())
		if pos.y < 0.3 and pitch < 0.0: pitch = 0.0
		return [pos, yaw, pitch, absf(pos.z) > 1300.0, i, s]
	return [Vector3(STAND_X, 0, GATES[0]), -PI / 2, 0.0, false, 0, 0.0]

const PLANE_CYCLE := 240.0
func _planes() -> void:
	var tails := [Color("#7b55d6"), Color("#2f6fd0"), Color("#1f9e8a"), Color("#d8a23a")]
	for i in range(2):
		var g: float = GATES[0] if i == 0 else GATES[2]
		var p := bld._plane(self, Vector3(STAND_X, 0, g), tails[i], 1.5)
		var segs := _route(g, PLANE_CYCLE)
		planes.append({"node": p, "segs": segs, "cycle": _cycle_of(segs), "off": 0.0 if i == 0 else 128.0, "gz": g})
		var tug := _vehicle("tug"); add_child(tug)
		planes[-1]["tug"] = tug
	# a third plane stays at the middle gate, being loaded
	var p3 := bld._plane(self, Vector3(STAND_X, 0, GATES[1]), tails[2], 1.5); p3.rotation.y = -PI / 2
	planes.append({"node": p3, "segs": [], "cycle": 1.0, "off": 0.0, "gz": GATES[1], "tug": _parked_tug(GATES[1])})

func _parked_tug(gz: float) -> Node3D:
	var t := _vehicle("tug"); add_child(t)
	t.position = Vector3(STAND_X - 8.2, 0, gz); t.rotation.y = PI / 2
	return t

func _step_planes(now: float, dt: float) -> void:
	for pl in planes:
		if (pl.segs as Array).is_empty(): continue
		var t := fposmod(now + float(pl.off), float(pl.cycle))
		var s: Array = _sample(pl.segs, t)
		var n: Node3D = pl.node
		n.visible = not s[3]
		n.position = s[0]
		var yaw := float(s[1])
		n.rotation = Vector3(-float(s[2]), lerp_angle(n.rotation.y, yaw, minf(1.0, dt * 8.0)) if n.visible else yaw, 0)
		# the pushback tug: at the nose while pushing; then it drives back to the stand and waits there
		var tug: Node3D = pl.tug
		var gz: float = pl.gz
		var home := Vector3(STAND_X - 8.2, 0, gz)
		var seg: int = s[4]
		var nose := n.position + Vector3(sin(n.rotation.y), 0, cos(n.rotation.y)) * 8.2
		if seg <= 1:
			tug.position = nose; tug.rotation.y = n.rotation.y + PI
		elif seg == 2:
			# unhooked: back along the empty stand to its place by the terminal
			var k := smooth((t - float(pl.segs[2].t0)) / float(pl.segs[2].dur))
			var from: Vector3 = (pl.segs[1].path as PackedVector3Array)[-1] + Vector3(0, 0, 8.2)
			var mid := Vector3(10, 0, gz + 1.5)
			tug.position = from.lerp(mid, minf(1.0, k * 2.0)) if k < 0.5 else mid.lerp(home, (k - 0.5) * 2.0)
			tug.rotation.y = lerp_angle(tug.rotation.y, -PI / 2, minf(1.0, dt * 4.0))
		else:
			tug.position = home; tug.rotation.y = lerp_angle(tug.rotation.y, PI / 2, minf(1.0, dt * 3.0))

static func smooth(x: float) -> float:
	x = clampf(x, 0, 1); return x * x * (3.0 - 2.0 * x)

# ---------- people: passengers on the kerb, ground crew beside the planes, never under them ----------
func _people() -> void:
	var pm: ArrayMesh = main.traffic._person_mesh()
	crew = MultiMesh.new(); crew.transform_format = MultiMesh.TRANSFORM_3D; crew.use_colors = true; crew.use_custom_data = true; crew.mesh = pm
	var rng := RandomNumberGenerator.new(); rng.seed = 77
	var paths: Array = []
	for i in range(18 if not low else 6): paths.append({"pts": [Vector2(-33.0, -88 + rng.randf() * 4), Vector2(-33.0 + rng.randf() * 0.8, -14 - rng.randf() * 4)], "speed": 1.2 + rng.randf() * 0.5, "off": rng.randf() * 200, "col": Color.from_hsv(rng.randf(), 0.45, 0.75), "walk": 1.0})
	for i in range(8 if not low else 3):
		paths.append({"pts": [Vector2(-30 + rng.randf() * 3, 36 + rng.randf() * 60), Vector2(-28 + rng.randf() * 10, 0)], "speed": 1.1 + rng.randf() * 0.4, "off": rng.randf() * 200, "col": Color.from_hsv(rng.randf(), 0.4, 0.7), "walk": 1.0})
	for g in GATES:
		# ground crew beside the nose (in front of the wing, clear of the fuselage) and a marshaller standing
		for k in range(2 if not low else 1):
			paths.append({"pts": [Vector2(-1.8 + k, g + 3.4), Vector2(0.6 + k, g + 6.4)], "speed": 0.7 + rng.randf() * 0.3, "off": rng.randf() * 100, "col": Color("#ff7a1a"), "walk": 1.0})
		paths.append({"pts": [Vector2(STAND_X - 6.6, g + 4.6), Vector2(STAND_X - 6.6, g + 4.6)], "speed": 0.0, "off": 0.0, "col": Color("#ff7a1a"), "walk": 0.0, "yaw": PI / 2})
	for k in range(4): paths.append({"pts": [Vector2(-2 + k * 1.2, -142), Vector2(3 + k, -116)], "speed": 0.8, "off": k * 13.0, "col": Color("#2e7dd8"), "walk": 1.0})
	crew.instance_count = paths.size()
	for i in range(paths.size()):
		crew.set_instance_color(i, paths[i].col)
		var pv := PackedVector2Array()
		for q in paths[i].pts: pv.append(q)
		paths[i]["pv"] = pv; paths[i]["len"] = pv[0].distance_to(pv[1]); paths[i]["skin"] = rng.randf()
	crew_paths = paths
	var mi := MultiMeshInstance3D.new(); mi.multimesh = crew; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(mi)

func _step_people(now: float) -> void:
	for i in range(crew_paths.size()):
		var c: Dictionary = crew_paths[i]
		var pv: PackedVector2Array = c.pv
		var L: float = c.len
		var pos := pv[0]; var yaw: float = c.get("yaw", 0.0); var walking: float = c.walk
		if L > 0.01 and c.speed > 0:
			var s := fmod(now * float(c.speed) + float(c.off), L * 2.0)
			var fwd := s < L
			var u := s / L if fwd else 2.0 - s / L
			pos = pv[0].lerp(pv[1], u)
			var d := (pv[1] - pv[0]) * (1.0 if fwd else -1.0)
			yaw = atan2(d.x, d.y)
		crew.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw), Vector3(pos.x, 0.08, pos.y)))
		crew.set_instance_custom_data(i, Color(fmod(float(c.off), 1.0), 0.5, walking, float(c.skin)))

# ---------- the departures board: the apps and their latest versions ----------
func _board_text() -> void:
	if board == null: return
	var lines := ["DEPARTURES                      "]
	var tags: Dictionary = main.feed.last_tags if main.get("feed") != null and main.feed != null else {}
	var i := 0
	for k in main.data.apps:
		var a: Dictionary = main.data.apps[k]
		var tag := str(tags.get(k, ""))
		lines.append("%s  %-16s %s" % ["%02d:%02d" % [(8 + i * 2) % 24, (i * 25) % 60], str(a.name).left(16), ("v" + tag.trim_prefix("v")) if tag != "" else "ON TIME"])
		i += 1
	board.text = "\n".join(lines)

# ---------- build and run ----------
func build() -> void:
	_ground()
	_terminal()
	_tower()
	_hangar()
	_service()
	_planes()
	# ground vehicles on their own lanes: the service road by the terminal (north on one side, south on
	# the other), the gaps between the stands (beside the wingtips, never under a wing) and the hangar apron.
	# They brake for anything in front of them: a plane, a tug, another vehicle.
	var N := -7.9; var S := -10.9
	_loop("tug", [Vector2(N, 20), Vector2(N, -38.4), Vector2(8, -38.4), Vector2(10, -40), Vector2(8, -41.6), Vector2(S, -41.6), Vector2(S, 20)], 4.0, 0.0, "cart", 3)
	_loop("fuel", [Vector2(N, 34), Vector2(N, -66.4), Vector2(8, -66.4), Vector2(10, -68), Vector2(8, -69.6), Vector2(S, -69.6), Vector2(S, 32), Vector2(-4, 43), Vector2(13, 41), Vector2(14, 33), Vector2(-2, 29)], 5.0, 20.0)
	if not low:
		_loop("catering", [Vector2(N, 0), Vector2(N, -96), Vector2(-6, -99.5), Vector2(4, -99.5), Vector2(6, -97.8), Vector2(4, -96), Vector2(S, -96), Vector2(S, 0)], 3.0, 0.0)
		_loop("follow", [Vector2(43.5, -140), Vector2(43.5, 100), Vector2(45, 102), Vector2(45, -142)], 7.0, 30.0)
		_loop("bus", [Vector2(-32.5, 100), Vector2(-32.5, 4), Vector2(-29, -1), Vector2(-17, -1), Vector2(-14, 4), Vector2(-14, 100)], 5.0, 0.0)
		_loop("tug", [Vector2(-4, -106), Vector2(-28, -106), Vector2(-28, -110), Vector2(-4, -110)], 3.0, 10.0)
		_people()
	Geo.cull_small(self)

func _process(dt: float) -> void:
	if not is_visible_in_tree(): return
	var now := _now()
	_step_planes(now, dt)
	_step_movers(dt)
	for m in movers:
		var n: Node3D = m.node
		if n.has_node("Box"): n.get_node("Box").position.y = 0.75 + maxf(0.0, sin(now * 0.3)) * 2.6
	for sp in spin:
		var node: Node3D = sp[0]
		if float(sp[1]) != 0.0: node.rotation.y = now * float(sp[1])
	if sock:
		var w := 0.6 + 0.25 * sin(now * 0.7)
		sock.rotation.y = w; sock.rotation.x = -0.08 * sin(now * 2.3)
		for sp in spin:
			if float(sp[1]) == 0.0: (sp[0] as Node3D).rotation.y = w
	for b in blink:
		var node: Node3D = b[0]
		node.visible = fmod(now + float(b[2]), float(b[1])) < float(b[1]) * 0.25
	if lift: lift.position.y = 0.4 + (sin(now * 0.4) * 0.5 + 0.5) * 5.0
	if crew: _step_people(now)
	if OS.get_environment("AP_DEBUG") != "" and Engine.get_process_frames() % 600 == 0:
		var st: Array = []
		for m in movers: st.append("%s:%.0f" % [(m.node as Node3D).get_child(0).name, float(m.get("max_stuck", 0.0))])
		print("AP stuck ", st)
	board_t -= dt
	if board_t <= 0: board_t = 20.0; _board_text()
