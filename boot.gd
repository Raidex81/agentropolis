extends Node
## Starts the app. If a newer version was downloaded in the background last time
## (user://update.pck), it is loaded first, so updates install themselves silently
## on the next start: nothing to reinstall, nothing to click.

const UPDATE_PCK := "user://update.pck"
const UPDATE_VER := "user://update_version.txt"

static func newer(a: String, b: String) -> bool:
	var x := a.trim_prefix("v").split(".")
	var y := b.trim_prefix("v").split(".")
	for i in range(max(x.size(), y.size())):
		var p := int(x[i]) if i < x.size() else 0
		var q := int(y[i]) if i < y.size() else 0
		if p != q:
			return p > q
	return false

func _ready() -> void:
	var built := str(ProjectSettings.get_setting("application/config/version", "1.0.0"))
	if FileAccess.file_exists(UPDATE_PCK) and FileAccess.file_exists(UPDATE_VER):
		var v := FileAccess.get_file_as_string(UPDATE_VER).strip_edges()
		if newer(v, built):
			if ProjectSettings.load_resource_pack(UPDATE_PCK, true):
				ProjectSettings.set_setting("application/config/version", v)
		else:
			# the installed app is already as new: the old download is not needed any more
			DirAccess.remove_absolute(ProjectSettings.globalize_path(UPDATE_PCK))
			DirAccess.remove_absolute(ProjectSettings.globalize_path(UPDATE_VER))
	get_tree().call_deferred("change_scene_to_file", "res://main.tscn")
