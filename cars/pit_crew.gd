class_name PitCrew
extends Node3D
## A toy pit crew for a car waiting in its pit box. The shutter of the box's garage rolls up and
## the crew pours out in the team's colours, each hugging a new tyre: the lollipop man plants
## himself in front of the nose, the car is jacked up, the mechanics on the far side leap clean
## over it (with a somersault), and the old tyres are flung over shoulders to bounce away. New
## tyres on, the car drops with a bounce, the lollipop turns green, everyone cheers and scurries
## back inside, and the shutter comes down.
## The times below are at normal speed; the whole stop plays PACE times slower.

## How many times slower than the times below the stop plays.
const PACE := 2.0
## Seconds from the start: when the car is jacked up, the crew cheers and the car drops.
const JACK_AT := 0.75
const CHEER_AT := 1.75
## When the shutter comes down, and when it is shut: the end of the stop.
const SHUT_AT := 2.85
const DURATION := 3.1
## Seconds between one mechanic coming out of the door and the next.
const STAGGER := 0.09
const RUN_TIME := 0.45
## How far each pit box's garage stands from the pit lane's centre, and its door's size.
const GARAGE_OUT := 1.1
const DOOR_SIZE := Vector2(0.6, 0.5)
## How far the shutter stays down when rolled up (a fraction of the door).
const SHUTTER_OPEN := 0.08
## The roof and sign of a garage nobody is using.
const GARAGE_EMPTY := Color("a9b0b8")

const LOLLY_STOP := Color("d63a2f")
const LOLLY_GO := Color("3fae4a")

var _car: CarView
var _outward: Vector3
var _forward: Vector3
var _floor: float


## Gives `car` new tyres, the crew coming out of `garage` (see build_garage). Returns when the
## crew has gone back in.
static func service(car: CarView, garage: Node3D) -> void:
	var crew := PitCrew.new()
	car.get_parent().add_child(crew)
	# Cleared away with the car (a restart or a load mid-stop), its tweens with it.
	car.tree_exiting.connect(crew.queue_free)
	await crew._service(car, garage)
	car.tree_exiting.disconnect(crew.queue_free)
	crew.queue_free()


## A pit box's garage under `parent`, its door facing -z, its floor at its origin. Its roof and
## the sign over the door are in two halves, left and right, for the teams using it (see
## paint_garage); it starts empty.
static func build_garage(parent: Node3D) -> Node3D:
	var garage := Node3D.new()
	garage.name = "PitGarage"
	parent.add_child(garage)
	MeshKit.box(garage, Vector3(0.9, 0.65, 0.5), Vector3(0, 0.325, 0.07), Palette.BUILDING, 0.6)
	MeshKit.box(garage, Vector3(DOOR_SIZE.x, DOOR_SIZE.y, 0.04), Vector3(0, DOOR_SIZE.y * 0.5, -0.17), Palette.CHARCOAL)
	for half in 2:
		var x := 0.245 * (half * 2 - 1)
		var roof := MeshKit.box(garage, Vector3(0.49, 0.1, 0.58), Vector3(x, 0.7, 0.07), GARAGE_EMPTY, 0.5)
		roof.name = "Roof%d" % half
		var band := MeshKit.box(garage, Vector3(0.45, 0.09, 0.04), Vector3(x, 0.58, -0.17), GARAGE_EMPTY, 0.5)
		band.name = "Sign%d" % half
	# The shutter hangs from the top of the door and rolls up into it.
	var shutter := Node3D.new()
	shutter.name = "Shutter"
	shutter.position = Vector3(0, DOOR_SIZE.y, -0.19)
	garage.add_child(shutter)
	for k in 5:
		var slat := DOOR_SIZE.y / 5.0
		MeshKit.box(shutter, Vector3(DOOR_SIZE.x, slat * 0.86, 0.03), Vector3(0, -slat * (k + 0.5), 0),
			Palette.DOOR.lightened(0.12 * (k % 2)))
	return garage


## Paints `garage`'s roof and sign in the colours of the teams using it: one colour all over,
## two half and half, none the empty grey.
static func paint_garage(garage: Node3D, colors: Array[Color]) -> void:
	for half in 2:
		var color := GARAGE_EMPTY if colors.is_empty() else colors[mini(half, colors.size() - 1)]
		for part in ["Roof%d", "Sign%d"]:
			var mesh: MeshInstance3D = garage.get_node(part % half)
			mesh.material_override = MeshKit.mat(color, 0.5)


