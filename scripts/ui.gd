extends CanvasLayer
class_name UI
## Everything on the screen around the city: the top bar with search, the legend that also
## works as a filter, the info view, the minimap, the hover card and the building panel.

signal pick(key: String)
signal toggle_info(on: bool)
signal toggle_links(on: bool)
signal toggle_night(on: bool)
var night_btn: Button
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
var cur_b: Dictionary = {}
var city_btn: Button
var edit_btn: Button
var req_btn: Button
var wide := false
var scale_ui := 1.0
var top_flow: HFlowContainer
var narrow := false
var d_scroll: ScrollContainer
## What is being typed in the side panel, so a redraw (the city feed and the Requests list refresh
## it every so often) never wipes it: text, the cursor, the focus and how far the panel is scrolled.
var drafts := {}
var _drawn := ""
var _focus_id := ""
var _caret := Vector2i.ZERO
## The longest suggestion the server keeps (ag_send_request cuts it there).
const REQ_MAX := 8000
const TITLE_MAX := 120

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
	# on a phone everything is scaled by the screen's density, so text is as big as in other phone apps
	scale_ui = clampf(DisplayServer.screen_get_dpi() / 165.0, 1.6, 3.0) if OS.has_feature("mobile") else 1.0
	var vp := get_viewport().get_visible_rect().size
	# --- top bar
	top = PanelContainer.new(); top.add_theme_stylebox_override("panel", _panel(16)); top.position = Vector2(14, 12); add_child(top)
	# the bar wraps onto more rows when the screen is narrow (a phone held upright)
	var hb := HFlowContainer.new(); hb.add_theme_constant_override("h_separation", int(10 * scale_ui)); hb.add_theme_constant_override("v_separation", int(6 * scale_ui)); top.add_child(hb)
	top_flow = hb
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
	info_btn.toggled.connect(func(on): toggle_info.emit(on); _layout())
	links_btn = _btn("Connections"); links_btn.toggle_mode = true; links_btn.button_pressed = not OS.has_feature("mobile"); hb.add_child(links_btn)
	links_btn.toggled.connect(func(on): toggle_links.emit(on))
	city_btn = _btn("My city"); hb.add_child(city_btn)
	city_btn.pressed.connect(func(): open_city())
	req_btn = _btn("Requests"); req_btn.visible = false; hb.add_child(req_btn)
	req_btn.pressed.connect(func(): open_requests())
	edit_btn = _btn("Edit"); edit_btn.toggle_mode = true; edit_btn.visible = false; hb.add_child(edit_btn)
	edit_btn.tooltip_text = "Change your city: drag buildings, add, change or remove them, add land"
	edit_btn.toggled.connect(func(on):
		main.shared.edit_on = on
		toast("Edit mode: drag your buildings to move them (R turns them), click one to change it. Press Edit again when you are done." if on else "Edit mode off: your city is saved.", 6.0)
		if cur == "__city": open_city()
		elif cur != "" and idx.has(cur): open(cur, main._agents_for(cur), main.conns_of(cur)))
	var night := _btn("Night"); night.toggle_mode = true; hb.add_child(night); night_btn = night
	night.toggled.connect(func(on): toggle_night.emit(on))
	update_btn = _btn("Update"); update_btn.visible = false; hb.add_child(update_btn)
	update_btn.add_theme_color_override("font_color", Color(0.55, 0.95, 0.6))
	update_btn.pressed.connect(func(): _restart_into_update())
	var gear := _btn("Settings"); hb.add_child(gear)
	gear.tooltip_text = "Graphics quality, fog, frame rate"
	gear.pressed.connect(func(): open_settings())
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
	tip_label = RichTextLabel.new(); tip_label.bbcode_enabled = true; tip_label.fit_content = true; tip_label.custom_minimum_size = Vector2(280 * scale_ui, 0); tip_label.scroll_active = false
	tip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE; tip_label.add_theme_font_size_override("normal_font_size", int(14 * scale_ui)); tip_label.add_theme_font_size_override("bold_font_size", int(16 * scale_ui))
	tip.add_child(tip_label)
	# --- drawer
	drawer = PanelContainer.new(); drawer.add_theme_stylebox_override("panel", _panel(18)); drawer.visible = false; add_child(drawer)
	var sc := ScrollContainer.new(); sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; drawer.add_child(sc); d_scroll = sc
	d_body = VBoxContainer.new(); d_body.add_theme_constant_override("separation", 10); d_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.add_child(d_body)
	# --- toast
	toast_label = _lbl("", 15, INK, true); toast_label.visible = false; toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.mouse_filter = Control.MOUSE_FILTER_STOP; toast_label.tooltip_text = "Click to close"
	toast_label.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed: toast_label.visible = false; toast_t = 0.0)
	var ts := _panel(12); ts.border_color = Color(1, 0.7, 0.28); toast_label.add_theme_stylebox_override("normal", ts); add_child(toast_label)
	get_viewport().size_changed.connect(_layout)
	_layout()

## Empties the side panel at once: the old texts are taken out before the new ones go in.
func _clear_body() -> void:
	# the same panel drawn again: remember where the writer was, to put them back there
	_focus_id = ""
	if _drawn == cur and cur != "":
		var f = get_viewport().gui_get_focus_owner()
		if f != null and d_body.is_ancestor_of(f) and f.has_meta("draft"):
			_focus_id = str(f.get_meta("draft"))
			if f is TextEdit: _caret = Vector2i(f.get_caret_column(), f.get_caret_line())
			elif f is LineEdit: _caret = Vector2i(f.caret_column, 0)
		var sv := d_scroll.scroll_vertical
		(func():
			await get_tree().process_frame
			await get_tree().process_frame
			if _drawn == cur: d_scroll.scroll_vertical = sv).call_deferred()
	_drawn = cur
	for ch in d_body.get_children():
		d_body.remove_child(ch); ch.queue_free()
	d_body.queue_sort()

## Keeps a text box's text across redraws of the panel (see drafts).
func _keep(c, id: String) -> void:
	c.set_meta("draft", id)
	if drafts.has(id): c.text = drafts[id]
	if c is TextEdit: c.text_changed.connect(func(): drafts[id] = c.text)
	elif c is LineEdit: c.text_changed.connect(func(_t): drafts[id] = c.text)
	if _focus_id == id:
		_focus_id = ""
		var at := _caret
		(func():
			if not is_instance_valid(c) or not c.is_inside_tree(): return
			c.grab_focus()
			if c is TextEdit: c.set_caret_line(at.y); c.set_caret_column(at.x)
			elif c is LineEdit: c.caret_column = at.x).call_deferred()

func forget_draft(id: String) -> void:
	drafts.erase(id)

## A box to write in that grows with the text (up to most of the screen; then it scrolls inside).
func _writer(min_h: float, ph: String, id: String, font := 15) -> TextEdit:
	var te := TextEdit.new(); te.custom_minimum_size = Vector2(0, min_h * scale_ui); te.placeholder_text = ph
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY; te.add_theme_font_size_override("font_size", int(font * scale_ui))
	var fit := func():
		if not is_instance_valid(te) or not te.is_inside_tree(): return
		var want := float(te.get_total_visible_line_count() + 1) * te.get_line_height() + 16.0 * scale_ui
		var cap := maxf(min_h * scale_ui, get_viewport().get_visible_rect().size.y * 0.55)
		var h := clampf(want, min_h * scale_ui, cap)
		if absf(te.custom_minimum_size.y - h) > 0.5: te.custom_minimum_size.y = h
	te.text_changed.connect(fit)
	te.resized.connect(func(): fit.call_deferred())
	_keep(te, id)
	return te

## A tick box you can always see on the dark panels.
static var _tick_off: ImageTexture
static var _tick_on: ImageTexture
func _check() -> CheckBox:
	if _tick_off == null:
		var n := int(22 * scale_ui)
		var off := Image.create(n, n, false, Image.FORMAT_RGBA8); off.fill(Color(0, 0, 0, 0))
		var on := Image.create(n, n, false, Image.FORMAT_RGBA8); on.fill(Color(0, 0, 0, 0))
		for x in range(n):
			for y in range(n):
				var edge := x < 2 or y < 2 or x >= n - 2 or y >= n - 2
				if edge: off.set_pixel(x, y, Color(0.85, 0.88, 0.95)); on.set_pixel(x, y, WARM)
				elif x >= 5 and y >= 5 and x < n - 5 and y < n - 5: on.set_pixel(x, y, WARM)
		_tick_off = ImageTexture.create_from_image(off); _tick_on = ImageTexture.create_from_image(on)
	var cb := CheckBox.new()
	for k in ["unchecked", "unchecked_disabled"]: cb.add_theme_icon_override(k, _tick_off)
	for k in ["checked", "checked_disabled"]: cb.add_theme_icon_override(k, _tick_on)
	cb.add_theme_color_override("font_color", INK); cb.add_theme_color_override("font_pressed_color", WARM); cb.add_theme_color_override("font_hover_color", Color.WHITE)
	cb.focus_mode = Control.FOCUS_NONE
	return cb

func _swatch(c: Color) -> ImageTexture:
	var im := Image.create(18, 18, false, Image.FORMAT_RGBA8); im.fill(c)
	return ImageTexture.create_from_image(im)

