extends CanvasLayer
class_name UI
## Everything on the screen around the city: the top bar with search, the legend that also
## works as a filter, the info view, the minimap, the hover card and the building panel.

signal pick(key: String)
signal toggle_info(on: bool)
signal toggle_links(on: bool)
signal toggle_night(on: bool)
signal focus_category(cat: String)
signal send(key: String, text: String, special: String, extra: String, consent: bool)

var main: Node
var update_btn: Button
var idx: Dictionary
var data: Dictionary
var top: PanelContainer
var status: Label
var search: LineEdit
var results: ItemList
var legend: PanelContainer
var legend_box: VBoxContainer
var drawer: PanelContainer
var d_body: VBoxContainer
var tip: PanelContainer
var tip_label: RichTextLabel
var toast_label: Label
var toast_t := 0.0
var minimap: TextureRect
var info_btn: Button
var links_btn: Button
var cur := ""
var scale_ui := 1.0

const BG := Color(0.05, 0.08, 0.14, 0.92)
const LINE := Color(0.11, 0.29, 0.39)
const INK := Color(0.93, 0.95, 0.98)
const MUTE := Color(0.65, 0.69, 0.81)
const WARM := Color(1.0, 0.81, 0.48)

func _panel(radius := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = BG; s.border_color = LINE; s.set_border_width_all(1); s.set_corner_radius_all(radius)
	s.content_margin_left = 14; s.content_margin_right = 14; s.content_margin_top = 10; s.content_margin_bottom = 10
	return s

func _lbl(t: String, size := 15, c := INK, bold := false, wrap := true) -> Label:
	var l := Label.new(); l.text = t; l.add_theme_font_size_override("font_size", int(size * scale_ui)); l.add_theme_color_override("font_color", c)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 120
	if bold:
		l.add_theme_constant_override("outline_size", 1); l.add_theme_color_override("font_outline_color", c)
	return l

func _btn(t: String) -> Button:
	var b := Button.new(); b.text = t; b.add_theme_font_size_override("font_size", int(15 * scale_ui)); b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 38 * scale_ui)
	return b