func _service(car: CarView, garage: Node3D) -> void:
	_car = car
	_forward = -car.global_basis.z
	_forward.y = 0.0
	_forward = _forward.normalized()
	# Its door faces the car: the way out of it is towards the pit wall.
	_outward = garage.global_basis.z
	_outward.y = 0.0
	_outward = _outward.normalized()
	_floor = car.global_position.y
	var door := garage.global_position - _outward * 0.15
	var shutter: Node3D = garage.get_node("Shutter")
	_tween(shutter).tween_property(shutter, "scale:y", SHUTTER_OPEN, 0.2).set_ease(Tween.EASE_OUT)
	# The lollipop man, then one mechanic per wheel: near side first, then the leapers.
	var lolly := Mechanic.new(car.team_color, car.team_helmet)
	add_child(lolly)
	var sign_disc := lolly.hold_lollipop(LOLLY_STOP)
	_send_out(lolly, door, car.global_position + _forward * 1.0, 0.0, false)
	_tween(lolly).tween_callback(lolly.face.bind(car.global_position)).set_delay(0.15 + RUN_TIME)
	var order := range(CarView.WHEELS.size())
	order.sort_custom(func(a: int, b: int) -> bool: return _is_near(a) and not _is_near(b))
	var flung_high: int = order.pick_random()
	for n in order.size():
		var wheel: int = order[n]
		var mechanic := Mechanic.new(car.team_color, car.team_helmet)
		add_child(mechanic)
		mechanic.hold_tyre(car.wheel_size(wheel))
		_change_tyre(mechanic, wheel, door, STAGGER * (n + 1), wheel == flung_high)
	var timeline := _tween(self)
	timeline.tween_interval(JACK_AT)
	timeline.tween_callback(func() -> void:
		car.jack(true, PACE)
		# The wheel guns, while the tyres come off and go on.
		Audio.play(&"pit_wrench")
		Audio.play_after(&"pit_wrench", 0.9, -2.0)
		MeshKit.pop_word(get_parent(), car.global_position + Vector3.UP * 1.1, tr("Chop chop!"), Palette.WHITE, 0.0, 30))
	timeline.tween_interval(CHEER_AT - JACK_AT)
	timeline.tween_callback(func() -> void:
		car.jack(false, PACE)
		car.say(tr("New tyres!"), Palette.SUN)
		sign_disc.material_override = MeshKit.mat(LOLLY_GO)
		lolly.cheer()
		MeshKit.pop_word(get_parent(), lolly.global_position + Vector3.UP * 0.7, tr("Go go go!"), LOLLY_GO, 0.15, 30))
	timeline.tween_interval(0.45)
	timeline.tween_callback(func() -> void: _send_home(lolly, door, false))
	timeline.tween_interval(SHUT_AT - CHEER_AT - 0.45)
	timeline.tween_property(shutter, "scale:y", 1.0, DURATION - SHUT_AT).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BOUNCE)
	await timeline.finished


## A tween on `node` that plays PACE times slower.
static func _tween(node: Node) -> Tween:
	return node.create_tween().set_speed_scale(1.0 / PACE)


## Whether wheel `i` is on the pit wall's side of the car.
func _is_near(i: int) -> bool:
	return (_car.wheel_transform(i).origin - _car.global_position).dot(_outward) > 0.0


## Where a mechanic stands to change wheel `i`: just outside it, facing it.
func _wheel_stand(i: int) -> Vector3:
	var at := _car.wheel_transform(i).origin
	var away := _outward if _is_near(i) else -_outward
	return Vector3(at.x, _floor, at.z) + away * 0.27


## A mechanic's whole stop: out of the door `delay` seconds in, over to wheel `wheel`, off with
## the old tyre (flung, really high when `high`), on with the new, a cheer and back home.
func _change_tyre(mechanic: Mechanic, wheel: int, door: Vector3, delay: float, high: bool) -> void:
	var stand := _wheel_stand(wheel)
	var leap := not _is_near(wheel)
	_send_out(mechanic, door, stand, delay, leap)
	# Starts on the wheel once it is there and the car is up.
	var start := maxf(delay + 0.15 + RUN_TIME, JACK_AT + 0.05)
	var tween := _tween(mechanic)
	tween.tween_interval(start)
	tween.tween_callback(func() -> void:
		mechanic.face(_car.wheel_transform(wheel).origin)
		mechanic.lean_in()
		_car.set_wheel_on(wheel, false, PACE)
		_fling(wheel, mechanic, high))
	tween.tween_interval(0.28)
	tween.tween_callback(func() -> void:
		mechanic.drop_tyre()
		mechanic.lean_in()
		_car.set_wheel_on(wheel, true, PACE))
	tween.tween_interval(maxf(CHEER_AT - (start + 0.28), 0.05) + randf_range(0.0, 0.1))
	tween.tween_callback(mechanic.cheer)
	tween.tween_interval(0.4)
	tween.tween_callback(func() -> void: _send_home(mechanic, door, leap))


