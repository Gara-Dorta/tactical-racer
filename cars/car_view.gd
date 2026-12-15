class_name CarView
extends Node3D
## A toy F1 car with an oversized bobblehead helmet on a spring.
## It drives down the road: revs and wheelies off the line, leans through corners, nose-dives and
## skids as it brakes, puffs smoke for each cl of petrol burned and shows off as it overtakes.

## An overtaking trick is coming up (true) or over (false): time for a closer look.
signal trick_zoom(on: bool)

const CAR_SCALE := 0.86
## Seconds a move takes: a fixed part for pulling away and stopping, plus one per world unit.
const DRIVE_BASE_TIME := 0.45
const DRIVE_SPEED := 7.0
## Fraction of a move spent speeding up, and the same again braking.
const RAMP := 0.3
## How far (world units) before an overtaking trick starts to ask for a closer look, and how
## fast the trick (and the drive, so the car stays with it) plays: slow motion.
const TRICK_ZOOM_LEAD := 2.0
const TRICK_SPEED := 0.5
const REV_TIME := 0.32
## How far before the car it passes an overtake starts (world units).
const OVERTAKE_LEAD := 0.9
## Height of the body's centre: tricks spin the car about it.
const CENTRE_HEIGHT := 0.35
## Pivots for the body's tilt: rear axle for a wheelie, front for a nose-dive, wheels for leaning.
const REAR_AXLE := 0.38
const FRONT_AXLE := -0.42
const TRACK_HALF := 0.29
## Wheel radius at the car's scale, for turning distance into spin.
const WHEEL_RADIUS := 0.14 * CAR_SCALE
const EXHAUST := Vector3(0, 0.22, 0.62)
## Wheels at the car's scale 1: x, z, radius, width (front left, front right, rear left, rear right).
const WHEELS := [[0.28, -0.42, 0.13, 0.12], [-0.28, -0.42, 0.13, 0.12], [0.29, 0.38, 0.155, 0.16],
	[-0.29, 0.38, 0.155, 0.16]]
## How high the jack lifts the car in the pit box.
const JACK_HEIGHT := 0.12

static var _unit_sphere := _make_unit_sphere()
static var _flame_materials: Array[StandardMaterial3D] = [_flame_material(Palette.SUN), _flame_material(Palette.MOVE_PATH)]

enum Trick { BARREL_ROLL, SPIN, WHEELIE }

## The trick shown at the next overtake (a Trick), or -1 for a random one. Used by the
## animation showcase (tools/animation_showcase.gd).
var next_trick := -1

## The team colours: body and helmet (the pit crew wears them too).
var team_color: Color
var team_helmet: Color

var _tilt: Node3D
var _trick: Node3D
var _body: Node3D
var _bobble: Node3D
var _wheels: Array[Node3D] = []
var _wobble := Vector2.ZERO
var _wobble_velocity := Vector2.ZERO
## Body pitch (x, nose up is positive) and roll (y) on a spring, pushed by `_accel`: the car's
## acceleration along (x) and across (y, to its right) its heading while it drives.
var _lean := Vector2.ZERO
var _lean_velocity := Vector2.ZERO
var _accel := Vector2.ZERO
## Extra nose-up pitch held for a wheelie.
var _wheelie := 0.0
var _tricking := false
## Engine shudder while revving, added to the body's place.
var _shake := Vector3.ZERO
## How high the pit crew's jack holds the car.
var _lift := 0.0
## The drive in progress (null: none), and whether a closer look at a trick was asked for.
var _drive: Drive
var _trick_zoomed := false


## A wheel under `parent`, its axle along x: a slick of `radius` and `width` with a grey rim and
## a dark spoke, so you can see it turn.
static func build_wheel(parent: Node3D, radius: float, width: float) -> Node3D:
	var wheel := Node3D.new()
	parent.add_child(wheel)
	var tyre := MeshKit.cylinder(wheel, radius, width, Vector3.ZERO, Palette.TYRE, 0.9)
	tyre.rotation.z = PI * 0.5
	var rim := MeshKit.cylinder(wheel, radius * 0.5, width + 0.01, Vector3.ZERO, Palette.RIM, 0.3)
	rim.rotation.z = PI * 0.5
	MeshKit.box(wheel, Vector3(width + 0.02, 0.035, radius * 1.1), Vector3.ZERO, Palette.CHARCOAL)
	return wheel


