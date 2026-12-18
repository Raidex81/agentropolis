class_name Traffic
## Cars, buses, taxis and people. Cars keep to the right lane, follow each other at a safe
## distance, stop at red lights and drive into buildings; people walk on the pavements.
## All of them are MultiMesh instances: hundreds cost a handful of draw calls.

const RW := 1.6
const CAR_LEN := {"car": 3.6, "taxi": 3.6, "van": 3.9, "bus": 7.6}

var root: Node3D
var data: Dictionary
var world: World
var roads: Array = []      # {a: Vector2, b: Vector2, len, ends:[..], drive, axis}
var adj := {}              # node key -> [[road index, at_start]]
var cars: Array = []
var people: Array = []
var fleet := {}            # id -> {node, path:[Vector2], s, state, kind, to}
var mm_cars := {}          # model -> MultiMesh
var mm_people: MultiMesh
var rng := RandomNumberGenerator.new()
var t := 0.0

func _init(r: Node3D, d: Dictionary, w: World) -> void:
	root = r; data = d; world = w; rng.seed = 7
	for rd in d.roads:
		var pts: Array = rd.pts
		var a := Vector2(pts[0][0], pts[0][1]); var b := Vector2(pts[-1][0], pts[-1][1])
		var axis := 0 if absf(b.x - a.x) > absf(b.y - a.y) else 1
		var i := roads.size()
		roads.append({"a": a, "b": b, "len": a.distance_to(b), "ends": rd.ends, "drive": rd.drive, "axis": axis})
		for e in [0, 1]:
			var k: String = rd.ends[e]
			if not adj.has(k): adj[k] = []
			adj[k].append([i, e == 0])

func is_xing(k: String) -> bool: return k.begins_with("p:") and adj.has(k) and adj[k].size() >= 3

# ---------- models ----------
func _car_mesh(kind: String) -> ArrayMesh:
	var L := 7.6 if kind == "bus" else (3.9 if kind == "van" else 3.6)
	var H := 2.7 if kind == "bus" else (1.75 if kind == "van" else 1.25)
	var W := 2.0 if kind == "bus" else 1.6
	var body := SurfaceTool.new(); body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark := SurfaceTool.new(); dark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lamps := SurfaceTool.new(); lamps.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tail := SurfaceTool.new(); tail.begin(Mesh.PRIMITIVE_TRIANGLES)
	# body along +z (forward), cabin and windows
	if kind == "bus":
		body.append_from(Geo.box(W, H - 0.4, L), 0, Transform3D(Basis(), Vector3(0, 0.4 + (H - 0.4) / 2, 0)))
		dark.append_from(Geo.box(W + 0.04, 0.8, L - 1.0), 0, Transform3D(Basis(), Vector3(0, H - 0.75, -0.2)))
	elif kind == "van":
		body.append_from(Geo.box(W, H - 0.35, L), 0, Transform3D(Basis(), Vector3(0, 0.35 + (H - 0.35) / 2, 0)))
		dark.append_from(Geo.box(W * 0.9, 0.5, 0.06), 0, Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(0, H - 0.4, L / 2 - 0.05)))
		dark.append_from(Geo.box(W + 0.03, 0.45, 1.0), 0, Transform3D(Basis(), Vector3(0, H - 0.45, L / 2 - 0.9)))
	else:
		body.append_from(Geo.box(W, 0.55, L), 0, Transform3D(Basis(), Vector3(0, 0.55, 0)))
		body.append_from(Geo.box(W * 0.9, 0.08, L * 0.42), 0, Transform3D(Basis(), Vector3(0, H, -0.25)))
		dark.append_from(Geo.box(W * 0.88, H - 0.85, L * 0.5), 0, Transform3D(Basis(), Vector3(0, 0.82 + (H - 0.85) / 2, -0.2)))
	for x in ([L / 2 - 1.3, -L / 2 + 1.5] if kind == "bus" else [L / 2 - 0.8, -L / 2 + 0.85]):
		for sd in [-1, 1]:
			dark.append_from(Geo.cyl(0.32, 0.32, 0.24, 12), 0, Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3(sd * (W / 2 - 0.05), 0.32, x)))
	lamps.append_from(Geo.box(W * 0.8, 0.1, 0.05), 0, Transform3D(Basis(), Vector3(0, 0.62, L / 2 + 0.02)))
	tail.append_from(Geo.box(W * 0.85, 0.1, 0.05), 0, Transform3D(Basis(), Vector3(0, 0.72, -L / 2 - 0.02)))
	if kind == "taxi":
		body.append_from(Geo.box(0.6, 0.2, 0.3), 0, Transform3D(Basis(), Vector3(0, H + 0.12, -0.3)))
	var m := body.commit()
	dark.commit(m); lamps.commit(m); tail.commit(m)
	var paint := StandardMaterial3D.new(); paint.vertex_color_use_as_albedo = true; paint.metallic = 0.55; paint.roughness = 0.3
	paint.clearcoat_enabled = true; paint.clearcoat = 1.0; paint.clearcoat_roughness = 0.1
	m.surface_set_material(0, paint)
	m.surface_set_material(1, Geo.mat(0x0c0f13, 0.8, 0.12))
	m.surface_set_material(2, Geo.mat(0xffffff, 0, 0.5, 6.0, 0xeaf6ff))
	m.surface_set_material(3, Geo.mat(0xff2a3a, 0, 0.5, 4.0, 0xff2a3a))
	return m

