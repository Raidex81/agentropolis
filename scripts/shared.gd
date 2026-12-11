extends Node
class_name SharedMap
## The shared map: friends' cities glued around Alfredo's capital.
##
## Every city is a 400 × 400 m plot on a grid around the capital (slot 0, drawn from this
## app's own data). The map lives in Supabase (tables ag_cities, ag_buildings, ag_links,
## readable by everyone). A city is changed only with its own city key, kept on the device
## in user://city_key.json; a building shared with other cities can also be edited by them.
## Everything is drawn in Agentropolis's own style: friends choose a look for each building,
## this app decides how that look is built.

const BASE := "https://hblndwtdksnxlzlhiqir.supabase.co/rest/v1/"
const PLOT := 400.0
const USABLE := 185.0
const CAP := Rect2(-340, -200, 600, 400)
const KEY_FILE := "user://city_key.json"
const ARCHS := ["tower", "house", "mall", "gift", "hub", "datacenter", "cinema", "broadcast", "dome", "library", "post", "clock",
	"hospital", "pyramid", "fortress", "twin", "cubes", "vault", "restaurant", "factory", "silos", "slab", "twist"]
const ARCH_NAMES := {"tower": "a glass tower", "house": "a house with a tiled roof"}
const CATEGORIES := ["app", "section", "version", "docs", "source", "service", "project"]
## Capital buildings that are someone else's project: when that project stands in its owner's
## city, the capital's copy is taken away and its roads of connections go there instead.
const CAPITAL_REPOS := {"dnd": "bpython91/dnd-character-sheet-creation"}
const LINK_TYPES := ["apps", "code", "release", "data", "mail", "sec", "source", "agents", "section", "platform", "docs", "promo", "fire"]

var main: Node3D
var ui: UI
var cities := {}          # id -> {id, slot, name, owner_name, color, roads, updated_at, buildings: [data], shared: {key: [ids]}}
var city_links := {}      # id -> [{a, b, type, note}]
var me := {}              # {id, key, slot} — this device's city, if it has one
var status := {}
var nodes := {}           # id -> Node3D of a drawn city
var keys_of := {}         # id -> [building keys added to the city index]
var drawn_sig := {}       # id -> updated_at when drawn
var frontier: Node3D
var links: Links
var online := false
var mode := ""            # "add", "move", "connect": the next click on the map is for the editor
var mode_key := ""
var poll_t := 0.5
var busy_put := false
var put_again := false
var mock := ""
var traffics := {}        # id -> Traffic of that city (its own cars and people)
var anchors: Array = []   # "city-<slot>" points in the index, where shared-project connections start
var moved := {}           # capital key -> the same project in a friend's city

static var _order: Array = []

# ---------- where each city is ----------
static func cells() -> Array:
	if _order.is_empty():
		_order = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
		for r in [2, 3]:
			var ring: Array = []
			for i in range(-r, r + 1):
				for j in range(-r, r + 1):
					if maxi(absi(i), absi(j)) == r: ring.append(Vector2i(i, j))
			ring.sort_custom(func(a, b): return fposmod(atan2(a.y, a.x), TAU) < fposmod(atan2(b.y, b.x), TAU))
			_order.append_array(ring)
	return _order

static func cell_of(slot: int) -> Vector2i: return cells()[clampi(slot, 0, cells().size() - 1)]

static func _xr(i: int) -> Vector2:
	if i == 0: return Vector2(-340, 260)
	if i > 0: return Vector2(260 + (i - 1) * 400, 260 + i * 400)
	return Vector2(-340 + i * 400, -340 + (i + 1) * 400)

static func center_of(slot: int) -> Vector2:
	if slot == 0: return Vector2.ZERO
	var c := cell_of(slot); var xr := _xr(c.x)
	return Vector2(-48.0 if c.x == 0 else (xr.x + xr.y) / 2.0, c.y * 400.0)

## A city's plot: its whole grid cell (400 × 400 m; 600 m wide north and south of the capital).
static func rect_of(slot: int) -> Rect2:
	if slot == 0: return CAP
	var c := cell_of(slot); var xr := _xr(c.x)
	return Rect2(xr.x, c.y * 400.0 - 200.0, xr.y - xr.x, 400.0)

func slot_at(p: Vector2) -> int:
	for id in cities:
		var s: int = cities[id].slot
		if rect_of(s).has_point(p): return s
	return -1

# ---------- start ----------
func _init(m: Node3D) -> void:
	main = m

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shared-mock="): mock = a.substr(14)
	if FileAccess.file_exists(KEY_FILE):
		var j = JSON.parse_string(FileAccess.get_file_as_string(KEY_FILE))
		if j is Dictionary and str(j.get("id", "")).length() == 36 and str(j.get("key", "")).length() >= 32: me = j
	if mock != "":
		var j = JSON.parse_string(FileAccess.get_file_as_string(mock))
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--me-slot="):
				for c in j.cities:
					if int(c.slot) == int(a.substr(10)): me = {"id": c.id, "key": "x".repeat(48), "slot": int(c.slot)}
		if j is Dictionary: _apply(j.cities, j.buildings, j.links); status = {"founder_open": "--founder" in OS.get_cmdline_user_args(), "cities": j.cities.size()}

func _process(dt: float) -> void:
	for tr in traffics.values(): tr.step(dt)
	if mock != "": return
	poll_t -= dt
	if poll_t <= 0:
		poll_t = 30.0
		_fetch()
		if me.is_empty(): _status()

func _headers(json := false) -> PackedStringArray:
	var h := PackedStringArray(["apikey: " + Feed.KEY, "Authorization: Bearer " + Feed.KEY])
	if json: h.append("Content-Type: application/json")
	return h