func build(color: Color, helmet_color: Color) -> void:
	team_color = color
	team_helmet = helmet_color
	_tilt = Node3D.new()
	add_child(_tilt)
	_trick = Node3D.new()
	_trick.position = Vector3.UP * CENTRE_HEIGHT
	_tilt.add_child(_trick)
	_body = Node3D.new()
	_body.position = Vector3.DOWN * CENTRE_HEIGHT
	_body.scale = Vector3.ONE * CAR_SCALE
	_trick.add_child(_body)
	var dark := color.darkened(0.35)
	var ink := Palette.CHARCOAL
	var b := _body
	# Forward is -Z.
	MeshKit.box(b, Vector3(0.36, 0.06, 1.2), Vector3(0, 0.1, 0), ink, 0.7)
	MeshKit.box(b, Vector3(0.24, 0.15, 1.0), Vector3(0, 0.2, -0.05), color, 0.3)
	MeshKit.box(b, Vector3(0.13, 0.09, 0.4), Vector3(0, 0.16, -0.68), color, 0.3)
	MeshKit.box(b, Vector3(0.46, 0.14, 0.44), Vector3(0, 0.19, 0.12), color, 0.3)
	MeshKit.box(b, Vector3(0.2, 0.17, 0.36), Vector3(0, 0.3, 0.28), dark, 0.3)
	MeshKit.box(b, Vector3(0.05, 0.01, 0.95), Vector3(0, 0.28, -0.1), Palette.WHITE, 0.4)
	MeshKit.box(b, Vector3(0.15, 0.06, 0.24), Vector3(0, 0.29, -0.12), ink, 0.3)
	# Wings.
	MeshKit.box(b, Vector3(0.66, 0.03, 0.15), Vector3(0, 0.07, -0.82), dark, 0.4)
	for x in [-0.33, 0.33]:
		MeshKit.box(b, Vector3(0.02, 0.1, 0.18), Vector3(x, 0.1, -0.82), ink)
		MeshKit.box(b, Vector3(0.02, 0.22, 0.2), Vector3(x * 0.85, 0.4, 0.56), ink)
	MeshKit.box(b, Vector3(0.58, 0.05, 0.16), Vector3(0, 0.5, 0.56), color, 0.3)
	for x in [-0.08, 0.08]:
		MeshKit.box(b, Vector3(0.03, 0.2, 0.04), Vector3(x, 0.38, 0.56), ink)
	for w in WHEELS:
		var wheel := build_wheel(b, w[2], w[3])
		wheel.position = Vector3(w[0], w[2], w[1])
		_wheels.append(wheel)
	# The bobblehead: spring, then a big helmet with a visor facing forward.
	_bobble = Node3D.new()
	_bobble.position = Vector3(0, 0.3, -0.12)
	b.add_child(_bobble)
	for i in 4:
		MeshKit.torus(_bobble, 0.025, 0.06, Vector3(0, 0.03 + i * 0.05, 0), Palette.RIM)
	MeshKit.sphere(_bobble, 0.26, Vector3(0, 0.42, 0), helmet_color, 0.25)
	MeshKit.box(_bobble, Vector3(0.34, 0.12, 0.14), Vector3(0, 0.44, -0.18), ink, 0.1)
	MeshKit.sphere(_bobble, 0.05, Vector3(-0.08, 0.6, -0.12), Palette.WHITE, 0.1)


## Places the car on `position_` facing `direction` without animating.
func place(position_: Vector3, direction: Vector3) -> void:
	position = position_
	rotation.y = _yaw_of(direction)
	_accel = Vector2.ZERO


## Drives a smooth line through each point in turn and stops on the last one facing `facing`.
## smoke[i] is the petrol burned reaching points[i] (one puff per cl); rivals[i] lists the cars
## it overtakes as it nears points[i] (CarViews). In `reverse` it backs up the whole way. `slow`
## stretches the drive.
func drive_along(points: Array[Vector3], facing: Vector3, smoke: Array[int], rivals: Array = [],
		reverse := false, slow := 1.0) -> void:
	if points.is_empty():
		return
	var curve := _drive_curve(points, facing, reverse)
	var length := curve.get_baked_length()
	if length < 0.01:
		place(points[-1], facing)
		return
	var drive := Drive.new()
	drive.curve = curve
	drive.length = length
	drive.duration = (DRIVE_BASE_TIME + length / DRIVE_SPEED) * slow
	for p in points:
		drive.marks.append(curve.get_closest_offset(p))
	drive.smoke = smoke
	drive.rivals = rivals
	drive.reverse = reverse
	await _rev_up(reverse)
	drive.tween = create_tween()
	drive.tween.tween_method(_drive_step.bind(drive), 0.0, 1.0, drive.duration)
	_drive = drive
	await drive.tween.finished
	_drive = null
	if not _tricking:
		_set_trick_zoom(false)
	_accel = Vector2.ZERO
	place(points[-1], facing)
	_land()


func _drive_curve(points: Array[Vector3], facing: Vector3, reverse: bool) -> Curve3D:
	var all: Array[Vector3] = [position]
	all.append_array(points)
	var sense := -1.0 if reverse else 1.0
	var curve := Curve3D.new()
	curve.bake_interval = 0.05
	for i in all.size():
		var handle: Vector3
		if i == 0:
			# Pull away the way the car points (straight back when reversing).
			handle = -transform.basis.z * sense * all[0].distance_to(all[1]) / 3.0
		elif i == all.size() - 1:
			handle = facing.normalized() * sense * all[i].distance_to(all[i - 1]) / 3.0
		else:
			handle = (all[i + 1] - all[i - 1]) / 6.0
		curve.add_point(all[i], -handle, handle)
	return curve