## Appends a primitive to st as one body part (UV2.x = part, UV2.y = sub-part) for the walking shader.
static func _part(st: SurfaceTool, mesh: Mesh, xf: Transform3D, part: int, sub := 0) -> void:
	var arr := mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var nb := xf.basis.inverse().transposed()
	for i in idx:
		st.set_normal((nb * ns[i]).normalized()); st.set_uv2(Vector2(part, sub)); st.add_vertex(xf * vs[i])

func _person_mesh() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var T := func(p: Vector3, s := Vector3.ONE, rx := 0.0, rz := 0.0) -> Transform3D:
		return Transform3D(Basis.from_euler(Vector3(rx, 0, rz)).scaled(s), p)
	var sph := func(r: float, seg := 10) -> SphereMesh: return Geo.sphere(r, seg)
	# legs (1 left, 2 right): thigh, shin, shoe
	for k in [[1, 0.09], [2, -0.09]]:
		_part(st, Geo.cyl(0.072, 0.06, 0.45, 8), T.call(Vector3(k[1], 0.715, 0)), k[0])
		_part(st, sph.call(0.062, 8), T.call(Vector3(k[1], 0.5, 0)), k[0])
		_part(st, Geo.cyl(0.058, 0.045, 0.43, 8), T.call(Vector3(k[1], 0.285, 0)), k[0])
		_part(st, Geo.box(0.1, 0.08, 0.26), T.call(Vector3(k[1], 0.04, 0.05)), k[0], 1)
	# body: hips, torso, shoulders, belt
	_part(st, Geo.cyl(0.15, 0.155, 0.18, 12), T.call(Vector3(0, 0.98, 0), Vector3(1, 1, 0.72)), 0)
	_part(st, Geo.cyl(0.19, 0.155, 0.5, 14), T.call(Vector3(0, 1.22, 0), Vector3(1, 1, 0.62)), 0)
	_part(st, Geo.cyl(0.158, 0.158, 0.04, 12), T.call(Vector3(0, 1.0, 0), Vector3(1, 1, 0.75)), 0, 1)
	for sd in [-1, 1]: _part(st, sph.call(0.075, 10), T.call(Vector3(0.2 * sd, 1.41, 0)), 0)
	# arms (3 left, 4 right): upper arm, forearm (sleeve), hand
	for k in [[3, 0.215], [4, -0.215]]:
		_part(st, Geo.cyl(0.05, 0.043, 0.29, 8), T.call(Vector3(k[1], 1.28, 0), Vector3.ONE, 0.0, -signf(k[1]) * 0.06), k[0])
		_part(st, Geo.cyl(0.042, 0.034, 0.27, 8), T.call(Vector3(k[1] * 1.04, 1.0, 0.0)), k[0])
		_part(st, sph.call(0.045, 8), T.call(Vector3(k[1] * 1.05, 0.84, 0.0), Vector3(0.8, 1.1, 0.7)), k[0], 1)
	# neck, head, hair
	_part(st, Geo.cyl(0.045, 0.05, 0.1, 8), T.call(Vector3(0, 1.5, 0)), 5)
	_part(st, sph.call(0.105, 14), T.call(Vector3(0, 1.66, 0.005), Vector3(0.92, 1.12, 1.0)), 5)
	_part(st, Geo.box(0.035, 0.03, 0.02), T.call(Vector3(0, 1.64, 0.105)), 5)
	var cap := SphereMesh.new(); cap.radius = 0.114; cap.height = 0.114; cap.is_hemisphere = true; cap.radial_segments = 14; cap.rings = 5
	_part(st, cap, T.call(Vector3(0, 1.675, -0.012), Vector3(0.96, 1.05, 1.04), -0.3), 6)
	var m := st.commit()
	var sm := ShaderMaterial.new(); sm.shader = preload("res://shaders/person.gdshader")
	m.surface_set_material(0, sm)
	return m

