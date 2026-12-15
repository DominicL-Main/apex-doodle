class_name TrackModel
extends RefCounted
## Track model built from a JSON track definition.
## Pure GDScript (RefCounted): samples the closed spline into equal-distance
## samples with position, tangent, right vector, banking, width and curvature.
## Also answers spatial queries used by the simulation.

const GRID_CELL: float = 24.0
const DEFAULT_INNER_WHEEL_OFFSET: float = 1.17

var id: String = ""
var name: String = ""
var description: String = ""
var difficulty: String = ""
var ds: float = 2.0
var length: float = 0.0
var count: int = 0

var pos: PackedVector3Array = PackedVector3Array()
var tangent: PackedVector3Array = PackedVector3Array()
var flat_tangent: PackedVector3Array = PackedVector3Array()
var right: PackedVector3Array = PackedVector3Array()
var half_width: PackedFloat32Array = PackedFloat32Array()
var bank: PackedFloat32Array = PackedFloat32Array()
var curvature: PackedFloat32Array = PackedFloat32Array()

var kerb_segments: Array = []
var drs_zones: Array = []
var gravel_ranges: Array = []
var sector_fracs: PackedFloat32Array = PackedFloat32Array()
var anchors: Array = []
var environment: Dictionary = {}

var kerb_width: float = 1.3
var grass_width: float = 5.0
var gravel_width: float = 7.0
var wall_offset: float = 1.2

var pit: Dictionary = {}

var grid: Dictionary = {}
var max_abs_curvature: float = 0.0
var min_corner_radius: float = 0.0
var merged_curvature: PackedFloat32Array = PackedFloat32Array()

static var _SIDE_MAP: Dictionary = {"left": -1, "right": 1, "both": 0}


static func load_file(path: String) -> TrackModel:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("TrackModel: cannot open %s" % path)
		return null
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("TrackModel: invalid JSON in %s" % path)
		return null
	return TrackModel.new(parsed)


func _init(data: Dictionary) -> void:
	id = str(data.get("id", "track"))
	name = str(data.get("name", id))
	description = str(data.get("description", ""))
	difficulty = str(data.get("difficulty", "Medium"))
	environment = data.get("environment", {})
	if environment.is_empty():
		environment = {
			"sky_top": "#2f7dff", "sky_horizon": "#c8ecff", "grass": "#57c94f",
			"asphalt": "#4a4f5e", "kerb_a": "#ff3b4e", "kerb_b": "#fff7ec",
			"barrier_a": "#ffd23f", "barrier_b": "#22243a", "sun_energy": 1.15,
			"ambient_energy": 0.6, "fog_density": 0.0012
		}
	_build_from_dict(data)