func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	narrow = vp.x / scale_ui < 900.0
	var m := 8.0 if narrow else 14.0
	# the top bar: as wide as its buttons need, never wider than the room left by the minimap
	minimap.visible = not narrow
	var room := vp.x - 2 * m - ((minimap.size.x + 14) if minimap.visible else 0.0)
	var nat := 0.0
	for ch in top_flow.get_children():
		if (ch as Control).visible: nat += (ch as Control).get_combined_minimum_size().x + 10 * scale_ui
	top.position = Vector2(m, m)
	top.size = Vector2(minf(nat + 34, room), 0)
	_layout_rest()
	# the bar's height is known once its buttons have wrapped: place the rest again then
	if not top.resized.is_connected(_layout_rest): top.resized.connect(_layout_rest)

func _layout_rest() -> void:
	var vp := get_viewport().get_visible_rect().size
	var m := 8.0 if narrow else 14.0
	var below := top.position.y + maxf(top.size.y, top.get_combined_minimum_size().y) + 8
	results.position = Vector2(m, below)
	# the "what is what" box: always on a computer; on a phone only with Info view on
	legend.visible = not narrow or info_btn.button_pressed
	legend.position = Vector2(m, vp.y - legend.get_combined_minimum_size().y - m)
	minimap.position = Vector2(vp.x - minimap.size.x - 14, 12)
	if narrow:
		drawer.size = Vector2(vp.x - 2 * m, vp.y - below - m)
		drawer.position = Vector2(m, below)
	else:
		var w := minf((680.0 if wide else 420.0) * scale_ui, vp.x - 28)
		drawer.size = Vector2(w, vp.y - minimap.size.y - 40)
		drawer.position = Vector2(vp.x - w - 14, minimap.size.y + 24)
	toast_label.custom_minimum_size = Vector2(minf(640 * scale_ui, vp.x - 2 * m), 0)
	toast_label.position = Vector2((vp.x - toast_label.custom_minimum_size.x) / 2, below + 4)

func _process(dt: float) -> void:
	_step_fps(dt)
	if toast_t > 0:
		toast_t -= dt
		if toast_t <= 0: toast_label.visible = false
	if Input.is_key_pressed(KEY_CTRL) and Input.is_key_pressed(KEY_F) and not search.has_focus(): search.grab_focus()
	if Input.is_key_pressed(KEY_ESCAPE):
		if search.has_focus(): search.release_focus(); results.visible = false
		elif drawer.visible: close()

func _restart_into_update() -> void:
	# the new version is loaded at start by boot.gd; on Windows it first takes the old one's place
	if main.feed and main.feed.has_swap(): main.feed.swap_on_exit(true)
	elif not OS.has_feature("mobile"): OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()

## A new version is downloaded: ask whether to update now or later (later = the next time the app opens).
func show_update(v: String) -> void:
	var ver := v.trim_prefix("v")
	update_btn.text = "Update to v%s" % ver
	update_btn.visible = true
	var dlg := ConfirmationDialog.new()
	dlg.title = "Agentropolis %s is ready" % ver
	dlg.dialog_text = "A new version of Agentropolis is downloaded.\n\nUpdate now: the app %s and opens the new version.\nLater: keep working; it installs itself the next time you open the app (or press \"Update to v%s\" at the top when you are ready)." % ["closes (open it again)" if OS.has_feature("mobile") else "restarts in a few seconds", ver]
	dlg.ok_button_text = "Update now"; dlg.cancel_button_text = "Later"
	dlg.dialog_autowrap = true; dlg.min_size = Vector2i(int(460 * scale_ui), 0)
	add_child(dlg)
	dlg.confirmed.connect(func(): _restart_into_update())
	dlg.canceled.connect(func(): dlg.queue_free(); toast("OK: it installs itself the next time you open Agentropolis.", 5.0))
	dlg.popup_centered()

func toast(t: String, secs := 6.0) -> void:
	toast_label.text = t; toast_label.visible = true; toast_t = secs; _layout()

func set_status(t: String) -> void: status.text = t

var fps_lbl: Label
var _fps_t := 0.0
func _step_fps(dt: float) -> void:
	if fps_lbl == null:
		fps_lbl = _lbl("", 14, Color(0.6, 1, 0.65), true, false); add_child(fps_lbl)
		fps_lbl.visible = Settings.show_fps()
	if not fps_lbl.visible: return
	_fps_t -= dt
	if _fps_t <= 0:
		_fps_t = 0.5
		fps_lbl.text = "%d fps" % Engine.get_frames_per_second()
		var vp := get_viewport().get_visible_rect().size
		fps_lbl.position = Vector2(vp.x - 90, vp.y - 34)

# ---------- search ----------
var _found: Array = []
func _on_search(t: String) -> void:
	results.clear(); _found = []
	var q := t.strip_edges().to_lower()
	if q.length() < 2: results.visible = false; return
	for b in data.buildings:
		if b.get("hidden", false): continue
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
	drawer.visible = false; cur = ""; _drawn = ""; main.on_close()

func open(key: String, agents: Array, conns: Array) -> void:
	cur = key
	if wide:
		wide = false; _layout()
	var b: Dictionary = idx[key]
	cur_b = b
	_clear_body()
	if b.has("city_slot"):
		_open_guest(key, b, conns)
		drawer.visible = true; tip.visible = false
		return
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
	var owner_ok: bool = main.capital_mine()
	if not owner_ok:
		d_body.add_child(_lbl("This is Alfredo's city. Claude's agents work here only for him; you can look around and open its apps.", 13, MUTE))
	# special buildings
	if b.docs and owner_ok:
		d_body.add_child(_lbl("Documentation", 16, INK, true))
		d_body.add_child(_lbl("Nothing happens here until you press the button. Then Claude creates or updates this app's documentation, and only that.", 14, MUTE))
		var go := _btn("Create or update the documentation"); go.pressed.connect(func(): send.emit(key, "", "docs", "", _consent())); d_body.add_child(go)
	if key == "ideas" and owner_ok: _ideas_section()
	if key == "studio" and owner_ok:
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
	# agents: the owner sees what they do; others only see that someone is at work
	d_body.add_child(_lbl("Agents here", 16, INK, true))
	if agents.is_empty():
		d_body.add_child(_lbl("No agent is working here right now.", 14, MUTE))
	elif not owner_ok:
		d_body.add_child(_lbl("● %d agent%s at work here" % [agents.size(), "" if agents.size() == 1 else "s"], 14, WARM))
	else:
		for a in agents:
			d_body.add_child(_lbl("● %s · %s · %s" % [str(a.kind), str(a.state), str(a.updated_at).substr(0, 16).replace("T", " ")], 14, WARM if a.state == "working" else MUTE))
	# a request to Claude (only the city's owner)
	if not owner_ok:
		drawer.visible = true; tip.visible = false
		return
	d_body.add_child(_lbl("Ask Claude to work here", 16, INK, true))
	var te := _writer(160, "E.g. make this section show the biggest discounts first", "ask:" + key); d_body.add_child(te)
	var ho: bool = b.handsOff or (b.parent != "" and idx.has(b.parent) and idx[b.parent].handsOff)
	var cb := _check(); cb.name = "Consent"; cb.text = "I consent to the changes in this request (your friend's app)"; cb.visible = ho; cb.add_theme_font_size_override("font_size", int(14 * scale_ui)); d_body.add_child(cb)
	var sendb := _btn("Send to Claude"); d_body.add_child(sendb)
	sendb.pressed.connect(func():
		if te.text.strip_edges().length() < 5: toast("Write what you want Claude to do."); return
		forget_draft("ask:" + key); send.emit(key, te.text.strip_edges(), "", "", cb.button_pressed); te.text = "")
	d_body.add_child(_lbl("Claude opens with your request ready (it is also copied, in case you need to paste it). Its agent records its progress in the city feed, so you see it working here.", 13, MUTE))
	drawer.visible = true
	tip.visible = false

func _consent() -> bool:
	var c := d_body.find_child("Consent", true, false)
	return c != null and c.button_pressed


# ---------- friends' cities: a building's panel, and the editor ----------
func _head(kind: String, title: String) -> void:
	var head := HBoxContainer.new(); d_body.add_child(head)
	var hv := VBoxContainer.new(); hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; head.add_child(hv)
	hv.add_child(_lbl(kind, 14, WARM, true))
	hv.add_child(_lbl(title, 26, INK, true))
	var x := _btn("Close"); x.pressed.connect(close); head.add_child(x)

static func _host(u: String) -> String:
	return u.trim_prefix("https://").split("/")[0]

func _link_btn(text: String, url: String) -> void:
	if not url.begins_with("https://"): return
	var b := _btn("%s  (%s)" % [text, _host(url)]); b.tooltip_text = url
	b.pressed.connect(func(): OS.shell_open(url))
	d_body.add_child(b)

var _pick_sel := {}   # fire station panel: which app was picked (survives redraws)