## A drive in progress (see drive_along): its line, what happens where, and how far it got.
class Drive:
	var curve: Curve3D
	var length: float
	var duration: float
	## Distance along the curve of each point the drive passes through.
	var marks: Array[float] = []
	var smoke: Array[int] = []
	var rivals: Array = []
	var reverse: bool
	var tween: Tween
	## How fast the drive plays (slow motion during a trick).
	var time_scale := 1.0
	var d := 0.0
	## The next mark to zoom in for, to overtake at and to puff smoke at.
	var next_zoom := 0
	var next_overtake := 0
	var next_puff := 0
	var braking := false
	var skid := 0.0


## Speed rises steadily for RAMP of the time, holds, then falls steadily to a stop. Returns, at
## `u` of the time, x: the fraction of the way covered, y: the speed, z: the acceleration (all
## relative to the whole drive).
static func _speed_profile(u: float) -> Vector3:
	var top := 1.0 / (1.0 - RAMP)
	if u < RAMP:
		return Vector3(top * u * u / (2.0 * RAMP), top * u / RAMP, top / RAMP)
	if u > 1.0 - RAMP:
		return Vector3(1.0 - top * (1.0 - u) * (1.0 - u) / (2.0 * RAMP), top * (1.0 - u) / RAMP, -top / RAMP)
	return Vector3(top * (u - RAMP * 0.5), top, 0.0)


## One frame of a drive, `u` of the way through its time.
func _drive_step(u: float, drive: Drive) -> void:
	var profile := _speed_profile(u)
	var length := drive.length
	var d := clampf(profile.x * length, 0.0, length)
	var travel := d - drive.d
	drive.d = d
	position = drive.curve.sample_baked(d, true)
	var heading := _tangent(drive.curve, d, length)
	rotation.y = _yaw_of(-heading if drive.reverse else heading)
	# How hard it speeds up or brakes, and how hard the road bends it sideways, in the car's frame.
	var speed := length * profile.y / drive.duration * drive.time_scale
	var along := length * profile.z / (drive.duration * drive.duration) * drive.time_scale * drive.time_scale
	var turn := (_tangent(drive.curve, d + 0.15, length) - _tangent(drive.curve, d - 0.15, length)) / 0.3
	var across := turn.dot(transform.basis.x) * speed * speed
	_accel = Vector2(-along if drive.reverse else along, across).clamp(Vector2(-40, -40), Vector2(40, 40))
	var sense := 1.0 if drive.reverse else -1.0
	for wheel in _wheels:
		wheel.rotation.x += sense * travel / WHEEL_RADIUS
	# Braking: the rear tyres lock up and smoke.
	if profile.z < 0.0:
		if not drive.braking:
			drive.braking = true
			_kick(Vector2(2.2, randf_range(-0.8, 0.8)))
		drive.skid += travel
		if drive.skid > 0.35:
			drive.skid = 0.0
			for x in [-TRACK_HALF, TRACK_HALF]:
				_dust(to_global(Vector3(x, 0.05, REAR_AXLE)), 0.08, 0.5)
	# A closer look a little before each overtake, the overtake just before each point, petrol
	# smoke on reaching it.
	var marks := drive.marks
	while drive.next_zoom < marks.size() and d >= marks[drive.next_zoom] - OVERTAKE_LEAD - TRICK_ZOOM_LEAD:
		if _overtakes_at(drive, drive.next_zoom):
			_set_trick_zoom(true)
		drive.next_zoom += 1
	while drive.next_overtake < marks.size() and d >= marks[drive.next_overtake] - OVERTAKE_LEAD:
		var beaten: Array = drive.rivals[drive.next_overtake] if drive.next_overtake < drive.rivals.size() else []
		if not beaten.is_empty():
			_overtake(beaten)
		drive.next_overtake += 1
	while drive.next_puff < marks.size() and d >= marks[drive.next_puff]:
		if drive.next_puff < drive.smoke.size():
			for puff in drive.smoke[drive.next_puff]:
				_puff(puff)
		drive.next_puff += 1


func _tangent(curve: Curve3D, d: float, length: float) -> Vector3:
	var a := curve.sample_baked(clampf(d - 0.04, 0.0, length), true)
	var b := curve.sample_baked(clampf(d + 0.04, 0.0, length), true)
	var t := b - a
	t.y = 0.0
	return t.normalized() if t.length() > 0.0001 else -transform.basis.z


## Before pulling away: the engine roars, the car shakes, the rear wheels spin and it backfires.
func _rev_up(reverse: bool) -> void:
	_kick(Vector2(-0.6, 0.0))
	_dust(to_global(EXHAUST), 0.09, 0.4, Palette.CHARCOAL)
	var shake := create_tween()
	shake.tween_method(func(t: float) -> void:
		_shake = Vector3(sin(t * 90.0) * 0.015, absf(sin(t * 70.0)) * 0.02, 0.0)
		for i in range(2, 4):
			_wheels[i].rotation.x += 0.6 * (1.0 if reverse else -1.0)
		, 0.0, 1.0, REV_TIME)
	await shake.finished
	_shake = Vector3.ZERO
	_dust(to_global(EXHAUST), 0.12, 0.6, Palette.CHARCOAL)
	# Pops a wheelie (or tips its tail up when reversing) as it bites.
	_lean_velocity.x += -4.0 if reverse else 6.0
	_kick(Vector2(-1.6, 0.0))