func _build_from_dict(data: Dictionary) -> void:
	var raw_cps: Array = data.get("control_points", [])
	var cp_count: int = raw_cps.size()
	if cp_count < 3:
		push_error("TrackModel: need at least 3 control points")
		return
	var start_index: int = int(data.get("start_index", 0)) % cp_count
	var pts: Array[Vector3] = []
	var widths: Array[float] = []
	var banks: Array[float] = []
	for k in cp_count:
		var cp: Dictionary = raw_cps[(start_index + k) % cp_count]
		pts.append(Vector3(float(cp.get("x", 0.0)), float(cp.get("y", 0.0)), float(cp.get("z", 0.0))))
		widths.append(float(cp.get("width", 14.0)))
		banks.append(deg_to_rad(float(cp.get("banking", 0.0))))

	# Dense spline samples, with width and bank carried along each segment.
	var sub: int = 24
	var dense: PackedVector3Array = Spline.interpolate_closed(pts, sub)
	var dense_n: int = dense.size()
	var dense_w := PackedFloat32Array()
	var dense_b := PackedFloat32Array()
	dense_w.resize(dense_n)
	dense_b.resize(dense_n)
	for i in cp_count:
		var w0: float = widths[i]
		var w1: float = widths[(i + 1) % cp_count]
		var b0: float = banks[i]
		var b1: float = banks[(i + 1) % cp_count]
		for j in sub:
			dense_w[i * sub + j] = lerpf(w0, w1, float(j) / float(sub))
			dense_b[i * sub + j] = lerpf(b0, b1, float(j) / float(sub))

	# Cumulative length of the dense closed polyline.
	var cum := PackedFloat32Array()
	cum.resize(dense_n + 1)
	cum[0] = 0.0
	for i in dense_n:
		cum[i + 1] = cum[i] + dense[i].distance_to(dense[(i + 1) % dense_n])
	var total_len: float = cum[dense_n]
	if total_len <= 1.0:
		push_error("TrackModel: degenerate track length")
		return
	var spacing: float = float(data.get("sample_spacing_m", 2.0))
	count = maxi(32, int(round(total_len / spacing)))
	ds = total_len / float(count)
	length = total_len

	pos.resize(count)
	half_width.resize(count)
	bank.resize(count)
	var seg: int = 0
	for k in count:
		var target: float = float(k) * ds
		while seg < dense_n - 1 and cum[seg + 1] < target:
			seg += 1
		var seg_len: float = cum[seg + 1] - cum[seg]
		var frac: float = 0.0 if seg_len <= 0.0 else (target - cum[seg]) / seg_len
		pos[k] = dense[seg].lerp(dense[(seg + 1) % dense_n], clampf(frac, 0.0, 1.0))
		half_width[k] = lerpf(dense_w[seg], dense_w[(seg + 1) % dense_n], clampf(frac, 0.0, 1.0)) * 0.5
		bank[k] = lerpf(dense_b[seg], dense_b[(seg + 1) % dense_n], clampf(frac, 0.0, 1.0))

	tangent.resize(count)
	flat_tangent.resize(count)
	right.resize(count)
	curvature.resize(count)
	merged_curvature.resize(count)
	var headings := PackedFloat32Array()
	headings.resize(count)
	for i in count:
		var p_prev: Vector3 = pos[(i - 1 + count) % count]
		var p_next: Vector3 = pos[(i + 1) % count]
		var t: Vector3 = (p_next - p_prev).normalized()
		tangent[i] = t
		var ft := Vector3(t.x, 0.0, t.z)
		if ft.length_squared() < 0.000001:
			ft = Vector3(1, 0, 0)
		ft = ft.normalized()
		flat_tangent[i] = ft
		right[i] = ft.cross(Vector3.UP).normalized()
		headings[i] = atan2(ft.z, ft.x)
	max_abs_curvature = 0.0
	for i in count:
		var h_prev: float = headings[(i - 1 + count) % count]
		var h_next: float = headings[(i + 1) % count]
		var dh: float = wrapf(h_next - h_prev, -PI, PI)
		var k: float = dh / (2.0 * ds)
		curvature[i] = k
		max_abs_curvature = maxf(max_abs_curvature, absf(k))
	min_corner_radius = (1.0 / max_abs_curvature) if max_abs_curvature > 0.00001 else 99999.0
	var smooth_n: int = 9
	for i in count:
		var acc: float = 0.0
		for o in range(-smooth_n, smooth_n + 1):
			acc += curvature[(i + o + count * 4) % count]
		merged_curvature[i] = acc / float(smooth_n * 2 + 1)

	# Kerbs, gravel, DRS.
	kerb_segments.clear()
	for seg_data in data.get("kerb_segments", []):
		var d: Dictionary = seg_data
		kerb_segments.append({
			"start_t": float(d.get("start_t", 0.0)),
			"end_t": float(d.get("end_t", 0.0)),
			"side": int(_SIDE_MAP.get(str(d.get("side", "both")), 0)),
		})
	gravel_ranges.clear()
	for gr_data in data.get("gravel_ranges", []):
		var gd: Dictionary = gr_data
		gravel_ranges.append({
			"start_t": float(gd.get("start_t", 0.0)),
			"end_t": float(gd.get("end_t", 0.0)),
			"side": int(_SIDE_MAP.get(str(gd.get("side", "both")), 0)),
		})
	drs_zones.clear()
	for dz_data in data.get("drs_zones", []):
		var zd: Dictionary = dz_data
		var s0: float = float(zd.get("start_t", 0.0)) * length
		var s1: float = float(zd.get("end_t", 0.0)) * length
		drs_zones.append({"start_s": wrap_s(s0), "end_s": wrap_s(s1)})

	var runoff: Dictionary = data.get("runoff", {})
	kerb_width = float(runoff.get("kerb_width", 1.3))
	grass_width = float(runoff.get("grass_width", 5.0))
	gravel_width = float(runoff.get("gravel_width", 7.0))
	wall_offset = float(runoff.get("wall_offset", 1.2))

	# Sectors.
	var raw_sectors: Array = data.get("sectors", [0.0, 0.3333, 0.6667])
	sector_fracs = PackedFloat32Array()
	for f_val in raw_sectors:
		sector_fracs.append(float(f_val))
	if sector_fracs.size() < 2:
		sector_fracs = PackedFloat32Array([0.0, 0.5])

	# Pit lane.
	var pd: Dictionary = data.get("pit_lane", {})
	var entry_t: float = float(pd.get("entry_t", 0.94))
	var exit_t: float = float(pd.get("exit_t", 0.02))
	var box_t: float = float(pd.get("box_t", 0.975))
	var side_sign: float = -1.0 if str(pd.get("side", "left")) == "left" else 1.0
	var entry_s: float = wrap_s(entry_t * length)
	var exit_s: float = wrap_s(exit_t * length)
	var box_s: float = wrap_s(box_t * length)
	var span_len: float = fposmod(exit_s - entry_s, length)
	if span_len < 1.0 or span_len > length * 0.5:
		span_len = maxf(length * 0.06, 1.0)
	var box_dist: float = fposmod(box_s - entry_s, length)
	box_dist = clampf(box_dist, span_len * 0.25, span_len * 0.85)
	box_s = wrap_s(entry_s + box_dist)
	pit = {
		"entry_s": entry_s, "exit_s": exit_s, "box_s": box_s,
		"span_len": span_len, "box_dist": box_dist,
		"side_sign": side_sign, "gap": float(pd.get("gap", 2.0)),
		"width": float(pd.get("width", 6.0)),
		"limit_kph": float(pd.get("speed_limit_kph", 60.0)),
		"limit_mps": float(pd.get("speed_limit_kph", 60.0)) / 3.6,
		"ramp_m": float(pd.get("ramp_m", 22.0)),
	}

	# Decoration anchors.
	anchors.clear()
	for anc_data in data.get("decoration_anchors", []):
		var ad: Dictionary = anc_data
		anchors.append({
			"t": float(ad.get("t", 0.0)),
			"s": wrap_s(float(ad.get("t", 0.0)) * length),
			"type": str(ad.get("type", "gantry")),
			"side": int(_SIDE_MAP.get(str(ad.get("side", "both")), 0)),
			"offset": float(ad.get("offset", 0.0)),
			"length_m": float(ad.get("length_m", 0.0)),
		})

	# Spatial grid for fast nearest-sample lookups.
	grid.clear()
	for i in count:
		var key := Vector2i(int(floor(pos[i].x / GRID_CELL)), int(floor(pos[i].z / GRID_CELL)))
		if not grid.has(key):
			grid[key] = PackedInt32Array()
		var cell: PackedInt32Array = grid[key]
		cell.append(i)
		grid[key] = cell

	# Optional decoration anchors in JSON may already be resolved by callers.


