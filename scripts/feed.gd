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

const SUPA := "https://hblndwtdksnxlzlhiqir.supabase.co/rest/v1/city_agent_events?select=task_id,building,kind,state,updated_at,city_id&order=updated_at.desc&limit=200"
const KEY := "sb_publishable_y8RbQHAV0rlHmkOLXz5iUw_5OdyUnpT"   # publishable (read-only by RLS)
const SELF_REPO := "Raidex81/agentropolis"
const REPOS := {"riftgate": "Raidex81/riftgate", "daybook": "Raidex81/daybook", "urgencias-agora": "Raidex81/urgencias-agora", "dune-companion": "Raidex81/dune-companion"}

var rows: Array = []
var online := false
var last_tags := {}       # what was seen last: repo or version address -> version
var etags := {}           # GitHub's "nothing new" markers, so unchanged checks don't use up its limit
var watch := {}           # friends' apps: "gh:owner/name" or "url:https://…" -> what to show
var _agents_t := 0.0
var _rel_t := 5.0
var _upd_t := 20.0
var _turn := 0
var _url_next := {}       # version address -> when it may be checked again (seconds, app clock)
var _clock := 0.0
const GH_EVERY := 75.0    # one GitHub check every 75 s, whatever the number of apps (GitHub allows 60 an hour)
const URL_EVERY := 1800.0 # an app's own version file at most every 30 min
const URL_MAX := 30

func _ready() -> void:
	if FileAccess.file_exists("user://tags.json"):
		var j = JSON.parse_string(FileAccess.get_file_as_string("user://tags.json"))
		if j is Dictionary: last_tags = j
	if FileAccess.file_exists("user://etags.json"):
		var e = JSON.parse_string(FileAccess.get_file_as_string("user://etags.json"))
		if e is Dictionary: etags = e

func _process(dt: float) -> void:
	_clock += dt
	_agents_t -= dt; _rel_t -= dt; _upd_t -= dt
	if _agents_t <= 0: _agents_t = 20.0; _get_agents()

## Read the city feed again in a moment (after this device started or finished a task).
func agents_soon() -> void:
	_agents_t = minf(_agents_t, 1.5)
	if _rel_t <= 0: _rel_t = GH_EVERY; _next_release()
	if _upd_t <= 0: _upd_t = 1200.0; _last_upd = _clock; _check_update()

var _last_upd := -1000.0
var _pending_tag := ""
## Someone on the map runs a newer Agentropolis: look for it now (at most every 2 minutes).
func check_soon() -> void:
	if _clock - _last_upd > 120.0 and _pending_tag == "": _upd_t = minf(_upd_t, 1.0)

## The latest release of a repository, read from github.com's own redirect (…/releases/latest →
## …/releases/tag/vX). Unlike GitHub's API it has no 60-an-hour limit, so update checks never get refused.
## cb gets the tag ("" when there is no release or the check failed).
func _latest_tag(full: String, cb: Callable) -> void:
	var h := _http(); h.max_redirects = 0
	h.request_completed.connect(func(res, code, hd, _body):
		h.queue_free()
		var tag := ""
		if (res == HTTPRequest.RESULT_SUCCESS or res == HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED) and code >= 300 and code < 400:
			for line in hd:
				if line.to_lower().begins_with("location:") and line.contains("/releases/tag/"):
					tag = line.get_slice("/releases/tag/", 1).strip_edges().uri_decode().left(60)
		cb.call(tag))
	h.request("https://github.com/%s/releases/latest" % full, ["User-Agent: Agentropolis"], HTTPClient.METHOD_HEAD)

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

func _save() -> void:
	var f := FileAccess.open("user://tags.json", FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(last_tags))
	var g := FileAccess.open("user://etags.json", FileAccess.WRITE)
	if g: g.store_string(JSON.stringify(etags))

## Every 75 s: the next app in turn — first Alfredo's, then every friend's app that has a GitHub repository.
## A version address of an app updated elsewhere is checked when its 30 minutes are up.
func _next_release() -> void:
	var list: Array = []
	for k in REPOS: list.append(k)
	for k in watch:
		if str(k).begins_with("gh:") and not REPOS.values().has(str(k).substr(3)): list.append(k)
	var n := 0
	for k in watch:
		if str(k).begins_with("url:") and n < URL_MAX:
			n += 1
			if _clock >= float(_url_next.get(k, 0.0)):
				_url_next[k] = _clock + URL_EVERY
				_check_url(k)
				return
	if list.is_empty(): return
	_turn = (_turn + 1) % list.size()
	var key: String = list[_turn]
	var full: String = REPOS[key] if REPOS.has(key) else key.substr(3)
	_latest_tag(full, func(tag: String):
		if tag == "": return
		if last_tags.has(key) and last_tags[key] != tag: released.emit(key, tag)
		if last_tags.get(key, "") != tag:
			last_tags[key] = tag
			_save())

