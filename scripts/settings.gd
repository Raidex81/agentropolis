class_name Settings
## The player's own display settings, kept on this device (user://settings.json):
## graphics quality (Low, Medium, High, Ultra), fog on or off, and the frame counter.

const FILE := "user://settings.json"
const LEVELS := ["Low", "Medium", "High", "Ultra"]
static var data := {}

static func _load() -> void:
	if not data.is_empty(): return
	data = {"graphics": 0 if OS.has_feature("mobile") else 2, "fog": false, "fps": false, "look": "cyberpunk", "names": false}
	if FileAccess.file_exists(FILE):
		var j = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		if j is Dictionary:
			if j.has("graphics"): data.graphics = int(j.graphics)
			if j.has("fog"): data.fog = bool(j.fog)
			if j.has("fps"): data.fps = bool(j.fps)
			if j.has("look"): data.look = str(j.look)
			if j.has("names"): data.names = bool(j.names)
	data.graphics = clampi(int(data.graphics), 0, 3)

static func save() -> void:
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(data))

static func level() -> int:
	_load(); return int(data.graphics)

static func fog() -> bool:
	_load(); return bool(data.fog)

## The capital's look: "cyberpunk" (neon, wet streets, a neon night) or "classic".
static func cyber() -> bool:
	_load(); return str(data.get("look", "cyberpunk")) == "cyberpunk"

static func names() -> bool:
	_load(); return bool(data.get("names", false))

static func show_fps() -> bool:
	_load(); return bool(data.fps)

static func set_value(k: String, v) -> void:
	_load(); data[k] = v; save()

## How many cars and people the capital's streets get at each level.
static func traffic_counts(mobile: bool) -> Vector2i:
	var l := level()
	if mobile: return [Vector2i(20, 50), Vector2i(40, 100), Vector2i(60, 150), Vector2i(80, 200)][l]
	return [Vector2i(40, 100), Vector2i(65, 170), Vector2i(90, 240), Vector2i(130, 340)][l]