func _open_guest(key: String, b: Dictionary, conns: Array) -> void:
	var sh: SharedMap = main.shared
	_head(b.kind, b.name)
	var city: Dictionary = sh.cities.get(str(b.city_id), {})
	var cc := Color.html(str(city.get("color", "#5b7fa6"))) if Color.html_is_valid(str(city.get("color", ""))) else Color("#5b7fa6")
	d_body.add_child(_lbl("■ In %s · %s's city" % [b.city_name, b.owner], 14, cc.lightened(0.3)))
	var vn: String = main.shared.version_note(str(b.city_id)) if str(b.city_id) != str(main.shared.me.get("id", "")) else ""
	if vn != "": d_body.add_child(_lbl(vn, 13, WARM))
	var cat := Buildings.category(b)
	var what: String = Buildings.ARCH_NOTE.get(str(b.arch), SharedMap.ARCH_NAMES.get(str(b.arch), ""))
	d_body.add_child(_lbl("■ " + Buildings.CATS[cat].name + ((" · built as " + what) if what != "" else ""), 14, Buildings.CATS[cat].color))
	if str(b.desc) != "": d_body.add_child(_lbl(b.desc, 15, MUTE))
	_link_btn("Download", str(b.download))
	_link_btn("Open its page", str(b.url))
	if str(b.repo) != "": _link_btn("Code on GitHub", "https://github.com/" + str(b.repo))
	var sw: Array = b.shared_with
	if not sw.is_empty():
		var names: Array = []
		for id in sw: names.append(str(sh.cities[id].name) if sh.cities.has(id) else "?")
		d_body.add_child(_lbl("Shared project with: " + ", ".join(names), 14, WARM))
	if conns.size() > 0:
		d_body.add_child(_lbl("Connections (%d)" % conns.size(), 16, INK, true))
		for rec in conns.slice(0, 40):
			var other: String = rec.b if rec.a == key else rec.a
			if not idx.has(other): continue
			var t := Button.new(); t.flat = true; t.alignment = HORIZONTAL_ALIGNMENT_LEFT; t.focus_mode = Control.FOCUS_NONE
			t.text = ("→ " if rec.a == key else "← ") + idx[other].full + "   · " + Links.TYPES.get(rec.type, ["", Color.WHITE])[0]
			t.icon = _swatch(Links.TYPES.get(rec.type, ["", Color.WHITE])[1]); t.add_theme_font_size_override("font_size", int(14 * scale_ui))
			t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			t.pressed.connect(func(): pick.emit(other))
			d_body.add_child(t)
	# Claude at work here: whoever sent a request sees what it is; everyone else only sees that an agent is at work
	var station := sh.fire_station_of(city) == str(b.local)
	if station:
		var outs: Array = main.city_fire_out(str(b.city_id))
		var mine_out: Array = []
		for o in outs: if sh.is_my_task(str(o[0])) and idx.has(o[1]): mine_out.append(idx[o[1]].name)
		d_body.add_child(_lbl("Fire trucks", 16, INK, true))
		if outs.is_empty(): d_body.add_child(_lbl("All fire trucks are in the station. When Claude starts fixing a bug in one of this city's apps, one drives there and stays until the fix is done.", 14, MUTE))
		else:
			var tx := "%d fire truck%s out: Claude is fixing a bug." % [outs.size(), "" if outs.size() == 1 else "s"]
			if not mine_out.is_empty(): tx += " Yours: " + ", ".join(mine_out) + "."
			d_body.add_child(_lbl(tx, 14, WARM))
	var here: Array = main._agents_for(key)
	var mine_here: Array = sh.my_working_at(key)
	if not here.is_empty() or not mine_here.is_empty():
		d_body.add_child(_lbl("Agents here", 16, INK, true))
		var others := here.filter(func(r): return not sh.is_my_task(str(r.task_id))).size()
		if others > 0: d_body.add_child(_lbl("● %d agent%s at work here" % [others, "" if others == 1 else "s"], 14, WARM))
		for tid in mine_here:
			var tk: Dictionary = sh.my_tasks[tid]
			var when := Time.get_datetime_string_from_unix_time(int(float(tk.at)) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60).substr(11, 5)
			d_body.add_child(_lbl("● Your request (%s, since %s): %s" % ["bug fix" if str(tk.kind) == "bug" else str(tk.kind), when, str(tk.text).left(90)], 14, WARM))
			var rowf := HBoxContainer.new(); d_body.add_child(rowf)
			var fin := _btn("Claude finished"); var drop := _btn("Stop showing it")
			for x in [fin, drop]: x.size_flags_horizontal = Control.SIZE_EXPAND_FILL; rowf.add_child(x)
			fin.pressed.connect(func(): sh.finish_task(tid, "done"))
			drop.pressed.connect(func(): sh.finish_task(tid, "failed"))
	if sh.can_edit(b):
		var mine := str(b.city_id) == str(sh.me.id)
		var fire_apps: Array = sh.fire_apps_of(city) if station else []
		var pick_app: OptionButton = null
		if not fire_apps.is_empty():
			d_body.add_child(_lbl("Report a bug", 16, INK, true))
			d_body.add_child(_lbl("Pick the app with the bug and say what goes wrong: Claude fixes it, and a fire truck drives from here to that app and stays there until the fix is done.", 13, MUTE))
			pick_app = OptionButton.new(); pick_app.add_theme_font_size_override("font_size", int(15 * scale_ui))
			for k in fire_apps:
				var gk := sh.gkey(int(city.slot), str(k))
				if idx.has(gk) and sh.can_edit(idx[gk]): pick_app.add_item(str(idx[gk].name)); pick_app.set_item_metadata(pick_app.item_count - 1, gk)
			if pick_app.item_count > 0: pick_app.select(clampi(int(_pick_sel.get(key, 0)), 0, pick_app.item_count - 1))
			pick_app.item_selected.connect(func(i): _pick_sel[key] = i)   # kept when the panel is redrawn
			d_body.add_child(pick_app)
		else: d_body.add_child(_lbl("Ask Claude to work here", 16, INK, true))
		if not mine: d_body.add_child(_lbl("This is %s's app, shared with you. Claude works on it only when you send a request, and its security is not checked automatically: use Security check." % b.owner, 13, MUTE))
		var te := _writer(160, "What should Claude do here?", "ask:" + key); d_body.add_child(te)
		var cb := _check(); cb.text = "I consent to the changes in this request (%s agreed)" % b.owner; cb.visible = not mine; cb.add_theme_font_size_override("font_size", int(14 * scale_ui)); d_body.add_child(cb)
		var row := HBoxContainer.new(); d_body.add_child(row)
		var sb := _btn("Send to Claude"); sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(sb)
		sb.pressed.connect(func():
			if te.text.strip_edges().length() < 5: toast("Write what you want Claude to do."); return
			var app := str(pick_app.get_item_metadata(pick_app.selected)) if pick_app and pick_app.item_count > 0 else ""
			forget_draft("ask:" + key); main.send_guest(b, te.text.strip_edges(), "", cb.button_pressed, app); te.text = "")
		if not mine:
			var sc := _btn("Security check"); sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(sc)
			sc.pressed.connect(func(): main.send_guest(b, "", "security", cb.button_pressed))
		if sh.edit_on: _editor(b)
		else: d_body.add_child(_lbl("To move or change it, press Edit at the top.", 13, WARM))

	elif not sh.me.is_empty() and int(sh.me.slot) == 0:
		d_body.add_child(_lbl("Capital", 16, INK, true))
		var rm := _btn("Remove %s from the map…" % b.city_name)
		rm.pressed.connect(func():
			if rm.text.begins_with("Sure?"):
				sh.rpc_call("ag_remove", {"p_city": sh.me.id, "p_key": sh.me.key, "p_target": b.city_id}, func(ok, r):
					toast("Removed." if ok else "Not removed: " + str(r), 6.0); sh.refresh_now())
			else: rm.text = "Sure? Press again to remove %s and all its buildings" % b.city_name)
		d_body.add_child(rm)

func _field(title: String, value: String, ph := "") -> LineEdit:
	d_body.add_child(_lbl(title, 13, MUTE))
	var e := LineEdit.new(); e.text = value; e.placeholder_text = ph; e.add_theme_font_size_override("font_size", int(15 * scale_ui))
	d_body.add_child(e)
	return e

func _spin(row: HBoxContainer, title: String, v: float, lo: float, hi: float) -> SpinBox:
	var box := VBoxContainer.new(); box.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(box)
	box.add_child(_lbl(title, 13, MUTE, false, false))
	var sp := SpinBox.new(); sp.min_value = lo; sp.max_value = hi; sp.step = 1; sp.value = v; box.add_child(sp)
	return sp

