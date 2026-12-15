class_name MinimapView
extends Control
## A small top-down map of the circuit with a dot for every car and an outline of what the
## camera shows. It turns with the camera, so "up" on the map is "up" on the screen. Clicking
## (or dragging) on it moves the camera there.

const MARGIN := 14.0
const CAR_RADIUS := 6.0
const CURRENT_RADIUS := 8.5

var board: BoardView
var rig: CameraRig
var cars: Array[CarView] = []
## The driver whose turn it is (drawn bigger, on top).
var current := -1

## The circuit's centre line, pit lane and start line (its two ends), on the ground (x, z).
var _road := PackedVector2Array()
var _pit := PackedVector2Array()
var _start_line := PackedVector2Array()
## Ground to map: rotation by the camera's yaw, then scale and offset. Set by _fit().
var _yaw := 0.0
var _scale := 1.0
var _offset := Vector2.ZERO
## The circuit, pit lane and start line on the map, for _yaw and _fitted_size.
var _map_road := PackedVector2Array()
var _map_pit := PackedVector2Array()
var _map_start := PackedVector2Array()
var _fitted_size := Vector2(-1, -1)
## What the last drawing showed (see _drawn_key): it is redrawn only when that changes.
var _last_key := []


func _init() -> void:
	custom_minimum_size = Vector2(300, 200)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Click the map to look there; R follows the cars again"


## Shows `p_board`'s circuit with `p_cars`, each a dot in its team colour.
func show_race(p_board: BoardView, p_cars: Array[CarView]) -> void:
	board = p_board
	cars = p_cars
	_road.clear()
	for point in board.track.centre_samples(0.5):
		var at := board.grid_to_world(point)
		_road.append(Vector2(at.x, at.z))
	_pit.clear()
	if board.track.has_pit():
		var from: int = board.track.pit["from"]
		for k in board.track.pit_length() + 1:
			var at := board.pit_position(from + k, 0.0)
			_pit.append(Vector2(at.x, at.z))
	# The start line: a bar across the road at space 0.
	var start := board.square_position(0)
	var across := board.travel_direction(0).cross(Vector3.UP) * 1.2
	_start_line = PackedVector2Array([_ground(start - across), _ground(start + across)])
	_fitted_size = Vector2(-1, -1)
	queue_redraw()


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var key := _drawn_key()
	if key != _last_key:
		_last_key = key
		queue_redraw()


## Everything the map shows that can change from frame to frame: the camera, the map's size,
## whose turn it is and where the cars are.
func _drawn_key() -> Array:
	var key := [size, current, get_viewport().get_visible_rect().size]
	if rig and rig.camera:
		key.append(rig.camera.global_transform)
	for car in cars:
		key.append(car.global_position if is_instance_valid(car) else Vector3.INF)
	return key


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(Palette.SEA, 0.85))
	if board == null or _road.is_empty() or not is_instance_valid(board):
		return
	var yaw := rig.rotation.y if rig else CameraRig.ISO_YAW
	if yaw != _yaw or size != _fitted_size:
		_yaw = yaw
		_fit()
	draw_polyline(_map_road, Palette.INK, 9.0, true)
	draw_polyline(_map_road, Palette.ASPHALT.lightened(0.25), 5.0, true)
	if _map_pit.size() > 1:
		draw_polyline(_map_pit, Palette.ASPHALT.lightened(0.45), 2.0, true)
	draw_line(_map_start[0], _map_start[1], Palette.WHITE, 3.0, true)
	_draw_view()
	for i in cars.size():
		if i != current and is_instance_valid(cars[i]):
			_draw_car(i, CAR_RADIUS)
	if current >= 0 and current < cars.size() and is_instance_valid(cars[current]):
		_draw_car(current, CURRENT_RADIUS)


func _draw_car(i: int, radius: float) -> void:
	var at := to_map(_ground(cars[i].global_position))
	draw_circle(at, radius + 2.0, Palette.WHITE if i == current else Palette.INK, true, -1.0, true)
	draw_circle(at, radius, cars[i].team_color, true, -1.0, true)


## The patch of ground the camera shows, as an outline.
func _draw_view() -> void:
	if rig == null or rig.camera == null:
		return
	var view := get_viewport().get_visible_rect().size
	var outline := PackedVector2Array()
	for corner in [Vector2.ZERO, Vector2(view.x, 0), view, Vector2(0, view.y), Vector2.ZERO]:
		var from := rig.camera.project_ray_origin(corner)
		var dir := rig.camera.project_ray_normal(corner)
		if dir.y > -0.01:
			return  # Looking at the horizon: no patch to draw.
		outline.append(to_map(_ground(from + dir * (-from.y / dir.y))))
	draw_polyline(outline, Color(Palette.WHITE, 0.9), 2.0, true)


## Map position of ground point `ground` (x, z).
func to_map(ground: Vector2) -> Vector2:
	return _rotated(ground) * _scale + _offset


## The ground point (x, z) under map position `point`.
func to_ground(point: Vector2) -> Vector2:
	return ((point - _offset) / _scale).rotated(-_yaw)


func _rotated(ground: Vector2) -> Vector2:
	return ground.rotated(_yaw)


static func _ground(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


## Scales and centres the circuit, turned by _yaw, to fill the map, and works out where its
## lines go on it.
func _fit() -> void:
	var box := Rect2(_rotated(_road[0]), Vector2.ZERO)
	for point in _road:
		box = box.expand(_rotated(point))
	for point in _pit:
		box = box.expand(_rotated(point))
	var room := size - Vector2.ONE * MARGIN * 2.0
	_scale = minf(room.x / maxf(box.size.x, 0.01), room.y / maxf(box.size.y, 0.01))
	_offset = size * 0.5 - box.get_center() * _scale
	_fitted_size = size
	_map_road = _to_map_all(_road)
	_map_road.append(_map_road[0])
	_map_pit = _to_map_all(_pit)
	_map_start = _to_map_all(_start_line)


func _to_map_all(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for point in points:
		out.append(to_map(point))
	return out


func _gui_input(event: InputEvent) -> void:
	var pressed := event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
		and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	var dragged := event is InputEventMouseMotion \
		and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT
	if (pressed or dragged) and rig and board:
		var ground := to_ground((event as InputEventMouse).position)
		rig.look_at_point(Vector3(ground.x, 0.0, ground.y))
		accept_event()
