extends Node3D
class_name CameraRig
## City-builder camera: drag or W A S D to move, wheel to zoom, middle/right button or arrow
## keys to turn and tilt; on a phone one finger moves, two fingers zoom and turn.

var cam: Camera3D
var target := Vector3(2, 0, 2)
var yaw := 0.38
var pitch := 0.95
var dist := 190.0
var _t := Vector3(); var _yaw := 0.0; var _pitch := 0.0; var _dist := 0.0
var bounds := Rect2(-330, -190, 620, 380)
var dragging := 0          # 0 none, 1 pan, 2 rotate
var last := Vector2()
var touches := {}
var fly: Tween
var locked := false      # true while a building is being dragged: the map doesn't move

func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 45
	cam.near = 0.5
	cam.far = 2600
	add_child(cam)
	_t = target; _yaw = yaw; _pitch = pitch; _dist = dist
	_apply()

func _apply() -> void:
	var off := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch)) * _dist
	cam.global_position = _t + off
	cam.look_at(_t, Vector3.UP)

func pan(dx: float, dz: float) -> void:
	var f := Vector3(-sin(yaw), 0, -cos(yaw)); var r := Vector3(cos(yaw), 0, -sin(yaw))
	target += r * dx + f * dz
	target.x = clampf(target.x, bounds.position.x, bounds.end.x)
	target.z = clampf(target.z, bounds.position.y, bounds.end.y)

func zoom(f: float) -> void: dist = clampf(dist * f, 10.0, 520.0)

func fly_to(p: Vector3, d := 70.0) -> void:
	target = Vector3(p.x, 0, p.z); dist = d

func _process(dt: float) -> void:
	var k := dist * 0.9 * dt
	if not _ui_focus():
		if Input.is_key_pressed(KEY_W): pan(0, k)
		if Input.is_key_pressed(KEY_S): pan(0, -k)
		if Input.is_key_pressed(KEY_A): pan(-k, 0)
		if Input.is_key_pressed(KEY_D): pan(k, 0)
		if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_Q): yaw += dt * 1.4
		if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_E): yaw -= dt * 1.4
		if Input.is_key_pressed(KEY_UP): pitch = clampf(pitch + dt * 0.8, 0.25, 1.45)
		if Input.is_key_pressed(KEY_DOWN): pitch = clampf(pitch - dt * 0.8, 0.25, 1.45)
	var s := minf(1.0, dt * 7.0)
	_t = _t.lerp(target, s); _yaw = lerp_angle(_yaw, yaw, s); _pitch = lerpf(_pitch, pitch, s); _dist = lerpf(_dist, dist, s)
	_apply()

func _ui_focus() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return f is LineEdit or f is TextEdit

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed: zoom(0.88)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed: zoom(1.0 / 0.88)
		elif e.button_index == MOUSE_BUTTON_LEFT: dragging = 1 if e.pressed else 0; last = e.position
		elif e.button_index in [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]: dragging = 2 if e.pressed else 0; last = e.position
	elif e is InputEventMouseMotion and dragging > 0 and not (locked and dragging == 1):
		var d: Vector2 = e.position - last; last = e.position
		if dragging == 1:
			var k := dist * 0.0016
			pan(-d.x * k, d.y * k)
		else:
			yaw -= d.x * 0.006; pitch = clampf(pitch + d.y * 0.004, 0.25, 1.45)
	elif e is InputEventScreenTouch:
		if e.pressed: touches[e.index] = e.position
		else: touches.erase(e.index)
	elif e is InputEventScreenDrag:
		if touches.size() == 1 and not locked:
			var k2 := dist * 0.0022
			pan(-e.relative.x * k2, e.relative.y * k2)
		elif touches.size() == 2 and touches.has(e.index):
			var other := -1
			for i in touches:
				if i != e.index: other = i
			var a: Vector2 = touches[other]; var before: Vector2 = touches[e.index]; var after: Vector2 = e.position
			var d0 := a.distance_to(before); var d1 := a.distance_to(after)
			if d0 > 1: zoom(d0 / maxf(1.0, d1))
			yaw += (before - a).angle_to(after - a)
		touches[e.index] = e.position
	elif e is InputEventMagnifyGesture:
		zoom(1.0 / e.factor)
	elif e is InputEventPanGesture:
		pan(e.delta.x * dist * 0.01, -e.delta.y * dist * 0.01)
