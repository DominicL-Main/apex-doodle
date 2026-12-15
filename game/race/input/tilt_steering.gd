class_name TiltSteering
extends RefCounted
## Tilt steering via the accelerometer (mobile) with a desktop keyboard fallback.

var zero: float = 0.0
var calibrated: bool = false
var _sum: float = 0.0
var _n: int = 0


func calibrate() -> void:
	calibrated = false
	_sum = 0.0
	_n = 0


func read(dt: float, sensitivity: float, invert: bool, _touch_steer: float) -> float:
	var steer: float = 0.0
	if OS.has_feature("mobile"):
		var acc: Vector3 = Input.get_accelerometer()
		var raw: float = acc.x
		if not calibrated:
			_sum += raw
			_n += 1
			if _n >= 24:
				zero = _sum / float(_n)
				calibrated = true
			return 0.0
		var v: float = (raw - zero) / 0.32 * sensitivity
		v = clampf(v, -1.0, 1.0)
		# Small dead zone and soft response curve.
		var dead: float = 0.05
		if absf(v) < dead:
			v = 0.0
		else:
			v = signf(v) * (absf(v) - dead) / (1.0 - dead)
		if invert:
			v = -v
		steer = v
	elif dt > 0.0:
		# Desktop test fallback is handled in TouchControls via keys.
		steer = 0.0
	return steer