func _fetch_json(path: String, cb: Callable) -> void:
	var h := HTTPRequest.new(); h.timeout = 25; add_child(h)
	h.request_completed.connect(func(res, code, _hd, body):
		h.queue_free()
		cb.call(JSON.parse_string(body.get_string_from_utf8()) if res == HTTPRequest.RESULT_SUCCESS and code == 200 else null))
	h.request(BASE + path, _headers())

## Calls one of the map's server functions. cb gets (ok: bool, result).
func rpc_call(fn: String, args: Dictionary, cb: Callable) -> void:
	var h := HTTPRequest.new(); h.timeout = 30; add_child(h)
	h.request_completed.connect(func(res, code, _hd, body):
		h.queue_free()
		var txt: String = body.get_string_from_utf8()
		var j = JSON.parse_string(txt) if txt != "" else null
		if res != HTTPRequest.RESULT_SUCCESS: cb.call(false, "No connection to the map. Try again in a moment.")
		elif code >= 200 and code < 300: cb.call(true, j)
		else: cb.call(false, str(j.get("message", txt)) if j is Dictionary else txt.left(200)))
	h.request(BASE + "rpc/" + fn, _headers(true), HTTPClient.METHOD_POST, JSON.stringify(args))

func _status() -> void:
	rpc_call("ag_status", {}, func(ok, r):
		if ok and r is Dictionary:
			var was: bool = status.get("founder_open", false)
			status = r
			if ui and ui.cur == "__city" and was != bool(r.get("founder_open", false)): ui.open_city())

func refresh_now() -> void:
	poll_t = 0.0

func _fetch() -> void:
	_fetch_json("ag_cities?select=id,slot,name,owner_name,color,roads,updated_at&order=slot", func(cs):
		if not (cs is Array): online = false; return
		online = true
		_fetch_json("ag_buildings?select=city_id,key,data,shared_with&limit=20000", func(bs):
			if not (bs is Array): return
			_fetch_json("ag_links?select=city_id,a,b,type,note&limit=40000", func(ls):
				if ls is Array: _apply(cs, bs, ls))))

func _apply(cs: Array, bs: Array, ls: Array) -> void:
	var fresh := {}
	for c in cs:
		if not (c is Dictionary) or int(c.get("slot", -1)) < 0 or int(c.slot) >= cells().size(): continue
		c["buildings"] = []; c["shared"] = {}
		fresh[str(c.id)] = c
	for b in bs:
		var id := str(b.get("city_id", ""))
		if not fresh.has(id) or not (b.get("data") is Dictionary): continue
		fresh[id].buildings.append(b.data)
		fresh[id].shared[str(b.key)] = b.get("shared_with", []) if b.get("shared_with") is Array else []
	var fl := {}
	for l in ls:
		var id := str(l.get("city_id", ""))
		if fresh.has(id): fl.get_or_add(id, []).append(l)
	cities = fresh; city_links = fl
	draw()

# ---------- drawing ----------
func _city_sig(c: Dictionary) -> String:
	return "%s|%s|%s" % [c.updated_at, JSON.stringify(c.shared), JSON.stringify(city_links.get(c.id, []))]

func draw() -> void:
	var changed := false
	for id in nodes.keys():
		if not cities.has(id) or drawn_sig.get(id, "") != _city_sig(cities[id]):
			_undraw(id); changed = true
	for id in cities:
		var c: Dictionary = cities[id]
		if c.slot == 0 or nodes.has(id): continue
		_draw_city(c); drawn_sig[id] = _city_sig(c); changed = true
	if changed or frontier == null:
		_find_moved()
		_draw_frontiers()
		_draw_links()
		_hide_outskirts()
		var r: Rect2 = CAP.grow(-40)
		for id in cities: r = r.merge(rect_of(cities[id].slot))
		main.rig.bounds = Rect2(r.position.x, r.position.y, r.size.x, r.size.y)
		main.shared_changed()

func _undraw(id: String) -> void:
	for k in keys_of.get(id, []): main.remove_building(k)
	keys_of.erase(id)
	if nodes.has(id): nodes[id].free()
	nodes.erase(id); drawn_sig.erase(id); traffics.erase(id)
	main.bld.prune()

func gkey(slot: int, key: String) -> String:
	return key if slot == 0 else "n%d-%s" % [slot, key]

## The index key of a link end: "key" in the same city, or "<city id>/<key>" anywhere.
func _end_key(city: Dictionary, e: String) -> String:
	if "/" in e:
		var p := e.split("/")
		if cities.has(p[0]): return gkey(int(cities[p[0]].slot), p[1])
		return ""
	return gkey(int(city.slot), e)

func _roads_of(c: Dictionary) -> Array:
	var out: Array = []
	var ctr := center_of(int(c.slot))
	for r in c.roads:
		var pts: Array = []
		for p in r.get("pts", []): pts.append(ctr + Vector2(float(p[0]), float(p[1])))
		if pts.size() >= 2: out.append(pts)
	if out.is_empty():
		# no streets given: a street every 48 m, like the capital's, kept off the buildings
		var pads: Array = []
		for b in c.buildings: pads.append(Rect2(ctr + Vector2(float(b.x) - float(b.w) / 2 - 2.5, float(b.z) - float(b.d) / 2 - 2.5), Vector2(float(b.w) + 5, float(b.d) + 5)))
		var lines := range(-168, 169, 48)
		for a in lines:
			for k in range(lines.size() - 1):
				for seg in [[Vector2(a, lines[k]), Vector2(a, lines[k + 1])], [Vector2(lines[k], a), Vector2(lines[k + 1], a)]]:
					var p0: Vector2 = ctr + seg[0]; var p1: Vector2 = ctr + seg[1]
					var hit := false
					for pr in pads:
						if _seg_hits(p0, p1, pr): hit = true; break
					if not hit: out.append([p0, p1])
	return out