func wrap_s(s: float) -> float:
	if length <= 0.0:
		return 0.0
	return fposmod(s, length)


func _lerp_index(s: float) -> Dictionary:
	var ss: float = wrap_s(s)
	var f: float = ss / ds
	var i0: int = int(floor(f)) % count
	var i1: int = (i0 + 1) % count
	var frac: float = f - floor(f)
	return {"i0": i0, "i1": i1, "f": frac}


func sample_at(s: float) -> Dictionary:
	var ix: Dictionary = _lerp_index(s)
	var i0: int = ix.i0
	var i1: int = ix.i1
	var f: float = ix.f
	var t: Vector3 = tangent[i0].lerp(tangent[i1], f).normalized()
	var ft: Vector3 = flat_tangent[i0].lerp(flat_tangent[i1], f).normalized()
	return {
		"pos": pos[i0].lerp(pos[i1], f),
		"tangent": t,
		"flat_tangent": ft,
		"right": right[i0].lerp(right[i1], f).normalized(),
		"half_width": lerpf(half_width[i0], half_width[i1], f),
		"bank": lerpf(bank[i0], bank[i1], f),
		"curvature": lerpf(curvature[i0], curvature[i1], f),
		"smooth_curvature": lerpf(merged_curvature[i0], merged_curvature[i1], f),
		"index": i0,
	}


func pos_at(s: float) -> Vector3:
	var ix: Dictionary = _lerp_index(s)
	return pos[ix.i0].lerp(pos[ix.i1], ix.f)