## Shows off past each car in `beaten`, which grumble back.
func _overtake(beaten: Array) -> void:
	_flames()
	for car in beaten:
		if is_instance_valid(car):
			car.get_overtaken(self)
	var trick: int = next_trick if next_trick >= 0 else randi() % Trick.size()
	next_trick = -1
	var shouts: Dictionary = {
		Trick.BARREL_ROLL: [tr("Woohoo!"), tr("Yeehaw!")],
		Trick.SPIN: [tr("Wheee!"), tr("Ta-da!")],
		Trick.WHEELIE: [tr("See ya!"), tr("Beep beep!")],
	}
	say(shouts[trick].pick_random(), Palette.SUN)
	if _tricking:
		return
	# In slow motion, the drive too so the car keeps pace with its trick.
	_set_trick_zoom(true)
	var drive := _drive
	if drive:
		drive.time_scale = TRICK_SPEED
		drive.tween.set_speed_scale(TRICK_SPEED)
	await _run_trick(_trick_moves.bind(trick), TRICK_SPEED)
	if drive and drive == _drive:
		drive.time_scale = 1.0
		drive.tween.set_speed_scale(1.0)
	# Zoom back out, unless the next overtake is already on its way.
	if _drive == null or not _overtake_coming(_drive):
		_set_trick_zoom(false)


func _overtakes_at(drive: Drive, mark: int) -> bool:
	return mark < drive.rivals.size() and not (drive.rivals[mark] as Array).is_empty()


## Whether the camera already zoomed in for an overtake still to come.
func _overtake_coming(drive: Drive) -> bool:
	for mark in range(drive.next_overtake, drive.next_zoom):
		if _overtakes_at(drive, mark):
			return true
	return false


func _set_trick_zoom(on: bool) -> void:
	if on != _trick_zoomed:
		_trick_zoomed = on
		trick_zoom.emit(on)