static func _seg_hits(a: Vector2, b: Vector2, r: Rect2) -> bool:
	for i in range(11):
		if r.has_point(a.lerp(b, i / 10.0)): return true
	return false

## Streets as single straight pieces joined at named crossings, the way the traffic drives them.
func _traffic_roads(roads: Array) -> Array:
	var out: Array = []
	var nk := func(p: Vector2) -> String: return "p:%d:%d" % [roundi(p.x), roundi(p.y)]
	for pts in roads:
		for i in range(1, pts.size()):
			var a: Vector2 = pts[i - 1]; var b: Vector2 = pts[i]
			if a.distance_to(b) < 4.0: continue
			out.append({"pts": [[a.x, a.y], [b.x, b.y]], "ends": [nk.call(a), nk.call(b)], "drive": false, "street": "h"})
	return out

func _nodes_of(roads: Array) -> Array:
	var out: Array = []
	for pts in roads:
		for p in [pts[0], pts[-1]]:
			if not out.has(p): out.append(p)
	return out

func _draw_city(c: Dictionary) -> void:
	var slot: int = c.slot
	var ctr := center_of(slot)
	var G := Node3D.new(); G.name = "City%d" % slot; main.add_child(G); nodes[c.id] = G
	var col := Color.html(c.color) if Color.html_is_valid(str(c.color)) else Color("#5b7fa6")
	# the ground
	var pr := rect_of(slot)
	Geo.add(G, Geo.box(pr.size.x, 2, pr.size.y), Geo.ground(0), Vector3(pr.get_center().x, -1, pr.get_center().y), Vector3.ZERO, false)
	# streets
	var roads := _roads_of(c)
	var deck := SurfaceTool.new(); deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pave := SurfaceTool.new(); pave.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paint := SurfaceTool.new(); paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	for pts in roads:
		for i in range(1, pts.size()):
			_street(deck, pave, paint, pts[i - 1], pts[i])
	for p in _nodes_of(roads): _joint(deck, pave, p)
	Geo.add(G, Geo.commit(deck), Geo.ground(1), Vector3.ZERO, Vector3.ZERO, false)
	Geo.add(G, Geo.commit(pave), Geo.ground(2), Vector3.ZERO, Vector3.ZERO, false)
	Geo.add(G, paint.commit(), Geo.mat(0xdedcd2, 0, 0.6, 0.15, 0x8a8a80), Vector3.ZERO, Vector3.ZERO, false)
	# the buildings, in this city's style
	var ks: Array = []
	var pads := SurfaceTool.new(); pads.begin(Mesh.PRIMITIVE_TRIANGLES)
	for d in c.buildings:
		var k := gkey(slot, str(d.key))
		var b := {"key": k, "name": str(d.name), "full": "%s · %s" % [d.name, c.name], "kind": str(d.kind) if str(d.kind) != "" else str(c.name),
			"desc": str(d.desc), "ctx": "", "x": ctr.x + float(d.x), "z": ctr.y + float(d.z), "y0": 0.0,
			"color": (str(d.color).substr(1).hex_to_int() if str(d.color).length() == 7 else 0x5b7fa6), "h": float(d.h), "pad": [float(d.w), float(d.d)],
			"sub": str(d.category) in ["section", "version", "docs"], "sec": false, "plat": "", "docs": false, "ind": false, "portal": false,
			"sign": "", "parent": "", "conn": 0, "arch": str(d.arch), "guest": true, "auto": false, "handsOff": false, "link": "", "match": "", "labelY": 0, "top": 10.0,
			"city_id": c.id, "city_slot": slot, "city_name": str(c.name), "owner": str(c.owner_name), "local": str(d.key), "category": str(d.category),
			"url": str(d.get("url", "")), "download": str(d.get("download", "")), "repo": str(d.get("repo", "")), "shared_with": c.shared.get(str(d.key), []), "data": d}
		Geo.quad_at(pads, Vector2(b.x, b.z), b.pad[0], b.pad[1], 0.04)
		main.add_building(b)
		ks.append(k)
	Geo.add(G, Geo.commit(pads), Geo.ground(3), Vector3.ZERO, Vector3.ZERO, false)
	keys_of[c.id] = ks
	# life in the streets: its own cars, buses and people
	var tr_roads := _traffic_roads(roads)
	if tr_roads.size() >= 2:
		var mobile := OS.has_feature("mobile")
		var w := World.new(G, {"R": 0, "xMin": 0, "HALF": 0.0, "RIVER_X": 0.0}, null)
		var tr := Traffic.new(G, {"roads": tr_roads}, w)
		tr.rng.seed = 100 + slot
		tr.build(mini(tr_roads.size(), 10 if mobile else 28), mini(tr_roads.size() * 2, 16 if mobile else 50))
		traffics[c.id] = tr
	# an empty plot says what to do
	if c.buildings.is_empty():
		var own := str(c.id) == str(me.get("id", ""))
		var e := Geo.label("YOUR PLOT" if own else "%s'S PLOT" % str(c.owner_name).to_upper(), Color("#ffe08a"), 64, 12)
		e.pixel_size = 0.0008; e.position = Vector3(ctr.x, 5, ctr.y)
		var e2 := Geo.label("Click here, or press My city › Paste your city file" if own else "Their city is on its way", Color(0.9, 0.93, 1.0), 32, 8)
		e2.pixel_size = e.pixel_size; e2.offset = Vector2(0, -64); e.add_child(e2); G.add_child(e)
	# its name, high above the middle of the plot, so you always know whose city it is
	var l := Geo.label(str(c.name).to_upper(), col.lightened(0.45), 72, 14)
	l.pixel_size = 0.0009; l.position = Vector3(ctr.x, 58, ctr.y)
	var sub := Geo.label("%s's city" % c.owner_name, Color(0.86, 0.9, 1.0), 34, 8); sub.pixel_size = l.pixel_size; sub.offset = Vector2(0, -70)
	l.add_child(sub); G.add_child(l)