func _editor(b: Dictionary) -> void:
	var sh: SharedMap = main.shared
	var mine := str(b.city_id) == str(sh.me.id)
	var d: Dictionary = b.data
	d_body.add_child(HSeparator.new())
	d_body.add_child(_lbl("Edit this building" if mine else "Edit this shared project", 18, INK, true))
	if not mine: d_body.add_child(_lbl("It stands in %s: you can change its name, text, look and links; %s decides where it stands." % [b.city_name, b.owner], 13, MUTE))
	var name_e := _field("Name", str(d.name))
	var kind_e := _field("What it is (one line)", str(d.kind))
	d_body.add_child(_lbl("Description", 13, MUTE))
	var desc_e := TextEdit.new(); desc_e.text = str(d.desc); desc_e.custom_minimum_size = Vector2(0, 100 * scale_ui); desc_e.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	desc_e.add_theme_font_size_override("font_size", int(15 * scale_ui)); d_body.add_child(desc_e)
	d_body.add_child(_lbl("Kind of building", 13, MUTE))
	var cat_o := OptionButton.new()
	for c in SharedMap.CATEGORIES: cat_o.add_item(Buildings.CATS[c].name)
	cat_o.selected = maxi(0, SharedMap.CATEGORIES.find(str(d.category))); d_body.add_child(cat_o)
	d_body.add_child(_lbl("Look (Agentropolis draws it in the city's style)", 13, MUTE))
	var arch_o := OptionButton.new()
	for a in SharedMap.ARCHS: arch_o.add_item("%s — %s" % [a, Buildings.ARCH_NOTE.get(a, SharedMap.ARCH_NAMES.get(a, ""))])
	arch_o.selected = maxi(0, SharedMap.ARCHS.find(str(d.arch))); d_body.add_child(arch_o)
	d_body.add_child(_lbl("Colour", 13, MUTE))
	var col_b := ColorPickerButton.new(); col_b.color = Color.html(str(d.color)) if Color.html_is_valid(str(d.color)) else Color("#5b7fa6")
	col_b.custom_minimum_size = Vector2(0, 36 * scale_ui); col_b.text = "Colour"; d_body.add_child(col_b)
	var row := HBoxContainer.new(); d_body.add_child(row)
	var w_s := _spin(row, "Width", float(d.w), 4, 40); var d_s := _spin(row, "Depth", float(d.d), 4, 40); var h_s := _spin(row, "Height", float(d.h), 2, 90)
	w_s.editable = mine; d_s.editable = mine
	var url_e := _field("Its page (https://…)", str(d.get("url", "")), "https://")
	var dl_e := _field("Download (https://…)", str(d.get("download", "")), "https://")
	var repo_e := _field("GitHub repository (owner/name) — a plane takes off at each new release", str(d.get("repo", "")), "owner/name")
	var vu_e := _field("Version file (https://…/latest.json with \"version\"), for apps updated outside GitHub", str(d.get("version_url", "")), "https://")
	var shares := {}
	if mine:
		var others: Array = []
		for id in sh.cities:
			if id != str(sh.me.id): others.append(id)
		if not others.is_empty():
			d_body.add_child(_lbl("Shared with (they can edit it too)", 13, MUTE))
			for id in others:
				var cb := _check(); cb.text = "%s (%s)" % [sh.cities[id].name, sh.cities[id].owner_name]
				cb.button_pressed = (b.shared_with as Array).has(id); d_body.add_child(cb); shares[id] = cb
	var save := _btn("Save"); d_body.add_child(save)
	save.pressed.connect(func():
		var nd := {"name": name_e.text.strip_edges(), "kind": kind_e.text.strip_edges(), "desc": desc_e.text.strip_edges(),
			"category": SharedMap.CATEGORIES[cat_o.selected], "arch": SharedMap.ARCHS[arch_o.selected], "color": "#" + col_b.color.to_html(false),
			"h": h_s.value, "url": url_e.text.strip_edges(), "download": dl_e.text.strip_edges(), "repo": repo_e.text.strip_edges(), "version_url": vu_e.text.strip_edges()}
		for u in [nd.url, nd.download, nd.version_url]:
			if u != "" and not str(u).begins_with("https://"): toast("Links must start with https://", 5.0); return
		if nd.name == "": toast("Give it a name.", 4.0); return
		if mine:
			nd["w"] = w_s.value; nd["d"] = d_s.value
			d.merge(nd, true)
			var sw: Array = []
			for id in shares:
				if shares[id].button_pressed: sw.append(id)
			sh.my_city().shared[str(d.key)] = sw
			sh.put_mine(func(ok):
				if ok: toast("Saved.", 3.0))
		else:
			sh.rpc_call("ag_put_building", {"p_city": sh.me.id, "p_key": sh.me.key, "p_host": b.city_id, "p_bkey": b.local, "p_data": nd}, func(ok, r):
				toast("Saved." if ok else "Not saved: " + str(r), 5.0)
				if ok: sh.refresh_now()))
	if mine:
		var row2 := HBoxContainer.new(); d_body.add_child(row2)
		var mv := _btn("Move"); var cn := _btn("Connect to…"); var del := _btn("Delete")
		for x in [mv, cn, del]: x.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row2.add_child(x)
		mv.pressed.connect(func():
			sh.mode = "move"; sh.mode_key = b.key; toast("Click where it should stand, inside your city.", 6.0))
		cn.pressed.connect(func():
			sh.mode = "connect"; sh.mode_key = b.key; toast("Click the building to connect it to (in any city).", 6.0))
		del.pressed.connect(func():
			if del.text != "Sure?": del.text = "Sure?"; return
			var c: Dictionary = sh.my_city()
			c.buildings = c.buildings.filter(func(x): return str(x.key) != str(d.key))
			sh.city_links[c.id] = sh.city_links.get(c.id, []).filter(func(l): return str(l.a) != str(d.key) and str(l.b) != str(d.key))
			sh.put_mine(func(ok):
				if ok: toast("Deleted.", 3.0)))
		var mylinks: Array = sh.city_links.get(str(sh.me.id), []).filter(func(l): return str(l.a) == str(d.key))
		for l in mylinks:
			var rb := _btn("Remove connection → %s (%s)" % [l.b, l.type]); rb.flat = true; d_body.add_child(rb)
			rb.pressed.connect(func():
				sh.city_links[str(sh.me.id)].erase(l)
				sh.put_mine(func(ok):
					if ok: toast("Connection removed.", 3.0)))

func ask_link_type(cb: Callable) -> void:
	var pm := PopupMenu.new(); add_child(pm)
	for t in SharedMap.LINK_TYPES: pm.add_item(Links.TYPES[t][0])
	pm.id_pressed.connect(func(i):
		cb.call(SharedMap.LINK_TYPES[i]); pm.queue_free())
	pm.popup_hide.connect(func(): pm.queue_free.call_deferred())
	pm.popup_centered(Vector2i(320, 0))

func _file_dialog(save: bool, title: String, file: String, cb: Callable) -> void:
	var fd := FileDialog.new(); fd.title = title; fd.use_native_dialog = true; fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.file_mode = FileDialog.FILE_MODE_SAVE_FILE if save else FileDialog.FILE_MODE_OPEN_FILE
	fd.filters = PackedStringArray(["*.json ; JSON"]); fd.current_file = file
	add_child(fd)
	fd.file_selected.connect(func(path):
		cb.call(path); fd.queue_free())
	fd.canceled.connect(func(): fd.queue_free())
	fd.popup_centered_ratio(0.7)

## Settings: graphics quality, fog and the frame counter. Saved on this device only.
func open_settings() -> void:
	cur = "__settings"; cur_b = {}
	if wide:
		wide = false; _layout()
	_clear_body()
	_head("This device", "Settings")
	d_body.add_child(_lbl("Graphics quality", 18, INK, true))
	d_body.add_child(_lbl("Lower it if the city feels slow; raise it for sharper shadows, reflections and smoother edges.", 14, MUTE))
	var row := HBoxContainer.new(); d_body.add_child(row)
	var grp := ButtonGroup.new()
	var notes := ["Low: no shadows' soft edges, no ambient shading or reflections, the picture drawn at 75 % and sharpened, fewer cars and people, a quieter airport.",
		"Medium: soft shadows and ambient shading, no reflections.",
		"High: everything on (the usual look).",
		"Ultra: sharper and longer shadows, 4× anti-aliasing with TAA, more traffic. For strong graphics cards."]
	var note := _lbl(notes[Settings.level()], 13, MUTE)
	for i in range(4):
		var b := _btn(Settings.LEVELS[i]); b.toggle_mode = true; b.button_group = grp; b.button_pressed = i == Settings.level()
		row.add_child(b)
		b.pressed.connect(func():
			var before := Settings.level()
			Settings.set_value("graphics", i); main.apply_graphics(); note.text = notes[i]
			if (i == 0) != (before == 0) or Settings.traffic_counts(main.mobile) != Settings.traffic_counts(main.mobile): toast("Saved. The number of cars and the airport's bustle change the next time you open Agentropolis.", 6.0))
	d_body.add_child(note)
	d_body.add_child(_lbl("Look of your city", 18, INK, true))
	var lrow := HBoxContainer.new(); d_body.add_child(lrow)
	var lg := ButtonGroup.new()
	for opt in [["cyberpunk", "Cyberpunk"], ["classic", "Classic"]]:
		var lb := _btn(opt[1]); lb.toggle_mode = true; lb.button_group = lg; lb.button_pressed = Settings.cyber() == (opt[0] == "cyberpunk"); lrow.add_child(lb)
		lb.pressed.connect(func():
			Settings.set_value("look", opt[0]); main.set_night(opt[0] == "cyberpunk"); main.apply_graphics())
	d_body.add_child(_lbl("Cyberpunk: neon on the towers, holographic signs, wet streets that mirror the lights and a neon night. Classic: the clear daylight city.", 13, MUTE))
	var nm := _check(); nm.text = "Names floating over the buildings"; nm.button_pressed = Settings.names(); d_body.add_child(nm)
	nm.toggled.connect(func(on): Settings.set_value("names", on); main.apply_names())
	d_body.add_child(_lbl("Off, the city looks like a real one: point at a building (or tap it) to see what it is.", 13, MUTE))
	d_body.add_child(_lbl("Fog", 18, INK, true))
	var fog := _check(); fog.text = "Fog in the distance"; fog.button_pressed = Settings.fog(); d_body.add_child(fog)
	d_body.add_child(_lbl("The far-off haze always hides where the map ends; on, it comes closer for a hazier day.", 13, MUTE))
	fog.toggled.connect(func(on): Settings.set_value("fog", on); main.apply_graphics())
	var fps := _check(); fps.text = "Show frames per second"; fps.button_pressed = Settings.show_fps(); d_body.add_child(fps)
	fps.toggled.connect(func(on): Settings.set_value("fps", on); fps_lbl.visible = on)
	d_body.add_child(_lbl("Saved on this device only; your friends keep their own settings.", 13, MUTE))
	d_body.add_child(_lbl("Credits", 18, INK, true))
	d_body.add_child(_lbl("Vehicles from Sketchfab, CC BY 4.0: \"Generic passenger car pack\" by comrade1280, \"Generic Town Bus\" by own.guest, \"European Delivery Van\" by evan.hiltz, \"2001 Crown Victoria Taxi Game Prop\" by haoliu95 (re-oriented, re-painted and simplified). Trees and lamps from Sketchfab, CC BY 4.0: \"Oak tree\", \"Pine Tree\" and \"Coconut Palm\" by evolveduk, \"Poplar tree\" by evseevdaniil0011, \"Street Lamp\" by bez_glaza. Photo textures and skies from Poly Haven (CC0).", 12, MUTE))
	drawer.visible = true; tip.visible = false

