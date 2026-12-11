class_name Trace
## How long the start took, step by step, written to user://startup.txt a minute after the app opens
## (and frames that took too long). It helps find what makes a start slow on a given computer.

static var lines: PackedStringArray = []
static var done := false
static var _last := 0

static func mark(what: String) -> void:
	if done: return
	var now := Time.get_ticks_msec()
	lines.append("%7d ms  (+%5d)  %s" % [now, now - _last, what])
	_last = now

## Called every frame: notes the slow ones, and writes the file once, after the first minute.
static func frame() -> void:
	if done: return
	var now := Time.get_ticks_msec()
	if Engine.get_process_frames() > 2 and now - _frame_at > 250: mark("slow frame: %d ms" % (now - _frame_at))
	_frame_at = now
	if now > (20000 if OS.get_environment("TRACE_SOON") != "" else 60000):
		done = true
		var f := FileAccess.open("user://startup.txt", FileAccess.WRITE)
		if f: f.store_string("Agentropolis %s — start, step by step\n%s\n" % [ProjectSettings.get_setting("application/config/version", "?"), "\n".join(lines)])

static var _frame_at := 0