## An app that updates itself outside GitHub: a small public JSON file with its "version".
func _check_url(key: String) -> void:
	var url := key.substr(4)
	if not url.begins_with("https://"): return
	var h := _http(); h.body_size_limit = 16384; h.timeout = 15; h.max_redirects = 2
	h.request_completed.connect(func(res, code, _hd, body):
		h.queue_free()
		if res != HTTPRequest.RESULT_SUCCESS or code != 200: return
		var j = JSON.parse_string(body.get_string_from_utf8())
		if not (j is Dictionary) or not j.has("version"): return
		var v := str(j.version).left(40)
		if last_tags.has(key) and last_tags[key] != v: released.emit(key, v)
		last_tags[key] = v
		_save())
	h.request(url, ["User-Agent: Agentropolis", "Accept: application/json"])

func _check_update() -> void:
	_latest_tag(SELF_REPO, func(tag_v: String):
		var tag := tag_v.trim_prefix("v")
		var cur := str(ProjectSettings.get_setting("application/config/version", "1.0.0"))
		if tag == "" or not _newer(tag, cur) or tag == _pending_tag: return
		var asset := "agentropolis-android.pck" if OS.has_feature("android") else "agentropolis.pck"
		_download("https://github.com/%s/releases/download/%s/%s" % [SELF_REPO, tag_v, asset], tag))

func _download(url: String, tag: String) -> void:
	var h := _http()
	h.timeout = 0  # no limit: big updates on slow connections must finish
	h.download_file = "user://update.pck.part"
	h.request_completed.connect(func(res, code, _hd, _body):
		h.queue_free()
		if res != HTTPRequest.RESULT_SUCCESS or code != 200: return
		var d := DirAccess.open("user://")
		if d.file_exists("update.pck"): d.remove("update.pck")
		if not d.file_exists("update.pck"):
			d.rename("update.pck.part", "update.pck")
			var f := FileAccess.open("user://update_version.txt", FileAccess.WRITE)
			f.store_string(tag)
		else:
			# Windows keeps the running version's file locked: the new one waits beside it and
			# takes its place the moment the app closes (see swap_on_exit)
			if d.file_exists("update_next.pck"): d.remove("update_next.pck")
			d.rename("update.pck.part", "update_next.pck")
			var g := FileAccess.open("user://update_next_version.txt", FileAccess.WRITE)
			g.store_string(tag)
		_pending_tag = tag
		update_ready.emit(tag))
	h.request(url, ["User-Agent: Agentropolis"])

## True when a downloaded version is waiting for the app to close (Windows).
func has_swap() -> bool:
	return FileAccess.file_exists("user://update_next.pck") and FileAccess.file_exists("user://update_next_version.txt")

## When the app closes: a tiny script waits for it to be gone, puts the new version in place of the old
## one and, for "Update now", opens the app again.
func swap_on_exit(restart: bool) -> void:
	if not has_swap() or not OS.has_feature("windows"): return
	var dir := ProjectSettings.globalize_path("user://").replace("/", "\\").trim_suffix("\\")
	var tag := FileAccess.get_file_as_string("user://update_next_version.txt").strip_edges()
	if tag.is_empty() or not tag.is_valid_float() and not tag.replace(".", "").is_valid_int(): return
	# tries for up to ~30 s: the app may take a moment to let go of the old file
	var bat := "@echo off\r\nset n=0\r\n:try\r\nping -n 2 127.0.0.1 >nul\r\n"
	bat += "move /y \"%s\\update_next.pck\" \"%s\\update.pck\" >nul 2>nul && goto ok\r\n" % [dir, dir]
	bat += "set /a n+=1\r\nif %n% lss 15 goto try\r\ngoto end\r\n:ok\r\n"
	bat += ">\"%s\\update_version.txt\" echo %s\r\ndel \"%s\\update_next_version.txt\"\r\n:end\r\n" % [dir, tag, dir]
	if restart: bat += "start \"\" \"%s\"\r\n" % OS.get_executable_path().replace("/", "\\")
	var f := FileAccess.open("user://swap_update.bat", FileAccess.WRITE)
	if f == null: return
	f.store_string(bat); f.close()
	OS.create_process("cmd.exe", ["/c", ProjectSettings.globalize_path("user://swap_update.bat").replace("/", "\\")])
	_swapped = true

var _swapped := false
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not _swapped: swap_on_exit(false)

static func _newer(a: String, b: String) -> bool:
	var x := a.split("."); var y := b.split(".")
	for i in range(max(x.size(), y.size())):
		var p := int(x[i]) if i < x.size() else 0
		var q := int(y[i]) if i < y.size() else 0
		if p != q: return p > q
	return false