const RW := 1.6
func _street(deck: SurfaceTool, pave: SurfaceTool, paint: SurfaceTool, a: Vector2, b: Vector2) -> void:
	Geo.strip(deck, a, b, RW * 2, 0.12)
	var d := (b - a).normalized(); var n := Vector2(-d.y, d.x)
	for sd in [-1, 1]:
		Geo.strip(pave, a + n * sd * (RW + 0.78), b + n * sd * (RW + 0.78), 1.36, 0.08)
	var L := a.distance_to(b); var t := 5.0
	while t < L - 5.0:
		Geo.strip(paint, a + d * t, a + d * (t + 1.4), 0.12, 0.14); t += 4.2

func _joint(deck: SurfaceTool, pave: SurfaceTool, c: Vector2) -> void:
	Geo.quad_at(deck, c, RW * 2, RW * 2, 0.12)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			Geo.quad_at(pave, c + Vector2(sx, sz) * (RW + 0.78), 1.36, 1.36, 0.08)

# ---------- frontiers, gates and the roads between cities ----------
func _occupied() -> Dictionary:
	var occ := {0: {"name": "Capital", "owner_name": "Alfredo", "color": "#7b54d6"}}
	for id in cities: occ[int(cities[id].slot)] = cities[id]
	return occ

## The capital's street ends on one side ("e", "w", "s", "n"): where a road to a neighbour can start.
func _cap_nodes(side: String) -> Array:
	var out: Array = []
	var ext := {"e": -INF, "w": INF, "s": -INF, "n": INF}
	var all: Array = []
	for r in main.data.roads:
		if r.drive: continue
		for p in [r.pts[0], r.pts[-1]]: all.append(Vector2(p[0], p[1]))
	for p in all:
		ext.e = maxf(ext.e, p.x); ext.w = minf(ext.w, p.x); ext.s = maxf(ext.s, p.y); ext.n = minf(ext.n, p.y)
	for p in all:
		var on := (side == "e" and absf(p.x - ext.e) < 1) or (side == "w" and absf(p.x - ext.w) < 1) or (side == "s" and absf(p.y - ext.s) < 1) or (side == "n" and absf(p.y - ext.n) < 1)
		if on and not out.has(p): out.append(p)
	return out

func _cap_path_free(a: Vector2, b: Vector2) -> bool:
	for bb in main.data.buildings:
		if bb.has("city_slot"): continue
		var w: float = 50.0 if bb.key == "aeroporto" else float(bb.pad[0]); var d: float = 84.0 if bb.key == "aeroporto" else float(bb.pad[1])
		if _seg_hits(a, b, Rect2(bb.x - w / 2 - 3, bb.z - d / 2 - 3, w + 6, d + 6)): return false
	return true

func _draw_frontiers() -> void:
	if frontier: frontier.free()
	frontier = Node3D.new(); frontier.name = "Frontiers"; main.add_child(frontier)
	var occ := _occupied()
	if occ.size() < 2: return
	# the capital's lawn reaches its border
	Geo.add(frontier, Geo.box(CAP.size.x, 2, CAP.size.y), Geo.ground(0), Vector3(CAP.get_center().x, -1.03, CAP.get_center().y), Vector3.ZERO, false)
	var by_cell := {}
	for s in occ: by_cell[cell_of(s)] = s
	var deck := SurfaceTool.new(); deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pave := SurfaceTool.new(); pave.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paint := SurfaceTool.new(); paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	var posts: Array = []
	# every city's border: a band of its colour on the ground, bollards, and a flag post at each corner
	for s in occ:
		var r := rect_of(s); var col := Color.html(str(occ[s].color)) if Color.html_is_valid(str(occ[s].color)) else Color("#5b7fa6")
		var line := SurfaceTool.new(); line.begin(Mesh.PRIMITIVE_TRIANGLES)
		var inset := 2.2
		var cs := [r.position + Vector2(inset, inset), Vector2(r.end.x - inset, r.position.y + inset), r.end - Vector2(inset, inset), Vector2(r.position.x + inset, r.end.y - inset)]
		for i in range(4):
			var a: Vector2 = cs[i]; var b: Vector2 = cs[(i + 1) % 4]
			var u := (b - a).normalized()
			Geo.strip(line, a - u * 1.5, b + u * 1.5, 3.0, 0.06)
			var L := a.distance_to(b); var t := 0.0
			while t <= L:
				posts.append([a.lerp(b, t / L), col]); t += 6.0
			_flag_post(a, col)
		var lm := StandardMaterial3D.new(); lm.albedo_color = col; lm.emission_enabled = true; lm.emission = col; lm.emission_energy_multiplier = 0.35
		lm.cull_mode = BaseMaterial3D.CULL_DISABLED; lm.roughness = 0.8
		Geo.add(frontier, Geo.commit(line), lm, Vector3.ZERO, Vector3.ZERO, false)
	_bollards(posts)
	# a gate and a road wherever two cities touch
	for s in occ:
		var c := cell_of(s)
		for dirv in [Vector2i(1, 0), Vector2i(0, 1)]:
			var nb: Vector2i = c + dirv
			if not by_cell.has(nb): continue
			_gate(s, int(by_cell[nb]), dirv, occ, deck, pave, paint)
	Geo.add(frontier, Geo.commit(deck), Geo.ground(1), Vector3.ZERO, Vector3.ZERO, false)
	Geo.add(frontier, Geo.commit(pave), Geo.ground(2), Vector3.ZERO, Vector3.ZERO, false)
	Geo.add(frontier, paint.commit(), Geo.mat(0xdedcd2, 0, 0.6, 0.15, 0x8a8a80), Vector3.ZERO, Vector3.ZERO, false)