func build(n_cars: int, n_people: int) -> void:
	var kinds := {"car": 0, "taxi": 0, "van": 0, "bus": 0}
	var plan: Array = []
	for i in range(n_cars):
		var q := rng.randf()
		var k := "bus" if q < 0.08 else ("taxi" if q < 0.2 else ("van" if q < 0.32 else "car"))
		plan.append(k); kinds[k] += 1
	for k in kinds:
		if kinds[k] == 0: continue
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.mesh = _car_mesh(k); mm.instance_count = kinds[k]
		var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; root.add_child(mi)
		mm_cars[k] = mm
	var idx := {"car": 0, "taxi": 0, "van": 0, "bus": 0}
	var cols := [Color("#e9ecef"), Color("#111317"), Color("#9aa1a8"), Color("#55595e"), Color("#1f2f4f"), Color("#8c1c1c"), Color("#2a3d33"), Color("#b8a98c")]
	var street: Array = []
	for i in range(roads.size()):
		if not roads[i].drive: street.append(i)
	for k in plan:
		var c: Color = Color("#f2c14e") if k == "taxi" else (Color("#dfe3e6") if k == "bus" else cols[rng.randi() % cols.size()])
		var ri: int = street[rng.randi() % street.size()]
		var car := {"kind": k, "i": idx[k], "r": ri, "s": rng.randf() * roads[ri].len, "dir": 1 if rng.randf() < 0.5 else -1,
			"v": (4.5 + rng.randf()) if k == "bus" else (6 + rng.randf() * 3.5), "cur": 0.0, "inside": 0.0, "pos": Vector3.ZERO, "yaw": 0.0, "snap": true}
		mm_cars[k].set_instance_color(idx[k], c)
		idx[k] += 1
		cars.append(car)
	mm_people = MultiMesh.new(); mm_people.transform_format = MultiMesh.TRANSFORM_3D; mm_people.use_colors = true; mm_people.use_custom_data = true; mm_people.mesh = _person_mesh(); mm_people.instance_count = n_people
	var mp := MultiMeshInstance3D.new(); mp.multimesh = mm_people; mp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; root.add_child(mp)
	var tops := [Color("#1f2a3d"), Color("#16171a"), Color("#5a5e66"), Color("#d9d9d6"), Color("#b59f80"), Color("#4f5338"), Color("#5a2228"), Color("#3d5170"), Color("#8a6a48"), Color("#a33b32")]
	for i in range(n_people):
		var ri: int = street[rng.randi() % street.size()]
		people.append({"r": ri, "s": rng.randf() * roads[ri].len, "dir": 1 if rng.randf() < 0.5 else -1, "side": 1 if rng.randf() < 0.5 else -1,
			"v": 1.1 + rng.randf() * 0.5, "ph": rng.randf() * TAU, "stop": 0.0, "next": 5 + rng.randf() * 25, "pos": Vector3.ZERO, "yaw": 0.0, "snap": true})
		mm_people.set_instance_color(i, tops[rng.randi() % tops.size()])
		people[i]["skin"] = pow(rng.randf(), 1.6)

