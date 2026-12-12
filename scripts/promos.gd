class_name Promos
extends Node
## The apps' promo videos, playing on the city's billboards (silent).
## Riftgate's comes with the app; any other app's appears by itself as soon as its repository has
## docs/promo/promo.ogv (the promo task makes one): it is downloaded once and kept in user://promo/.
## The Promo Studio's big screen plays every promo there is, one after the other.

const BUNDLED := {"riftgate": "res://media/riftgate-promo.ogv"}
const SIZE := Vector2i(800, 430)

var feed_repos: Dictionary          # app key -> "owner/name"
var streams := {}                   # app key -> VideoStream
var views := {}                     # app key (or "__studio") -> [SubViewport, VideoStreamPlayer]
var screens: Array = []             # [StandardMaterial3D, app key or "__studio", the screen's holder node]
var studio_order: Array = []
var studio_i := 0

func _init(repos: Dictionary) -> void:
	feed_repos = repos

func _ready() -> void:
	for k in BUNDLED:
		if ResourceLoader.exists(BUNDLED[k]): streams[k] = load(BUNDLED[k])
	DirAccess.make_dir_recursive_absolute("user://promo")
	for k in feed_repos:
		var path := "user://promo/%s.ogv" % k   # a newer one from the app's repository wins over the bundled one
		if FileAccess.file_exists(path): _add_stream(k, path)
	_refresh()
	# look for new promos a little after start, then every 6 hours
	var t := Timer.new(); t.wait_time = 6 * 3600; t.autostart = true; add_child(t)
	t.timeout.connect(_look)
	get_tree().create_timer(40.0).timeout.connect(_look)

func _add_stream(k: String, path: String) -> void:
	var vs := VideoStreamTheora.new(); vs.file = path
	streams[k] = vs

## Downloads docs/promo/promo.ogv of each app whose repository is public (skipped quietly otherwise).
func _look() -> void:
	for k in feed_repos:
		var h := HTTPRequest.new(); h.timeout = 0; add_child(h)
		var part := "user://promo/%s.ogv.part" % k
		h.download_file = part
		h.body_size_limit = 40 * 1024 * 1024
		h.request_completed.connect(func(res, code, _hd, _b):
			h.queue_free()
			if res != HTTPRequest.RESULT_SUCCESS or code != 200:
				DirAccess.remove_absolute(part); return
			var final := "user://promo/%s.ogv" % k
			var same := FileAccess.file_exists(final) and FileAccess.get_file_as_bytes(final).size() == FileAccess.get_file_as_bytes(part).size()
			if same:
				DirAccess.remove_absolute(part); return
			if FileAccess.file_exists(final): DirAccess.remove_absolute(final)
			DirAccess.rename_absolute(part, final)
			_add_stream(k, final)
			if views.has(k): (views[k][1] as VideoStreamPlayer).stream = streams[k]; (views[k][1] as VideoStreamPlayer).play()
			_refresh())
		h.request("https://raw.githubusercontent.com/%s/main/docs/promo/promo.ogv" % feed_repos[k])

## A screen (from Buildings.screen) that shows an app's promo, or every promo in turn ("__studio").
func attach(mat: StandardMaterial3D, key: String, holder: Node3D) -> void:
	screens.append([mat, key, holder])
	_refresh()

func _view(key: String) -> ViewportTexture:
	if not views.has(key):
		var vp := SubViewport.new(); vp.size = SIZE; vp.disable_3d = true; vp.transparent_bg = false
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var p := VideoStreamPlayer.new(); p.expand = true; p.size = Vector2(SIZE); p.volume_db = -80.0
		vp.add_child(p); add_child(vp)
		views[key] = [vp, p]
		if key == "__studio":
			p.finished.connect(func():
				studio_i += 1
				p.stream = streams[studio_order[studio_i % studio_order.size()]]; p.play())
			p.stream = streams[studio_order[0]]
		else:
			p.loop = true
			p.stream = streams[key]
		p.play()
	return (views[key][0] as SubViewport).get_texture()

func _refresh() -> void:
	if not is_inside_tree(): return
	studio_order = streams.keys()
	studio_order.sort()
	for s in screens:
		var mat: StandardMaterial3D = s[0]; var key: String = s[1]; var holder: Node3D = s[2]
		var has: bool = (not studio_order.is_empty()) if key == "__studio" else streams.has(key)
		# on a phone, videos play only at High and Ultra (decoding them costs a lot there): the poster shows instead
		if OS.has_feature("mobile") and Settings.level() < 2:
			if is_instance_valid(holder): holder.visible = key == "__studio" or key == "riftgate"
			continue
		if is_instance_valid(holder): holder.visible = has or key == "__studio"
		if has:
			mat.albedo_texture = _view(key)
			mat.albedo_color = Color.WHITE
