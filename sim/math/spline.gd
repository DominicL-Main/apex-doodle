class_name Spline
extends RefCounted
## Pure math helpers for closed centripetal Catmull-Rom splines.
## No scene tree or Node dependencies, so it can be unit tested headless.


static func _next_t(t: float, a: Vector3, b: Vector3) -> float:
	var d: float = a.distance_to(b)
	return t + sqrt(maxf(d, 0.0001))


## Returns a dense, closed polyline through the control points.
## Point i of the result belongs to the segment from points[i] to points[i + 1].
static func interpolate_closed(points: Array[Vector3], subdivisions: int = 16) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n: int = points.size()
	if n < 3:
		return out
	for i in n:
		var p0: Vector3 = points[(i - 1 + n) % n]
		var p1: Vector3 = points[i]
		var p2: Vector3 = points[(i + 1) % n]
		var p3: Vector3 = points[(i + 2) % n]
		var t0: float = 0.0
		var t1: float = _next_t(t0, p0, p1)
		var t2: float = _next_t(t1, p1, p2)
		var t3: float = _next_t(t2, p2, p3)
		for j in subdivisions:
			var u: float = float(j) / float(subdivisions)
			var t: float = lerpf(t1, t2, u)
			var a1: Vector3 = p0 * ((t1 - t) / (t1 - t0)) + p1 * ((t - t0) / (t1 - t0))
			var a2: Vector3 = p1 * ((t2 - t) / (t2 - t1)) + p2 * ((t - t1) / (t2 - t1))
			var a3: Vector3 = p2 * ((t3 - t) / (t3 - t2)) + p3 * ((t - t2) / (t3 - t2))
			var b1: Vector3 = a1 * ((t2 - t) / (t2 - t0)) + a2 * ((t - t0) / (t2 - t0))
			var b2: Vector3 = a2 * ((t3 - t) / (t3 - t1)) + a3 * ((t - t1) / (t3 - t1))
			out.append(b1 * ((t2 - t) / (t2 - t1)) + b2 * ((t - t1) / (t2 - t1)))
	return out


## Wraps an angle in radians into [-PI, PI).
static func wrap_angle(a: float) -> float:
	return wrapf(a, -PI, PI)