func _flag_post(p: Vector2, col: Color) -> void:
	var g := Node3D.new(); g.position = Vector3(p.x, 0, p.y); frontier.add_child(g)
	Geo.add(g, Geo.cyl(0.14, 0.18, 9.0, 8), Geo.mat(0xc9ced4, 0.8, 0.3), Vector3(0, 4.5, 0))
	var fm := StandardMaterial3D.new(); fm.albedo_color = col; fm.cull_mode = BaseMaterial3D.CULL_DISABLED; fm.emission_enabled = true; fm.emission = col; fm.emission_energy_multiplier = 0.25
	Geo.add(g, Geo.box(2.6, 1.6, 0.05), fm, Vector3(1.4, 8.0, 0), Vector3.ZERO, false)

func _bollards(posts: Array) -> void:
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true
	mm.mesh = Geo.cyl(0.18, 0.22, 1.3, 8); mm.instance_count = posts.size()
	for i in range(posts.size()):
		var p: Vector2 = posts[i][0]
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(p.x, 0.65, p.y)))
		mm.set_instance_color(i, posts[i][1])
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.roughness = 0.4
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = m
	frontier.add_child(mi)

func _gate(sa: int, sb: int, dirv: Vector2i, occ: Dictionary, deck: SurfaceTool, pave: SurfaceTool, paint: SurfaceTool) -> void:
	var ra := rect_of(sa); var rb := rect_of(sb)
	var horiz := dirv.x != 0   # cities side by side: the border runs north–south
	var edge: float = ra.end.x if horiz else ra.end.y
	var lo: float = maxf(ra.position.y, rb.position.y) if horiz else maxf(ra.position.x, rb.position.x)
	var hi: float = minf(ra.end.y, rb.end.y) if horiz else minf(ra.end.x, rb.end.x)
	var mid := (lo + hi) / 2.0
	# where the road crosses: on the capital, at one of its own street ends; otherwise on the 48 m street grid
	var along := mid
	var start_a := Vector2.INF; var start_b := Vector2.INF
	if sa == 0 or sb == 0:
		var side := ("e" if sa == 0 else "w") if horiz else ("s" if sa == 0 else "n")
		var best := INF
		for p in _cap_nodes(side):
			var v: float = p.y if horiz else p.x
			if v < lo + 30 or v > hi - 30: continue
			var g := Vector2(edge, v) if horiz else Vector2(v, edge)
			if not _cap_path_free(p, g): continue
			if absf(v - mid) < best:
				best = absf(v - mid); along = v
				if sa == 0: start_a = p
				else: start_b = p
	else:
		along = 24.0 + roundf((mid - 24.0) / 48.0) * 48.0
	var gp := Vector2(edge, along) if horiz else Vector2(along, edge)
	# the road on each side: from the gate to the nearest street of that city
	for pair in [[sa, start_a], [sb, start_b]]:
		var s: int = pair[0]; var from: Vector2 = pair[1]
		if s == 0:
			if from != Vector2.INF: _street(deck, pave, paint, from, gp); _joint(deck, pave, from)
			continue
		var id := _id_of(s)
		if id == "": continue
		var ns := _nodes_of(_roads_of(cities[id]))
		if ns.is_empty(): continue
		var near: Vector2 = ns[0]
		for p in ns:
			if p.distance_to(gp) < near.distance_to(gp): near = p
		var corner := Vector2(near.x, gp.y) if horiz else Vector2(gp.x, near.y)
		if corner.distance_to(gp) > 0.5: _street(deck, pave, paint, gp, corner)
		if corner.distance_to(near) > 0.5: _street(deck, pave, paint, corner, near); _joint(deck, pave, corner)
	_joint(deck, pave, gp)
	# the gate: two pillars and a beam, with the name of the city you are entering on each face
	var ca := Color.html(str(occ[sa].color)) if Color.html_is_valid(str(occ[sa].color)) else Color.WHITE
	var cb := Color.html(str(occ[sb].color)) if Color.html_is_valid(str(occ[sb].color)) else Color.WHITE
	var g := Node3D.new(); g.position = Vector3(gp.x, 0, gp.y); g.rotation.y = PI / 2 if horiz else 0.0; frontier.add_child(g)
	var stone := Geo.ground(8, Color(0.92, 0.9, 0.86))
	for sd in [-1, 1]:
		Geo.add(g, Geo.box(1.4, 8.5, 1.4), stone, Vector3(sd * (RW + 3.4), 4.25, 0))
		Geo.add(g, Geo.box(1.8, 0.5, 1.8), stone, Vector3(sd * (RW + 3.4), 8.75, 0))
	Geo.add(g, Geo.box((RW + 3.4) * 2 + 1.4, 1.6, 0.9), Geo.mat(0x1b2230, 0.4, 0.4), Vector3(0, 7.6, 0))
	for face in [[1, occ[sa], ca], [-1, occ[sb], cb]]:
		# the face seen by someone coming from the other city names the city they enter
		var who: Dictionary = face[1]
		var l := Label3D.new(); l.text = "WELCOME TO %s" % str(who.name).to_upper()
		l.font_size = 64; l.pixel_size = 0.011; l.outline_size = 10; l.modulate = (face[2] as Color).lightened(0.5)
		l.position = Vector3(0, 7.6, -face[0] * 0.48); l.rotation.y = 0.0 if face[0] == -1 else PI
		l.double_sided = false
		g.add_child(l)

