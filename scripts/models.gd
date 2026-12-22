class_name Models
## Loads a real model (GLB in models/, see the CREDITS there) and merges it into one mesh, one surface
## per material, ready for a MultiMesh. Cached; null when the file is missing.

static var _cache := {}

static func mesh(path: String) -> ArrayMesh:
	if _cache.has(path): return _cache[path]
	var out: ArrayMesh = null
	if ResourceLoader.exists(path):
		var ps = load(path)
		if ps is PackedScene:
			var root: Node3D = ps.instantiate()
			var groups := {}
			var order: Array = []
			for mi in root.find_children("*", "MeshInstance3D", true, false):
				var m: MeshInstance3D = mi
				if m.mesh == null: continue
				var xf := _rel(m, root)
				for si in range(m.mesh.get_surface_count()):
					var mat: Material = m.get_active_material(si)
					if not groups.has(mat):
						var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
						groups[mat] = st; order.append(mat)
					groups[mat].append_from(m.mesh, si, xf)
			out = ArrayMesh.new()
			for mat in order:
				(groups[mat] as SurfaceTool).commit(out)
				var mm: Material = mat
				if mm is BaseMaterial3D:
					var bm := (mm as BaseMaterial3D).duplicate() as BaseMaterial3D
					bm.cull_mode = BaseMaterial3D.CULL_DISABLED
					# leaves and fronds: cut out their shape (no sorting problems, casts the right shadow)
					var nm: String = (mat as Material).resource_name.to_lower()
					var leafy: bool = "leaf" in nm or "leaves" in nm or "frond" in nm
					if leafy or (bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and not "glass" in nm and not "light" in nm and not "window" in nm):
						bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR; bm.alpha_scissor_threshold = 0.2
						bm.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
					mm = bm
				out.surface_set_material(out.get_surface_count() - 1, mm)
			root.free()
	_cache[path] = out
	return out

static func _rel(n: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D()
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D: t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t

## The surface whose material is named like `name_part` (from the GLB), or -1.
static func surface_named(m: ArrayMesh, name_part: String) -> int:
	for i in range(m.get_surface_count()):
		var mat := m.surface_get_material(i)
		if mat != null and name_part in mat.resource_name.to_lower(): return i
	return -1

## Chunked MultiMeshes: the instances are split into squares of `size` metres, each square its own
## MultiMeshInstance with a visibility range, so detailed models show only near the camera.
static func chunked(root: Node3D, mesh: Mesh, items: Array, size: float, begin: float, end: float, shadow: bool, mat: Material = null, colors := false) -> void:
	var cells := {}
	for it in items:
		var xf: Transform3D = it[0]
		var key := Vector2i(floori(xf.origin.x / size), floori(xf.origin.z / size))
		if not cells.has(key): cells[key] = []
		cells[key].append(it)
	for key in cells:
		var list: Array = cells[key]
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = colors; mm.mesh = mesh
		mm.instance_count = list.size()
		for i in range(list.size()):
			mm.set_instance_transform(i, list[i][0])
			if colors: mm.set_instance_color(i, list[i][1])
		var mi := MultiMeshInstance3D.new(); mi.multimesh = mm
		if mat != null: mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_begin = begin; mi.visibility_range_end = end
		mi.visibility_range_begin_margin = 8.0 if begin > 0.0 else 0.0
		mi.visibility_range_end_margin = 8.0 if end > 0.0 else 0.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF if not OS.has_feature("mobile") else GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		root.add_child(mi)