func setup(m: Node, d: Dictionary, index: Dictionary) -> void:
	main = m; data = d; idx = index
	scale_ui = 1.35 if OS.has_feature("mobile") else 1.0
	var vp := get_viewport().get_visible_rect().size
	# --- top bar
	top = PanelContainer.new(); top.add_theme_stylebox_override("panel", _panel(16)); top.position = Vector2(14, 12); add_child(top)
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 10); top.add_child(hb)
	var tb := VBoxContainer.new(); hb.add_child(tb)
	var title := HBoxContainer.new(); tb.add_child(title)
	title.add_child(_lbl("Agentropolis", 22, INK, true, false))
	var ver := _lbl("v" + str(ProjectSettings.get_setting("application/config/version", "")), 13, MUTE, false, false)
	ver.size_flags_vertical = Control.SIZE_SHRINK_END; title.add_child(ver)
	status = _lbl("Connecting to the city feed…", 13, MUTE, false, false); tb.add_child(status)
	search = LineEdit.new(); search.placeholder_text = "Find a building…  (Ctrl+F)"; search.custom_minimum_size = Vector2(260 * scale_ui, 40 * scale_ui)
	search.add_theme_font_size_override("font_size", int(15 * scale_ui)); hb.add_child(search)
	search.text_changed.connect(_on_search)
	search.text_submitted.connect(_submit)
	info_btn = _btn("Info view"); info_btn.toggle_mode = true; hb.add_child(info_btn)
	info_btn.toggled.connect(func(on): toggle_info.emit(on))
	links_btn = _btn("Connections"); links_btn.toggle_mode = true; links_btn.button_pressed = true; hb.add_child(links_btn)
	links_btn.toggled.connect(func(on): toggle_links.emit(on))
	var night := _btn("Night"); night.toggle_mode = true; hb.add_child(night)
	night.toggled.connect(func(on): toggle_night.emit(on))
	update_btn = _btn("Update"); update_btn.visible = false; hb.add_child(update_btn)
	update_btn.add_theme_color_override("font_color", Color(0.55, 0.95, 0.6))
	update_btn.pressed.connect(func():
		# restart straight into the new version (it is loaded at start by boot.gd)
		OS.set_restart_on_exit(true, OS.get_cmdline_args())
		get_tree().quit())
	var help := _btn("?"); hb.add_child(help)
	help.pressed.connect(func(): toast("Drag or W A S D to move · wheel to zoom · right/middle drag or arrows to turn · click a building to open it · Info view colours every building by what it is · Ctrl+F finds a building", 9.0))
	results = ItemList.new(); results.visible = false; results.position = Vector2(14, 92 * scale_ui); results.custom_minimum_size = Vector2(420 * scale_ui, 0)
	results.add_theme_font_size_override("font_size", int(15 * scale_ui)); results.auto_height = true; add_child(results)
	results.item_activated.connect(_choose); results.item_clicked.connect(func(i, _p, _b): _choose(i))
	# --- legend (also a filter)
	legend = PanelContainer.new(); legend.add_theme_stylebox_override("panel", _panel()); add_child(legend)
	legend_box = VBoxContainer.new(); legend.add_child(legend_box)
	legend_box.add_child(_lbl("What is what", 16, INK, true, false))
	var counts := {}
	for b in data.buildings:
		var c := Buildings.category(b); counts[c] = counts.get(c, 0) + 1
	for c in Buildings.CATS:
		if not counts.has(c): continue
		var row := Button.new(); row.flat = true; row.alignment = HORIZONTAL_ALIGNMENT_LEFT; row.focus_mode = Control.FOCUS_NONE
		row.text = "  %s  (%d)" % [Buildings.CATS[c].name, counts[c]]; row.add_theme_font_size_override("font_size", int(14 * scale_ui))
		row.icon = _swatch(Buildings.CATS[c].color); row.tooltip_text = Buildings.CATS[c].desc
		row.pressed.connect(func(): focus_category.emit(c))
		legend_box.add_child(row)
	var clear := Button.new(); clear.flat = true; clear.text = "  Show everything"; clear.focus_mode = Control.FOCUS_NONE; clear.add_theme_color_override("font_color", MUTE)
	clear.pressed.connect(func(): focus_category.emit("")); legend_box.add_child(clear)
	# --- minimap
	minimap = TextureRect.new(); minimap.custom_minimum_size = Vector2(230, 150) * scale_ui; minimap.size = minimap.custom_minimum_size
	minimap.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; minimap.stretch_mode = TextureRect.STRETCH_SCALE; minimap.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(minimap)
	minimap.gui_input.connect(_on_minimap)
	# --- hover card
	tip = PanelContainer.new(); tip.add_theme_stylebox_override("panel", _panel(10)); tip.visible = false; tip.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(tip)
	tip_label = RichTextLabel.new(); tip_label.bbcode_enabled = true; tip_label.fit_content = true; tip_label.custom_minimum_size = Vector2(280, 0); tip_label.scroll_active = false
	tip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE; tip_label.add_theme_font_size_override("normal_font_size", int(14 * scale_ui)); tip_label.add_theme_font_size_override("bold_font_size", int(16 * scale_ui))
	tip.add_child(tip_label)
	# --- drawer
	drawer = PanelContainer.new(); drawer.add_theme_stylebox_override("panel", _panel(18)); drawer.visible = false; add_child(drawer)
	var sc := ScrollContainer.new(); sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; drawer.add_child(sc)
	d_body = VBoxContainer.new(); d_body.add_theme_constant_override("separation", 10); d_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.add_child(d_body)
	# --- toast
	toast_label = _lbl("", 15, INK, true); toast_label.visible = false; toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var ts := _panel(12); ts.border_color = Color(1, 0.7, 0.28); toast_label.add_theme_stylebox_override("normal", ts); add_child(toast_label)
	get_viewport().size_changed.connect(_layout)
	_layout()

func _swatch(c: Color) -> ImageTexture:
	var im := Image.create(18, 18, false, Image.FORMAT_RGBA8); im.fill(c)
	return ImageTexture.create_from_image(im)

func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	legend.position = Vector2(14, vp.y - legend.get_combined_minimum_size().y - 14)
	minimap.position = Vector2(vp.x - minimap.size.x - 14, 12)
	var w := minf(420.0 * scale_ui, vp.x - 28)
	drawer.size = Vector2(w, vp.y - minimap.size.y - 40)
	drawer.position = Vector2(vp.x - w - 14, minimap.size.y + 24)
	toast_label.custom_minimum_size = Vector2(minf(640, vp.x - 40), 0)
	toast_label.position = Vector2((vp.x - toast_label.custom_minimum_size.x) / 2, 100 * scale_ui)

