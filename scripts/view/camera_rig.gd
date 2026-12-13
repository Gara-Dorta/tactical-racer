class_name CameraRig
extends Node3D
## Orthographic camera that starts in an isometric view. Players can orbit (left-drag, Q/E),
## zoom (wheel), pan (right- or middle-drag, WASD) and reset to isometric (R).
## A left click without a drag is reported as `clicked` so the board can pick a square.

signal clicked(screen_position: Vector2)
signal hovered(screen_position: Vector2)

const ISO_YAW := deg_to_rad(45.0)
const ISO_PITCH := -0.6155  # atan(1 / sqrt(2)): the true isometric angle.
const MIN_PITCH := deg_to_rad(-85.0)
const MAX_PITCH := deg_to_rad(-12.0)
const DRAG_THRESHOLD := 6.0
const SMOOTHING := 12.0

var camera: Camera3D
var home_target := Vector3.ZERO
var home_zoom := 40.0
var min_zoom := 8.0
var max_zoom := 90.0

var _yaw := ISO_YAW
var _pitch := ISO_PITCH
var _zoom := 40.0
var _target := Vector3.ZERO
var _orbiting := false
var _panning := false
var _drag_distance := 0.0


func _ready() -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.position = Vector3(0, 0, 80)
	camera.near = 0.5
	camera.far = 300.0
	add_child(camera)
	camera.make_current()
	_apply(1.0)


## Sets where R returns to and jumps there.
func set_home(target: Vector3, zoom: float) -> void:
	home_target = target
	home_zoom = zoom
	max_zoom = zoom * 2.0
	reset_view()


func reset_view() -> void:
	_yaw = ISO_YAW
	_pitch = ISO_PITCH
	_zoom = home_zoom
	_target = home_target


## dir: -1 or 1, a 45 degree step around the board.
func orbit_step(dir: int) -> void:
	_yaw += dir * PI * 0.25


## dir: -1 zooms in, 1 zooms out.
func zoom_step(dir: int) -> void:
	_zoom = clampf(_zoom * (1.0 + 0.15 * dir), min_zoom, max_zoom)


func _process(delta: float) -> void:
	var pan := Vector2(
		Input.get_axis(&"ui_left", &"ui_right") + _key_axis(KEY_A, KEY_D),
		Input.get_axis(&"ui_up", &"ui_down") + _key_axis(KEY_W, KEY_S))
	if pan != Vector2.ZERO:
		_pan_by(pan.limit_length(1.0) * _zoom * 0.8 * delta)
	_apply(1.0 - exp(-SMOOTHING * delta))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_orbiting = true
					_drag_distance = 0.0
				else:
					_orbiting = false
					if _drag_distance < DRAG_THRESHOLD:
						clicked.emit(mb.position)
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				_panning = mb.pressed
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					zoom_step(-1)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					zoom_step(1)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _orbiting:
			_drag_distance += mm.relative.length()
			if _drag_distance >= DRAG_THRESHOLD:
				_yaw -= mm.relative.x * 0.008
				_pitch = clampf(_pitch - mm.relative.y * 0.006, MIN_PITCH, MAX_PITCH)
		elif _panning:
			var per_pixel := _zoom / get_viewport().get_visible_rect().size.y
			_pan_by(-mm.relative * per_pixel)
		else:
			hovered.emit(mm.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).keycode:
			KEY_R:
				reset_view()
			KEY_Q:
				orbit_step(-1)
			KEY_E:
				orbit_step(1)


## Moves the look-at point along the ground, in screen directions (x right, y down).
func _pan_by(screen_delta: Vector2) -> void:
	var right := Vector3(cos(_yaw), 0, -sin(_yaw))
	var down := Vector3(sin(_yaw), 0, cos(_yaw))
	_target += right * screen_delta.x + down * screen_delta.y / maxf(sin(-_pitch), 0.3)


func _apply(weight: float) -> void:
	position = position.lerp(_target, weight)
	rotation.y = lerp_angle(rotation.y, _yaw, weight)
	rotation.x = lerpf(rotation.x, _pitch, weight)
	if camera:
		camera.size = lerpf(camera.size, _zoom, weight)


func _key_axis(negative: Key, positive: Key) -> float:
	return float(Input.is_key_pressed(positive)) - float(Input.is_key_pressed(negative))
