extends SceneTree
## Renders every vehicle model side by side: godot --path . --script res://tests/vehicles_shot.gd -- --out=/tmp/v.png
var frames := 0
var out := "/tmp/vehicles.png"
func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
	var r := Node3D.new(); root.add_child(r)
	var env := WorldEnvironment.new(); var e := Environment.new()
	e.background_mode = Environment.BG_SKY; var sky := Sky.new(); sky.sky_material = ProceduralSkyMaterial.new(); e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e; r.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation = Vector3(-0.8, 0.6, 0); sun.shadow_enabled = true; r.add_child(sun)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(60, 60); g.mesh = pm
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.25, 0.25, 0.27); g.material_override = gm; r.add_child(g)
	var cols := {"car": Color("#8c1c1c"), "taxi": Color("#f2c14e"), "suv": Color("#1f2f4f"), "van": Color("#e9ecef"), "bus": Color("#dfe3e6")}
	var x := -9.0
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.substr(7)
	for k in ["car", "taxi", "suv", "van", "bus"]:
		if only != "" and k != only: continue
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true
		mm.mesh = Vehicles.mesh(k); mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, 0.6), Vector3(x, 0, 0)))
		mm.set_instance_color(0, cols[k])
		var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; r.add_child(mi)
		x += 4.5
	var cam := Camera3D.new(); r.add_child(cam); cam.fov = 40
	cam.look_at_from_position(Vector3(0, 6, 17), Vector3(0, 0.9, 0))
	if only != "": cam.look_at_from_position(Vector3(-9 + 4.5 * ["car", "taxi", "suv", "van", "bus"].find(only) + 5.5, 2.2, 4.0), Vector3(-9 + 4.5 * ["car", "taxi", "suv", "van", "bus"].find(only), 0.7, 0))
func _process(_d: float) -> bool:
	frames += 1
	if frames == 12:
		root.get_viewport().get_texture().get_image().save_png(out)
		print("saved ", out)
		return true
	return false
