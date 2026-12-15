class_name CarSlide
extends RefCounted
## A scripted slide in progress (a spin-out or a skid off the road, see CarView): the line the car
## follows and where it was last frame, so its body can react and its tyres smoke.

var curve: Curve3D
var length: float
## Time of the last frame, the car's place and velocity then, and its rear axle's place.
var t := 0.0
var pos: Vector3
var vel := Vector3.ZERO
var rear: Vector3
## How far the rear axle has scrubbed since the last puff of tyre smoke.
var scrub := 0.0


## A smooth line through `points`, leaving the first along `start_dir` and reaching the last
## along `end_dir`.
static func smooth_curve(points: Array[Vector3], start_dir: Vector3, end_dir: Vector3) -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = 0.05
	var last := points.size() - 1
	for i in points.size():
		var handle: Vector3
		if i == 0:
			handle = start_dir.normalized() * points[0].distance_to(points[1]) / 3.0
		elif i == last:
			handle = end_dir.normalized() * points[i].distance_to(points[i - 1]) / 3.0
		else:
			handle = (points[i + 1] - points[i - 1]) / 6.0
		curve.add_point(points[i], -handle, handle)
	return curve


## The fraction (0 to 1) of a turn done at `tau` (0 to 1) of its time, starting at yaw rate
## `start_rate` (in turns per whole time) so it carries on from what came before, rising, then
## easing to a stop.
static func spin_ease(tau: float, start_rate: float) -> float:
	var c0 := clampf(start_rate, 0.0, 2.4)
	var c1 := 12.0 * (1.0 - c0 / 3.0)
	return c0 * tau + (c1 - 2.0 * c0) * tau * tau / 2.0 + (c0 - 2.0 * c1) * pow(tau, 3.0) / 3.0 \
		+ c1 * pow(tau, 4.0) / 4.0


## Fraction of the way left at `w` (0 to 1) of the time, slowing smoothly to a stop.
static func ease_to_stop(w: float) -> float:
	return pow(1.0 - w, 3.0) * (1.0 + 3.0 * w)