func height_at(s: float) -> float:
	var ix: Dictionary = _lerp_index(s)
	return lerpf(pos[ix.i0].y, pos[ix.i1].y, ix.f)


func half_width_at(s: float) -> float:
	var ix: Dictionary = _lerp_index(s)
	return lerpf(half_width[ix.i0], half_width[ix.i1], ix.f)


func bank_at(s: float) -> float:
	var ix: Dictionary = _lerp_index(s)
	return lerpf(bank[ix.i0], bank[ix.i1], ix.f)


func curvature_at(s: float) -> float:
	var ix: Dictionary = _lerp_index(s)
	return lerpf(curvature[ix.i0], curvature[ix.i1], ix.f)


func smooth_curvature_at(s: float) -> float:
	var ix: Dictionary = _lerp_index(s)
	return lerpf(merged_curvature[ix.i0], merged_curvature[ix.i1], ix.f)


func right_at(s: float) -> Vector3:
	var ix: Dictionary = _lerp_index(s)
	return right[ix.i0].lerp(right[ix.i1], ix.f).normalized()


func tangent_at(s: float) -> Vector3:
	var ix: Dictionary = _lerp_index(s)
	return tangent[ix.i0].lerp(tangent[ix.i1], ix.f).normalized()


func nearest_index(x: float, z: float, hint: int = -1) -> int:
	var best: int = -1
	var best_d: float = INF
	if hint >= 0 and hint < count:
		for off in range(-10, 11):
			var i: int = (hint + off + count * 2) % count
			var p: Vector3 = pos[i]
			var dx: float = p.x - x
			var dz: float = p.z - z
			var d2: float = dx * dx + dz * dz
			if d2 < best_d:
				best_d = d2
				best = i
		if best_d <= 400.0:
			return best
	var cx: int = int(floor(x / GRID_CELL))
	var cz: int = int(floor(z / GRID_CELL))
	for radius in [1, 2, 4, 8]:
		best = -1
		best_d = INF
		for gx in range(cx - radius, cx + radius + 1):
			for gz in range(cz - radius, cz + radius + 1):
				if not grid.has(Vector2i(gx, gz)):
					continue
				var cell: PackedInt32Array = grid[Vector2i(gx, gz)]
				for i in cell:
					var p: Vector3 = pos[i]
					var dx: float = p.x - x
					var dz: float = p.z - z
					var d2: float = dx * dx + dz * dz
					if d2 < best_d:
						best_d = d2
						best = i
		if best != -1:
			var reach: float = float(radius) * GRID_CELL
			if best_d <= reach * reach:
				return best
	best = -1
	best_d = INF
	for i in count:
		var p: Vector3 = pos[i]
		var dx: float = p.x - x
		var dz: float = p.z - z
		var d2: float = dx * dx + dz * dz
		if d2 < best_d:
			best_d = d2
			best = i
	return best


## Projects a world position onto the track.
## Returns: index, s, lateral (+ is right of the direction of travel),
## height, half_width, curvature, smooth_curvature, bank, tangent, right, flat_tangent.
func project(p: Vector3, hint: int = -1) -> Dictionary:
	var idx: int = nearest_index(p.x, p.z, hint)
	var base: Vector3 = pos[idx]
	var ft: Vector3 = flat_tangent[idx]
	var along: float = (p.x - base.x) * ft.x + (p.z - base.z) * ft.z
	along = clampf(along, -ds, ds)
	var s: float = wrap_s(float(idx) * ds + along)
	var ix: Dictionary = _lerp_index(s)
	var i0: int = ix.i0
	var i1: int = ix.i1
	var f: float = ix.f
	var p_s: Vector3 = pos[i0].lerp(pos[i1], f)
	var r_s: Vector3 = right[i0].lerp(right[i1], f).normalized()
	var t_s: Vector3 = tangent[i0].lerp(tangent[i1], f).normalized()
	var lateral: float = (p.x - p_s.x) * r_s.x + (p.z - p_s.z) * r_s.z
	return {
		"index": idx,
		"s": s,
		"lateral": lateral,
		"height": p_s.y,
		"half_width": lerpf(half_width[i0], half_width[i1], f),
		"curvature": lerpf(curvature[i0], curvature[i1], f),
		"smooth_curvature": lerpf(merged_curvature[i0], merged_curvature[i1], f),
		"bank": lerpf(bank[i0], bank[i1], f),
		"tangent": t_s,
		"right": r_s,
		"flat_tangent": flat_tangent[i0].lerp(flat_tangent[i1], f).normalized(),
	}