func open_city() -> void:
	var sh: SharedMap = main.shared
	cur = "__city"; cur_b = {}
	if wide:
		wide = false; _layout()
	_clear_body()
	_head("The shared map", "My city")
	d_body.add_child(_lbl("Friends' cities sit next to this one, each on the same land as the capital (600 × 400 m) with a coloured border. You change only your own city, and the projects others share with you.", 14, MUTE))
	d_body.add_child(_lbl(("%d cities on the map." % sh.cities.size()) if sh.online or sh.mock != "" else "Connecting to the map…", 14, WARM))
	if sh.me.is_empty():
		if bool(sh.status.get("founder_open", false)):
			d_body.add_child(_lbl("Claim the capital", 18, INK, true))
			d_body.add_child(_lbl("The map has no capital yet. The capital is this city, Alfredo's: claim it once, from his device.", 14, MUTE))
			var cn := _field("Capital's name", "Agentropolis"); var co := _field("Your name", "Alfredo")
			var go := _btn("Claim the capital"); d_body.add_child(go)
			go.pressed.connect(func(): _join("", cn.text, co.text, "#7b54d6"))
		d_body.add_child(_lbl("Join with your own city", 18, INK, true))
		d_body.add_child(_lbl("Ask someone already on the map for an invite code (My city › Invite a friend).", 14, MUTE))
		var ic := _field("Invite code", "", "ABCD2345EF"); var nm := _field("Your city's name", ""); var ow := _field("Your first name", "")
		d_body.add_child(_lbl("Border colour", 13, MUTE))
		var col := ColorPickerButton.new(); col.color = Color.from_hsv(randf(), 0.55, 0.75); col.text = "Border colour"; col.custom_minimum_size = Vector2(0, 36 * scale_ui); d_body.add_child(col)
		var jb := _btn("Join the map"); d_body.add_child(jb)
		jb.pressed.connect(func(): _join(ic.text, nm.text, ow.text, "#" + col.color.to_html(false)))
		d_body.add_child(_lbl("Already have a city on another device?", 16, INK, true))
		var row := HBoxContainer.new(); d_body.add_child(row)
		var lf := _btn("Load my key file"); var pk := _btn("Paste my key")
		for x in [lf, pk]: x.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(x)
		lf.pressed.connect(func(): _file_dialog(false, "Your city key", "", func(p): _use_key(FileAccess.get_file_as_string(p))))
		pk.pressed.connect(func(): _use_key(DisplayServer.clipboard_get()))
		drawer.visible = true
		return
	var c: Dictionary = sh.my_city()
	var slot := int(sh.me.slot)
	if c.is_empty():
		d_body.add_child(_lbl("Your city is not on the map (yet, or any more).", 14, MUTE))
	else:
		d_body.add_child(_lbl("%s · %s's city" % [c.name, c.owner_name], 18, INK, true))
	if slot == 0:
		d_body.add_child(_lbl("This is the capital. Its buildings come with Agentropolis itself (ask Claude to change them). Here you invite friends, edit the projects they share with you and, if needed, remove a city (open one of its buildings).", 14, MUTE))
	elif not c.is_empty():
		var go := _btn("Go to my city"); d_body.add_child(go)
		go.pressed.connect(func(): main.rig.fly_to(Vector3(SharedMap.center_of(slot).x, 0, SharedMap.center_of(slot).y), 330.0))
		if c.buildings.is_empty(): _import_section(c)
		var nm := _field("City name", str(c.name)); var ow := _field("Your name", str(c.owner_name))
		d_body.add_child(_lbl("Border colour", 13, MUTE))
		var col := ColorPickerButton.new(); col.color = Color.html(str(c.color)) if Color.html_is_valid(str(c.color)) else Color("#5b7fa6"); col.text = "Border colour"
		col.custom_minimum_size = Vector2(0, 36 * scale_ui); d_body.add_child(col)
		var sv := _btn("Save name and colour"); d_body.add_child(sv)
		sv.pressed.connect(func():
			c.name = nm.text.strip_edges(); c.owner_name = ow.text.strip_edges(); c.color = "#" + col.color.to_html(false)
			sh.put_mine(func(ok):
				if ok: toast("Saved.", 3.0)))
		d_body.add_child(_lbl("Ask Claude to change my city", 16, INK, true))
		d_body.add_child(_lbl("Say what you want (new buildings, new connections, a different look...). Claude gets your city as it is now and gives you back the changed file: then press Paste a city file.", 13, MUTE))
		var ct := _writer(150, "E.g. add my new app Weather Now (a broadcast tower) next to my other apps, with its download link, connected to GitHub", "city-change"); d_body.add_child(ct)
		var cg := _btn("Send to Claude"); d_body.add_child(cg)
		cg.pressed.connect(func():
			if ct.text.strip_edges().length() < 5: toast("Write what should change in your city.", 4.0); return
			var pr := sh.change_prompt(ct.text.strip_edges()); forget_draft("city-change")
			DisplayServer.clipboard_set(pr)
			if pr.length() < 6000:
				OS.shell_open("https://claude.ai/new?q=" + pr.uri_encode()); toast("Claude is opening with your request and your city (also copied).", 7.0)
			else:
				OS.shell_open("https://claude.ai/new"); toast("Your request and your city are copied: paste them in Claude (Ctrl+V), then bring back the file with Paste a city file.", 10.0))
		d_body.add_child(_lbl("Buildings (%d)" % c.buildings.size(), 16, INK, true))
		if sh.edit_on:
			var add := _btn("Add a building"); d_body.add_child(add)
			add.pressed.connect(func():
				sh.mode = "add"; toast("Click where the new building should stand, inside your city's border.", 6.0)
				main.rig.fly_to(Vector3(SharedMap.center_of(slot).x, 0, SharedMap.center_of(slot).y), 330.0))
		else: d_body.add_child(_lbl("Press Edit at the top to add, move, change or remove buildings and to get more land.", 13, WARM))
		_land_section(c)
		for d in c.buildings:
			var k := sh.gkey(slot, str(d.key))
			var t := Button.new(); t.flat = true; t.alignment = HORIZONTAL_ALIGNMENT_LEFT; t.text = "· " + str(d.name); t.focus_mode = Control.FOCUS_NONE
			t.add_theme_font_size_override("font_size", int(14 * scale_ui)); t.pressed.connect(func(): pick.emit(k)); d_body.add_child(t)
		if not c.buildings.is_empty(): _import_section(c)
	# shared with me
	var mine_sh: Array = []
	for b in main.data.buildings:
		if b.has("city_id") and str(b.city_id) != str(sh.me.id) and (b.shared_with as Array).has(str(sh.me.id)): mine_sh.append(b)
	if not mine_sh.is_empty():
		d_body.add_child(_lbl("Projects shared with you", 16, INK, true))
		for b in mine_sh:
			var t := Button.new(); t.flat = true; t.alignment = HORIZONTAL_ALIGNMENT_LEFT; t.text = "· %s (in %s)" % [b.name, b.city_name]; t.focus_mode = Control.FOCUS_NONE
			var k: String = b.key
			t.pressed.connect(func(): pick.emit(k)); d_body.add_child(t)
	d_body.add_child(_lbl("Invite a friend", 16, INK, true))
	var inv := _btn("Make an invite code"); d_body.add_child(inv)
	var inv_l := _lbl("", 20, WARM, true); d_body.add_child(inv_l)
	inv.pressed.connect(func():
		sh.rpc_call("ag_invite", {"p_city": sh.me.id, "p_key": sh.me.key}, func(ok, r):
			if ok:
				inv_l.text = str(r); DisplayServer.clipboard_set(str(r))
				toast("Invite code copied. It works once, for 14 days. Send it with the download link: github.com/Raidex81/agentropolis/releases/latest", 10.0)
			else: toast("No code: " + str(r), 6.0)))
	d_body.add_child(_lbl("Your city key", 16, INK, true))
	d_body.add_child(_lbl("This device keeps your city's key. To change your city from another device, move the key there. Anyone with the key can change your city: keep it private.", 13, MUTE))
	var row3 := HBoxContainer.new(); d_body.add_child(row3)
	var sk := _btn("Save key to a file"); var ck := _btn("Copy key")
	for x in [sk, ck]: x.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row3.add_child(x)
	sk.pressed.connect(func(): _file_dialog(true, "Save your city key", "agentropolis-city-key.json", func(p):
		var f := FileAccess.open(p, FileAccess.WRITE)
		if f: f.store_string(JSON.stringify(sh.me)); toast("Key saved. Keep that file private.", 5.0)
		else: toast("Could not write there.", 5.0)))
	ck.pressed.connect(func():
		DisplayServer.clipboard_set(JSON.stringify(sh.me)); toast("Key copied. Paste it only on your own device (My city › Paste my key).", 6.0))
	if slot != 0:
		var lv := _btn("Leave the map…"); d_body.add_child(lv)
		lv.pressed.connect(func():
			if not lv.text.begins_with("Sure?"): lv.text = "Sure? Press again: your city and its buildings are removed for everyone"; return
			sh.rpc_call("ag_remove", {"p_city": sh.me.id, "p_key": sh.me.key, "p_target": sh.me.id}, func(ok, r):
				if ok:
					DirAccess.remove_absolute(ProjectSettings.globalize_path(SharedMap.KEY_FILE)); sh.me = {}; toast("You left the map.", 5.0); sh.refresh_now(); open_city()
				else: toast("Not done: " + str(r), 6.0)))
	drawer.visible = true