func _process(dt: float) -> void:
	if toast_t > 0:
		toast_t -= dt
		if toast_t <= 0: toast_label.visible = false
	if Input.is_key_pressed(KEY_CTRL) and Input.is_key_pressed(KEY_F) and not search.has_focus(): search.grab_focus()
	if Input.is_key_pressed(KEY_ESCAPE):
		if search.has_focus(): search.release_focus(); results.visible = false
		elif drawer.visible: close()

func show_update(v: String) -> void:
	if OS.has_feature("mobile"):
		toast("Agentropolis %s is ready: it installs itself the next time you open the app." % v, 8.0)
		return
	update_btn.text = "Restart for v%s" % v.trim_prefix("v")
	update_btn.visible = true
	toast("Agentropolis %s is downloaded. It installs itself next time you open the app, or press \"Restart for v%s\" now." % [v, v.trim_prefix("v")], 9.0)

func toast(t: String, secs := 6.0) -> void:
	toast_label.text = t; toast_label.visible = true; toast_t = secs; _layout()

func set_status(t: String) -> void: status.text = t

# ---------- search ----------
var _found: Array = []
func _on_search(t: String) -> void:
	results.clear(); _found = []
	var q := t.strip_edges().to_lower()
	if q.length() < 2: results.visible = false; return
	for b in data.buildings:
		var hay := ("%s %s %s" % [b.full, b.kind, b.desc]).to_lower()
		if q in hay: _found.append(b.key)
	_found.sort_custom(func(a, b): return (0 if q in idx[a].full.to_lower() else 1) < (0 if q in idx[b].full.to_lower() else 1))
	for k in _found.slice(0, 12):
		var b: Dictionary = idx[k]
		results.add_item("%s   ·   %s" % [b.full, Buildings.CATS[Buildings.category(b)].name])
		results.set_item_icon(results.item_count - 1, _swatch(Buildings.CATS[Buildings.category(b)].color))
	results.visible = results.item_count > 0

func _submit(_t: String) -> void:
	if results.item_count > 0: _choose(0)

func _choose(i: int) -> void:
	if i < _found.size():
		results.visible = false; search.release_focus(); pick.emit(_found[i])

