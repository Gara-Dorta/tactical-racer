class_name Motion
extends Node3D
## A Node3D that animates itself forever: swinging, bobbing, spinning, rolling to and fro, or
## rippling outwards. Props use it for idle life (a waving flag, a floating duck, a circling
## seagull, a tumbleweed, a whistle).

enum Kind { SWING_Z, BOB, SPIN_Y, ROLL_X, RIPPLE_Z }

var kind: Kind = Kind.SWING_Z
var amplitude := 0.4
var speed := 1.0
## Where in its cycle it starts (RIPPLE_Z: 0..1); negative picks a random start.
var phase := -1.0

var _time := 0.0
var _base := Vector3.ZERO
var _excited_time := 0.0
var _excited_intensity := 0.0


static func make(p_kind: Kind, p_amplitude: float, p_speed: float) -> Motion:
	var m := Motion.new()
	m.kind = p_kind
	m.amplitude = p_amplitude
	m.speed = p_speed
	return m


func _ready() -> void:
	_base = position
	_time = phase if phase >= 0.0 else randf() * TAU


func _process(delta: float) -> void:
	_excited_time = maxf(_excited_time - delta, 0.0)
	if _excited_time <= 0.0:
		_excited_intensity = 0.0
	var multiplier := 1.0 + 1.4 * _excited_intensity
	_time += delta * speed * multiplier
	var current_amplitude := amplitude * multiplier
	match kind:
		Kind.SWING_Z:
			rotation.z = sin(_time) * current_amplitude
		Kind.BOB:
			position.y = _base.y + sin(_time) * current_amplitude
			rotation.z = sin(_time * 0.7) * current_amplitude
		Kind.SPIN_Y:
			rotation.y = _time
		Kind.ROLL_X:
			# Rolls `amplitude` units either way along x, turning as a ball would.
			position.x = _base.x + sin(_time) * amplitude
			rotation.z = -position.x * 2.0
		Kind.RIPPLE_Z:
			# Travels `amplitude` units along +z while growing, shrinks away at the end, then
			# starts again: one of a train of sound waves.
			var t := fposmod(_time, 1.0)
			position = _base + Vector3(0, 0, t * amplitude)
			var grow := lerpf(0.3, 1.4, t) * (1.0 if t < 0.8 else (1.0 - t) / 0.2)
			scale = Vector3.ONE * maxf(grow, 0.001)


func excite(duration := 0.9, intensity := 1.0) -> void:
	_excited_time = maxf(_excited_time, duration)
	_excited_intensity = maxf(_excited_intensity, intensity)
