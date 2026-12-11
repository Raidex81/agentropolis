extends Node
class_name Feed
## Live data, without Claude's API:
## - the agents' state from the city feed (Supabase table public.city_agent_events, read-only key)
## - new releases of each app from GitHub (a plane takes off for each one)
## - Agentropolis's own updates: the new version is downloaded in the background and
##   installed by itself on the next start (see boot.gd).

signal agents_changed(rows: Array)
signal released(repo: String, tag: String)
signal update_ready(version: String)

const SUPA := "https://hblndwtdksnxlzlhiqir.supabase.co/rest/v1/city_agent_events?select=task_id,building,kind,state,updated_at&order=updated_at.desc&limit=200"
const KEY := "sb_publishable_y8RbQHAV0rlHmkOLXz5iUw_5OdyUnpT"   # publishable (read-only by RLS)
const SELF_REPO := "Raidex81/agentropolis"
const REPOS := {"riftgate": "Raidex81/riftgate", "daybook": "Raidex81/daybook", "urgencias-agora": "Raidex81/urgencias-agora", "dune-companion": "Raidex81/dune-companion"}

var rows: Array = []
var online := false
var last_tags := {}
var _agents_t := 0.0
var _rel_t := 5.0
var _upd_t := 20.0
var _rel_queue: Array = []

func _ready() -> void:
	if FileAccess.file_exists("user://tags.json"):
		var j = JSON.parse_string(FileAccess.get_file_as_string("user://tags.json"))
		if j is Dictionary: last_tags = j

func _process(dt: float) -> void:
	_agents_t -= dt; _rel_t -= dt; _upd_t -= dt
	if _agents_t <= 0: _agents_t = 20.0; _get_agents()
	if _rel_t <= 0: _rel_t = 900.0; _rel_queue = REPOS.keys(); _next_release()
	if _upd_t <= 0: _upd_t = 3600.0; _check_update()

func _http() -> HTTPRequest:
	var h := HTTPRequest.new(); h.timeout = 20; add_child(h); return h

func _get_agents() -> void:
	var h := _http()
	h.request_completed.connect(func(res, code, _hd, body):
		h.queue_free()
		if res != HTTPRequest.RESULT_SUCCESS or code != 200:
			online = false; return
		var j = JSON.parse_string(body.get_string_from_utf8())
		if j is Array:
			online = true; rows = j; agents_changed.emit(rows))
	h.request(SUPA, ["apikey: " + KEY, "Authorization: Bearer " + KEY])

func _next_release() -> void:
	if _rel_queue.is_empty():
		var f := FileAccess.open("user://tags.json", FileAccess.WRITE)
		if f: f.store_string(JSON.stringify(last_tags))
		return
	var repo: String = _rel_queue.pop_front()
	var h := _http()
	h.request_completed.connect(func(res, code, _hd, body):
		h.queue_free()
		if res == HTTPRequest.RESULT_SUCCESS and code == 200:
			var j = JSON.parse_string(body.get_string_from_utf8())
			if j is Dictionary and j.has("tag_name"):
				var tag := str(j.tag_name)
				if last_tags.has(repo) and last_tags[repo] != tag: released.emit(repo, tag)
				last_tags[repo] = tag
		_next_release())
	h.request("https://api.github.com/repos/%s/releases/latest" % REPOS[repo], ["Accept: application/vnd.github+json", "User-Agent: Agentropolis"])

func _check_update() -> void:
	var h := _http()
	h.request_completed.connect(func(res, code, _hd, body):
		h.queue_free()
		if res != HTTPRequest.RESULT_SUCCESS or code != 200: return
		var j = JSON.parse_string(body.get_string_from_utf8())
		if not (j is Dictionary): return
		var tag := str(j.get("tag_name", "")).trim_prefix("v")
		var cur := str(ProjectSettings.get_setting("application/config/version", "1.0.0"))
		if tag == "" or not _newer(tag, cur): return
		for a in j.get("assets", []):
			if str(a.get("name", "")) == ("agentropolis-android.pck" if OS.has_feature("android") else "agentropolis.pck"):
				_download(str(a.browser_download_url), tag)
				return)
	h.request("https://api.github.com/repos/%s/releases/latest" % SELF_REPO, ["Accept: application/vnd.github+json", "User-Agent: Agentropolis"])

func _download(url: String, tag: String) -> void:
	var h := _http()
	h.timeout = 0  # no limit: big updates on slow connections must finish
	h.download_file = "user://update.pck.part"
	h.request_completed.connect(func(res, code, _hd, _body):
		h.queue_free()
		if res != HTTPRequest.RESULT_SUCCESS or code != 200: return
		var d := DirAccess.open("user://")
		if d.file_exists("update.pck"): d.remove("update.pck")
		d.rename("update.pck.part", "update.pck")
		var f := FileAccess.open("user://update_version.txt", FileAccess.WRITE)
		f.store_string(tag)
		update_ready.emit(tag))
	h.request(url)

static func _newer(a: String, b: String) -> bool:
	var x := a.split("."); var y := b.split(".")
	for i in range(max(x.size(), y.size())):
		var p := int(x[i]) if i < x.size() else 0
		var q := int(y[i]) if i < y.size() else 0
		if p != q: return p > q
	return false