func _id_of(slot: int) -> String:
	for id in cities:
		if int(cities[id].slot) == slot: return id
	return ""

func _find_moved() -> void:
	moved = {}
	for k in CAPITAL_REPOS:
		for id in cities:
			var c: Dictionary = cities[id]
			if int(c.slot) == 0: continue
			for d in c.buildings:
				if str(d.get("repo", "")).to_lower() == CAPITAL_REPOS[k]: moved[k] = gkey(int(c.slot), str(d.key))
	main.set_moved(moved)

func _draw_links() -> void:
	if links and links.node: links.node.free()
	for a in anchors: main.idx.erase(a)
	anchors = []
	var all: Array = []
	# where each city's shared-project connections start: the capital's city hall, or the middle of a friend's plot
	var anchor_of := {}
	for id in cities:
		var s := int(cities[id].slot)
		if s == 0:
			if main.idx.has("agentropolis"): anchor_of[id] = "agentropolis"
			continue
		var k := "city-%d" % s; var ctr := center_of(s)
		main.idx[k] = {"key": k, "name": str(cities[id].name), "full": "%s (%s's city)" % [cities[id].name, cities[id].owner_name], "x": ctr.x, "z": ctr.y, "y0": 0.0, "top": 36.0, "sub": false}
		anchors.append(k); anchor_of[id] = k
	for id in cities:
		var c: Dictionary = cities[id]
		for d in c.buildings:
			for sid in c.shared.get(str(d.key), []):
				if anchor_of.has(sid): all.append({"a": anchor_of[sid], "b": gkey(int(c.slot), str(d.key)), "type": "shared", "note": "Shared project of %s and %s" % [c.owner_name, cities[sid].owner_name if cities.has(sid) else "?"]})
	# the capital's connections to a project that moved to its owner's city now go there
	for l in main.data.links:
		var a := str(l.a).split(":")[0]; var b := str(l.b).split(":")[0]
		if moved.has(a) and not main.idx.get(b, {}).get("hidden", false): all.append({"a": moved[a], "b": b, "type": l.type, "note": l.note})
		elif moved.has(b) and not main.idx.get(a, {}).get("hidden", false): all.append({"a": a, "b": moved[b], "type": l.type, "note": l.note})
	for id in city_links:
		var c: Dictionary = cities[id]
		for l in city_links[id]:
			var a := _end_key(c, str(l.a)); var b := _end_key(c, str(l.b))
			if a != "" and b != "" and main.idx.has(a) and main.idx.has(b):
				all.append({"a": a, "b": b, "type": str(l.type), "note": str(l.get("note", ""))})
	var seen := {}
	var uniq: Array = []
	for l in all:
		var k1 := "%s|%s|%s" % [l.a, l.b, l.type]; var k2 := "%s|%s|%s" % [l.b, l.a, l.type]
		if seen.has(k1) or seen.has(k2): continue
		seen[k1] = true; uniq.append(l)
	links = Links.new(main)
	links.build({"links": uniq}, main.idx)

func _hide_outskirts() -> void:
	var o := main.get_node_or_null("Outskirts")
	if o == null: return
	var rs: Array = []
	for id in cities:
		if int(cities[id].slot) != 0: rs.append(rect_of(int(cities[id].slot)).grow(12))
	for ch in o.get_children():
		if ch is Node3D:
			var p := Vector2(ch.position.x, ch.position.z)
			var hide := false
			for r in rs:
				if r.has_point(p): hide = true; break
			ch.visible = not hide

# ---------- what I may change ----------
func my_city() -> Dictionary:
	return cities.get(str(me.get("id", "")), {})

func can_edit(b: Dictionary) -> bool:
	if me.is_empty() or not b.has("city_id"): return false
	return str(b.city_id) == str(me.id) or (b.shared_with as Array).has(str(me.id))

func save_key(j: Dictionary) -> void:
	me = {"id": str(j.id), "key": str(j.key), "slot": int(j.slot)}
	var f := FileAccess.open(KEY_FILE, FileAccess.WRITE)
	f.store_string(JSON.stringify(me))

## Saves my whole city (buildings, streets, connections). The map keeps it for everyone.
func put_mine(cb := Callable()) -> void:
	var c := my_city()
	if c.is_empty(): return
	if busy_put: put_again = true; return
	busy_put = true
	var bl: Array = []
	for d in c.buildings:
		var x: Dictionary = d.duplicate()
		x["shared_with"] = c.shared.get(str(d.key), [])
		bl.append(x)
	var payload := {"name": c.name, "owner": c.owner_name, "color": c.color, "roads": c.get("roads_in", c.roads), "buildings": bl, "links": city_links.get(c.id, [])}
	rpc_call("ag_put_city", {"p_city": me.id, "p_key": me.key, "p_city_data": payload}, func(ok, r):
		busy_put = false
		if not ok: ui.toast("Not saved: " + str(r), 8.0)
		else: refresh_now()
		if cb.is_valid(): cb.call(ok)
		if put_again:
			put_again = false
			get_tree().create_timer(2.2).timeout.connect(func(): put_mine()))

