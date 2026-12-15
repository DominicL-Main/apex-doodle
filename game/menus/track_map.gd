class_name TrackMap
extends Control
## Small 2D preview of a track layout, drawn from the TrackModel centreline.

var track: TrackModel
var line_color: Color = UIKit.COL_WHITE
var bg_color: Color = Color(0, 0, 0, 0)
var show_start: bool = true
var _pts: PackedVector2Array = PackedVector2Array()


func set_track(t: TrackModel) -> void:
	track = t
	_build_points()
	queue_redraw()


func _build_points() -> void:
	_pts = PackedVector2Array()
	if track == null or track.count <= 0:
		return
	var min_x: float = 1e9
	var max_x: float = -1e9
	var min_z: float = 1e9
	var max_z: float = -1e9
	for i in track.count:
		min_x = minf(min_x, track.pos[i].x)
		max_x = maxf(max_x, track.pos[i].x)
		min_z = minf(min_z, track.pos[i].z)
		max_z = maxf(max_z, track.pos[i].z)
	var w: float = maxf(max_x - min_x, 1.0)
	var h: float = maxf(max_z - min_z, 1.0)
	var pad: float = 0.08
	for i in track.count:
		var nx: float = (track.pos[i].x - min_x) / w
		var nz: float = (track.pos[i].z - min_z) / h
		_pts.append(Vector2(pad + nx * (1.0 - 2.0 * pad), pad + nz * (1.0 - 2.0 * pad)))


func _map(norm: Vector2, s: Vector2) -> Vector2:
	var m: float = minf(s.x, s.y)
	var off := Vector2((s.x - m) * 0.5, (s.y - m) * 0.5)
	return off + norm * m


func _draw() -> void:
	if bg_color.a > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), bg_color)
	if _pts.size() < 2:
		return
	var pts := PackedVector2Array()
	for p in _pts:
		pts.append(_map(p, size))
	draw_polyline(pts, Color(0.02, 0.03, 0.1, 0.85), 9.0, true)
	draw_polyline(pts, line_color, 4.5, true)
	if show_start and track != null:
		var p0: Vector2 = pts[0]
		var p1: Vector2 = pts[1 % pts.size()]
		var dir: Vector2 = (p1 - p0).normalized()
		var side := Vector2(-dir.y, dir.x)
		draw_line(p0 - side * 7.0, p0 + side * 7.0, UIKit.COL_YELLOW, 4.0, true)
