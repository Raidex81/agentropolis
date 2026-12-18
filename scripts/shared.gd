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
var cache := {}           # id -> the full city, as last downloaded
var anims_of := {}        # id -> moving parts of that city's models
var inbox: Array = []     # requests to my city
var sent: Array = []      # requests I sent
var req_t := 3.0
var my_tasks := {}        # task id -> {key, host, local, kind, text, at}: requests this device sent to Claude (only it sees them)
const TASKS_FILE := "user://my_tasks.json"
var release_targets := {} # "gh:owner/name" or "url:https://…" -> {name, color, airport}: whose plane takes off where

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

## Every plot is exactly the capital's size: 600 × 400 m, side by side on a grid.
static func _xr(i: int) -> Vector2:
	return Vector2(-340 + i * 600, 260 + i * 600)

## The point a city's coordinates start from. North and south of the capital it sits east of the river,
## so the river runs through the plot's west side, as in the capital; east and west, the first 400 m
## are next to the capital and the rest is room to grow.
static func center_of(slot: int) -> Vector2:
	if slot == 0: return Vector2.ZERO
	var c := cell_of(slot)
	var x := 48.0
	if c.x > 0: x = 460.0 + (c.x - 1) * 600.0
	elif c.x < 0: x = -540.0 + (c.x + 1) * 600.0
	return Vector2(x, c.y * 400.0)

## A plot of land: the same size for everyone (the capital's).
static func rect_of(slot: int) -> Rect2:
	if slot == 0: return CAP
	var c := cell_of(slot); var xr := _xr(c.x)
	return Rect2(xr.x, c.y * 400.0 - 200.0, 600.0, 400.0)

const RIVER_X := -192.0
const RIVER_W := 26.0
static func river_in(slot: int) -> bool:
	var r := rect_of(slot)
	return RIVER_X > r.position.x and RIVER_X < r.end.x

## Every plot of a city: its first one and the land it added.
static func plots_of(c: Dictionary) -> Array:
	var out: Array = [int(c.slot)]
	for s in c.get("lands", []):
		if int(s) > 0 and int(s) < cells().size() and not out.has(int(s)): out.append(int(s))
	return out

func owner_of_slot(slot: int) -> String:
	for id in cities:
		if plots_of(cities[id]).has(slot): return id
	return ""

## Free plots next to my land that my city could add (up to 4 plots in all).
func free_next_to_mine() -> Array:
	var c := my_city()
	if c.is_empty() or plots_of(c).size() >= 8: return []
	var taken := {}
	for id in cities:
		for s in plots_of(cities[id]): taken[s] = true
	var out: Array = []
	for s in plots_of(c):
		for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nb: Vector2i = cell_of(s) + dv
			var ns := cells().find(nb)
			if ns < 1 or ns > 48 or taken.has(ns) or out.has(ns): continue
			out.append(ns)
	return out

## Free places right next to another player's land, where my city could move.
func free_next_to_others() -> Array:
	var c := my_city()
	if c.is_empty(): return []
	var taken := {}
	for id in cities:
		for s in plots_of(cities[id]): taken[s] = id
	taken[0] = "capital"
	var out: Array = []
	for s in taken:
		if str(taken[s]) == str(c.id): continue
		for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var ns := cells().find(cell_of(s) + dv)
			if ns < 1 or ns > 48 or taken.has(ns) or out.has(ns): continue
			out.append([ns, s])
	return out

func owner_name_of(slot: int) -> String:
	if slot == 0: return "Alfredo's capital"
	var id := owner_of_slot(slot)
	return ("%s's city" % cities[id].owner_name) if id != "" else "?"

static func direction(from_slot: int, to_slot: int) -> String:
	var d := cell_of(to_slot) - cell_of(from_slot)
	var ns := "north" if d.y < 0 else ("south" if d.y > 0 else "")
	var ew := "west" if d.x < 0 else ("east" if d.x > 0 else "")
	return (ns + ("-" if ns != "" and ew != "" else "") + ew) if ns + ew != "" else "here"

func slot_at(p: Vector2) -> int:
	for id in cities:
		for s in plots_of(cities[id]):
			if rect_of(s).has_point(p): return s
	return -1

var edit_on := false   # changes to the map only while the Edit button is on

# ---------- start ----------
func _init(m: Node3D) -> void:
	main = m

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shared-mock="): mock = a.substr(14)
	_load_tasks()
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
	# tell the map which Agentropolis this player runs, so others can see when someone is behind
	if mock == "" and not me.is_empty():
		rpc_call("ag_hello", {"p_city": me.id, "p_key": me.key, "p_version": str(ProjectSettings.get_setting("application/config/version", "0.0.0"))}, func(_ok, _r): pass)

var versions := {}   # city id -> the Agentropolis version its owner last opened

## "" when the owner runs the same version as this one (or newer); else a short note.
func version_note(city_id: String) -> String:
	var v := str(versions.get(city_id, ""))
	var mine := str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	if v == "": return "Their Agentropolis is older than 1.7.1 (it doesn't say its version yet), so their screen can show some things differently. Ask them to update: Update button, or close and reopen."
	if _ver(v) < _ver(mine): return "They use Agentropolis %s (yours is %s): until they update, some things look different on their screen." % [v, mine]
	return ""

static func _ver(v: String) -> int:
	var p := v.split(".")
	return int(p[0]) * 10000 + (int(p[1]) if p.size() > 1 else 0) * 100 + (int(p[2]) if p.size() > 2 else 0)