## Pops `who` out of the door after `delay` seconds and runs (or leaps, over the car) to `to`.
func _send_out(who: Mechanic, door: Vector3, to: Vector3, delay: float, leap: bool) -> void:
	var start := Vector3(door.x, _floor, door.z)
	who.global_position = start
	who.scale = Vector3.ZERO
	who.face(to)
	var tween := _tween(who)
	tween.tween_interval(delay)
	tween.tween_property(who, "scale", Vector3.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_method(who.hop.bind(start, to, 1.25 if leap else 0.0), 0.0, 1.0, RUN_TIME)


## Runs `who` back to the door (leaping over the car again from the far side) and in.
func _send_home(who: Mechanic, door: Vector3, leap: bool) -> void:
	var home := Vector3(door.x, _floor, door.z)
	who.face(home)
	var tween := _tween(who)
	tween.tween_method(who.hop.bind(who.global_position, home, 1.25 if leap else 0.0), 0.0, 1.0, RUN_TIME)
	tween.tween_property(who, "scale", Vector3.ZERO, 0.12).set_ease(Tween.EASE_IN)


## The old tyre on wheel `i` flies off over `by`'s shoulder towards the pit wall, bounces and
## rolls away, shrinking. When `high` it goes sky high first.
func _fling(i: int, by: Mechanic, high: bool) -> void:
	var size := _car.wheel_size(i)
	var tyre := CarView.build_wheel(self, size.x, size.y)
	var from := _car.wheel_transform(i)
	tyre.global_transform = from
	var land := Vector3(from.origin.x, _floor + size.x, from.origin.z) + _outward * randf_range(1.6, 2.2) \
		+ _forward * randf_range(-0.7, 0.7)
	var peak := 2.6 if high else randf_range(0.7, 1.1)
	var air := 0.85 if high else 0.45
	var spin := Vector3(randf_range(-3.0, 3.0), randf_range(-2.0, 2.0), randf_range(-3.0, 3.0)) * TAU * (1.5 if high else 1.0)
	var start := from.origin
	var turn := from.basis.get_euler()
	var tween := _tween(tyre)
	tween.tween_method(func(u: float) -> void:
		tyre.global_position = start.lerp(land, u) + Vector3.UP * sin(PI * u) * peak
		tyre.rotation = turn + spin * u
		, 0.0, 1.0, air)
	if high:
		tween.tween_callback(func() -> void:
			MeshKit.pop_word(get_parent(), land + Vector3.UP * 0.4, tr("Boing!"), Palette.SUN, 0.0, 30))
	# Lands upright and bounces on, rolling away from the car, smaller each time.
	var roll := land + _outward * 0.9
	tween.tween_method(func(u: float) -> void:
		tyre.global_position = land.lerp(roll, u) + Vector3.UP * absf(sin(PI * 2.0 * u)) * 0.3 * (1.0 - u)
		tyre.rotation = Vector3(-u * TAU * 2.0, MeshKit.yaw_of(_outward), 0.0)
		, 0.0, 1.0, 0.55)
	tween.tween_property(tyre, "scale", Vector3.ZERO, 0.2).set_ease(Tween.EASE_IN)
	tween.tween_callback(tyre.queue_free)
	if high:
		by.say_later(tr("Oops!"), 0.1 * PACE)


## One pit crew member: a stubby body in team colours and a big helmet, waddling as it moves.
class Mechanic:
	extends Node3D

	var _body: Node3D
	var _hands: Node3D
	var _carried: Node3D
	var _last := Vector3.ZERO
	var _stride := 0.0

	func _init(color: Color, helmet: Color) -> void:
		_body = Node3D.new()
		add_child(_body)
		for x in [-0.045, 0.045]:
			MeshKit.box(_body, Vector3(0.05, 0.1, 0.06), Vector3(x, 0.05, 0), Palette.CHARCOAL)
		MeshKit.cylinder(_body, 0.09, 0.17, Vector3(0, 0.18, 0), color, 0.5, 0.07)
		MeshKit.box(_body, Vector3(0.16, 0.025, 0.16), Vector3(0, 0.13, 0), Palette.CHARCOAL)
		# A helmet too big for it, visor forward (-z).
		MeshKit.sphere(_body, 0.12, Vector3(0, 0.36, 0), helmet, 0.25)
		MeshKit.box(_body, Vector3(0.16, 0.06, 0.08), Vector3(0, 0.37, -0.08), Palette.CHARCOAL, 0.1)
		MeshKit.sphere(_body, 0.025, Vector3(-0.04, 0.45, -0.07), Palette.WHITE, 0.1)
		_hands = Node3D.new()
		_hands.position = Vector3(0, 0.2, -0.12)
		_body.add_child(_hands)
		for x in [-0.09, 0.09]:
			MeshKit.sphere(_hands, 0.035, Vector3(x, 0, 0), Palette.CHARCOAL)

	func _ready() -> void:
		_last = global_position

	## Hugs a new tyre (`size`: radius, width) in front of it.
	func hold_tyre(size: Vector2) -> void:
		_carried = CarView.build_wheel(_hands, size.x, size.y)
		_carried.rotation.y = PI * 0.5
		_carried.position = Vector3(0, 0.02, -0.04)

	func drop_tyre() -> void:
		if _carried:
			_carried.queue_free()
			_carried = null

	## Holds the lollipop up in front; returns its disc, to turn it green.
	func hold_lollipop(color: Color) -> MeshInstance3D:
		MeshKit.cylinder(_hands, 0.012, 0.5, Vector3(0.09, 0.2, 0), Palette.OFF_WHITE)
		var disc := MeshKit.cylinder(_hands, 0.13, 0.025, Vector3(0.09, 0.5, 0), color, 0.5)
		disc.rotation.x = PI * 0.5
		return disc

	## Turns to look at `point` (staying upright).
	func face(point: Vector3) -> void:
		var d := point - global_position
		if Vector2(d.x, d.z).length() > 0.01:
			rotation.y = MeshKit.yaw_of(d)

	## On a hop from `a` to `b`, `u` of the way: a run along the ground when `height` is 0, else
	## a leap that high with a somersault.
	func hop(u: float, a: Vector3, b: Vector3, height: float) -> void:
		global_position = a.lerp(b, u) + Vector3.UP * sin(PI * u) * height
		_body.rotation.x = wrapf(-TAU * u, -PI, PI) if height > 0.0 and u < 1.0 else 0.0

	## Bends forward to the wheel with a quick squash, like a wheel gun's rattle.
	func lean_in() -> void:
		var tween := PitCrew._tween(self)
		tween.tween_property(_body, "rotation:x", -0.35, 0.06)
		tween.tween_property(_body, "scale", Vector3(1.15, 0.85, 1.15), 0.05)
		tween.tween_property(_body, "scale", Vector3.ONE, 0.1).set_trans(Tween.TRANS_BACK)
		tween.tween_property(_body, "rotation:x", 0.0, 0.1)

	## A jump for joy, arms up.
	func cheer() -> void:
		var tween := PitCrew._tween(self)
		tween.tween_property(_hands, "position:y", 0.42, 0.1)
		tween.parallel().tween_property(_body, "position:y", 0.22, 0.14).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(_body, "position:y", 0.0, 0.14).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(_hands, "position:y", 0.2, 0.1)

	func say_later(text: String, delay: float) -> void:
		MeshKit.pop_word(get_parent(), global_position + Vector3.UP * 0.6, text, Palette.WHITE, delay, 26)

	## Waddles while it moves along the ground.
	func _process(delta: float) -> void:
		var moved := global_position - _last
		_last = global_position
		moved.y = 0.0
		if delta > 0.0 and moved.length() / delta > 0.4 and absf(_body.rotation.x) < 0.01:
			_stride += delta * 26.0 / PACE
			_body.position.y = absf(sin(_stride)) * 0.05
			_body.rotation.z = sin(_stride) * 0.2
		else:
			_body.rotation.z = lerpf(_body.rotation.z, 0.0, minf(delta * 12.0, 1.0))
			if moved.length() > 0.0:
				_body.position.y = 0.0
