class_name CameraRig
extends Node3D
## Orthographic camera that starts in an isometric view. Players can orbit (left-drag, Q/E),
## zoom (wheel, +/-), pan (right- or middle-drag, WASD/arrows) and reset to isometric (R).
## Keys are the camera_* input actions in the project settings.
## In a race it follows a car (follow()) until the player pans away; R toggles between
## following and the whole circuit. The race presenter asks for close-ups (close_up()).
## A left click without a drag is reported as `clicked` so the board can pick a square.

signal clicked(screen_position: Vector2)
signal hovered(screen_position: Vector2)

const ISO_YAW := deg_to_rad(45.0)
const ISO_PITCH := -0.6155  # atan(1 / sqrt(2)): the true isometric angle.
const MIN_PITCH := deg_to_rad(-85.0)
const MAX_PITCH := deg_to_rad(-12.0)
const DRAG_THRESHOLD := 6.0
const SMOOTHING := 12.0
## How much ground (world units, top to bottom of the screen) the camera shows while following.
const FOLLOW_ZOOM := 18.0
## Zoom for a close-up of the followed car (a pit stop).
const CLOSE_UP_ZOOM := 6.0
## Zoom for watching an overtaking trick.
const TRICK_ZOOM := 9.0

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
## The car being followed (null: none), and whether the camera is following it right now.
var _follow_node: Node3D
var _following := false
## During a close-up, the zoom to go back to after it (-1: no close-up), and its own zoom.
var _zoom_before_close_up := -1.0
var _close_up_zoom := CLOSE_UP_ZOOM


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


## The whole circuit from the isometric angle. Stops following.
func reset_view() -> void:
	_following = false
	_zoom_before_close_up = -1.0
	_yaw = ISO_YAW
	_pitch = ISO_PITCH
	_zoom = home_zoom
	_target = home_target


## Follows `node` (null: nobody), zooming in to the follow zoom if further out. A new node
## always takes the camera back, even if the player had panned away; the same one again only
## if `resume`. The first node after nobody (a race starting) is followed from the isometric
## angle, whatever the camera was showing.
func follow(node: Node3D, resume := false) -> void:
	var changed := node != _follow_node
	var after_nobody := _follow_node == null
	_follow_node = node
	if node == null:
		_following = false
	elif after_nobody:
		_follow_from_home()
	elif changed or resume:
		if not _following:
			_zoom = minf(_zoom, FOLLOW_ZOOM)
		_following = true


## Follows the followed car again from the isometric angle, at the follow zoom, with no close-up.
func _follow_from_home() -> void:
	_yaw = ISO_YAW
	_pitch = ISO_PITCH
	_zoom = minf(FOLLOW_ZOOM, max_zoom)
	_zoom_before_close_up = -1.0
	_following = true


## Zooms in to `zoom` on the followed car, or back out to where it was (0). Does nothing while
## the player looks elsewhere, is already as close, or a close-up is already on; zooming by
## hand during the close-up keeps that zoom.
func close_up(zoom: float) -> void:
	if zoom > 0.0:
		if is_following() and _zoom_before_close_up < 0.0 and _zoom > zoom:
			_zoom_before_close_up = _zoom
			_close_up_zoom = zoom
			_zoom = zoom
	elif _zoom_before_close_up >= 0.0:
		if is_equal_approx(_zoom, _close_up_zoom):
			_zoom = _zoom_before_close_up
		_zoom_before_close_up = -1.0


func is_following() -> bool:
	return _following and is_instance_valid(_follow_node)


## Looks at `point` on the ground, keeping the zoom and angle. Stops following.
func look_at_point(point: Vector3) -> void:
	_following = false
	_target = Vector3(point.x, 0.0, point.z)


## Frames the home view inside the part of the screen right of `covered_px` (canvas units),
## zooming out so it still fits. 0 is the plain home view.
func frame_home_beside(covered_px: float) -> void:
	reset_view()
	var view := get_viewport().get_visible_rect().size
	var free_width := view.x - covered_px
	if covered_px <= 0.0 or free_width < covered_px * 0.5 or view.y <= 0.0:
		return  # Nothing covered, or too little room (or no window, in headless tests).
	var zoom := home_zoom * maxf(1.0, view.x / free_width)
	var shift := covered_px * 0.5 * zoom / view.y
	frame(home_target - _screen_right(ISO_YAW) * shift, zoom)


## Points the camera at `target`. instant skips the smooth glide (used for screenshots).
func frame(target: Vector3, zoom: float, yaw := ISO_YAW, pitch := ISO_PITCH, instant := false) -> void:
	_following = false
	_target = target
	_zoom = zoom
	_yaw = yaw
	_pitch = pitch
	if instant:
		_apply(1.0)


## Runs one of the camera_* input actions (also used by the HUD buttons).
func run_action(action: StringName) -> void:
	match action:
		&"camera_reset":
			if is_following() or not is_instance_valid(_follow_node):
				reset_view()
			else:
				_follow_from_home()
		&"camera_orbit_left":
			orbit_step(-1)
		&"camera_orbit_right":
			orbit_step(1)
		&"camera_zoom_in":
			zoom_step(-1)
		&"camera_zoom_out":
			zoom_step(1)


## dir: -1 or 1, a 45 degree step around the board.
func orbit_step(dir: int) -> void:
	_yaw += dir * PI * 0.25


## dir: -1 zooms in, 1 zooms out.
func zoom_step(dir: int) -> void:
	_zoom = clampf(_zoom * (1.0 + 0.15 * dir), min_zoom, max_zoom)


## Off while the keys that pan the camera do something else.
var pans_by_keys := true


func _process(delta: float) -> void:
	var pan := Input.get_vector(&"camera_pan_left", &"camera_pan_right", &"camera_pan_forward", &"camera_pan_back")
	# Keys typed into a text box (the console, a driver's name) are not for the camera.
	if pans_by_keys and pan != Vector2.ZERO and not get_viewport().gui_get_focus_owner() is LineEdit:
		_pan_by(pan * _zoom * 0.8 * delta)
	if is_following():
		var at := _follow_node.global_position
		_target = Vector3(at.x, 0.0, at.z)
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
	else:
		for action in [&"camera_reset", &"camera_orbit_left", &"camera_orbit_right", &"camera_zoom_in", &"camera_zoom_out"]:
			if event.is_action_pressed(action):
				run_action(action)


## Moves the look-at point along the ground, in screen directions (x right, y down).
func _pan_by(screen_delta: Vector2) -> void:
	_following = false
	var right := _screen_right(_yaw)
	var down := Vector3(sin(_yaw), 0, cos(_yaw))
	_target += right * screen_delta.x + down * screen_delta.y / maxf(sin(-_pitch), 0.3)


## The ground direction that points right on screen when the camera faces `yaw`.
static func _screen_right(yaw: float) -> Vector3:
	return Vector3(cos(yaw), 0, -sin(yaw))


func _apply(weight: float) -> void:
	position = position.lerp(_target, weight)
	rotation.y = lerp_angle(rotation.y, _yaw, weight)
	rotation.x = lerpf(rotation.x, _pitch, weight)
	if camera:
		camera.size = lerpf(camera.size, _zoom, weight)