# ---------- lights ----------
func light_go(xing_key: String, axis: int) -> bool:
	var off := float(hash(xing_key) % 16)
	var ph := fmod(t + off, 16.0)
	return ph < 7.0 if axis == 0 else (ph >= 8.0 and ph < 15.0)

func update_lights() -> void:
	for l in world.tlights:
		var k := "p:%d:%d" % [int(l.x), int(l.z)]
		var ph := fmod(t + float(hash(k) % 16), 16.0)
		var go := (ph < 7.0) if l.axis == 0 else (ph >= 8.0 and ph < 15.0)
		var amber := (ph >= 7.0 and ph < 8.0) if l.axis == 0 else (ph >= 15.0)
		l.mat.albedo_color = Color(1, 0.7, 0.1) if amber else (Color(0.17, 1, 0.53) if go else Color(1, 0.18, 0.15))

# ---------- moving ----------
func _point(ri: int, s: float, dir: int, off: float) -> Array:
	var r: Dictionary = roads[ri]
	var a: Vector2 = r.a; var b: Vector2 = r.b
	var d := (b - a) / maxf(0.001, r.len)
	var p := a + d * clampf(s, 0.0, r.len)
	var f := d * dir
	var right := Vector2(-f.y, f.x)
	var q := p + right * off
	return [Vector3(q.x, 0, q.y), atan2(f.x, f.y)]

func _next_road(ri: int, dir: int, walker := false) -> Array:
	var r: Dictionary = roads[ri]
	var node: String = r.ends[1 if dir > 0 else 0]
	var here: Vector2 = r.b if dir > 0 else r.a
	var fwd: Vector2 = ((r.b - r.a) * dir).normalized()
	var opts: Array = []
	for o in adj.get(node, []):
		if o[0] == ri: continue
		if walker and roads[o[0]].drive: continue
		opts.append(o)
	if opts.is_empty():
		return [ri, -dir, node]
	var straight: Array = []
	for o in opts:
		var rr: Dictionary = roads[o[0]]
		var od: Vector2 = (rr.b - rr.a).normalized() * (1 if o[1] else -1)
		if od.dot(fwd) > 0.9: straight.append(o)
	var pick: Array = straight[0] if (straight.size() > 0 and rng.randf() < 0.55) else opts[rng.randi() % opts.size()]
	return [pick[0], 1 if pick[1] else -1, node]