func sector_of(s: float) -> int:
	var t: float = wrap_s(s) / length
	var idx: int = 0
	for i in sector_fracs.size():
		if t >= sector_fracs[i]:
			idx = i
	return idx


func sector_count() -> int:
	return sector_fracs.size()


func in_drs(s: float) -> bool:
	var ss: float = wrap_s(s)
	for z in drs_zones:
		var s0: float = z.start_s
		var s1: float = z.end_s
		if s0 <= s1:
			if ss >= s0 and ss <= s1:
				return true
		else:
			if ss >= s0 or ss <= s1:
				return true
	return false


func _side_matches(seg_side: int, side: int) -> bool:
	return seg_side == 0 or seg_side == side


func _is_kerb_at(s: float, side: int) -> bool:
	var t: float = wrap_s(s) / length
	for seg in kerb_segments:
		if t >= seg.start_t and t <= seg.end_t and _side_matches(seg.side, side):
			return true
	return false


func _is_gravel_at(s: float, side: int) -> bool:
	var t: float = wrap_s(s) / length
	for seg in gravel_ranges:
		if t >= seg.start_t and t <= seg.end_t and _side_matches(seg.side, side):
			return true
	return false


## Classifies the surface under a point given in track coordinates.
## Returns {surface: StringName, wall_hit: bool, wall_lateral: float}.
func surface_at(s: float, lateral: float, in_pit: bool = false) -> Dictionary:
	if in_pit:
		return {"surface": "asphalt", "wall_hit": false, "wall_lateral": lateral}
	var hw: float = half_width_at(s)
	var aw: float = absf(lateral)
	if aw <= hw:
		return {"surface": "asphalt", "wall_hit": false, "wall_lateral": lateral}
	var side: int = 1 if lateral >= 0.0 else -1
	var kerb_end: float = hw + kerb_width
	var is_gravel: bool = _is_gravel_at(s, side)
	var runoff_w: float = gravel_width if is_gravel else grass_width
	var wall_at: float = kerb_end + runoff_w + wall_offset
	if aw > wall_at:
		return {"surface": "wall", "wall_hit": true, "wall_lateral": signf(lateral) * wall_at}
	if aw <= kerb_end:
		if _is_kerb_at(s, side):
			return {"surface": "kerb", "wall_hit": false, "wall_lateral": lateral}
		return {"surface": "grass", "wall_hit": false, "wall_lateral": lateral}
	if is_gravel and aw <= kerb_end + gravel_width:
		return {"surface": "gravel", "wall_hit": false, "wall_lateral": lateral}
	return {"surface": "grass", "wall_hit": false, "wall_lateral": lateral}


## Lateral position of the pit lane path at distance s (used for the rail,
## AI pit steering and for building the pit lane mesh).
func pit_lane_lateral(s: float) -> float:
	var hw: float = half_width_at(s)
	var side: float = pit.side_sign
	var full: float = side * (hw + pit.gap + pit.width * 0.5)
	var d: float = pit_dist_from_entry(s)
	var span: float = pit.span_len
	var ramp: float = pit.ramp_m
	if d <= span:
		if d < ramp:
			return lerpf(side * (hw - 1.0), full, smoothstep(0.0, 1.0, d / ramp))
		if d > span - ramp:
			return lerpf(full, side * (hw - 1.2), smoothstep(0.0, 1.0, (d - (span - ramp)) / ramp))
		return full
	return side * (hw - 1.2)


func pit_full_center(s: float) -> float:
	return pit.side_sign * (half_width_at(s) + pit.gap + pit.width * 0.5)


func pit_dist_from_entry(s: float) -> float:
	return fposmod(wrap_s(s) - pit.entry_s, length)


func in_pit_span(s: float) -> bool:
	return pit_dist_from_entry(s) <= pit.span_len


## True when all four wheels are fully outside the white line.
func track_limit_exceeded(s: float, lateral: float, inner_wheel_offset: float = DEFAULT_INNER_WHEEL_OFFSET) -> bool:
	return absf(lateral) > half_width_at(s) + inner_wheel_offset


func wall_limit_at(s: float, side: int) -> float:
	var hw: float = half_width_at(s)
	var runoff_w: float = gravel_width if _is_gravel_at(s, side) else grass_width
	return hw + kerb_width + runoff_w + wall_offset