var clock := 0.0
func _process(dt: float) -> void:
	clock += dt
	if not me.is_empty() and mock == "":
		req_t -= dt
		if req_t <= 0: req_t = 60.0; load_requests(); _idea_tick()
	for tr in traffics.values(): tr.step(dt)
	var now := fmod(Time.get_unix_time_from_system(), 86400.0)
	for a in anims_of.values(): CityModel.step(a, now)
	if not jobs.is_empty(): _run_jobs()
	elif _more: draw()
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
	var t0 := Time.get_ticks_msec()
	h.request_completed.connect(func(res, code, _hd, body):
		h.queue_free()
		Trace.mark("map: %s — %d KB in %d ms (result %d, HTTP %d)" % [path.get_slice("?", 0), body.size() / 1024, Time.get_ticks_msec() - t0, res, code])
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
	# a light check first; only the cities that changed are downloaded again
	_fetch_json("ag_cities?select=id,slot,lands,moves_used,name,owner_name,color,updated_at,app_version,seen_at&order=slot", func(cs):
		if not (cs is Array): online = false; return
		online = true
		var mine := _ver(str(ProjectSettings.get_setting("application/config/version", "0.0.0")))
		for c in cs:
			if not (c is Dictionary): continue
			var v := str(c.get("app_version", "")) if c.get("app_version") != null else ""
			versions[str(c.get("id", ""))] = v
			# a friend already runs a newer Agentropolis: fetch it now, so everyone sees the same city
			if v != "" and _ver(v) > mine and main.feed: main.feed.check_soon()
		var want: Array = []
		var keep := {}
		for c in cs:
			if not (c is Dictionary) or int(c.get("slot", -1)) < 0 or int(c.slot) >= cells().size(): continue
			var id := str(c.id); keep[id] = c
			if not cache.has(id) or str(cache[id].updated_at) != str(c.updated_at): want.append(id)
		var gone := false
		for id in cache.keys():
			if not keep.has(id): cache.erase(id); gone = true
		if want.is_empty():
			if gone: _publish()
			return
		var ids := ",".join(want)
		_fetch_json("ag_cities?select=id,roads,extras&id=in.(%s)" % ids, func(full):
			_fetch_json("ag_buildings?select=city_id,key,data,shared_with&city_id=in.(%s)&limit=20000" % ids, func(bs):
				_fetch_json("ag_links?select=city_id,a,b,type,note&city_id=in.(%s)&limit=40000" % ids, func(ls):
					if not (full is Array and bs is Array and ls is Array): return
					var light: Array = []
					for id in want: light.append(keep[id])
					_take(light, full, bs, ls)
					_publish()))))

## Puts downloaded cities into the cache.
func _take(cs: Array, full: Array, bs: Array, ls: Array) -> void:
	for c0 in cs:
		var c: Dictionary = c0.duplicate()
		c["roads"] = []; c["extras"] = {}; c["buildings"] = []; c["shared"] = {}; c["links"] = []
		cache[str(c.id)] = c
	for f in full:
		var id := str(f.get("id", ""))
		if not cache.has(id): continue
		if f.get("roads") is Array: cache[id].roads = f.roads
		if f.get("extras") is Dictionary: cache[id].extras = f.extras
	for b in bs:
		var id := str(b.get("city_id", ""))
		if not cache.has(id) or not (b.get("data") is Dictionary): continue
		cache[id].buildings.append(b.data)
		cache[id].shared[str(b.key)] = b.get("shared_with", []) if b.get("shared_with") is Array else []
	for l in ls:
		var id := str(l.get("city_id", ""))
		if cache.has(id): cache[id].links.append(l)

## Friends' apps whose new versions make a plane take off: from their city's airport, or the capital's.
func _watch_releases() -> void:
	release_targets = {}
	for id in cities:
		var c: Dictionary = cities[id]
		if int(c.slot) == 0: continue
		var airport := ""
		for d in c.buildings:
			var k := str(d.key).to_lower(); var nm := str(d.get("name", "")).to_lower()
			if k in ["aeroporto", "airport"] or nm.contains("aeroporto") or nm.contains("airport"): airport = gkey(int(c.slot), str(d.key)); break
		for d in c.buildings:
			if not (str(d.get("category", "app")) in ["app", "version"]): continue
			var col := Color.html(str(d.color)) if Color.html_is_valid(str(d.get("color", ""))) else Color("#5b7fa6")
			var t := {"name": str(d.name), "color": col, "airport": airport if airport != "" else "aeroporto"}
			var repo := str(d.get("repo", "")).to_lower()
			if repo != "" and not release_targets.has("gh:" + repo): release_targets["gh:" + repo] = t
			var vu := str(d.get("version_url", ""))
			if vu.begins_with("https://") and not release_targets.has("url:" + vu): release_targets["url:" + vu] = t
	if main.feed: main.feed.watch = release_targets

func _publish() -> void:
	cities = cache
	if ui and ui.edit_btn: ui.edit_btn.visible = not me.is_empty()
	if ui and ui.req_btn: ui.req_btn.visible = not me.is_empty()
	_watch_releases()
	city_links = {}
	for id in cache: city_links[id] = cache[id].links
	draw()

func _apply(cs: Array, bs: Array, ls: Array) -> void:
	cache = {}
	_take(cs, cs, bs, ls)
	_publish()

# ---------- drawing ----------
func _city_sig(c: Dictionary) -> String:
	return "%s|%s|%s" % [c.updated_at, JSON.stringify(c.shared), JSON.stringify(city_links.get(c.id, []))]

var _more := false
var jobs: Array = []        # [city id, its node, building] waiting to be built
var instant := false        # screenshots for tests: build everything at once
var _job_t0 := 0

## Builds friends' buildings for at most a few milliseconds per frame, so the city keeps moving
## while they appear (a big city used to freeze the app for a second or more).
func _run_jobs() -> void:
	if _job_t0 == 0: _job_t0 = Time.get_ticks_msec()
	var t0 := Time.get_ticks_usec()
	var slice := 9000 if OS.has_feature("mobile") else 6000
	if instant: slice = 100000000
	while not jobs.is_empty() and Time.get_ticks_usec() - t0 < slice:
		var j: Array = jobs.pop_front()
		var id: String = j[0]
		if not nodes.has(id) or nodes[id] != j[1] or not is_instance_valid(j[1]): continue   # that city was redrawn meanwhile
		var b: Dictionary = j[2]
		main.add_building(b)
		if anims_of.has(id): anims_of[id].append_array(b.get("anims", []))
	if jobs.is_empty():
		Trace.mark("friends' buildings built (spread over %d ms)" % (Time.get_ticks_msec() - _job_t0))
		for id in nodes: Geo.cull_small(nodes[id])
		for b in main.data.buildings:
			if b.get("budget") is Dictionary and int(b.budget.get("skipped", 0)) > 0 and not b.budget.get("told", false):
				b.budget["told"] = true
				Trace.mark("%s: %d shapes left out (too many for this device)" % [str(b.get("city_name", "")), int(b.budget.skipped)])
		_job_t0 = 0
		_more = true   # now the frontiers and the connection lines

func draw() -> void:
	var changed := false
	for id in nodes.keys():
		if not cities.has(id) or drawn_sig.get(id, "") != _city_sig(cities[id]):
			_undraw(id); changed = true
	# one city per frame, so the window never freezes while friends' cities are built
	for id in cities:
		var c: Dictionary = cities[id]
		if c.slot == 0 or nodes.has(id): continue
		var t0 := Time.get_ticks_msec()
		_draw_city(c); drawn_sig[id] = _city_sig(c)
		Trace.mark("%s's city drawn in %d ms" % [str(c.owner_name), Time.get_ticks_msec() - t0])
		_more = true
		return
	# frontiers and connection lines wait until every building of every city is up
	if not jobs.is_empty(): return
	if _more: _more = false; changed = true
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
	nodes.erase(id); drawn_sig.erase(id); traffics.erase(id); anims_of.erase(id)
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

## A city's streets in world space: [{pts: [Vector2], w: width, path: bool}].
func _roads_of(c: Dictionary) -> Array:
	var out: Array = []
	var ctr := center_of(int(c.slot))
	for r in c.roads:
		if not (r is Dictionary): continue
		var pts: Array = []
		for p in r.get("pts", []):
			if p is Array and p.size() >= 2: pts.append(ctr + Vector2(float(p[0]), float(p[1])))
		if pts.size() >= 2: out.append({"pts": pts, "w": clampf(float(r.get("width", RW * 2)), 1.0, 30.0), "path": str(r.get("kind", "road")) == "path"})
	if out.is_empty():
		# no streets given: a street every 48 m, like the capital's, kept off the buildings
		var pads: Array = []
		for b in c.buildings:
			if str(b.get("category", "")) == "decor": continue
			pads.append(Rect2(ctr + Vector2(float(b.x) - float(b.w) / 2 - 2.5, float(b.z) - float(b.d) / 2 - 2.5), Vector2(float(b.w) + 5, float(b.d) + 5)))
		var river := Rect2(RIVER_X - RIVER_W / 2 - 6, -100000, RIVER_W + 12, 200000)
		pads.append(river)
		for ps in plots_of(c):
			var pc := center_of(ps); var pr0 := rect_of(ps).grow(-14)
			var xs: Array = []; var zs: Array = []
			var v := pc.x + 24.0 - ceilf((pc.x + 24.0 - pr0.position.x) / 48.0) * 48.0
			while v <= pr0.end.x:
				if v >= pr0.position.x: xs.append(v)
				v += 48.0
			v = pc.y + 24.0 - ceilf((pc.y + 24.0 - pr0.position.y) / 48.0) * 48.0
			while v <= pr0.end.y:
				if v >= pr0.position.y: zs.append(v)
				v += 48.0
			var segs: Array = []
			for x in xs:
				for k in range(zs.size() - 1): segs.append([Vector2(x, zs[k]), Vector2(x, zs[k + 1])])
			for z in zs:
				for k in range(xs.size() - 1): segs.append([Vector2(xs[k], z), Vector2(xs[k + 1], z)])
			for seg in segs:
				var hit := false
				for pr in pads:
					if _seg_hits(seg[0], seg[1], pr): hit = true; break
				if not hit: out.append({"pts": [seg[0], seg[1]], "w": RW * 2, "path": false})
	return out

static func _seg_hits(a: Vector2, b: Vector2, r: Rect2) -> bool:
	for i in range(11):
		if r.has_point(a.lerp(b, i / 10.0)): return true
	return false

## Streets as single straight pieces joined at named crossings, the way the traffic drives them.
func _traffic_roads(roads: Array, solid := []) -> Array:
	var out: Array = []
	var nk := func(p: Vector2) -> String: return "p:%d:%d" % [roundi(p.x), roundi(p.y)]
	for r in roads:
		if r.path or r.w < 4.5: continue
		var pts: Array = r.pts
		for i in range(1, pts.size()):
			var a: Vector2 = pts[i - 1]; var b: Vector2 = pts[i]
			if a.distance_to(b) < 1.0: continue
			var through := false
			for box in solid:
				if _seg_hits(a, b, box): through = true; break
			if through: continue
			out.append({"pts": [[a.x, a.y], [b.x, b.y]], "ends": [nk.call(a), nk.call(b)], "drive": false, "street": "h"})
	return out

func _nodes_of(roads: Array) -> Array:
	var out: Array = []
	for r in roads:
		if r.path: continue
		for p in [r.pts[0], r.pts[-1]]:
			if not out.has(p): out.append(p)
	return out

const GROUNDS := {"grass": 0, "asphalt": 1, "paving": 2, "concrete": 3, "plaza": 4, "sand": 5, "brick": 7, "plaster": 8, "wood": 10}
const TREE_TYPES := ["broad", "pine", "cyp", "palm", "birch", "bush"]

## A plot's ground; where the river crosses it, the ground opens for the river, its bed and its stone banks.
func _land(G: Node3D, pr: Rect2, m: Material) -> void:
	if not (RIVER_X > pr.position.x and RIVER_X < pr.end.x):
		Geo.add(G, Geo.box(pr.size.x, 2, pr.size.y), m, Vector3(pr.get_center().x, -1, pr.get_center().y), Vector3.ZERO, false)
		return
	var rg := RIVER_W / 2
	for span in [[pr.position.x, RIVER_X - rg], [RIVER_X + rg, pr.end.x]]:
		var w: float = span[1] - span[0]
		if w > 0.5: Geo.add(G, Geo.box(w, 2, pr.size.y), m, Vector3((span[0] + span[1]) / 2.0, -1, pr.get_center().y), Vector3.ZERO, false)
	Geo.add(G, Geo.box(RIVER_W, 1, pr.size.y), Geo.ground(6), Vector3(RIVER_X, -1.4, pr.get_center().y), Vector3.ZERO, false)
	for sd in [-1, 1]:
		Geo.add(G, Geo.box(0.8, 1.6, pr.size.y), Geo.ground(4), Vector3(RIVER_X + sd * (rg - 0.4), -0.8, pr.get_center().y), Vector3.ZERO, false)

## A street that crosses the river gets a bridge: a stone deck with railings and lamps.
func _bridges(G: Node3D, roads: Array) -> void:
	var rail := Geo.mat(0xb8bec6, 0.8, 0.3)
	for r in roads:
		var pts: Array = r.pts
		for i in range(1, pts.size()):
			var a: Vector2 = pts[i - 1]; var b: Vector2 = pts[i]
			if (a.x - RIVER_X) * (b.x - RIVER_X) > 0 or absf(b.x - a.x) < 0.01: continue
			var t := (RIVER_X - a.x) / (b.x - a.x)
			var c := a.lerp(b, t); var d := (b - a).normalized()
			var ang := atan2(d.x, d.y)
			var span := RIVER_W / maxf(0.25, absf(d.x)) + 2.0; var half: float = r.w / 2.0 + 2.2
			var g := Node3D.new(); g.position = Vector3(c.x, 0, c.y); g.rotation.y = ang; G.add_child(g)
			Geo.add(g, Geo.box(half * 2, 0.7, span), Geo.ground(3), Vector3(0, -0.34, 0), Vector3.ZERO, false)
			for sd in [-1, 1]:
				Geo.add(g, Geo.box(0.35, 0.35, span), Geo.ground(4), Vector3(sd * (half - 0.17), 0.17, 0))
				Geo.add(g, Geo.box(0.1, 0.1, span), rail, Vector3(sd * (half - 0.17), 1.15, 0))
				for e in [-1, 1]:
					Geo.add(g, Geo.box(0.9, 2.6, 0.9), Geo.ground(4), Vector3(sd * (half - 0.17), 1, e * (span / 2 - 0.2)))
					Geo.add(g, Geo.sphere(0.28, 10), Geo.mat(0xffe2b0, 0, 0.5, 4.0), Vector3(sd * (half - 0.17), 2.5, e * (span / 2 - 0.2)), Vector3.ZERO, false)

func _ground_mat(kind: String) -> Material:
	if kind == "water": return CityModel.material({"mat": "water"})[1]
	if kind == "snow": return Geo.mat(0xf2f5f8, 0, 0.9)
	return Geo.ground(GROUNDS.get(kind, 0))

func _draw_city(c: Dictionary) -> void:
	var slot: int = c.slot
	var ctr := center_of(slot)
	var G := Node3D.new(); G.name = "City%d" % slot; main.add_child(G); nodes[c.id] = G
	var col := Color.html(c.color) if Color.html_is_valid(str(c.color)) else Color("#5b7fa6")
	var ex: Dictionary = c.get("extras", {}) if c.get("extras") is Dictionary else {}
	# the ground, then the areas the city drew on it (water, plazas, sand...)
	for ps in plots_of(c):
		_land(G, rect_of(ps), _ground_mat(str(ex.get("ground", "grass"))))
	var areas = ex.get("areas", [])
	var by_kind := {}
	if areas is Array:
		for a in areas.slice(0, 400):
			if not (a is Dictionary) or not (a.get("points") is Array): continue
			var poly := PackedVector2Array()
			for q in a.points.slice(0, 300):
				if q is Array and q.size() >= 2: poly.append(ctr + Vector2(clampf(float(q[0]), -200, 200), clampf(float(q[1]), -200, 200)))
			if poly.size() < 3: continue
			var tri := Geometry2D.triangulate_polygon(poly)
			var kind := str(a.get("type", "grass"))
			if not by_kind.has(kind):
				var st0 := SurfaceTool.new(); st0.begin(Mesh.PRIMITIVE_TRIANGLES); by_kind[kind] = st0
			var st: SurfaceTool = by_kind[kind]
			var y := 0.02 if kind == "water" else 0.035
			for i in range(0, tri.size(), 3):
				for j in [0, 2, 1]:
					var v: Vector2 = poly[tri[i + j]]
					st.set_normal(Vector3.UP); st.set_uv(v); st.add_vertex(Vector3(v.x, y, v.y))
	for kind in by_kind:
		var m: Material = _ground_mat(kind)
		if m is StandardMaterial3D: m = (m as StandardMaterial3D).duplicate(); (m as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
		Geo.add(G, Geo.commit(by_kind[kind]), m, Vector3.ZERO, Vector3.ZERO, false)
	# trees and flower beds
	var trees: Array = []; var beds: Array = []
	var tl = ex.get("trees", [])
	if tl is Array:
		for t in tl.slice(0, 4000):
			if not (t is Dictionary): continue
			var p := ctr + Vector2(clampf(float(t.get("x", 0)), -200, 200), clampf(float(t.get("z", 0)), -200, 200))
			var ty := str(t.get("type", ""))
			if ty == "flowers": beds.append([p.x, p.y, clampf(float(t.get("scale", 1.2)), 0.3, 4)])
			else: trees.append([p.x, p.y, clampf(float(t.get("scale", 1.0)), 0.2, 4.0), ty if TREE_TYPES.has(ty) else ""])
	if not trees.is_empty() or not beds.is_empty():
		var trng := RandomNumberGenerator.new(); trng.seed = 300 + slot
		Trees.plant(G, trees, beds, trng)
	# streets (any shape and width) and paths
	var roads := _roads_of(c)
	var deck := SurfaceTool.new(); deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pave := SurfaceTool.new(); pave.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paint := SurfaceTool.new(); paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	_bridges(G, roads)
	var n_road := 0; var n_path := 0
	for r in roads:
		var pts: Array = r.pts
		for i in range(1, pts.size()):
			_street(deck, pave, paint, pts[i - 1], pts[i], r.w, r.path)
		for p in pts: _joint(deck, pave, p, r.w, r.path)
		if r.path: n_path += 1
		else: n_road += 1
	if n_road > 0:
		Geo.add(G, Geo.commit(deck), Geo.ground(1), Vector3.ZERO, Vector3.ZERO, false)
		Geo.add(G, paint.commit(), Geo.mat(0xdedcd2, 0, 0.6, 0.15, 0x8a8a80), Vector3.ZERO, Vector3.ZERO, false)
	if n_road + n_path > 0: Geo.add(G, Geo.commit(pave), Geo.ground(2), Vector3.ZERO, Vector3.ZERO, false)
	# the buildings and objects, as the city made them
	var ks: Array = []
	var anims: Array = []
	var budget := {"verts": 900000 if OS.has_feature("mobile") else 4000000, "lights": ([0, 4, 8, 8] if OS.has_feature("mobile") else [4, 12, 24, 32])[Settings.level()]}
	var pads := SurfaceTool.new(); pads.begin(Mesh.PRIMITIVE_TRIANGLES)
	var npads := 0
	var land: Array = []
	for ps in plots_of(c): land.append(rect_of(ps))
	for d in c.buildings:
		var k := gkey(slot, str(d.key))
		var decor := str(d.get("category", "")) == "decor"
		var on_land := false
		for lr in land:
			if lr.has_point(ctr + Vector2(float(d.x), float(d.z))): on_land = true
		if not on_land: continue
		var b := {"key": k, "name": str(d.name), "full": "%s · %s" % [d.name, c.name], "kind": str(d.kind) if str(d.kind) != "" else str(c.name),
			"desc": str(d.desc), "ctx": "", "x": ctr.x + float(d.x), "z": ctr.y + float(d.z), "y0": 0.0,
			"color": (str(d.color).substr(1).hex_to_int() if str(d.color).length() == 7 else 0x5b7fa6), "h": float(d.h), "pad": [float(d.w), float(d.d)],
			"sub": str(d.category) in ["section", "version", "docs"], "sec": false, "plat": "", "docs": false, "ind": false, "portal": false,
			"sign": "", "parent": "", "conn": 0, "arch": str(d.arch), "guest": true, "auto": false, "handsOff": false, "link": "", "match": "", "labelY": 0, "top": 10.0,
			"city_id": c.id, "city_slot": slot, "city_name": str(c.name), "owner": str(c.owner_name), "local": str(d.key), "category": str(d.category),
			"url": str(d.get("url", "")), "download": str(d.get("download", "")), "repo": str(d.get("repo", "")), "shared_with": c.shared.get(str(d.key), []), "data": d,
			"decor": decor, "rot": float(d.get("rot", 0)), "budget": budget, "rules": int(ex.get("model_rules", 1))}
		if bool(d.get("lot", true)) and not decor:
			Geo.quad_at(pads, Vector2(b.x, b.z), b.pad[0], b.pad[1], 0.04); npads += 1
		jobs.append([c.id, G, b])   # built a few at a time, between frames (see _run_jobs)
		ks.append(k)
	if npads > 0: Geo.add(G, Geo.commit(pads), Geo.ground(3), Vector3.ZERO, Vector3.ZERO, false)
	keys_of[c.id] = ks
	anims_of[c.id] = anims
	# life in the streets: its own cars, buses and people
	# cars and buses never drive through the city's buildings: stretches of road under one are left out
	var solid: Array = []
	for d in c.buildings:
		if str(d.get("category", "")) == "decor": continue
		var w := float(d.get("w", 10)); var dd := float(d.get("d", 10))
		solid.append(Rect2(ctr.x + float(d.x) - w / 2 + 0.8, ctr.y + float(d.z) - dd / 2 + 0.8, maxf(0.5, w - 1.6), maxf(0.5, dd - 1.6)))
	var tr_roads := _traffic_roads(roads, solid)
	if tr_roads.size() >= 2:
		var mobile := OS.has_feature("mobile")
		var w := World.new(G, {"R": 0, "xMin": 0, "HALF": 0.0, "RIVER_X": 0.0}, null)
		var tr := Traffic.new(G, {"roads": tr_roads}, w)
		tr.rng.seed = 100 + slot
		tr.build(mini(tr_roads.size(), 10 if mobile else 28), mini(tr_roads.size() * 2, 16 if mobile else 50))
		traffics[c.id] = tr
	if int(ex.get("model_rules", 1)) > 2:
		var up := Geo.label("UPDATE AGENTROPOLIS TO SEE THIS CITY AS ITS OWNER MADE IT", Color("#ffd84a"), 40, 10); up.pixel_size = 0.0007; up.position = Vector3(ctr.x, 14, ctr.y + 150); up.visibility_range_begin = 380.0; G.add_child(up)
	# an empty plot says what to do
	if c.buildings.is_empty():
		var own := str(c.id) == str(me.get("id", ""))
		var e := Geo.label("YOUR PLOT" if own else "%s'S PLOT" % str(c.owner_name).to_upper(), Color("#ffe08a"), 64, 12)
		e.pixel_size = 0.0008; e.position = Vector3(ctr.x, 5, ctr.y)
		var e2 := Geo.label("Click here, or press My city › Paste your city file" if own else "Their city is on its way", Color(0.9, 0.93, 1.0), 32, 8)
		e2.pixel_size = e.pixel_size; e2.offset = Vector2(0, -64); e.add_child(e2); G.add_child(e)
	# its name, at the plot's front edge, shown only from afar (zoomed out over the map): close up it
	# disappears, so it never covers the city you are looking at
	var l := Geo.label(str(c.name).to_upper(), col.lightened(0.45), 56, 12)
	l.pixel_size = 0.0008; l.position = Vector3(ctr.x, 16, ctr.y + 175)
	l.visibility_range_begin = 380.0
	var sub := Geo.label("%s's city" % c.owner_name, Color(0.86, 0.9, 1.0), 30, 8); sub.pixel_size = l.pixel_size; sub.offset = Vector2(0, -58)
	sub.visibility_range_begin = 380.0
	l.add_child(sub); G.add_child(l)

const RW := 1.6
func _street(deck: SurfaceTool, pave: SurfaceTool, paint: SurfaceTool, a: Vector2, b: Vector2, w := RW * 2, path := false) -> void:
	if path:
		Geo.strip(pave, a, b, w, 0.1); return
	Geo.strip(deck, a, b, w, 0.12)
	var d := (b - a).normalized(); var n := Vector2(-d.y, d.x)
	for sd in [-1, 1]:
		Geo.strip(pave, a + n * sd * (w / 2 + 0.78), b + n * sd * (w / 2 + 0.78), 1.36, 0.08)
	var L := a.distance_to(b); var t := 5.0
	while t < L - 5.0:
		Geo.strip(paint, a + d * t, a + d * (t + 1.4), 0.12, 0.14); t += 4.2

func _joint(deck: SurfaceTool, pave: SurfaceTool, c: Vector2, w := RW * 2, path := false) -> void:
	if path:
		Geo.quad_at(pave, c, w, w, 0.1); return
	Geo.quad_at(deck, c, w, w, 0.12)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			Geo.quad_at(pave, c + Vector2(sx, sz) * (w / 2 + 0.78), 1.36, 1.36, 0.08)

# ---------- frontiers, gates and the roads between cities ----------
func _occupied() -> Dictionary:
	var occ := {0: {"id": "", "name": "Capital", "owner_name": "Alfredo", "color": "#7b54d6"}}
	for id in cities:
		for s in plots_of(cities[id]): occ[s] = cities[id]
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
		var r := Rect2(bb.x - float(bb.pad[0]) / 2, bb.z - float(bb.pad[1]) / 2, float(bb.pad[0]), float(bb.pad[1]))
		if bb.key == "aeroporto": r = Rect2(Vector2(bb.x, bb.z) + Airport.AREA.position, Airport.AREA.size)
		if _seg_hits(a, b, r.grow(3)): return false
	return true

func _draw_frontiers() -> void:
	if frontier: frontier.free()
	frontier = Node3D.new(); frontier.name = "Frontiers"; main.add_child(frontier)
	var occ := _occupied()
	if occ.size() < 2: return
	# the capital's lawn reaches its border
	for span in [[CAP.position.x, RIVER_X - RIVER_W / 2], [RIVER_X + RIVER_W / 2, CAP.end.x]]:
		var w: float = span[1] - span[0]
		Geo.add(frontier, Geo.box(w, 2, CAP.size.y), Geo.ground(0), Vector3((span[0] + span[1]) / 2.0, -1.03, CAP.get_center().y), Vector3.ZERO, false)
	# the river runs on past the capital, through the plots north and south of it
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
		var nbs := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
		for i in range(4):
			var nb: Vector2i = cell_of(s) + nbs[i]
			if by_cell.has(nb) and s != 0 and int(by_cell[nb]) != 0 and str(occ[int(by_cell[nb])].get("id", "")) == str(occ[s].get("id", "")): continue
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
	var same := sa != 0 and sb != 0 and str(occ[sa].get("id", "")) == str(occ[sb].get("id", ""))
	var edge: float = ra.end.x if horiz else ra.end.y
	var edge_b: float = rb.position.x if horiz else rb.position.y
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
	var gb := Vector2(edge_b, along) if horiz else Vector2(along, edge_b)
	if gp.distance_to(gb) > 0.5:
		_street(deck, pave, paint, gp, gb); _joint(deck, pave, gb)
		_bridges(frontier, [{"pts": [gp, gb], "w": RW * 2}])
	# the road on each side: from the border to the nearest street of that city
	for pair in [[sa, start_a, gp], [sb, start_b, gb]]:
		var s: int = pair[0]; var from: Vector2 = pair[1]
		var gp2: Vector2 = pair[2]
		if s == 0:
			if from != Vector2.INF: _street(deck, pave, paint, from, gp2); _joint(deck, pave, from)
			continue
		var id := owner_of_slot(s)
		if id == "": continue
		var ns := _nodes_of(_roads_of(cities[id]))
		var pr2 := rect_of(s)
		ns = ns.filter(func(q): return pr2.has_point(q))
		if ns.is_empty(): continue
		var near: Vector2 = ns[0]
		for p in ns:
			if p.distance_to(gp2) < near.distance_to(gp2): near = p
		var corner := Vector2(near.x, gp2.y) if horiz else Vector2(gp2.x, near.y)
		if corner.distance_to(gp2) > 0.5: _street(deck, pave, paint, gp2, corner)
		if corner.distance_to(near) > 0.5:
			_street(deck, pave, paint, corner, near); _joint(deck, pave, corner)
	_joint(deck, pave, gp)
	if same: return   # two plots of the same city: just the road, no gate
	gp = (gp + gb) / 2.0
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
	return owner_of_slot(slot)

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

# ---------- requests to Claude from friends' cities (the city feed) ----------
## A city's fire station: the building with the key "bombeiros" or "fire", else the one with the most
## "fire" (Bug fixes) connections. "" when the city has none.
func fire_station_of(c: Dictionary) -> String:
	if c.is_empty(): return ""
	for want in ["bombeiros", "fire"]:
		for d in c.buildings:
			if str(d.get("key", "")) == want: return want
	var n := {}
	for l in city_links.get(str(c.id), []):
		if str(l.get("type", "")) != "fire": continue
		for e in [str(l.get("a", "")), str(l.get("b", ""))]:
			if e != "" and not "/" in e and _has_key(c, e): n[e] = int(n.get(e, 0)) + 1
	var best := ""
	for k in n:
		if best == "" or n[k] > n[best]: best = k
	return best

## The apps the fire station looks after (its "fire" connections), as keys of that city.
func fire_apps_of(c: Dictionary) -> Array:
	var st := fire_station_of(c)
	var out: Array = []
	if st == "": return out
	for l in city_links.get(str(c.id), []):
		if str(l.get("type", "")) != "fire": continue
		var a := str(l.get("a", "")); var b := str(l.get("b", ""))
		var other := b if a == st else (a if b == st else "")
		if other != "" and not "/" in other and other != st and _has_key(c, other) and not out.has(other): out.append(other)
	return out

## The map key of a feed row: the capital's own key, or "n<slot>-<key>" in a friend's city ("" if not on the map).
func row_key(r: Dictionary) -> String:
	var cid = r.get("city_id")
	if cid == null or str(cid) == "": return str(r.get("building", ""))
	if not cities.has(str(cid)): return ""
	return gkey(int(cities[str(cid)].slot), str(r.get("building", "")))

func is_my_task(task_id: String) -> bool:
	return my_tasks.has(task_id)

func _load_tasks() -> void:
	if not FileAccess.file_exists(TASKS_FILE): return
	var j = JSON.parse_string(FileAccess.get_file_as_string(TASKS_FILE))
	if not (j is Dictionary): return
	var now := Time.get_unix_time_from_system()
	for id in j:
		if j[id] is Dictionary and now - float(j[id].get("at", 0)) < 7 * 86400: my_tasks[id] = j[id]

func _save_tasks() -> void:
	var f := FileAccess.open(TASKS_FILE, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(my_tasks))

## Records a request sent from a building of my city (or of a project shared with me) in the city feed,
## so the whole map sees an agent (or a fire truck) at work there. Only this device knows what it is.
func start_task(b: Dictionary, kind: String, text: String) -> String:
	if me.is_empty() or not b.has("city_id") or mock != "": return ""
	var task_id := "ag-%s-%d" % [String.num_int64(int(Time.get_unix_time_from_system() * 1000), 36), randi() % 1000]
	my_tasks[task_id] = {"key": str(b.key), "host": str(b.city_id), "local": str(b.local), "kind": kind, "text": text.left(140), "at": Time.get_unix_time_from_system(), "state": "working"}
	_save_tasks()
	rpc_call("ag_task", {"p_city": me.id, "p_key": me.key, "p_host": str(b.city_id), "p_task": task_id, "p_building": str(b.local), "p_kind": kind, "p_state": "working"}, func(ok, r):
		if ok:
			if main.feed: main.feed.agents_soon()
		else:
			my_tasks.erase(task_id); _save_tasks()
			if ui: ui.toast("The map could not show this request at work: " + str(r), 8.0))
	return task_id

## Claude finished (done) or the request was dropped (failed): the truck or agent goes back.
func finish_task(task_id: String, state := "done") -> void:
	if not my_tasks.has(task_id) or me.is_empty(): return
	rpc_call("ag_task", {"p_city": me.id, "p_key": me.key, "p_host": str(my_tasks[task_id].host), "p_task": task_id, "p_building": str(my_tasks[task_id].local), "p_kind": str(my_tasks[task_id].kind), "p_state": state}, func(ok, r):
		if ok or str(r).contains("unknown task"):
			my_tasks[task_id]["state"] = state; _save_tasks()
			if main.feed: main.feed.agents_soon()
			if ui: ui.toast("Marked as finished: the fire truck heads back." if str(my_tasks[task_id].kind) == "bug" else "Marked as finished.", 5.0)
		elif ui: ui.toast("Not changed: " + str(r), 6.0))

## My requests still at work on a building (newest first).
func my_working_at(key: String) -> Array:
	var out: Array = []
	for id in my_tasks:
		var t: Dictionary = my_tasks[id]
		if str(t.key) == key and str(t.get("state", "working")) == "working": out.append(id)
	out.sort_custom(func(a, b): return float(my_tasks[a].at) > float(my_tasks[b].at))
	return out

# ---------- what I may change ----------
func my_city() -> Dictionary:
	return cities.get(str(me.get("id", "")), {})

func can_edit(b: Dictionary) -> bool:
	if me.is_empty() or not b.has("city_id"): return false
	return str(b.city_id) == str(me.id) or (b.shared_with as Array).has(str(me.id))

## The Ideas Lab's suggestions for the capital's apps (only the capital's owner reads and decides them).
var ideas: Array = []
var _idea_t := 0
var _ideas_sig := ""
func _idea_tick() -> void:
	_idea_t -= 1
	if _idea_t <= 0: _idea_t = 5; load_ideas()   # every 5 minutes

func load_ideas(then := Callable()) -> void:
	if me.is_empty() or int(me.get("slot", -1)) != 0: return
	rpc_call("ag_ideas", {"p_city": me.id, "p_key": me.key}, func(ok, r):
		if not ok or not (r is Array): return
		ideas = r
		var fresh := ideas.filter(func(x): return x.status == "new")
		# a new batch: say so once, and the Ideas Lab's panel has them
		var seen: Array = []
		if FileAccess.file_exists("user://ideas_seen.json"):
			var j = JSON.parse_string(FileAccess.get_file_as_string("user://ideas_seen.json"))
			if j is Array: seen = j
		var unseen := fresh.filter(func(x): return not seen.has(str(x.id)))
		if not unseen.is_empty():
			ui.toast("Ideas Lab: %d new idea%s for your apps. Click the Ideas Lab to accept, refuse or keep them for later." % [unseen.size(), "" if unseen.size() == 1 else "s"], 9.0)
			var f := FileAccess.open("user://ideas_seen.json", FileAccess.WRITE)
			if f: f.store_string(JSON.stringify(ideas.map(func(x): return str(x.id))))
		var sig := JSON.stringify(ideas)
		if sig != _ideas_sig:
			_ideas_sig = sig
			if ui.cur == "ideas": main.open("ideas")
		if then.is_valid(): then.call())

func set_idea(id: String, status: String, then: Callable) -> void:
	rpc_call("ag_idea_set", {"p_city": me.id, "p_key": me.key, "p_id": id, "p_status": status}, func(ok, r):
		if not ok: ui.toast("Couldn't save that: " + str(r), 7.0); return
		for x in ideas:
			if str(x.id) == id: x.status = status
		then.call())

## Requests between cities: only the sender and the receiver can read them (with their city keys).
var _req_sig := ""
func load_requests() -> void:
	if me.is_empty(): return
	rpc_call("ag_requests", {"p_city": me.id, "p_key": me.key}, func(ok, r):
		if not ok or not (r is Dictionary): return
		var before := inbox.filter(func(x): return x.status == "new").size()
		inbox = r.get("inbox", []); sent = r.get("sent", [])
		_answers()
		var now_new := inbox.filter(func(x): return x.status == "new").size()
		if ui:
			ui.set_requests_badge(now_new)
			if now_new > before and before >= 0 and req_t > 0: ui.toast("New request from %s: press Requests at the top." % str(inbox[0].from_owner), 8.0)
			# the open panel is redrawn only when something changed (ticked boxes stay ticked)
			var sig := JSON.stringify([inbox, sent])
			if sig != _req_sig:
				_req_sig = sig
				if ui.cur == "__req": ui.open_requests()
				elif ui.cur == "__reqhist": ui.open_request_history())

## A popup when someone answers one of my requests (only once per answer).
func _answers() -> void:
	var path := "user://request_answers.json"
	var first := not FileAccess.file_exists(path)
	var seen := {}
	if not first:
		var j = JSON.parse_string(FileAccess.get_file_as_string(path))
		if j is Dictionary: seen = j
	var changed := false
	for r in sent:
		var id := str(r.get("id", "")); var st := str(r.get("status", "new"))
		if id == "" or seen.get(id, "new") == st: continue
		seen[id] = st; changed = true
		if not first and ui: ui.show_answer(r)
	if changed or first:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f: f.store_string(JSON.stringify(seen))

## Drag and drop: only buildings and objects of my own city.
func can_move(key: String) -> bool:
	if key == "" or me.is_empty() or not edit_on: return false
	var b: Dictionary = main.idx.get(key, {})
	return b.has("city_id") and str(b.city_id) == str(me.id)

func clamp_to_my_plot(p: Vector2) -> Vector2:
	var c := my_city()
	if p == Vector2.INF or c.is_empty(): return Vector2.INF
	var best := Vector2.INF
	for s in plots_of(c):
		var r := rect_of(s).grow(-4)
		var q := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
		if best == Vector2.INF or q.distance_to(p) < best.distance_to(p): best = q
	return best

func on_my_land(p: Vector2) -> bool:
	var c := my_city()
	if c.is_empty() or p == Vector2.INF: return false
	for s in plots_of(c):
		if rect_of(s).grow(-4).has_point(p): return true
	return false

func dropped(b: Dictionary) -> void:
	var c := my_city()
	if c.is_empty(): return
	var ctr := center_of(int(c.slot))
	for d in c.buildings:
		if str(d.key) == str(b.local):
			d.x = snappedf(b.x - ctr.x, 0.1); d.z = snappedf(b.z - ctr.y, 0.1)
			if is_instance_valid(b.node): d["rot"] = snappedf(fposmod(rad_to_deg(b.node.rotation.y) + 180.0, 360.0) - 180.0, 1.0)
	put_mine(func(ok):
		if ok: ui.toast("Moved.", 2.0))

func save_key(j: Dictionary) -> void:
	me = {"id": str(j.id), "key": str(j.key), "slot": int(j.slot)}
	if ui and ui.edit_btn: ui.edit_btn.visible = true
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
	var payload := {"name": c.name, "owner": c.owner_name, "color": c.color, "roads": c.get("roads_in", c.roads), "extras": c.get("extras", {}), "buildings": bl, "links": city_links.get(c.id, [])}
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
	var ex := {}
	for k in ["ground", "areas", "trees"]:
		if j.has(k): ex[k] = j[k]
	# which way its models are read: files from the current prompt say so; older files keep the old way
	ex["model_rules"] = clampi(int(j.get("model_rules", 2 if int(j.get("agentropolis_city", 1)) >= 3 else 1)), 1, 2)
	return {"name": str(j.get("name", "")), "owner": str(j.get("owner", "")), "color": str(j.get("color", "")), "buildings": bl, "shared": shared, "links": ls, "roads": j.get("roads", []), "extras": ex}

func import_city(txt: String) -> void:
	var p := parse_city_file(txt)
	if p.has("error"): ui.toast(p.error, 8.0); return
	var c := my_city()
	if c.is_empty(): ui.toast("Join the map first: then your city file goes on your plot.", 7.0); return
	if p.name != "": c.name = p.name
	if p.owner != "": c.owner_name = p.owner
	if Color.html_is_valid(p.color): c.color = p.color
	c.buildings = p.buildings; c.shared = p.shared; c["roads_in"] = p.roads if p.roads is Array else []; c["extras"] = p.extras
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
	var ex: Dictionary = c.get("extras", {})
	return JSON.stringify({"agentropolis_city": 3, "model_rules": int(ex.get("model_rules", 1)), "name": c.name, "owner": c.owner_name, "color": c.color, "ground": ex.get("ground", "grass"),
		"areas": ex.get("areas", []), "trees": ex.get("trees", []), "buildings": bl, "roads": c.roads, "links": city_links.get(c.id, [])}, "  ")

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
	if not on_my_land(p):
		ui.toast("That is outside your city. Click inside your own land (inside its coloured border).", 5.0); return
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

## What other cities have, so Claude can connect my buildings to them ("city name/key").
func others_list() -> String:
	var lines: Array = []
	for b in main.data.buildings:
		if b.get("hidden", false) or b.get("decor", false): continue
		if b.has("city_id"):
			if str(b.city_id) == str(me.get("id", "")): continue
			lines.append("- %s/%s — %s (%s's city)" % [b.city_name, b.local, b.name, b.owner])
		elif not b.sub and not b.ind and not b.plat and not b.docs and b.key != "aeroporto":
			lines.append("- capital/%s — %s (Alfredo's capital): %s" % [b.key, b.name, str(b.kind)])
	if lines.is_empty(): return ""
	return "\n\nBuildings already on the map that my buildings can connect to (write \"b\" exactly like this):\n" + "\n".join(lines.slice(0, 160))

func prompt_full() -> String:
	return PROMPT + others_list()

## A request to Claude to change my city: my current city file goes with it, and Claude gives back the whole file changed.
func change_prompt(request: String) -> String:
	var fmt := PROMPT.substr(PROMPT.find("Write ONE JSON file"))
	fmt = fmt.substr(0, fmt.find("Give me the file"))
	return "I have a city of apps on the Agentropolis shared map (https://github.com/Raidex81/agentropolis). Change it as I ask below and give me back the WHOLE file my-city.json, changed, to download.\n\nWhat I want changed:\n\"\"\"\n%s\n\"\"\"\n\nKeep everything I did not ask to change exactly as it is: the same keys, places, names, texts, connections and \"model_rules\" (others may have connected their buildings to mine by key). If \"model_rules\" is 1, the existing models are already right as they are: write any new or changed parts the same way the existing ones are written (rotations in Y, X, Z order, a torus lies flat, mesh triangles clockwise). New buildings get new keys; put them in free spots inside my plot, not on a street.\n\nMy city file now:\n```json\n%s\n```\n\nThe format and its rules:\n%s\nGive me the file to download and check it is valid JSON. Then say in one or two lines what changed, and remind me: copy all its text and press My city › Paste a city file in Agentropolis.%s" % [request, export_city(), fmt, others_list()]

const PROMPT := """I want to put my city of apps into Agentropolis, a shared map where friends' cities sit next to each other (https://github.com/Raidex81/agentropolis). Make me the file my-city.json that Agentropolis imports. I have full freedom: every building and object can look exactly the way I want, and the streets and the land can have any shape.

Read my city first: the page, app or files where my city of apps is drawn — its buildings (their shapes, colours and animations), where they stand, their names and descriptions, the roads, the landscape, and EVERY connection between them (to my apps' sections and versions, to GitHub, Supabase, outside sources, and to anything of my friends'). If my city is a claude.ai artifact (a page made with Claude), read it with your artifact tools; if it is in a repository or a file, read it there. If you can't find it, ask me where it is.

Write ONE JSON file, exactly in this format:
{
  "agentropolis_city": 3,
  "model_rules": 2,
  "name": "My city's name (max 40 characters)",
  "owner": "My first name",
  "color": "#rrggbb  (the colour of my border on the map)",
  "ground": "grass | sand | paving | plaza | concrete | asphalt | snow | water  (my land's ground)",
  "areas": [ { "type": "grass | water | plaza | paving | sand | concrete | asphalt | brick | wood | snow", "points": [[x, z], [x, z], [x, z]] } ],
  "trees": [ { "x": 0, "z": 0, "type": "broad | pine | cyp | palm | birch | bush | flowers", "scale": 1 } ],
  "buildings": [
    {
      "key": "short-id (lowercase letters, digits, - or _; unique)",
      "name": "Name shown on the map (max 60)",
      "kind": "One line: what it is (max 80)",
      "desc": "What it is and does, for my friends (max 700 characters)",
      "category": "app | section | version | docs | source | service | project | decor",
      "x": 0, "z": 0, "rot": 0,
      "w": 16, "d": 16, "h": 14,
      "lot": true,
      "color": "#rrggbb",
      "arch": "a ready-made look, used only when there is no model (see below)",
      "model": { "parts": [ … ], "groups": { … } },
      "url": "https://… the app's page (or empty)",
      "download": "https://… where to download it (or empty)",
      "repo": "owner/name on GitHub (or empty) — when it publishes a new release, a plane with the app's name takes off from my city's airport (a building with the key "aeroporto" or "airport"), or from the capital's",
      "version_url": "https://… a small public JSON file with a \"version\" field, for an app that updates itself outside GitHub (or empty); everyone's Agentropolis reads it every 30 minutes",
      "parent": "key of the main app, for its sections and versions (or empty)",
      "shared_with": ["capital"]
    }
  ],
  "roads": [ { "pts": [[x, z], [x, z], …], "width": 7, "kind": "road | path" } ],
  "links": [ { "a": "key", "b": "key, or capital/key for a building in Alfredo's capital", "type": "apps | code | release | data | mail | sec | source | agents | section | platform | docs | promo | fire", "note": "" } ]
}

The land
- Metres. +x is east, +z is south (the front of a building faces +z), y is up. My land is a plot of 600 × 400 m (the same as everyone's): put my city inside x -185…185 and z -185…185; the rest of the plot is room to grow. If I add more land in the app, it continues the same coordinates (for example the next plot to the east starts 600 m further east).
- Keep my layout (same places relative to each other), scaled to fit.
- "ground", "areas" (water, plazas, sand… as outlines) and "trees" shape the landscape. At most 400 areas and 4000 trees.

Streets
- Any shape: a curved street is many short straight pieces ("pts" up to 200 points; a circle of 24 points looks round). "width" 1–30 m (cars drive on roads 4.5 m wide or more). "kind": "road" (asphalt, pavements, traffic) or "path" (paving, for people). At most 800 streets.
- With no streets at all, Agentropolis draws a street every 48 m (at -168, -120, …, 168): then put the buildings between them.

Buildings and objects
- Everything in my city is a building in the list: apps, services, and also objects (statues, fountains, benches, signs, bridges…) with "category": "decor" (no name floats above them and they can't be clicked by others).
- x, z: where it stands; rot: turn in degrees; w, d: its lot (1–80 m), h: its height (1–300 m). "lot": false = no grey lot under it.
- "model" makes it look EXACTLY as I want. If my city's buildings are drawn with code (for example three.js), rebuild each one as a model with the same shapes, sizes, colours, materials and animations. Without a model, "arch" picks a ready-made look: tower, house, mall, gift, hub, datacenter, cinema, broadcast, dome, library, post, clock, hospital, pyramid, fortress, twin, cubes, vault, restaurant, factory, silos, slab, twist.

The model
- "parts": the pieces, each one:
  { "shape": "box | cylinder | cone | sphere | hemisphere | torus | capsule | plane | quad | prism | lathe | mesh | tower | text | light",
    "pos": [x, y, z], "rot": [x, y, z] (degrees), "scale": [x, y, z] or a number,
    "color": "#rrggbb", "mat": "plain | glass | windows | brick | stone | plaster | metal | wood | concrete | paving | plaza | grass | sand | asphalt | water | light",
    "emit": 0–8 (glow), "opacity": 0.05–1, "two_sided": true/false, "group": "name of a group (to move together)" }
  Sizes by shape: box "size": [w, h, d]; cylinder "radius", "radius_top", "height", "sides"; cone "radius", "height"; sphere/hemisphere "radius" ("sides": 5 gives a faceted gem or a die); torus "radius", "tube"; capsule "radius", "height"; plane "size": [w, d] (lying flat); quad "size": [w, h] (standing, facing +z: banners, signs, screens); prism "points": [[x, z], …] (an outline pushed up) and "height"; lathe "profile": [[radius, y], …] (turned around the vertical axis: domes, vases, columns, towers) and "sides"; mesh "vertices": [x, y, z, x, y, z, …] and "triangles": [i, j, k, …] (any shape at all); tower "width", "depth", "height", "style" 0–3, "twist", "taper", "round" (an office tower with lit windows); text "text", "size", "billboard"; light "color", "energy", "range" (a lamp; at most 4 per building).
  Positions are in the building's own space: (0, 0, 0) is the middle of its lot, on the ground. Conventions are three.js's: rotations are applied in X, Y, Z order; a torus stands up facing +z (rot [90, 0, 0] lays it flat); mesh triangles go counter-clockwise seen from outside.
  For realistic buildings like the rest of the map: "mat": "windows" on a box gives real lit windows; brick, stone, plaster, concrete, metal, wood, paving and sand are photo textures (tinted by "color"); big "plain" walls get a fine plaster surface in their colour. Use "emit" only for things that really glow (signs, neon, lamps).
- "groups": parts that move together, each { "pivot": [x, y, z], "parent": "another group (optional)", "rot": [x, y, z], "anim": { "type": "spin | swing | bob | orbit | pulse | blink", "axis": "x | y | z", "speed": …, "amount": …, "radius": …, "phase": … } }.
  spin: turns all the time ("speed" degrees per second). swing: goes back and forth ("amount" degrees, "speed" swings per second). bob: up and down ("amount" metres). orbit: goes round its pivot ("radius" m, "speed" degrees per second). pulse: grows and shrinks ("amount" 0.1 = 10 %). blink: on and off ("speed" per second). Groups inside groups move together (an arm that swings on a body that bobs on a tower that turns).
- Limits per building: 4000 parts and 400 KB. A whole city: 3 MB. Keep models reasonable so phones run them smoothly.

Rules
- Keep EVERY building and EVERY connection my city already has: one building per building, one link per connection (a road of light between two buildings), with the same names. Services such as GitHub, Supabase or an outside data source are buildings too (category service or source), so their connections are kept.
- Keys: make them from the names (for example "riftgate", "github", "dnd"). If I already have a city in Agentropolis, keep the same keys, so the connections my friends made to my buildings stay.
- shared_with: for a project I share with someone already on the map, write their city's name, their first name, or "capital" for Alfredo. They can then edit that building's name, text, look and links too.
- links: "a" is one of my buildings; "b" is one of mine, or another city's building written as "city name/key" (Alfredo's is "capital/key", e.g. capital/riftgate).
- url and download must start with https://. Never put passwords, tokens, keys, e-mail addresses, home addresses, phone numbers or anything private in the file: everyone on the map can read it.
- At most 400 buildings, 800 streets and 1500 links. If my city is bigger, keep the main apps, their connections and services first, and tell me what you left out.

Give me the file to download (my-city.json) and check it is valid JSON. Then list what is in it (how many buildings, models and connections) and tell me, in short steps:
1. Install Agentropolis if I don't have it: https://github.com/Raidex81/agentropolis/releases/latest — on Windows download Agentropolis-Windows.zip, unzip it and run Agentropolis.exe (if Windows SmartScreen warns, press "More info" › "Run anyway"); on Android download Agentropolis.apk on the phone and open it (allow installing apps from the browser when asked). It updates itself after that.
2. In Agentropolis press "My city", type the invite code my friend gave me, my city's name and my name, and press "Join the map".
3. Still in "My city", press "Paste a city file" after copying the whole text of my-city.json (or "Import a city file" and pick the file). My city appears on my land. To move things by hand later, press "Edit" at the top and drag them."""
