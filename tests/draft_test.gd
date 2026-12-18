extends SceneTree
## Checks that what is typed in the side panel survives the panel being redrawn (the Requests list
## and the city feed redraw it every so often), and that the writing box grows with the text.
## Run: godot --headless --path . --script res://tests/draft_test.gd

class FakeMain extends Node:
	func on_close() -> void: pass

var ui: UI
var fails := 0
var long_text := ""

func _init() -> void:
	for i in 60: long_text += "Ponto %d: uma ideia comprida para explicar bem o que eu quero no edificio. " % i
	_run.call_deferred()

func _draw_panel() -> TextEdit:
	ui._clear_body()
	ui.d_body.add_child(ui._lbl("Requests", 18))
	var te := ui._writer(220, "write", "req-body", 14)
	ui.d_body.add_child(te)
	return te

func _run() -> void:
	root.size = Vector2i(1280, 800)
	var m := FakeMain.new(); root.add_child(m)
	ui = UI.new(); root.add_child(ui)
	ui.setup(m, {"buildings": []}, {})
	ui.drawer.visible = true
	ui.cur = "__req"
	var te := _draw_panel()
	await process_frame
	te.grab_focus()
	te.text = long_text; te.text_changed.emit()
	te.set_caret_line(0); te.set_caret_column(42)
	await process_frame; await process_frame
	var h0 := te.custom_minimum_size.y
	if h0 <= 220.0: print("FAIL the box did not grow: ", h0); fails += 1
	if h0 > root.get_visible_rect().size.y * 0.56: print("FAIL the box grew past the screen cap: ", h0); fails += 1
	# the 60-second refresh redraws the panel
	var te2 := _draw_panel()
	await process_frame; await process_frame
	if te2.text != long_text: print("FAIL the text was lost on redraw (", te2.text.length(), " of ", long_text.length(), " chars)"); fails += 1
	if root.gui_get_focus_owner() != te2: print("FAIL the focus was not given back"); fails += 1
	if te2.get_caret_column() != 42: print("FAIL the cursor moved to ", te2.get_caret_column()); fails += 1
	# after sending, the draft is forgotten
	ui.forget_draft("req-body")
	var te3 := _draw_panel()
	await process_frame
	if te3.text != "": print("FAIL the draft came back after sending"); fails += 1
	# another panel does not get this text
	ui.cur = "some-building"
	ui._clear_body()
	var other := ui._writer(160, "x", "ask:some-building")
	ui.d_body.add_child(other)
	if other.text != "": print("FAIL a draft leaked into another panel"); fails += 1
	print("draft tests: ", "OK" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
