class_name RaceMinimap
extends Control
## Small track map with sector colours (yellow when under yellow flag), pit lane and car dots.

var track: TrackModel
var _pts: PackedVector2Array = PackedVector2Array()
var _pit_pts: PackedVector2Array = PackedVector2Array()
var _sector_of_pt: PackedInt32Array = PackedInt32Array()
var _cars: Array = []
var _player_id: String = ""
var _yellow: Array = [false, false, false]
var _min_x: float = 0.0
var _max_x: float = 1.0
var _min_z: float = 0.0
var _max_z: float = 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_track(t: TrackModel) -> void:
	track = t
	_pts = PackedVector2Array()
	_sector_of_pt = PackedInt32Array()
	_pit_pts = PackedVector2Array()
	if track == null or track.count < 2:
		return
	_min_x = 1e9
	_max_x = -1e9
	_min_z = 1e9
	_max_z = -1e9
	for i in track.count:
		if i % 2 != 0:
			continue
		var p: Vector3 = track.pos[i]
		_min_x = minf(_min_x, p.x)
		_max_x = maxf(_max_x, p.x)
		_min_z = minf(_min_z, p.z)
		_max_z = maxf(_max_z, p.z)
		_pts.append(Vector2(p.x, p.z))
		_sector_of_pt.append(track.sector_of(float(i) * track.ds))
	var entry_s: float = float(track.pit.entry_s)
	var span: float = float(track.pit.span_len)
	var steps: int = 12
	for k in steps + 1:
		var s: float = fposmod(entry_s + span * float(k) / float(steps), track.length)
		var idx: int = int(s / track.ds) % track.count
		var lat: float = track.pit_lane_lateral(s)
		var r: Vector3 = track.right[idx]
		var p2: Vector3 = track.pos[idx]
		_pit_pts.append(Vector2(p2.x + r.x * lat, p2.z + r.z * lat))


func update_state(cars: Array, player_id: String, yellow_sectors: Array) -> void:
	_cars = cars
	_player_id = player_id
	for i in 3:
		_yellow[i] = bool(yellow_sectors[i]) if i < yellow_sectors.size() else false
	queue_redraw()


func _map(p: Vector2) -> Vector2:
	var pad: float = 8.0
	var w: float = maxf(_max_x - _min_x, 1.0)
	var h: float = maxf(_max_z - _min_z, 1.0)
	var avail: Vector2 = size - Vector2(pad, pad) * 2.0
	var sc: float = minf(avail.x / w, avail.y / h)
	var off := Vector2((size.x - w * sc) * 0.5, (size.y - h * sc) * 0.5)
	return Vector2(off.x + (p.x - _min_x) * sc, off.y + (p.y - _min_z) * sc)


func _draw() -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.06, 0.16, 0.62)
	bg.set_corner_radius_all(16)
	bg.border_color = Color(0.5, 0.58, 0.9, 0.45)
	bg.set_border_width_all(2)
	draw_style_box(bg, Rect2(Vector2.ZERO, size))
	if _pts.size() < 2 or track == null:
		return
	var mapped := PackedVector2Array()
	for p in _pts:
		mapped.append(_map(p))
	# Outline then coloured sector segments
	draw_polyline(mapped, Color(0.02, 0.03, 0.1, 0.9), 9.0, true)
	for i in range(mapped.size() - 1):
		var sec: int = _sector_of_pt[i]
		var col: Color = Color(1.0, 0.82, 0.25) if (sec < 3 and _yellow[sec]) else Color(0.9, 0.92, 1.0, 0.9)
		draw_line(mapped[i], mapped[i + 1], col, 4.0, true)
	draw_line(mapped[mapped.size() - 1], mapped[0], Color(0.9, 0.92, 1.0, 0.9), 4.0, true)
	# Pit lane
	if _pit_pts.size() >= 2:
		var pm := PackedVector2Array()
		for p in _pit_pts:
			pm.append(_map(p))
		draw_polyline(pm, Color(0.09, 0.78, 0.72, 0.85), 2.5, true)
	# Start line
	var p0: Vector2 = mapped[0]
	var p1: Vector2 = mapped[1 % mapped.size()]
	var dir: Vector2 = (p1 - p0).normalized()
	var side := Vector2(-dir.y, dir.x)
	draw_line(p0 - side * 6.0, p0 + side * 6.0, Color(1.0, 1.0, 1.0), 3.5, true)
	# Cars: opponents first, player on top.
	for pass_i in 2:
		for c_obj in _cars:
			var c: Dictionary = c_obj
			var is_p: bool = str(c.get("id", "")) == _player_id
			if (pass_i == 0) == is_p:
				continue
			var pos2: Vector2 = c.get("pos", Vector2.ZERO)
			var mp: Vector2 = _map(pos2)
			var col: Color = c.get("primary_color", Color.WHITE) if c.get("primary_color") is Color else Color.from_string(str(c.get("primary_color", "#ffffff")), Color.WHITE)
			if is_p:
				draw_circle(mp, 8.0, Color(0.03, 0.04, 0.12))
				draw_circle(mp, 6.0, Color(1.0, 1.0, 1.0))
				draw_circle(mp, 3.6, col)
			else:
				draw_circle(mp, 5.2, Color(0.03, 0.04, 0.12))
				draw_circle(mp, 3.8, col)