func _use_key(txt: String) -> void:
	var j = JSON.parse_string(txt.strip_edges())
	if j is Dictionary and str(j.get("id", "")).length() == 36 and str(j.get("key", "")).length() >= 32:
		main.shared.save_key(j); toast("This device can now change your city.", 5.0); main.shared.refresh_now(); open_city()
	else: toast("That is not a city key.", 5.0)

func _join(code: String, name_: String, owner: String, color: String) -> void:
	var sh: SharedMap = main.shared
	if name_.strip_edges().length() < 2 or owner.strip_edges() == "": toast("Give your city a name and your own name.", 5.0); return
	sh.rpc_call("ag_join", {"p_invite": code.strip_edges(), "p_name": name_.strip_edges(), "p_owner": owner.strip_edges(), "p_color": color}, func(ok, r):
		if not ok: toast(str(r), 8.0); return
		sh.save_key(r)
		toast("Welcome to the map! Your city is on plot %d." % int(r.slot) if int(r.slot) > 0 else "You are the capital of the map.", 8.0)
		sh.refresh_now()
		if int(r.slot) > 0: main.rig.fly_to(Vector3(SharedMap.center_of(int(r.slot)).x, 0, SharedMap.center_of(int(r.slot)).y), 330.0)
		open_city())

func _import_section(c: Dictionary) -> void:
	var sh: SharedMap = main.shared
	var empty: bool = c.buildings.is_empty()
	d_body.add_child(_lbl("Import your city" if empty else "Bring your city from elsewhere", 18 if empty else 16, WARM if empty else INK, true))
	if empty:
		d_body.add_child(_lbl("1. Press Copy the prompt for Claude.\n2. In Claude, paste it and give Claude your city (your city page or app).\n3. Claude gives you my-city.json: copy all its text and press Paste a city file (or save it and press Import a city file).\nYour buildings, their places, links and connections come in as they are.", 14, INK))
		d_body.add_child(_lbl("No city yet? Start from zero: press Add a building and click a spot on your plot, or write what you want in Ask Claude to change my city (for example \"make my city with my apps X and Y\") and Claude builds the file for you.", 14, WARM))
	else:
		d_body.add_child(_lbl("Copy the prompt, give it to Claude with your city's page or app, and import the file it makes (it replaces your city here; keep the same keys and the connections others made to your buildings stay).", 13, MUTE))
	var cp := _btn("Copy the prompt for Claude"); d_body.add_child(cp)
	cp.pressed.connect(func():
		DisplayServer.clipboard_set(sh.prompt_full()); toast("Prompt copied: paste it in Claude.", 5.0))
	var row := HBoxContainer.new(); d_body.add_child(row)
	var imf := _btn("Import a city file"); var imp := _btn("Paste a city file")
	for x in [imf, imp]:
		x.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(x)
	imf.pressed.connect(func(): _file_dialog(false, "Your city file", "my-city.json", func(p): sh.import_city(FileAccess.get_file_as_string(p))))
	imp.pressed.connect(func(): sh.import_city(DisplayServer.clipboard_get()))
	var ex := _btn("Save my city as a file"); d_body.add_child(ex)
	ex.pressed.connect(func(): _file_dialog(true, "Save your city", "my-city.json", func(p): _write_file(p, sh.export_city())))