# ---------- reading a city file (made by Claude with the prompt) ----------
func parse_city_file(txt: String) -> Dictionary:
	var j = JSON.parse_string(txt.strip_edges().trim_prefix("```json").trim_prefix("```").trim_suffix("```"))
	if not (j is Dictionary) or not (j.get("buildings") is Array): return {"error": "This is not an Agentropolis city file (it needs a \"buildings\" list)."}
	var names := {}
	for id in cities: names[str(cities[id].name).to_lower()] = id; names[str(cities[id].owner_name).to_lower()] = id
	var cap := _id_of(0)
	if cap != "": names["capital"] = cap; names["alfredo"] = cap
	var resolve := func(v: String) -> String:
		if cities.has(v): return v
		return names.get(v.strip_edges().to_lower(), "")
	var bl: Array = []
	var shared := {}
	for b in j.buildings:
		if not (b is Dictionary): continue
		var key := str(b.get("key", "")).to_lower().replace(" ", "-")
		var x: Dictionary = b.duplicate()
		x["key"] = key
		bl.append(x)
		var sw: Array = []
		for v in b.get("shared_with", []):
			var id: String = resolve.call(str(v))
			if id != "" and id != str(me.get("id", "")) and not sw.has(id): sw.append(id)
		shared[key] = sw
	var ls: Array = []
	for l in j.get("links", []):
		if not (l is Dictionary): continue
		var b := str(l.get("b", ""))
		if "/" in b:
			var p := b.split("/")
			var id: String = resolve.call(p[0])
			if id == "": continue
			b = id + "/" + p[1]
		ls.append({"a": str(l.get("a", "")), "b": b, "type": str(l.get("type", "apps")), "note": str(l.get("note", ""))})
	return {"name": str(j.get("name", "")), "owner": str(j.get("owner", "")), "color": str(j.get("color", "")), "buildings": bl, "shared": shared, "links": ls, "roads": j.get("roads", [])}

func import_city(txt: String) -> void:
	var p := parse_city_file(txt)
	if p.has("error"): ui.toast(p.error, 8.0); return
	var c := my_city()
	if c.is_empty(): ui.toast("Join the map first: then your city file goes on your plot.", 7.0); return
	if p.name != "": c.name = p.name
	if p.owner != "": c.owner_name = p.owner
	if Color.html_is_valid(p.color): c.color = p.color
	c.buildings = p.buildings; c.shared = p.shared; c["roads_in"] = p.roads if p.roads is Array else []
	city_links[c.id] = p.links
	ui.toast("Uploading your city…", 4.0)
	put_mine(func(ok):
		if ok:
			ui.toast("Your city is on the map: %d buildings." % p.buildings.size(), 7.0)
			main.rig.fly_to(Vector3(center_of(int(me.slot)).x, 0, center_of(int(me.slot)).y), 330.0))

func export_city() -> String:
	var c := my_city()
	if c.is_empty(): return ""
	var bl: Array = []
	for d in c.buildings:
		var x: Dictionary = d.duplicate()
		x["shared_with"] = c.shared.get(str(d.key), [])
		bl.append(x)
	return JSON.stringify({"agentropolis_city": 1, "name": c.name, "owner": c.owner_name, "color": c.color, "buildings": bl, "roads": c.roads, "links": city_links.get(c.id, [])}, "  ")

# ---------- clicks on the map while editing ----------
func map_click(p: Vector2, picked: String) -> void:
	var c := my_city()
	var m := mode; mode = ""
	if c.is_empty(): return
	var ctr := center_of(int(c.slot)); var loc := p - ctr
	if m == "connect":
		if picked == "" or picked == mode_key: ui.toast("Connection cancelled.", 3.0); return
		var b: Dictionary = main.idx[picked]
		var target := ""
		if b.has("city_slot"): target = str(b.local) if str(b.city_id) == str(c.id) else "%s/%s" % [b.city_id, b.local]
		else:
			var cap := _id_of(0)
			if cap == "": ui.toast("The capital is not on the map yet.", 5.0); return
			target = "%s/%s" % [cap, picked]
		ui.ask_link_type(func(t):
			city_links.get_or_add(c.id, []).append({"a": main.idx[mode_key].local, "b": target, "type": t, "note": ""})
			put_mine(func(ok):
				if ok: ui.toast("Connected.", 3.0)))
		return
	if absf(loc.x) > USABLE or absf(loc.y) > USABLE:
		ui.toast("That is outside your city. Click inside your own plot (inside its coloured border).", 5.0); return
	if m == "add":
		var n := 1
		while _has_key(c, "building-%d" % n): n += 1
		var d := {"key": "building-%d" % n, "name": "New building", "kind": "", "desc": "", "category": "app", "arch": "tower", "color": c.color,
			"x": snappedf(loc.x, 0.5), "z": snappedf(loc.y, 0.5), "w": 16, "d": 16, "h": 14, "url": "", "download": "", "repo": "", "parent": ""}
		c.buildings.append(d); c.shared[d.key] = []
		put_mine(func(ok):
			if ok: ui.toast("Building added: click it to give it a name and a look.", 6.0))
	elif m == "move":
		for d in c.buildings:
			if gkey(int(c.slot), str(d.key)) == mode_key: d.x = snappedf(loc.x, 0.5); d.z = snappedf(loc.y, 0.5)
		put_mine(func(ok):
			if ok: ui.toast("Moved.", 3.0))

func _has_key(c: Dictionary, k: String) -> bool:
	for d in c.buildings:
		if str(d.key) == k: return true
	return false

