class_name MenuBackdrop
extends Control
## Animated cartoon menu backdrop: sunset sky, hills, clouds and a bobbing doodle F1 car.

var _t: float = 0.0
var _clouds: Array = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 6:
		_clouds.append({"x": float(i) * 0.21 + 0.05, "y": 0.08 + 0.09 * float(i % 3), "s": 0.8 + 0.25 * float(i % 2)})
	set_process(true)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w <= 1.0 or h <= 1.0:
		return
	# Sky bands.
	var top := Color(0.09, 0.12, 0.36)
	var mid := Color(0.32, 0.22, 0.6)
	var low := Color(1.0, 0.45, 0.42)
	var horizon := Color(1.0, 0.78, 0.42)
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.62), Vector2(0, h * 0.62)]), PackedColorArray([top, top, mid, mid]))
	draw_polygon(PackedVector2Array([Vector2(0, h * 0.42), Vector2(w, h * 0.42), Vector2(w, h * 0.7), Vector2(0, h * 0.7)]), PackedColorArray([Color(mid.r, mid.g, mid.b, 0.0), Color(mid.r, mid.g, mid.b, 0.0), low, low]))
	draw_polygon(PackedVector2Array([Vector2(0, h * 0.5), Vector2(w, h * 0.5), Vector2(w, h), Vector2(0, h)]), PackedColorArray([horizon, horizon, Color(1.0, 0.55, 0.35), Color(1.0, 0.55, 0.35)]))
	# Sun.
	var sun_pos := Vector2(w * 0.76, h * 0.6)
	draw_circle(sun_pos, h * 0.26, Color(1.0, 0.86, 0.35, 0.22))
	draw_circle(sun_pos, h * 0.19, Color(1.0, 0.9, 0.45))
	# Clouds drifting slowly.
	for c_obj in _clouds:
		var c: Dictionary = c_obj
		var cx: float = fposmod(float(c.x) * w + _t * 14.0 * float(c.s), w + 260.0) - 130.0
		var cy: float = float(c.y) * h
		var s: float = float(c.s) * h * 0.05
		var col := Color(1.0, 0.93, 0.9, 0.85)
		draw_circle(Vector2(cx, cy), s, col)
		draw_circle(Vector2(cx + s * 1.1, cy + s * 0.2), s * 0.8, col)
		draw_circle(Vector2(cx - s * 1.1, cy + s * 0.25), s * 0.7, col)
		draw_rect(Rect2(cx - s * 1.6, cy + s * 0.3, s * 3.3, s * 0.7), col)
	# Far hills.
	_hills(w, h, h * 0.6, h * 0.12, Color(0.24, 0.2, 0.46), 0.0, 3.0)
	_hills(w, h, h * 0.68, h * 0.1, Color(0.18, 0.32, 0.42), 1.7, 4.0)
	_hills(w, h, h * 0.78, h * 0.09, Color(0.12, 0.5, 0.36), 3.1, 5.0)
	# Ground and road band.
	draw_rect(Rect2(0, h * 0.82, w, h * 0.18), Color(0.09, 0.36, 0.3))
	var road_y: float = h * 0.84
	draw_colored_polygon(PackedVector2Array([Vector2(0, road_y), Vector2(w, road_y), Vector2(w, h)], ), Color(0.11, 0.11, 0.22))
	# Road dashes zooming to the left.
	var dash_off: float = fposmod(_t * 520.0, 180.0)
	for i in 14:
		var x: float = w + 160.0 - float(i) * 180.0 - dash_off
		var p0 := Vector2(x, road_y + 8.0)
		var p1 := Vector2(x - 70.0, road_y + 8.0)
		var p2 := Vector2(x - 92.0, road_y + 26.0)
		var p3 := Vector2(x - 22.0, road_y + 26.0)
		draw_colored_polygon(PackedVector2Array([p0, p1, p2, p3]), Color(1.0, 0.82, 0.25, 0.75))
	# Cartoon car drove on the road, bobbing with speed.
	var car_x: float = w * 0.22 + sin(_t * 0.7) * w * 0.025
	var car_y: float = h * 0.8 + sin(_t * 11.0) * h * 0.004
	_draw_car(Vector2(car_x, car_y), h * 0.0022)
	# Speed streaks behind the car.
	for i in 5:
		var sy: float = car_y - 30.0 + float(i) * 12.0
		var sx: float = car_x - 150.0 - float(i) * 26.0 - fposmod(_t * 380.0 + float(i) * 77.0, 160.0)
		draw_line(Vector2(sx, sy), Vector2(sx - 90.0, sy), Color(1.0, 1.0, 1.0, 0.22), 3.0, true)


