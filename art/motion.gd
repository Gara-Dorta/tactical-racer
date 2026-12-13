class_name Motion
extends Node3D
## A Node3D that animates itself forever: swinging, bobbing, spinning or rolling to and fro.
## Props use it for idle life (a waving flag, a floating duck, a circling seagull, a tumbleweed).

enum Kind { SWING_Z, BOB, SPIN_Y, ROLL_X }

var kind: Kind = Kind.SWING_Z
var amplitude := 0.4
var speed := 1.0

var _time := 0.0
var _base := Vector3.ZERO


static func make(p_kind: Kind, p_amplitude: float, p_speed: float) -> Motion:
	var m := Motion.new()
	m.kind = p_kind
	m.amplitude = p_amplitude
	m.speed = p_speed
	return m


func _ready() -> void:
	_base = position
	_time = randf() * TAU


func _process(delta: float) -> void:
	_time += delta * speed
	match kind:
		Kind.SWING_Z:
			rotation.z = sin(_time) * amplitude
		Kind.BOB:
			position.y = _base.y + sin(_time) * amplitude
			rotation.z = sin(_time * 0.7) * amplitude
		Kind.SPIN_Y:
			rotation.y = _time
		Kind.ROLL_X:
			# Rolls `amplitude` units either way along x, turning as a ball would.
			position.x = _base.x + sin(_time) * amplitude
			rotation.z = -position.x * 2.0