## Adds overtaking trick `trick` to `tween`.
func _trick_moves(tween: Tween, trick: Trick) -> void:
	match trick:
		Trick.BARREL_ROLL:
			# A hop and a full roll about its nose.
			var side := 1.0 if randf() < 0.5 else -1.0
			tween.tween_method(func(t: float) -> void:
				_trick.rotation.z = side * TAU * t
				_trick.position.y = CENTRE_HEIGHT + sin(PI * t) * 0.5
				, 0.0, 1.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		Trick.SPIN:
			# A pirouette on the spot while it keeps rolling forward.
			_twirl(tween, 1.0, 0.5, Tween.EASE_IN_OUT)
		Trick.WHEELIE:
			tween.tween_property(self, "_wheelie", 0.55, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tween.tween_interval(0.3)
			tween.tween_property(self, "_wheelie", 0.0, 0.2).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


## Plays the trick `build` adds to a new tween at `speed`, unless one is already running, then
## sets the car straight again and lands it.
func _run_trick(build: Callable, speed := 1.0) -> void:
	if _tricking:
		return
	_tricking = true
	var tween := create_tween().set_speed_scale(speed)
	build.call(tween)
	await tween.finished
	_trick.transform = Transform3D(Basis(), Vector3.UP * CENTRE_HEIGHT)
	_wheelie = 0.0
	_tricking = false
	_land()


## Adds `turns` turns on the spot over `time` seconds to `tween`.
func _twirl(tween: Tween, turns: float, time: float, ease_type: Tween.EaseType) -> void:
	tween.tween_method(func(t: float) -> void:
		_trick.rotation.y = TAU * turns * t
		, 0.0, 1.0, time).set_trans(Tween.TRANS_QUAD).set_ease(ease_type)


## A spin: the car twirls round twice in a cloud of smoke, slowing down, and the driver yelps.
## Lasts `time` seconds; runs alongside a move back (drive_along in reverse). `yelp` false: no
## bubble (the caller says something of its own).
func spin_out(time := 0.9, yelp := true) -> void:
	if yelp:
		say([tr("Whoa!"), tr("Oops!"), tr("Aaah!")].pick_random(), Palette.WHITE)
	for i in 4:
		_dust(global_position + Vector3(randf_range(-0.3, 0.3), 0.1, randf_range(-0.3, 0.3)), 0.25, 0.6)
	await _run_trick(_twirl.bind(2.0, time, Tween.EASE_OUT))


## A spin card, in one continuous motion. `road` runs forward along the track: the squares the
## car slides back over (road[0] is where it stops), then where it stands now (road[here]) and
## the next two squares. `back_facing` and `far_facing` are the road's heading at its two ends.
## The car pulls away fishtailing harder and harder, overcorrects, and the tail swings round into
## a spin that carries it on to halfway across the second square ahead; there its momentum runs
## out and, still spinning, it slides back down the road to road[0], stopping facing forward.
func spin_back(road: Array[Vector3], here: int, back_facing: Vector3, far_facing: Vector3) -> void:
	_tricking = true
	var curve := Curve3D.new()
	curve.bake_interval = 0.05
	for i in road.size():
		var handle: Vector3
		if i == 0:
			handle = back_facing.normalized() * road[0].distance_to(road[1]) / 3.0
		elif i == road.size() - 1:
			handle = far_facing.normalized() * road[i].distance_to(road[i - 1]) / 3.0
		else:
			handle = (road[i + 1] - road[i - 1]) / 6.0
		curve.add_point(road[i], -handle, handle)
	var length := curve.get_baked_length()
	var start := curve.get_closest_offset(road[here])
	var apex := lerpf(curve.get_closest_offset(road[here + 1]), length, 0.5)
	var spin := SpinOut.new()
	spin.curve = curve
	spin.length = length
	spin.start = start
	spin.apex = apex
	spin.t1 = 0.75 + (apex - start) / 5.0
	spin.t2 = 0.6 + apex / 4.5
	spin.side = 1.0 if randf() < 0.5 else -1.0
	spin.turns_angle = TAU * (2.0 + floorf(apex / 5.0))
	# The yaw rate when the swerving hands over to the spin, so the spin picks up where it left off.
	var t_s := SpinOut.SWERVE_END * spin.t1
	var handover := spin.swerve_amp(SpinOut.SWERVE_END) * TAU * SpinOut.SWERVE_FREQ / spin.t1
	spin.c0 = clampf(handover * (spin.t1 + spin.t2 - t_s) / spin.turns_angle, 0.0, 2.4)
	spin.c1 = 12.0 * (1.0 - spin.c0 / 3.0)
	spin.pos = position
	spin.rear = to_global(Vector3(0, 0, REAR_AXLE))
	var cues := create_tween()
	cues.tween_interval(0.3 * spin.t1)
	cues.tween_callback(func() -> void: say([tr("Whoa!"), tr("Oops!")].pick_random(), Palette.WHITE))
	cues.tween_interval(t_s - 0.3 * spin.t1)
	cues.tween_callback(func() -> void:
		say(tr("Aaah!"), Palette.WHITE)
		_kick(Vector2(0.0, -spin.side * 2.5))
		for i in 4:
			_dust(global_position + Vector3(randf_range(-0.35, 0.35), 0.1, randf_range(-0.35, 0.35)), 0.22, 0.7))
	var tween := create_tween()
	tween.tween_method(_spin_step.bind(spin), 0.0, spin.t1 + spin.t2, spin.t1 + spin.t2)
	await tween.finished
	cues.kill()
	_accel = Vector2.ZERO
	place(road[0], back_facing)
	_tricking = false
	_land()


## A spin-out in progress (see spin_back): its timing and shape, and where the car got to.
class SpinOut:
	## Of the way to the apex: when the fishtailing turns into the spin, and how many swerves
	## (left-right cycles) there are before it. 1.5 swerves: a small one, a bigger one back, a
	## big one, and the overcorrection back the other way is the spin.
	const SWERVE_END := 0.7
	const SWERVE_FREQ := 1.5 / SWERVE_END
	var curve: Curve3D
	var length: float
	var start: float
	var apex: float
	## Seconds out to the apex, and back from it.
	var t1: float
	var t2: float
	## Which way the first swerve goes (the spin goes the other way).
	var side: float
	## How far it spins round in all (whole turns, so it ends facing forward).
	var turns_angle: float
	## Shape of the spin's yaw rate: c0 at the start, rising, then easing to a stop.
	var c0: float
	var c1: float
	var t := 0.0
	var pos: Vector3
	var vel := Vector3.ZERO
	var rear: Vector3
	var skid := 0.0

	func swerve_amp(a: float) -> float:
		return lerpf(0.12, 0.6, a / SWERVE_END)

	## Distance along the road at `time`: out to the apex (pulling away, then slowing as it
	## slides), then back to the start of the road, quickly at first, then easing to a stop.
	func distance(time: float) -> float:
		if time < t1:
			var u := time / t1
			return start + (apex - start) * u * u * (3.0 - 2.0 * u)
		var w := minf((time - t1) / t2, 1.0)
		return apex * pow(1.0 - w, 3.0) * (1.0 + 3.0 * w)

	## How far into the spin (0 to 1) at `time`, or -1 while still fishtailing.
	func spin_part(time: float) -> float:
		var t_s := SWERVE_END * t1
		return -1.0 if time < t_s else minf((time - t_s) / (t1 + t2 - t_s), 1.0)

	## Yaw away from the road's heading, and drift left of the lane (world units).
	func yaw_and_drift(time: float) -> Vector2:
		var tau := spin_part(time)
		if tau < 0.0:
			var a := time / t1
			return Vector2(side * swerve_amp(a) * sin(TAU * SWERVE_FREQ * a),
				side * 0.12 * a * sin(TAU * SWERVE_FREQ * a - 0.7))
		var g := c0 * tau + (c1 - 2.0 * c0) * tau * tau / 2.0 + (c0 - 2.0 * c1) * pow(tau, 3.0) / 3.0 \
			+ c1 * pow(tau, 4.0) / 4.0
		var drift_in := side * 0.12 * SWERVE_END * sin(TAU * 1.5 - 0.7)
		return Vector2(-side * turns_angle * g,
			drift_in * (1.0 - tau) * (1.0 - tau) - side * 0.2 * sin(PI * tau) * (1.0 - tau))


## One frame of a spin-out, `time` seconds in.
func _spin_step(time: float, spin: SpinOut) -> void:
	var d := spin.distance(time)
	var heading := _tangent(spin.curve, d, spin.length)
	var left := Vector3(heading.z, 0.0, -heading.x)
	var yd := spin.yaw_and_drift(time)
	var road_yaw := _yaw_of(heading)
	# It pivots about its front wheels while fishtailing (the tail swings out), more and more
	# about its middle as the spin takes over.
	var tau := spin.spin_part(time)
	var pivot := Vector3(0, 0, FRONT_AXLE * CAR_SCALE) * (1.0 if tau < 0.0 else 1.0 - tau)
	position = spin.curve.sample_baked(d, true) + left * yd.y \
		+ Basis(Vector3.UP, road_yaw) * pivot - Basis(Vector3.UP, road_yaw + yd.x) * pivot
	rotation.y = road_yaw + yd.x
	var dt := time - spin.t
	if dt > 0.0001:
		var vel := (position - spin.pos) / dt
		var acc := (vel - spin.vel) / dt
		spin.vel = vel
		var forward := -transform.basis.z
		_accel = _accel.lerp(Vector2(acc.dot(forward), acc.dot(transform.basis.x)).clamp(
			Vector2(-40, -40), Vector2(40, 40)), 0.25)
		for wheel in _wheels:
			wheel.rotation.x -= (position - spin.pos).dot(forward) / WHEEL_RADIUS
	spin.t = time
	spin.pos = position
	# Tyre smoke from the rear wheels as they scrub sideways.
	var rear := to_global(Vector3(0, 0, REAR_AXLE))
	spin.skid += rear.distance_to(spin.rear)
	spin.rear = rear
	if spin.skid > 0.22 and time > 0.25 * spin.t1:
		spin.skid = 0.0
		for x in [-TRACK_HALF, TRACK_HALF]:
			_dust(to_global(Vector3(x, 0.05, REAR_AXLE)), 0.08, 0.55)


## Losing control: the car pulls away, twitches left and right, then the tail snaps out and it
## slides off the road on a skid, nose swinging away from the road, and digs into the grass at
## `out`. `road_facing` is the road's heading where it set off. The road is on its left.
func skid_off(out: Vector3, road_facing: Vector3) -> void:
	_tricking = true
	say([tr("Whoa!"), tr("Oops!")].pick_random(), Palette.WHITE)
	var curve := Curve3D.new()
	curve.bake_interval = 0.05
	var reach := position.distance_to(out)
	var forward := road_facing.normalized()
	curve.add_point(position, Vector3.ZERO, forward * reach / 2.0)
	curve.add_point(out, -(out - position).slerp(forward, 0.3).normalized() * reach / 4.0)
	var skid := Skid.new()
	skid.curve = curve
	skid.length = curve.get_baked_length()
	skid.road_yaw = _yaw_of(forward)
	skid.end_yaw = -randf_range(1.0, 1.5)
	skid.pos = position
	skid.rear = to_global(Vector3(0, 0, REAR_AXLE))
	var duration := 1.3 + skid.length / 6.0
	var tween := create_tween()
	tween.tween_method(_skid_step.bind(skid, duration), 0.0, duration, duration)
	await tween.finished
	_accel = Vector2.ZERO
	_tricking = false
	# The thump into the grass.
	_kick(Vector2(2.8, -2.5))
	_land()
	for i in 6:
		var where := to_global(Vector3(randf_range(-0.4, 0.4), 0.1, randf_range(-0.7, 0.3)))
		_dust(where, 0.18, 0.8, Palette.SAND if i % 2 else Palette.SMOKE)


## A skid off the road in progress (see skid_off).
class Skid:
	## Of the way through: when the twitching turns into the slide off.
	const TWITCH_END := 0.35
	const TWITCH_AMP := 0.22
	var curve: Curve3D
	var length: float
	var road_yaw: float
	## Yaw from the road's heading it ends up at (negative: nose to the right, away from the road).
	var end_yaw: float
	var t := 0.0
	var pos: Vector3
	var vel := Vector3.ZERO
	var rear: Vector3
	var scrub := 0.0

	## Distance along the line at `u` of the way through: it pulls away, and the grass slows it to
	## a stop from early on.
	func distance(u: float) -> float:
		return length * (1.0 - pow(1.0 - u, 3.0) * (1.0 + 3.0 * u))

	## Yaw from the road's heading at `u` of the way through: a twitch right and back left, then
	## the snap the other way, slowing as it slides.
	func yaw(u: float) -> float:
		if u < TWITCH_END:
			return -TWITCH_AMP * (u / TWITCH_END) * sin(TAU * u / TWITCH_END)
		var tau := (u - TWITCH_END) / (1.0 - TWITCH_END)
		var handover := TWITCH_AMP * TAU * (1.0 - TWITCH_END) / TWITCH_END
		var c0 := clampf(handover / absf(end_yaw), 0.0, 2.4)
		var c1 := 12.0 * (1.0 - c0 / 3.0)
		var g := c0 * tau + (c1 - 2.0 * c0) * tau * tau / 2.0 + (c0 - 2.0 * c1) * pow(tau, 3.0) / 3.0 \
			+ c1 * pow(tau, 4.0) / 4.0
		return end_yaw * g


## One frame of a skid off the road, `time` of `duration` seconds in.
func _skid_step(time: float, skid: Skid, duration: float) -> void:
	var u := time / duration
	var d := skid.distance(u)
	var psi := skid.yaw(u)
	# It pivots about its front wheels, so the tail is what swings out.
	var pivot := Vector3(0, 0, FRONT_AXLE * CAR_SCALE)
	position = skid.curve.sample_baked(d, true) + Basis(Vector3.UP, skid.road_yaw) * pivot \
		- Basis(Vector3.UP, skid.road_yaw + psi) * pivot
	rotation.y = skid.road_yaw + psi
	var dt := time - skid.t
	if dt > 0.0001:
		var vel := (position - skid.pos) / dt
		var acc := (vel - skid.vel) / dt
		skid.vel = vel
		var forward := -transform.basis.z
		_accel = _accel.lerp(Vector2(acc.dot(forward), acc.dot(transform.basis.x)).clamp(
			Vector2(-40, -40), Vector2(40, 40)), 0.25)
		for wheel in _wheels:
			wheel.rotation.x -= (position - skid.pos).dot(forward) / WHEEL_RADIUS
	skid.t = time
	skid.pos = position
	# Tyre smoke while the tail scrubs on the road, a spray of dirt once it is in the grass.
	var rear := to_global(Vector3(0, 0, REAR_AXLE))
	skid.scrub += rear.distance_to(skid.rear)
	skid.rear = rear
	if skid.scrub > 0.2 and u > 0.2:
		skid.scrub = 0.0
		var dirt := d > skid.length * 0.6
		for x in [-TRACK_HALF, TRACK_HALF]:
			_dust(to_global(Vector3(x, 0.05, REAR_AXLE)), 0.09 if dirt else 0.08, 0.6,
				Palette.SAND if dirt else Palette.SMOKE)


## Where wheel `i` (see WHEELS) is now, in world space, and its tyre's radius and width there.
func wheel_transform(i: int) -> Transform3D:
	return Transform3D(_wheels[i].global_basis.orthonormalized(), _wheels[i].global_position)


func wheel_size(i: int) -> Vector2:
	return Vector2(WHEELS[i][2], WHEELS[i][3]) * CAR_SCALE


## Takes wheel `i` off (hides it) or puts a fresh one on, spinning.
## `slow` stretches the animation.
func set_wheel_on(i: int, on: bool, slow := 1.0) -> void:
	_wheels[i].visible = on
	if on:
		var spin := create_tween()
		spin.tween_property(_wheels[i], "rotation:x", _wheels[i].rotation.x - TAU * 3.0, 0.35 * slow).set_ease(Tween.EASE_OUT)
		_kick(Vector2(randf_range(-0.5, 0.5), randf_range(-1.2, 1.2)))


## The jack: hoists the car up with a jolt, or drops it back down with a bounce. `slow`
## stretches the animation.
func jack(up: bool, slow := 1.0) -> void:
	var tween := create_tween().set_speed_scale(1.0 / slow)
	if up:
		_kick(Vector2(-1.5, 0.0))
		tween.tween_property(self, "_lift", JACK_HEIGHT, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		tween.tween_property(self, "_lift", 0.0, 0.12).set_ease(Tween.EASE_IN)
		await tween.finished
		_land()


## Another car just shot past `by`: the helmet whips round, the car rocks, the driver complains.
func get_overtaken(by: CarView) -> void:
	var side := signf(transform.basis.x.dot(by.position - position))
	_kick(Vector2(randf_range(-0.5, 0.5), side * 3.0))
	_lean_velocity.y += -side * 5.0
	say([tr("Hey!"), tr("Rude!"), tr("Grrr!"), tr("No fair!")].pick_random(), Palette.WHITE, 0.15)


func _process(delta: float) -> void:
	if _bobble == null:
		return
	# Springs keep the helmet wobbling and the body rocking. They are stepped in slices of at
	# most 1/60 s: one big step (a slow frame, or a sped-up test) would make them blow up.
	var steps := ceili(delta * 60.0)
	var dt := delta / maxi(steps, 1)
	var target := Vector2(clampf(_accel.x * 0.02, -0.25, 0.3) + _wheelie, clampf(_accel.y * 0.012, -0.22, 0.22))
	for i in steps:
		_wobble_velocity += (-_wobble * 90.0 - _wobble_velocity * 7.0 + Vector2(_accel.x, _accel.y) * 0.6) * dt
		_wobble += _wobble_velocity * dt
		_lean_velocity += ((target - _lean) * 160.0 - _lean_velocity * 9.0) * dt
		_lean += _lean_velocity * dt
	_bobble.rotation = Vector3(_wobble.x, 0.0, _wobble.y)
	# Tilt about the wheels that stay down: the rear axle for nose up, the front for nose down,
	# the outside wheels for a lean, so the car never sinks into the road.
	var basis := Basis.from_euler(Vector3(_lean.x, 0.0, _lean.y))
	var pivot := Vector3(-TRACK_HALF * signf(_lean.y), 0.0, REAR_AXLE if _lean.x > 0.0 else FRONT_AXLE) * CAR_SCALE
	_tilt.transform = Transform3D(basis, pivot - basis * pivot + _shake + Vector3.UP * _lift)


func _kick(impulse: Vector2) -> void:
	_wobble_velocity += impulse * 6.0


func _land() -> void:
	_kick(Vector2(1.8, randf_range(-1.2, 1.2)))
	var squash := create_tween()
	squash.tween_property(_body, "scale", Vector3(1.12, 0.8, 1.12) * CAR_SCALE, 0.06)
	squash.tween_property(_body, "scale", Vector3.ONE * CAR_SCALE, 0.14).set_trans(Tween.TRANS_BACK)


## Nitro: a burst of fire from the exhaust.
func _flames() -> void:
	for i in 5:
		var flame := _ball(self, EXHAUST + Vector3(randf_range(-0.05, 0.05), 0, 0),
			0.1 * (1.6 - 0.15 * i), _flame_materials[i % 2])
		var tween := flame.create_tween().set_parallel()
		var t := 0.25 + 0.05 * i
		tween.tween_property(flame, "position", EXHAUST + Vector3(randf_range(-0.15, 0.15), randf_range(0.0, 0.15), 0.5 + 0.15 * i), t)
		tween.tween_property(flame, "scale", Vector3.ONE * 0.02, t)
		tween.tween_property(flame, "transparency", 1.0, t)
		tween.chain().tween_callback(flame.queue_free)


## A word that pops up over the car (after `delay` seconds) and floats away.
func say(text: String, color: Color, delay := 0.0) -> void:
	pop_word(get_parent(), global_position + Vector3.UP * 1.3, text, color, delay)


## A word that pops up at `at` under `parent` (after `delay` seconds) and floats away.
static func pop_word(parent: Node, at: Vector3, text: String, color: Color, delay := 0.0, size := 40) -> void:
	var label := MeshKit.billboard_label(text, size, color, 11)
	label.scale = Vector3.ZERO
	label.rotation.z = randf_range(-0.25, 0.25)
	parent.add_child(label)
	label.global_position = at
	var tween := label.create_tween()
	tween.tween_interval(delay)
	tween.tween_property(label, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.set_parallel()
	tween.tween_property(label, "global_position", label.global_position + Vector3.UP * 0.9, 1.0).set_delay(0.25)
	tween.tween_property(label, "modulate:a", 0.0, 0.4).set_delay(0.85)
	tween.tween_property(label, "outline_modulate:a", 0.0, 0.4).set_delay(0.85)
	tween.chain().tween_callback(label.queue_free)


func _puff(index: int) -> void:
	_dust(to_global(Vector3(0.15 * (index % 2 - 0.5), 0.3, 0.6)), 0.12, 0.9, Palette.SMOKE,
		Vector3(0, 0.9 + 0.2 * index, 0))


## A soft ball of smoke at `where` that grows, drifts up and fades.
func _dust(where: Vector3, radius: float, time: float, color := Palette.SMOKE, rise := Vector3(0, 0.4, 0)) -> void:
	var puff := _ball(get_parent(), Vector3.ZERO, radius, MeshKit.mat(Color(color, 0.8)))
	puff.global_position = where
	var tween := puff.create_tween().set_parallel()
	tween.tween_property(puff, "global_position", where + rise, time)
	tween.tween_property(puff, "scale", Vector3.ONE * radius * 2.4, time)
	tween.tween_property(puff, "transparency", 1.0, time)
	tween.chain().tween_callback(puff.queue_free)


## A ball of `radius` at `at` under `parent`, sharing one sphere mesh with every other ball. It
## fades out through its `transparency`, so balls can share their material.
static func _ball(parent: Node, at: Vector3, radius: float, material: Material) -> MeshInstance3D:
	var ball := MeshInstance3D.new()
	ball.mesh = _unit_sphere
	ball.material_override = material
	ball.scale = Vector3.ONE * radius
	ball.position = at
	parent.add_child(ball)
	return ball


static func _make_unit_sphere() -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	return mesh


static func _flame_material(color: Color) -> StandardMaterial3D:
	var m := MeshKit.glow(color, 3.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _yaw_of(direction: Vector3) -> float:
	return atan2(-direction.x, -direction.z)