func step(dt: float) -> void:
	t += dt
	update_lights()
	# cars
	var by_road := {}
	for c in cars:
		if c.inside > 0: continue
		var key := "%d|%d" % [c.r, c.dir]
		if not by_road.has(key): by_road[key] = []
		by_road[key].append(c)
	var counters := {}
	for c in cars:
		var mm: MultiMesh = mm_cars[c.kind]
		if c.inside > 0:
			c.inside -= dt
			if c.inside <= 0:
				c.dir = -c.dir; c.s = roads[c.r].len if c.dir < 0 else 0.0; c.snap = true
			else:
				mm.set_instance_transform(c.i, Transform3D(Basis().scaled(Vector3.ONE * 0.001), c.pos))
				continue
		var r: Dictionary = roads[c.r]
		var rem: float = r.len - c.s if c.dir > 0 else c.s
		var target: float = c.v
		# anything ahead in this lane (on this road or the next), keeping a gap that depends on both lengths
		var f := Vector2(sin(c.yaw), cos(c.yaw))
		var my_len: float = CAR_LEN[c.kind]
		for o in cars:
			if is_same(o, c) or o.inside > 0: continue
			var d := Vector2(o.pos.x - c.pos.x, o.pos.z - c.pos.z)
			var ahead := d.dot(f)
			if ahead <= 0.0 or ahead > 18.0: continue
			var lat := absf(d.x * f.y - d.y * f.x)
			if lat > 1.45: continue
			var fo := Vector2(sin(o.yaw), cos(o.yaw))
			var gap: float = ahead - (my_len + CAR_LEN[o.kind]) * 0.5
			if fo.dot(f) > 0.3 or (ahead < 7.0 and c.i + hash(c.kind) > o.i + hash(o.kind)):
				target = minf(target, maxf(0.0, (gap - 1.4) * 1.4))
		# red light ahead
		var node: String = r.ends[1 if c.dir > 0 else 0]
		if not r.drive and is_xing(node) and rem < 12.0 and rem > RW + 1.6 and not light_go(node, r.axis):
			target = minf(target, maxf(0.0, (rem - (RW + 2.6)) * 1.5))
		if r.drive and rem < 7: target = minf(target, 2.5 + rem * 0.4)
		c.cur = move_toward(c.cur, target, dt * (6.0 if target < c.cur else 2.5))
		c.s += c.cur * dt * c.dir
		if (c.dir > 0 and c.s >= r.len) or (c.dir < 0 and c.s <= 0):
			var nx := _next_road(c.r, c.dir)
			if not String(nx[2]).begins_with("p:") or nx[0] == c.r and nx[1] == -c.dir and r.drive:
				# into the building: stay a while, then come back out
				c.inside = 3.0 + rng.randf() * 8.0
				mm.set_instance_transform(c.i, Transform3D(Basis().scaled(Vector3.ONE * 0.001), c.pos))
				continue
			c.r = nx[0]; c.dir = nx[1]; c.s = 0.0 if c.dir > 0 else roads[c.r].len
		var lane := 0.85 if c.kind == "bus" else 0.8
		var pt := _point(c.r, c.s, c.dir, lane)
		var p: Vector3 = pt[0]
		if c.snap:
			c.pos = p; c.yaw = pt[1]; c.snap = false
		else:
			# round the corners: the car eases towards its lane and points where it is really going
			var before: Vector3 = c.pos
			c.pos = c.pos.lerp(p, minf(1.0, dt * 4.5))
			var mv: Vector3 = c.pos - before
			var head: float = atan2(mv.x, mv.z) if mv.length() > 0.02 else float(pt[1])
			c.yaw = lerp_angle(c.yaw, head, minf(1.0, dt * 6.0))
		mm.set_instance_transform(c.i, Transform3D(Basis(Vector3.UP, c.yaw), c.pos + Vector3(0, 0.12, 0)))
	# people
	for i in range(people.size()):
		var w: Dictionary = people[i]
		if w.stop > 0:
			w.stop -= dt
		else:
			w.next -= dt
			if w.next <= 0:
				w.stop = 2 + rng.randf() * 5; w.next = 10 + rng.randf() * 30
			w.s += w.v * dt * w.dir
			var r2: Dictionary = roads[w.r]
			if (w.dir > 0 and w.s >= r2.len) or (w.dir < 0 and w.s <= 0):
				var nx := _next_road(w.r, w.dir, true)
				if nx[0] == w.r:
					w.dir = -w.dir
				else:
					w.r = nx[0]; w.dir = nx[1]; w.s = 0.0 if w.dir > 0 else roads[w.r].len
		var pt2 := _point(w.r, w.s, w.dir, (RW + 0.78) * w.side * w.dir)
		var p2: Vector3 = pt2[0]
		if w.snap:
			w.pos = p2; w.snap = false
		else:
			w.pos = w.pos.lerp(p2, minf(1.0, dt * 6.0))
		w.yaw = lerp_angle(w.yaw, pt2[1], minf(1.0, dt * 6.0))
		mm_people.set_instance_transform(i, Transform3D(Basis(Vector3.UP, w.yaw), w.pos + Vector3(0, 0.08, 0)))
		mm_people.set_instance_custom_data(i, Color(fmod(w.ph / TAU, 1.0), (w.v - 1.1) / 0.5, 0.0 if w.stop > 0 else 1.0, w.skin))
	_step_fleet(dt)