func _write_file(path: String, txt: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(txt); toast("Saved.", 3.0)
	else: toast("Could not write there.", 5.0)

func _land_section(c: Dictionary) -> void:
	var sh: SharedMap = main.shared
	var plots := SharedMap.plots_of(c)
	var used := int(c.get("moves_used", 0))
	d_body.add_child(_lbl("Land", 16, INK, true))
	d_body.add_child(_lbl("Every city starts with the same land as the capital: one plot of 600 × 400 m. You can add ONE plot of the same size next to it, and move your city ONCE next to another player, by yourself. After that, more land or another move is a request that Alfredo accepts or refuses.", 13, MUTE))
	d_body.add_child(_lbl("Your city: %d plot%s · free extra plot %s · free move %s" % [plots.size(), "" if plots.size() == 1 else "s", "used" if plots.size() >= 2 else "available", "used" if used >= 1 else "available"], 13, WARM))
	if not sh.edit_on:
		d_body.add_child(_lbl("Press Edit at the top to add land or move your city.", 13, WARM)); return
	var free_extra := plots.size() < 2
	for s in sh.free_next_to_mine():
		var lb := _btn(("Add the plot to the %s" if free_extra else "Ask Alfredo for the plot to the %s") % SharedMap.direction(int(c.slot), s)); d_body.add_child(lb)
		lb.pressed.connect(func():
			if free_extra:
				sh.rpc_call("ag_buy_land", {"p_city": sh.me.id, "p_key": sh.me.key, "p_slot": s}, func(ok, r):
					if not ok: toast("No land: " + str(r).replace("ASK: ", ""), 6.0); return
					toast("The new plot is yours: your city now reaches it.", 6.0); sh.refresh_now()
					main.rig.fly_to(Vector3(SharedMap.center_of(s).x, 0, SharedMap.center_of(s).y), 420.0))
			else:
				sh.rpc_call("ag_request_land", {"p_city": sh.me.id, "p_key": sh.me.key, "p_action": "land", "p_slot": s, "p_note": ""}, func(ok, r):
					toast("Asked: Alfredo will accept or refuse, and you'll get his answer here." if ok else "Not sent: " + str(r), 6.0)
					if ok: sh.load_requests()))
	var moves: Array = sh.free_next_to_others()
	if not moves.is_empty() and int(c.slot) != 0:
		d_body.add_child(_lbl("Move my city (all of it, with its buildings) next to:", 13, MUTE))
		for m in moves.slice(0, 10):
			var target: int = m[0]
			var mb := _btn(("Move: %s of %s" if used < 1 else "Ask Alfredo to move: %s of %s") % [SharedMap.direction(int(m[1]), target), sh.owner_name_of(int(m[1]))]); mb.flat = true; d_body.add_child(mb)
			mb.pressed.connect(func():
				if not mb.text.begins_with("Sure?"):
					mb.text = "Sure? Press again (your extra plot is given back)" if used < 1 else "Sure? Press again to ask Alfredo"
					return
				if used < 1:
					sh.rpc_call("ag_relocate", {"p_city": sh.me.id, "p_key": sh.me.key, "p_slot": target}, func(ok, r):
						if not ok: toast("Not moved: " + str(r).replace("ASK: ", ""), 6.0); return
						sh.me.slot = target; sh.save_key(sh.me); toast("Your city moved.", 5.0); sh.refresh_now()
						main.rig.fly_to(Vector3(SharedMap.center_of(target).x, 0, SharedMap.center_of(target).y), 420.0))
				else:
					sh.rpc_call("ag_request_land", {"p_city": sh.me.id, "p_key": sh.me.key, "p_action": "move", "p_slot": target, "p_note": ""}, func(ok, r):
						toast("Asked: Alfredo will accept or refuse, and you'll get his answer here." if ok else "Not sent: " + str(r), 6.0)
						if ok: sh.load_requests()))
	for s in plots:
		if s == int(c.slot): continue
		var gb := _btn("Give back the plot to the %s…" % SharedMap.direction(int(c.slot), s)); gb.flat = true; d_body.add_child(gb)
		gb.pressed.connect(func():
			if not gb.text.begins_with("Sure?"): gb.text = "Sure? What stands on it is no longer shown"; return
			sh.rpc_call("ag_drop_land", {"p_city": sh.me.id, "p_key": sh.me.key, "p_slot": s}, func(ok, r):
				toast("Plot given back." if ok else "Not done: " + str(r), 5.0); sh.refresh_now()))


# ---------- requests and suggestions between cities ----------
func set_requests_badge(n_new: int) -> void:
	req_btn.visible = not main.shared.me.is_empty()
	req_btn.text = "Requests (%d new)" % n_new if n_new > 0 else "Requests"
	req_btn.add_theme_color_override("font_color", WARM if n_new > 0 else INK)

## The numbered or bulleted points of a request, so they can be chosen one by one.
static func request_items(body: String) -> Array:
	var items: Array = []
	var re := RegEx.new(); re.compile("^\\s*(\\d+[.)]|[-•*])\\s+")
	for line in body.split("\n"):
		if re.search(line) != null: items.append(re.sub(line, "").strip_edges())
		elif not items.is_empty() and line.strip_edges() != "": items[-1] += " " + line.strip_edges()
	return items if items.size() >= 2 else []

func open_requests() -> void:
	var sh: SharedMap = main.shared
	cur = "__req"; cur_b = {}
	wide = true; _layout()
	_clear_body()
	_head("Between cities", "Requests")
	# only what still needs a decision stays here; treated and refused ones move to the history
	var inbox: Array = sh.inbox.filter(func(x): return str(x.status) in OPEN_STATES)
	var closed: int = sh.inbox.size() - inbox.size() + sh.sent.filter(func(x): return not (str(x.status) in OPEN_STATES)).size()
	var hb := _btn("Request history: treated and refused (%d)  ›" % closed); hb.alignment = HORIZONTAL_ALIGNMENT_LEFT; d_body.add_child(hb)
	hb.pressed.connect(func(): open_request_history())
	var picks := []   # [request, item index or -1, CheckBox]
	d_body.add_child(_lbl("Waiting for you (%d)" % inbox.size(), 18, INK, true))
	if inbox.is_empty(): d_body.add_child(_lbl("Nothing waiting. Treated and refused requests are in the history above; friends send new ones from My city's map with Requests › Send a suggestion.", 13, MUTE))
	for r in inbox:
		var box := VBoxContainer.new(); box.size_flags_horizontal = Control.SIZE_EXPAND_FILL; d_body.add_child(box)
		var cb := _check(); cb.text = "%s — %s" % [r.title, r.from_owner]; cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; cb.add_theme_font_size_override("font_size", int(16 * scale_ui)); cb.tooltip_text = "Tick to choose this request"
		box.add_child(cb); picks.append([r, -1, cb])
		var land: bool = str(r.get("kind", "")) == "land"
		var st: String = {"new": "NEW", "analysing": "being analysed", "accepted": "accepted", "partly": "partly accepted", "refused": "refused", "done": "done"}.get(str(r.status), str(r.status))
		box.add_child(_lbl("From %s (%s) · %s · %s" % [r.from_owner, r.from_name, str(r.created_at).substr(0, 16).replace("T", " "), st], 12, WARM if r.status == "new" else MUTE))
		var items := [] if land else request_items(str(r.body))
		var rd := _btn("Read all of it"); rd.flat = true; rd.alignment = HORIZONTAL_ALIGNMENT_LEFT; box.add_child(rd)
		rd.pressed.connect(func(): _read_all(r))
		if items.is_empty():
			box.add_child(_lbl(str(r.body), 14, MUTE))
		else:
			var intro := str(r.body).split("\n")[0]
			if request_items(intro).is_empty(): box.add_child(_lbl(intro, 14, MUTE))
			for i in range(items.size()):
				var ic := _check(); ic.text = "%d. %s" % [i + 1, items[i]]; ic.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				ic.custom_minimum_size.x = 300; ic.add_theme_font_size_override("font_size", int(13 * scale_ui)); box.add_child(ic)
				picks.append([r, i, ic])
		var row := HBoxContainer.new(); box.add_child(row)
		var ok := _btn("Accept and apply"); var an := _btn("Analyse first"); var no := _btn("Refuse")
		for x in [ok, an, no]:
			x.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(x)
		an.visible = not land
		if land:
			ok.text = "Accept (give the land)" if str(r.payload.get("action", "")) == "land" else "Accept (move the city)"
			ok.pressed.connect(func():
				sh.rpc_call("ag_grant", {"p_city": sh.me.id, "p_key": sh.me.key, "p_request": r.id}, func(ok2, res):
					toast("Done: %s has it now." % r.from_owner if ok2 else "Not done: " + str(res), 6.0); sh.load_requests(); sh.refresh_now()))
		else:
			ok.pressed.connect(func(): _act([r], {}, "apply"))
			an.pressed.connect(func(): _act([r], {}, "analyse"))
		no.pressed.connect(func(): _refuse([r]))
		if str(r.status) == "analysing":
			var dn := _btn("Mark as done"); dn.flat = true; box.add_child(dn)
			dn.pressed.connect(func(): sh.rpc_call("ag_decide", {"p_city": sh.me.id, "p_key": sh.me.key, "p_request": r.id, "p_status": "done"}, func(_ok, _r): sh.load_requests()))
		box.add_child(HSeparator.new())
	if inbox.size() > 0:
		d_body.add_child(_lbl("Tick requests (or single points) above, then:", 13, MUTE))
		var row2 := HBoxContainer.new(); d_body.add_child(row2)
		var ok2 := _btn("Apply the chosen"); var an2 := _btn("Analyse the chosen"); var no2 := _btn("Refuse the chosen")
		for x in [ok2, an2, no2]:
			x.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row2.add_child(x)
		var chosen := func() -> Array:
			var reqs: Array = []; var pts := {}
			for p in picks:
				if not (p[2] as CheckBox).button_pressed: continue
				if not reqs.has(p[0]): reqs.append(p[0])
				if p[1] >= 0: pts.get_or_add(str(p[0].id), []).append(p[1])
			return [reqs, pts]
		ok2.pressed.connect(func():
			var c: Array = chosen.call()
			var lands: Array = c[0].filter(func(x): return str(x.get("kind", "")) == "land")
			for lr in lands: sh.rpc_call("ag_grant", {"p_city": sh.me.id, "p_key": sh.me.key, "p_request": lr.id}, func(_o, _r): sh.refresh_now())
			var rest: Array = c[0].filter(func(x): return str(x.get("kind", "")) != "land")
			if c[0].is_empty(): toast("Tick at least one request or point.", 4.0); return
			if not rest.is_empty(): _act(rest, c[1], "apply")
			else: get_tree().create_timer(1.5).timeout.connect(func(): sh.load_requests()))
		an2.pressed.connect(func():
			var c: Array = chosen.call()
			if c[0].is_empty(): toast("Tick at least one request or point.", 4.0); return
			_act(c[0], c[1], "analyse"))
		no2.pressed.connect(func():
			var c: Array = chosen.call()
			if c[0].is_empty(): toast("Tick at least one request.", 4.0); return
			_refuse(c[0]))
	# send one
	d_body.add_child(_lbl("Send a suggestion", 18, INK, true))
	var to := OptionButton.new(); var ids: Array = []
	for id in sh.cities:
		if id == str(sh.me.id): continue
		var c: Dictionary = sh.cities[id]
		to.add_item("%s (%s)" % [c.owner_name, "capital" if int(c.slot) == 0 else str(c.name)]); ids.append(id)
	d_body.add_child(to)
	if drafts.has("req-to") and ids.has(drafts["req-to"]): to.select(ids.find(drafts["req-to"]))
	to.item_selected.connect(func(i): drafts["req-to"] = ids[i])
	var tt := _field("Title", "", "What it is about, in a few words"); tt.max_length = TITLE_MAX; _keep(tt, "req-title")
	d_body.add_child(_lbl("Your suggestion (number the points if there are several: 1. … 2. …)", 13, MUTE))
	var bt := _writer(220, "Write as much as you need: the box grows as you write, and nothing is lost when the list refreshes.", "req-body", 14); d_body.add_child(bt)
	var count := _lbl("", 12, MUTE)
	var recount := func():
		var n := bt.text.strip_edges().length()
		count.text = "%d / %d characters" % [n, REQ_MAX] + ("  — too long: shorten it or send the rest in a second suggestion" if n > REQ_MAX else "")
		count.add_theme_color_override("font_color", Color(1, 0.45, 0.4) if n > REQ_MAX else (WARM if n > REQ_MAX * 0.9 else MUTE))
	bt.text_changed.connect(recount); recount.call(); d_body.add_child(count)
	var sb := _btn("Send"); d_body.add_child(sb)
	sb.pressed.connect(func():
		if ids.is_empty(): toast("There is nobody else on the map yet.", 4.0); return
		if bt.text.strip_edges().length() < 5: toast("Write your suggestion.", 4.0); return
		if bt.text.strip_edges().length() > REQ_MAX: toast("Your suggestion is %d characters; the most is %d. Shorten it or send the rest in a second suggestion." % [bt.text.strip_edges().length(), REQ_MAX], 8.0); return
		sh.rpc_call("ag_send_request", {"p_city": sh.me.id, "p_key": sh.me.key, "p_to": ids[to.selected], "p_title": tt.text.strip_edges(), "p_body": bt.text.strip_edges()}, func(ok, r):
			if ok:
				forget_draft("req-body"); forget_draft("req-title"); toast("Sent. You'll see the answer here.", 5.0); sh.load_requests()
			else: toast("Not sent: " + str(r), 6.0)))
	var sent: Array = sh.sent.filter(func(x): return str(x.status) in OPEN_STATES)
	if not sent.is_empty():
		d_body.add_child(_lbl("Sent, waiting for an answer (%d)" % sent.size(), 16, INK, true))
		for r in sent:
			var st2: String = {"new": "not read yet", "analysing": "being analysed", "accepted": "accepted", "partly": "partly accepted", "refused": "refused", "done": "done"}.get(str(r.status), str(r.status))
			d_body.add_child(_lbl("· %s → %s: %s%s" % [r.title, r.to_owner, st2, (" — \"%s\"" % r.reply) if str(r.reply) != "" else ""], 13, MUTE))
	drawer.visible = true

## Which building an idea is about (its app), so an accepted idea goes to Claude from there.
const IDEA_APPS := {"Riftgate": "riftgate", "Yliop": "yliop", "Urgências Agora": "urgencias", "Dune Companion": "dune", "Passo a Passo": "escola", "Agentropolis": "agentropolis"}

## The Ideas Lab: new suggestions to accept (Claude starts on it at once), refuse or keep for later.
func _ideas_section() -> void:
	var sh: SharedMap = main.shared
	if sh.ideas.is_empty(): sh.load_ideas()
	var fresh: Array = sh.ideas.filter(func(x): return x.status == "new")
	var kept: Array = sh.ideas.filter(func(x): return x.status == "archived")
	var done: Array = sh.ideas.filter(func(x): return x.status in ["accepted", "refused"])
	d_body.add_child(_lbl("New ideas (%d)" % fresh.size(), 18, INK, true))
	if fresh.is_empty(): d_body.add_child(_lbl("Nothing new right now. The next ideas arrive on Wednesday.", 13, MUTE))
	for it in fresh: _idea_card(it, true)
	if not kept.is_empty():
		d_body.add_child(_lbl("Kept for later (%d)" % kept.size(), 18, INK, true))
		for it in kept: _idea_card(it, false)
	if not done.is_empty():
		d_body.add_child(_lbl("Decided (%d)" % done.size(), 16, INK, true))
		for it in done:
			var ok: bool = it.status == "accepted"
			d_body.add_child(_lbl("%s  %s — %s" % ["✓" if ok else "✕", it.app, it.title], 13, Color("#7fe3a0") if ok else Color("#ff8a7a")))

func _idea_card(it: Dictionary, is_new: bool) -> void:
	var sh: SharedMap = main.shared
	var box := VBoxContainer.new(); box.size_flags_horizontal = Control.SIZE_EXPAND_FILL; d_body.add_child(box)
	box.add_child(_lbl(str(it.title), 16, INK, true))
	box.add_child(_lbl("%s%s" % [it.app, (" · effort: " + str(it.effort)) if str(it.effort) != "" else ""], 12, WARM))
	box.add_child(_lbl(str(it.body), 13, MUTE))
	var row := HFlowContainer.new(); box.add_child(row)
	var acc := _btn("Accept: Claude starts now"); row.add_child(acc)
	var ref := _btn("Refuse"); ref.flat = true; row.add_child(ref)
	var id := str(it.id)
	acc.pressed.connect(func():
		sh.set_idea(id, "accepted", func():
			var bk: String = IDEA_APPS.get(str(it.app), "ideas")
			if not idx.has(bk): bk = "ideas"
			var text := "Ideas Lab suggestion I accepted for %s — please implement it now.\n\n%s\n%s%s\n\nRead the app's code first, build it, test it, and release it the usual way (silent update)." % [it.app, it.title, it.body, ("\n(Estimated effort: %s)" % it.effort) if str(it.effort) != "" else ""]
			send.emit(bk, text, "", "", false)
			main.open("ideas")))
	ref.pressed.connect(func(): sh.set_idea(id, "refused", func(): main.open("ideas")))
	if is_new:
		var later := _btn("Keep for later"); later.flat = true; row.add_child(later)
		later.pressed.connect(func(): sh.set_idea(id, "archived", func(): main.open("ideas")))
	box.add_child(HSeparator.new())

const OPEN_STATES := ["new", "analysing"]
const STATE_NAMES := {"new": "not read yet", "analysing": "being analysed", "accepted": "accepted and applied", "partly": "partly accepted", "refused": "refused", "done": "done"}

## Request history: every request that was treated (accepted, partly accepted, done) or refused,
## received and sent, newest first, with the answer and the points that were chosen.
func open_request_history() -> void:
	var sh: SharedMap = main.shared
	cur = "__reqhist"; cur_b = {}
	wide = true; _layout()
	_clear_body()
	_head("Between cities", "Request history")
	var back := _btn("‹  Back to Requests"); back.alignment = HORIZONTAL_ALIGNMENT_LEFT; d_body.add_child(back)
	back.pressed.connect(func(): open_requests())
	var got: Array = sh.inbox.filter(func(x): return not (str(x.status) in OPEN_STATES))
	var gave: Array = sh.sent.filter(func(x): return not (str(x.status) in OPEN_STATES))
	d_body.add_child(_lbl("Received (%d)" % got.size(), 18, INK, true))
	if got.is_empty(): d_body.add_child(_lbl("No treated or refused requests yet.", 13, MUTE))
	for r in got: _history_entry(r, "From %s (%s)" % [r.get("from_owner", "?"), r.get("from_name", "")])
	d_body.add_child(_lbl("Sent (%d)" % gave.size(), 18, INK, true))
	if gave.is_empty(): d_body.add_child(_lbl("No answers to your requests yet.", 13, MUTE))
	for r in gave: _history_entry(r, "To %s (%s)" % [r.get("to_owner", "?"), r.get("to_name", "")])
	drawer.visible = true

func _history_entry(r: Dictionary, who: String) -> void:
	var box := VBoxContainer.new(); box.size_flags_horizontal = Control.SIZE_EXPAND_FILL; d_body.add_child(box)
	var st := str(r.status)
	var col: Color = Color("#ff8a7a") if st == "refused" else Color("#7fe3a0")
	box.add_child(_lbl(str(r.get("title", "")), 16, INK, true))
	var when := str(r.get("decided_at", "")) if r.get("decided_at") != null else ""
	box.add_child(_lbl("%s · sent %s · %s%s" % [who, str(r.get("created_at", "")).substr(0, 10), STATE_NAMES.get(st, st), (" on " + when.substr(0, 10)) if when != "" else ""], 12, col))
	var ch = r.get("choice")
	if st == "partly" and ch is Array and not (ch as Array).is_empty():
		box.add_child(_lbl("Points accepted: " + ", ".join((ch as Array).map(func(i): return str(int(i) + 1))), 13, MUTE))
	if r.get("reply") != null and str(r.reply) != "": box.add_child(_lbl("Answer: \"%s\"" % str(r.reply), 13, MUTE))
	if r.has("body") and str(r.body) != "":
		var rd := _btn("Read all of it"); rd.flat = true; rd.alignment = HORIZONTAL_ALIGNMENT_LEFT; box.add_child(rd)
		rd.pressed.connect(func(): _read_all(r))
	box.add_child(HSeparator.new())

## The whole request in a big window, to read it calmly.
func _read_all(r: Dictionary) -> void:
	var dlg := AcceptDialog.new(); dlg.title = "%s — %s" % [r.title, ("from " + str(r.from_owner)) if r.has("from_owner") else ("to " + str(r.get("to_owner", "")))]; dlg.ok_button_text = "Close"
	var te := TextEdit.new(); te.text = str(r.body); te.editable = false; te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.custom_minimum_size = Vector2(minf(760.0 * scale_ui, get_viewport().get_visible_rect().size.x - 60), minf(480.0 * scale_ui, get_viewport().get_visible_rect().size.y - 160))
	te.add_theme_font_size_override("font_size", int(15 * scale_ui))
	dlg.add_child(te); add_child(dlg)
	dlg.confirmed.connect(func(): dlg.queue_free()); dlg.canceled.connect(func(): dlg.queue_free())
	dlg.popup_centered()

func _refuse(reqs: Array) -> void:
	var sh: SharedMap = main.shared
	var dlg := ConfirmationDialog.new(); dlg.title = "Refuse"; dlg.ok_button_text = "Refuse"; dlg.cancel_button_text = "Cancel"
	var v := VBoxContainer.new(); dlg.add_child(v)
	v.add_child(_lbl("A short answer for %s (optional):" % ", ".join(reqs.map(func(r): return str(r.from_owner))), 14, INK))
	var le := LineEdit.new(); le.custom_minimum_size = Vector2(380 * scale_ui, 0); v.add_child(le)
	add_child(dlg)
	dlg.confirmed.connect(func():
		for r in reqs: sh.rpc_call("ag_decide", {"p_city": sh.me.id, "p_key": sh.me.key, "p_request": r.id, "p_status": "refused", "p_reply": le.text.strip_edges()}, func(_ok, _r): pass)
		toast("Refused.", 3.0); get_tree().create_timer(1.5).timeout.connect(func(): sh.load_requests())
		dlg.queue_free())
	dlg.canceled.connect(func(): dlg.queue_free())
	dlg.popup_centered()

## Accept (all, or the chosen points) and apply, or analyse first: Claude opens with the request(s) ready.
func _act(reqs: Array, points: Dictionary, how: String) -> void:
	var sh: SharedMap = main.shared
	for r in reqs:
		var pts: Array = points.get(str(r.id), [])
		var status := "analysing" if how == "analyse" else ("partly" if not pts.is_empty() else "accepted")
		sh.rpc_call("ag_decide", {"p_city": sh.me.id, "p_key": sh.me.key, "p_request": r.id, "p_status": status, "p_choice": pts}, func(_ok, _r): pass)
	main.send_requests(reqs, points, how)
	get_tree().create_timer(1.5).timeout.connect(func(): sh.load_requests())


## The answer to a request I sent: yes, no (and why), or which points were accepted.
func show_answer(r: Dictionary) -> void:
	var who := str(r.get("to_owner", "?")); var title := str(r.get("title", ""))
	var txt := ""
	match str(r.status):
		"accepted": txt = "%s ACCEPTED your request \"%s\". Claude is applying it." % [who, title]
		"partly":
			var items := request_items(str(r.get("body", "")))
			var pts: Array = []
			for i in r.get("choice", []):
				var k := int(i)
				pts.append(("%d. %s" % [k + 1, items[k]]) if k < items.size() else str(k + 1))
			txt = "%s accepted PART of your request \"%s\":\n\n%s\n\nThe other points were not accepted." % [who, title, "\n".join(pts)]
		"refused": txt = "%s REFUSED your request \"%s\"." % [who, title] + (("\n\nWhy: " + str(r.reply)) if str(r.get("reply", "")) != "" else "")
		"analysing": txt = "%s is analysing your request \"%s\" first: you'll get the answer here." % [who, title]
		"done": txt = "%s finished your request \"%s\": it is applied." % [who, title]
		_: return
	var dlg := AcceptDialog.new(); dlg.title = "Answer from %s" % who; dlg.dialog_text = txt; dlg.ok_button_text = "OK"
	dlg.dialog_autowrap = true; dlg.min_size = Vector2i(int(440 * scale_ui), 0)
	add_child(dlg)
	dlg.confirmed.connect(func(): dlg.queue_free())
	dlg.canceled.connect(func(): dlg.queue_free())
	dlg.popup_centered()
