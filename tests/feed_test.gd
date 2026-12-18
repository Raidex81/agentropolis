extends SceneTree
## Checks the city feed for friends' cities: fire trucks from each city's own fire station, agents,
## stale requests and the building panels. Run:
## godot --headless --path . --script res://tests/feed_test.gd -- --shared-mock=res://tests/feed_mock.json --me-slot=1

const P := "11111111-1111-1111-1111-111111111111"
const I := "22222222-2222-2222-2222-222222222222"
var fails := 0
var frames := 0
var main: Node

func _init() -> void:
	# the street finder on its own: through the crossings, then to the door
	var holder := Node3D.new()
	var tr := Traffic.new(holder, {"roads": [
		{"pts": [[0, 0], [50, 0]], "ends": ["p:0:0", "p:50:0"], "drive": false},
		{"pts": [[50, 0], [50, 50]], "ends": ["p:50:0", "p:50:50"], "drive": false}]}, null)
	var path: Array = tr.path_between(Vector2(-5, 2), Vector2(52, 55))
	_check(path.size() == 5 and path[0] == Vector2(-5, 2) and path[-1] == Vector2(52, 55), "path along the streets: %s" % [path])
	_check(tr.path_between(Vector2(1, 1), Vector2(2, 2)).size() == 3, "short path")
	_check(tr.dispatch_path("fire|x", "fire", [Vector2(0, 0), Vector2(10, 0)], "k") and tr.fleet.has("fire|x"), "dispatch along a path")
	holder.free()
	change_scene_to_file.call_deferred("res://main.tscn")

func _process(_dt: float) -> bool:
	frames += 1
	if frames == 30:
		main = current_scene
		main.shared.instant = true
	if frames == 90: _run()
	return false

func _check(ok: bool, what: String) -> void:
	if not ok: print("FAIL ", what); fails += 1

func _row(id: String, b: String, kind: String, st: String, city, age := 0) -> Dictionary:
	return {"task_id": id, "building": b, "kind": kind, "state": st, "city_id": city,
		"updated_at": Time.get_datetime_string_from_unix_time(int(Time.get_unix_time_from_system()) - age) + ".123+00:00"}

func _run() -> void:
	var sh: SharedMap = main.shared
	var pc: Dictionary = sh.cities.get(P, {})
	_check(not pc.is_empty(), "Paulo's city loaded")
	_check(sh.fire_station_of(pc) == "bombeiros", "station by key: " + sh.fire_station_of(pc))
	_check(sh.fire_apps_of(pc) == ["friday", "manutencao", "organizator"], "station's apps: %s" % [sh.fire_apps_of(pc)])
	_check(sh.fire_station_of(sh.cities.get(I, {})) == "hq", "station by fire connections: " + sh.fire_station_of(sh.cities.get(I, {})))
	_check(main.idx.has("n1-organizator") and main.idx.has("n1-bombeiros"), "buildings on the map")
	sh.my_tasks["ag-mine1-1"] = {"key": "n1-organizator", "host": P, "local": "organizator", "kind": "bug", "text": "o botão guardar não funciona", "at": Time.get_unix_time_from_system(), "state": "working"}
	var rows := [_row("ag-mine1-1", "organizator", "bug", "working", P), _row("ag-oth2-2", "friday", "request", "working", P),
		_row("ag-old3-3", "manutencao", "bug", "working", P, 8 * 3600), _row("ag-ivo4-4", "app", "bug", "working", I),
		_row("ag-cap5-5", "riftgate", "request", "working", null)]
	main._on_agents(rows)
	var fl: Dictionary = main.traffic.fleet
	_check(fl.has("fire|ag-mine1-1") and fl["fire|ag-mine1-1"].to == "n1-organizator", "fire truck to Paulo's app")
	if fl.has("fire|ag-mine1-1"):
		var st: Dictionary = main.idx["n1-bombeiros"]
		_check((fl["fire|ag-mine1-1"].pts[0] as Vector2).distance_to(Vector2(st.x, st.z)) < 1.0, "it leaves from Paulo's fire station")
	_check(fl.has("van|ag-oth2-2"), "an agent for a non-bug request")
	_check(not fl.has("fire|ag-old3-3"), "a request left open for 8 hours shows no truck")
	_check(fl.has("fire|ag-ivo4-4") and fl["fire|ag-ivo4-4"].to == "n2-app", "Ivo's truck from his own station")
	_check(main._agents_for("n1-organizator").size() == 1 and main._agents_for("organizator").is_empty(), "agents per building")
	_check(main.city_fire_out(P).size() == 1, "trucks out of Paulo's station")
	_check(main.fire_targets().is_empty() or not main.fire_targets().has("Organizátor"), "the capital's station does not list friends' trucks")
	main.ui.open("n1-bombeiros", main._agents_for("n1-bombeiros"), main.conns_of("n1-bombeiros"))
	main.ui.open("n1-organizator", main._agents_for("n1-organizator"), main.conns_of("n1-organizator"))
	_check(main.ui.d_body.find_children("*", "Button", true, false).any(func(b): return b.text == "Claude finished"), "my request has a Claude finished button")
	main.ui.open("n1-friday", main._agents_for("n1-friday"), main.conns_of("n1-friday"))
	_check(not main.ui.d_body.find_children("*", "Button", true, false).any(func(b): return b.text == "Claude finished"), "someone else's request shows no details")
	rows[0].state = "done"
	main._on_agents(rows)
	_check(fl.has("fire|ag-mine1-1") and fl["fire|ag-mine1-1"].state == "back", "the truck goes back when it is done")
	_check(str(sh.my_tasks["ag-mine1-1"].state) == "done", "my list knows it is done")
	sh.my_tasks.erase("ag-mine1-1")
	print("feed tests: ", "OK" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
