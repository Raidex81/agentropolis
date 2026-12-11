extends SceneTree
## Checks the shared map's arithmetic and the city-file reader. Run: godot --headless --path . --script res://tests/shared_test.gd

func _init() -> void:
	var fails := 0
	var seen := {}
	for s in range(49):
		var r := SharedMap.rect_of(s)
		var c := SharedMap.cell_of(s)
		if seen.has(c): print("FAIL duplicate cell ", c); fails += 1
		seen[c] = true
		if s > 0 and r.intersects(SharedMap.CAP.grow(-0.5)): print("FAIL slot ", s, " overlaps the capital"); fails += 1
		var ctr := SharedMap.center_of(s)
		if s > 0 and not r.grow(-14).encloses(Rect2(ctr - Vector2(185, 185), Vector2(370, 370))): print("FAIL slot ", s, " usable area leaves its plot"); fails += 1
		for t in range(s):
			if s > 0 and t > 0 and SharedMap.rect_of(t).grow(-0.5).intersects(r.grow(-0.5)): print("FAIL plots ", s, " and ", t, " overlap"); fails += 1
	var sm := SharedMap.new(null)
	sm.me = {"id": "11111111-1111-1111-1111-111111111111", "key": "k", "slot": 1}
	sm.cities = {"00000000-0000-0000-0000-000000000000": {"id": "00000000-0000-0000-0000-000000000000", "slot": 0, "name": "Agentropolis", "owner_name": "Alfredo"},
		"11111111-1111-1111-1111-111111111111": {"id": "11111111-1111-1111-1111-111111111111", "slot": 1, "name": "Ivo's Realm", "owner_name": "Ivo"}}
	var p := sm.parse_city_file('```json\n{"name":"Ivo","buildings":[{"key":"DnD App","name":"D&D","shared_with":["capital","Ivo","nobody"]}],"links":[{"a":"dnd-app","b":"capital/riftgate","type":"apps"},{"a":"dnd-app","b":"Nowhere/x"}]}\n```')
	if p.has("error"): print("FAIL parse: ", p.error); fails += 1
	else:
		if p.buildings[0].key != "dnd-app": print("FAIL key ", p.buildings[0].key); fails += 1
		if p.shared["dnd-app"] != ["00000000-0000-0000-0000-000000000000"]: print("FAIL shared ", p.shared); fails += 1
		if p.links.size() != 1 or p.links[0].b != "00000000-0000-0000-0000-000000000000/riftgate": print("FAIL links ", p.links); fails += 1
	if not sm.parse_city_file("not json").has("error"): print("FAIL bad file accepted"); fails += 1
	sm.free()
	print("shared map tests: ", "OK" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