func _on_minimap(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		main.minimap_click(e.position / minimap.size)

# ---------- hover card ----------
func hover(key: String, pos: Vector2) -> void:
	if key == "" or drawer.visible and key == cur:
		tip.visible = false; return
	var b: Dictionary = idx[key]
	var cat := Buildings.category(b)
	var what: String = Buildings.ARCH_NOTE.get(b.get("arch", ""), "")
	var c: Color = Buildings.CATS[cat].color
	tip_label.text = "[b]%s[/b]\n[color=#%s]%s[/color]%s\n[color=#a7b1cf]%s[/color]" % [b.full, c.to_html(false), Buildings.CATS[cat].name,
		(" · built as " + what) if what != "" else "", b.desc.substr(0, 160) + ("…" if b.desc.length() > 160 else "")]
	tip.visible = true
	tip.reset_size()
	var vp := get_viewport().get_visible_rect().size
	tip.position = Vector2(minf(pos.x + 18, vp.x - tip.size.x - 8), minf(pos.y + 18, vp.y - tip.size.y - 8))

# ---------- the building panel ----------
func close() -> void:
	drawer.visible = false; cur = ""; main.on_close()

func open(key: String, agents: Array, conns: Array) -> void:
	cur = key
	var b: Dictionary = idx[key]
	for ch in d_body.get_children(): ch.queue_free()
	var cat := Buildings.category(b)
	var head := HBoxContainer.new(); d_body.add_child(head)
	var hv := VBoxContainer.new(); hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; head.add_child(hv)
	hv.add_child(_lbl(b.kind, 14, WARM, true))
	hv.add_child(_lbl(b.name, 26, INK, true))
	var x := _btn("Close"); x.pressed.connect(close); head.add_child(x)
	var what: String = Buildings.ARCH_NOTE.get(b.get("arch", ""), "")
	var chip := _lbl("■ " + Buildings.CATS[cat].name + ((" · built as " + what) if what != "" else ""), 14, Buildings.CATS[cat].color)
	d_body.add_child(chip)
	d_body.add_child(_lbl(b.desc, 15, MUTE))
	# special buildings
	if b.docs:
		d_body.add_child(_lbl("Documentation", 16, INK, true))
		d_body.add_child(_lbl("Nothing happens here until you press the button. Then Claude creates or updates this app's documentation, and only that.", 14, MUTE))
		var go := _btn("Create or update the documentation"); go.pressed.connect(func(): send.emit(key, "", "docs", "", _consent())); d_body.add_child(go)
	if key == "studio":
		d_body.add_child(_lbl("Make a promo video", 16, INK, true))
		var pickA := OptionButton.new(); pickA.add_theme_font_size_override("font_size", int(15 * scale_ui))
		var keys: Array = []
		for r in data.apps:
			var a: Dictionary = data.apps[r]
			if idx.has(a.b) and not idx[a.b].guest:
				pickA.add_item(a.name); keys.append(a.b)
		d_body.add_child(pickA)
		var row := HBoxContainer.new(); d_body.add_child(row)
		var mk := _btn("New video"); var up := _btn("Update to the latest version")
		mk.pressed.connect(func(): send.emit(key, "", "promo_new", keys[pickA.selected], _consent()))
		up.pressed.connect(func(): send.emit(key, "", "promo_update", keys[pickA.selected], _consent()))
		row.add_child(mk); row.add_child(up)
	if key == "fire":
		var out: Array = main.fire_targets()
		d_body.add_child(_lbl("Fire trucks", 16, INK, true))
		d_body.add_child(_lbl(("On their way or on site: " + ", ".join(out) + ". Claude is fixing the bug.") if out.size() > 0 else "All fire trucks are in the station. When Claude starts fixing a bug in an app, one drives there and stays until the fix is done.", 14, MUTE))
	if b.link != "":
		var lk := _btn("Open " + b.name); lk.pressed.connect(func(): OS.shell_open(b.link)); d_body.add_child(lk)
	# connections
	if conns.size() > 0:
		d_body.add_child(_lbl("Connections (%d)" % conns.size(), 16, INK, true))
		for rec in conns.slice(0, 40):
			var other: String = rec.b if rec.a == key else rec.a
			if not idx.has(other): continue
			var t := Button.new(); t.flat = true; t.alignment = HORIZONTAL_ALIGNMENT_LEFT; t.focus_mode = Control.FOCUS_NONE
			t.text = ("→ " if rec.a == key else "← ") + idx[other].full + "   · " + Links.TYPES.get(rec.type, ["", Color.WHITE])[0]
			t.icon = _swatch(Links.TYPES.get(rec.type, ["", Color.WHITE])[1]); t.tooltip_text = rec.note
			t.add_theme_font_size_override("font_size", int(14 * scale_ui)); t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			t.pressed.connect(func(): pick.emit(other))
			d_body.add_child(t)
	# agents
	d_body.add_child(_lbl("Agents here", 16, INK, true))
	if agents.is_empty():
		d_body.add_child(_lbl("No agent is working here right now.", 14, MUTE))
	for a in agents:
		d_body.add_child(_lbl("● %s · %s · %s" % [str(a.kind), str(a.state), str(a.updated_at).substr(0, 16).replace("T", " ")], 14, WARM if a.state == "working" else MUTE))
	# a request to Claude
	d_body.add_child(_lbl("Ask Claude to work here", 16, INK, true))
	var te := TextEdit.new(); te.custom_minimum_size = Vector2(0, 110 * scale_ui); te.placeholder_text = "E.g. make this section show the biggest discounts first"
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY; te.add_theme_font_size_override("font_size", int(15 * scale_ui)); d_body.add_child(te)
	var ho: bool = b.handsOff or (b.parent != "" and idx.has(b.parent) and idx[b.parent].handsOff)
	var cb := CheckBox.new(); cb.name = "Consent"; cb.text = "I consent to the changes in this request (your friend's app)"; cb.visible = ho; cb.add_theme_font_size_override("font_size", int(14 * scale_ui)); d_body.add_child(cb)
	var sendb := _btn("Send to Claude"); d_body.add_child(sendb)
	sendb.pressed.connect(func():
		if te.text.strip_edges().length() < 5: toast("Write what you want Claude to do."); return
		send.emit(key, te.text.strip_edges(), "", "", cb.button_pressed); te.text = "")
	d_body.add_child(_lbl("Claude opens with your request ready (it is also copied, in case you need to paste it). Its agent records its progress in the city feed, so you see it working here.", 13, MUTE))
	drawer.visible = true
	tip.visible = false

func _consent() -> bool:
	var c := d_body.find_child("Consent", true, false)
	return c != null and c.button_pressed