## A request to Claude to change my city: my current city file goes with it, and Claude gives back the whole file changed.
func change_prompt(request: String) -> String:
	var fmt := PROMPT.substr(PROMPT.find("Write ONE JSON file"))
	fmt = fmt.substr(0, fmt.find("Give me the file"))
	return "I have a city of apps on the Agentropolis shared map (https://github.com/Raidex81/agentropolis). Change it as I ask below and give me back the WHOLE file my-city.json, changed, to download.\n\nWhat I want changed:\n\"\"\"\n%s\n\"\"\"\n\nKeep everything I did not ask to change exactly as it is: the same keys, places, names, texts and connections (others may have connected their buildings to mine by key). New buildings get new keys; put them in free spots inside my plot, not on a street.\n\nMy city file now:\n```json\n%s\n```\n\nThe format and its rules:\n%s\nGive me the file to download and check it is valid JSON. Then say in one or two lines what changed, and remind me: copy all its text and press My city › Paste a city file in Agentropolis." % [request, export_city(), fmt]

const PROMPT := """I want to put my city of apps into Agentropolis, a shared map where friends' cities sit next to each other (https://github.com/Raidex81/agentropolis). Make me the file my-city.json that Agentropolis imports.

Read my city first: the page, app or files where my city of apps is drawn — its buildings, where they stand, their names and descriptions, the roads, and EVERY connection between them (to my apps' sections and versions, to GitHub, Supabase, outside sources, and to anything of my friends'). If my city is a claude.ai artifact (a page made with Claude), read it with your artifact tools; if it is in a repository or a file, read it there. If you can't find it, ask me where it is.

Write ONE JSON file, exactly in this format:
{
  "agentropolis_city": 1,
  "name": "My city's name (max 40 characters)",
  "owner": "My first name",
  "color": "#rrggbb  (the colour of my border on the map)",
  "buildings": [
    {
      "key": "short-id (lowercase letters, digits, - or _; unique)",
      "name": "Name shown on the map (max 60)",
      "kind": "One line: what it is (max 80)",
      "desc": "What it is and does, for my friends (max 700 characters)",
      "category": "app | section | version | docs | source | service | project",
      "arch": "the look, from the list below",
      "color": "#rrggbb",
      "x": 0, "z": 0,
      "w": 16, "d": 16, "h": 14,
      "url": "https://… the app's page (or empty)",
      "download": "https://… where to download it (or empty)",
      "repo": "owner/name on GitHub (or empty)",
      "parent": "key of the main app, for its sections and versions (or empty)",
      "shared_with": ["capital"]
    }
  ],
  "roads": [ { "pts": [[x, z], [x, z]] } ],
  "links": [ { "a": "key", "b": "key, or capital/key for a building in Alfredo's capital", "type": "apps | code | release | data | mail | sec | source | agents | section | platform | docs | promo | fire", "note": "" } ]
}

Rules:
- Positions are in metres. Keep my layout (same places relative to each other), scaled to fit inside x and z from -180 to 180. +z is south (the front of the buildings), +x is east. My plot is 400 × 400 m.
- w and d are the building's lot (4 to 40 m), h its height (2 to 90 m).
- Roads: export my streets if my city has them (straight segments). If it has none, leave "roads": [] — Agentropolis then draws a street every 48 m (at -168, -120, -72, -24, 24, 72, 120, 168), so put the buildings in the blocks between them (centres at multiples of 48, for example 0, 48, -96) so streets don't run through them.
- "arch" is only the kind of building; Agentropolis draws it in its own style. Pick what fits what the building does: tower (glass offices), house, mall (a store), gift (giveaways), hub, datacenter (data), cinema (films, videos), broadcast (news, notifications), dome (maps), library (books, documents), post (email, messages), clock (time, schedules), hospital (health), pyramid (games about deserts or history), fortress (games, security), twin (two connected parts), cubes (many small parts), vault (private files, accounts), restaurant (food), factory (making things, builds), silos (farming, storage), slab (plain offices), twist (modern tower).
- shared_with: for a project I share with someone already on the map, write their city's name, their first name, or "capital" for Alfredo. They can then edit that building's name, text, look and links too.
- links: "a" is one of my buildings; "b" is one of mine, or another city's building written as "city name/key" (Alfredo's is "capital/key", e.g. capital/riftgate).
- url and download must start with https://. Never put passwords, tokens, keys, e-mail addresses, home addresses, phone numbers or anything private in the file: everyone on the map can read it.
- Keep EVERY building and EVERY connection my city already has: one building per building, one link per connection (a road of light between two buildings), with the same names. Services such as GitHub, Supabase or an outside data source are buildings too (category service or source), so their connections are kept.
- Keys: make them from the names (for example "riftgate", "github", "dnd"). If I already have a city in Agentropolis, keep the same keys, so the connections my friends made to my buildings stay.
- At most 300 buildings, 400 roads and 800 links. If my city is bigger, keep the main apps, their connections and services first, and tell me what you left out.

Give me the file to download (my-city.json) and check it is valid JSON. Then list what is in it (how many buildings and connections) and tell me, in short steps:
1. Install Agentropolis if I don't have it: https://github.com/Raidex81/agentropolis/releases/latest — on Windows download Agentropolis-Windows.zip, unzip it and run Agentropolis.exe (if Windows SmartScreen warns, press "More info" › "Run anyway"); on Android download Agentropolis.apk on the phone and open it (allow installing apps from the browser when asked). It updates itself after that.
2. In Agentropolis press "My city", type the invite code my friend gave me, my city's name and my name, and press "Join the map".
3. Still in "My city", press "Paste a city file" after copying the whole text of my-city.json (or "Import a city file" and pick the file). My city appears on my plot."""