func _hills(w: float, h: float, base_y: float, amp: float, col: Color, phase: float, freq: float) -> void:
	var pts := PackedVector2Array()
	pts.append(Vector2(0, h))
	var steps: int = 40
	for i in steps + 1:
		var fx: float = float(i) / float(steps)
		var y: float = base_y - amp * (0.55 + 0.45 * sin(fx * freq * PI + phase) * sin(fx * 2.3 + phase * 1.3))
		pts.append(Vector2(fx * w, y))
	pts.append(Vector2(w, h))
	draw_colored_polygon(pts, col)


func _pt(pos: Vector2, s: float, x: float, y: float) -> Vector2:
	return pos + Vector2(x * s, y * s)


func _poly(pos: Vector2, s: float, pts: Array, col: Color) -> void:
	var out := PackedVector2Array()
	for p in pts:
		out.append(pos + Vector2(float(p[0]) * s, float(p[1]) * s))
	draw_colored_polygon(out, col)


func _draw_car(pos: Vector2, s: float) -> void:
	# s = pixels per unit scale factor (car is ~450 * s wide).
	var dark := Color(0.05, 0.05, 0.14)
	var body := Color(1.0, 0.23, 0.31)
	var body2 := Color(0.14, 0.34, 1.0)
	var yellow := Color(1.0, 0.82, 0.25)
	draw_circle(pos + Vector2(0, 34.0 * s), 190.0 * s, Color(0, 0, 0, 0.25))
	_poly(pos, s, [[-200.0, -80.0], [-120.0, -80.0], [-110.0, -40.0], [-190.0, -40.0]], body2)
	_poly(pos, s, [[-204.0, -92.0], [-116.0, -92.0], [-116.0, -76.0], [-204.0, -76.0]], yellow)
	_poly(pos, s, [[-150.0, -40.0], [-40.0, -70.0], [40.0, -56.0], [150.0, -26.0], [210.0, -10.0], [212.0, 12.0], [150.0, 20.0], [-150.0, 20.0]], body)
	_poly(pos, s, [[-130.0, -24.0], [120.0, -24.0], [170.0, -6.0], [-130.0, -6.0]], body2)
	draw_circle(_pt(pos, s, 6.0, -64.0), 30.0 * s, dark)
	draw_circle(_pt(pos, s, 8.0, -66.0), 22.0 * s, yellow)
	_poly(pos, s, [[18.0, -80.0], [34.0, -76.0], [32.0, -60.0], [16.0, -62.0]], dark)
	_poly(pos, s, [[196.0, 4.0], [246.0, 10.0], [246.0, 26.0], [190.0, 22.0]], yellow)
	for wpos in [Vector2(-110.0, 6.0), Vector2(138.0, 12.0)]:
		var c: Vector2 = _pt(pos, s, wpos.x, wpos.y)
		draw_circle(c, 46.0 * s, dark)
		draw_circle(c, 30.0 * s, Color(0.85, 0.86, 0.92))
		draw_circle(c, 16.0 * s, body2)
		draw_arc(c, 38.0 * s, 0.0, TAU, 20, Color(1, 1, 1, 0.35), 3.0 * s, true)
	_poly(pos, s, [[-152.0, -38.0], [-42.0, -68.0], [38.0, -54.0], [148.0, -24.0], [208.0, -8.0], [208.0, -3.0], [148.0, -20.0], [38.0, -50.0], [-42.0, -64.0], [-148.0, -35.0]], dark)