# ---------- vehicles on duty (fire trucks, agent vans) ----------
func _node_of(key: String) -> String:
	return key if adj.has(key) else ""

func route(from_key: String, to_key: String) -> Array:
	if not adj.has(from_key) or not adj.has(to_key): return []
	var dist := {from_key: 0.0}; var prev := {}; var done := {}
	while true:
		var u := ""; var best := INF
		for k in dist:
			if not done.has(k) and dist[k] < best: best = dist[k]; u = k
		if u == "": return []
		if u == to_key: break
		done[u] = true
		for o in adj[u]:
			var rr: Dictionary = roads[o[0]]
			var v: String = rr.ends[1] if o[1] else rr.ends[0]
			if done.has(v): continue
			if v != to_key and not v.begins_with("p:"): continue
			var nd: float = dist[u] + rr.len
			if nd < dist.get(v, INF):
				dist[v] = nd; prev[v] = [u, o[0], o[1]]
	var pts: Array = []
	var k2 := to_key
	var steps: Array = []
	while k2 != from_key:
		steps.push_front(prev[k2]); k2 = prev[k2][0]
	for st in steps:
		var rr: Dictionary = roads[st[1]]
		var a: Vector2 = rr.a if st[2] else rr.b; var b: Vector2 = rr.b if st[2] else rr.a
		if pts.is_empty(): pts.append(a)
		pts.append(b)
	return pts

func dispatch(id: String, kind: String, from_key: String, to_key: String) -> bool:
	if fleet.has(id):
		fleet[id].state = "out"; return true
	var pts := route(from_key, to_key)
	if pts.size() < 2: return false
	var node := _vehicle(kind)
	root.add_child(node)
	var cum := [0.0]
	for i in range(1, pts.size()): cum.append(cum[-1] + pts[i - 1].distance_to(pts[i]))
	fleet[id] = {"node": node, "pts": pts, "cum": cum, "s": 0.0, "state": "out", "kind": kind, "to": to_key}
	return true

## A path along this town's streets from one point to another (for a city whose streets have no
## building ends, like friends' cities): to the nearest crossing, along the streets, then to the door.
## Without a way through, a straight line.
func path_between(from_p: Vector2, to_p: Vector2) -> Array:
	var pos := {}
	for rr in roads:
		pos[rr.ends[0]] = rr.a; pos[rr.ends[1]] = rr.b
	var near := func(p: Vector2) -> String:
		var best := ""; var bd := INF
		for k in pos:
			var d: float = p.distance_squared_to(pos[k])
			if d < bd: bd = d; best = k
		return best
	var na: String = near.call(from_p); var nb: String = near.call(to_p)
	if na == "" or nb == "": return [from_p, to_p]
	if na == nb: return [from_p, pos[na], to_p]
	var mid := route(na, nb)
	if mid.size() < 2: return [from_p, to_p]
	return [from_p] + mid + [to_p]

## Sends a vehicle along a path already worked out (see path_between).
func dispatch_path(id: String, kind: String, pts: Array, to_key: String) -> bool:
	if fleet.has(id):
		fleet[id].state = "out"; return true
	if pts.size() < 2: return false
	var node := _vehicle(kind)
	root.add_child(node)
	var cum := [0.0]
	for i in range(1, pts.size()): cum.append(cum[-1] + (pts[i - 1] as Vector2).distance_to(pts[i]))
	fleet[id] = {"node": node, "pts": pts, "cum": cum, "s": 0.0, "state": "out", "kind": kind, "to": to_key}
	return true

func recall(id: String) -> void:
	if fleet.has(id): fleet[id].state = "back"

func _vehicle(kind: String) -> Node3D:
	var g := Node3D.new()
	var lights: Array = []
	if kind == "fire":
		var red := Geo.mat(0xc8201e, 0.45, 0.35)
		Geo.add(g, Geo.box(1.35, 1.35, 3.4), red, Vector3(0, 1.05, -0.35))
		Geo.add(g, Geo.box(1.32, 1.3, 1.15), red, Vector3(0, 1.0, 1.85))
		Geo.add(g, Geo.box(1.12, 0.5, 0.06), Geo.mat(0x101418, 0.9, 0.05), Vector3(0, 1.3, 2.43))
		for sd in [-1, 1]: Geo.add(g, Geo.box(0.08, 0.08, 3.2), Geo.mat(0xd0d4d9, 0.9, 0.25), Vector3(sd * 0.36, 1.9, -0.4))
		for k in range(8): Geo.add(g, Geo.box(0.72, 0.06, 0.06), Geo.mat(0xd0d4d9, 0.9, 0.25), Vector3(0, 1.9, -1.9 + k * 0.42))
		for c in [Color(1, 0.1, 0.1), Color(1, 1, 1)]:
			lights.append(Geo.add(g, Geo.box(0.3, 0.16, 0.3), Geo.mat(c, 0, 0.5, 6.0, c), Vector3(0.35 if lights.is_empty() else -0.35, 1.75, 1.85), Vector3.ZERO, false))
	else:
		var c2 := Geo.mat(0xe07a4f, 0.4, 0.35)
		Geo.add(g, Geo.box(1.15, 0.9, 2.3), c2, Vector3(0, 0.8, 0))
		Geo.add(g, Geo.box(1.05, 0.5, 0.9), Geo.mat(0x14202e, 0.6, 0.2), Vector3(0, 1.3, 0.5))
		lights.append(Geo.add(g, Geo.box(0.5, 0.12, 0.5), Geo.mat(0xffcf7a, 0, 0.5, 5.0), Vector3(0, 1.36, -0.4), Vector3.ZERO, false))
	for x in [-1.0, 1.0]:
		for sd in [-1, 1]: Geo.add(g, Geo.cyl(0.33, 0.33, 0.24, 12), Geo.mat(0x111214, 0, 0.9), Vector3(sd * 0.62, 0.34, x), Vector3(0, 0, PI / 2))
	g.scale = Vector3.ONE * 1.25
	g.set_meta("lights", lights)
	return g

func _step_fleet(dt: float) -> void:
	for id in fleet.keys():
		var v: Dictionary = fleet[id]
		var total: float = v.cum[-1]
		v.s = minf(total, v.s + 16.0 * dt) if v.state == "out" else maxf(0.0, v.s - 16.0 * dt)
		if v.state == "back" and v.s <= 0:
			v.node.queue_free(); fleet.erase(id); continue
		var i := 1
		while i < v.cum.size() - 1 and v.cum[i] < v.s: i += 1
		var a: Vector2 = v.pts[i - 1]; var b: Vector2 = v.pts[i]
		var k: float = (v.s - v.cum[i - 1]) / maxf(0.001, v.cum[i] - v.cum[i - 1])
		var p := a.lerp(b, clampf(k, 0, 1))
		var f := (b - a).normalized() * (1 if v.state == "out" else -1)
		var right := Vector2(-f.y, f.x)
		p += right * 0.8
		v.node.position = Vector3(p.x, 0.12, p.y)
		v.node.rotation.y = atan2(f.x, f.y)
		var on := int(t * 5.0) % 2
		var ls: Array = v.node.get_meta("lights")
		for j in range(ls.size()):
			ls[j].visible = (j % 2 == on) if v.kind == "fire" else true
