class_name TrackMeshBuilder
extends RefCounted
## Builds all 3D track geometry procedurally from a TrackModel:
## chunked road/kerbs/run-off/walls, pit lane, start line, grid boxes, gantries,
## grandstands, bridges, tunnels, distance boards, posts, banners, trees and hills.
## Every surface uses vertex colours + the toon shader, so the whole track is
## original and asset-free. Geometry is merged into few draw calls.

const CHUNK_M: float = 128.0
const TEAM_COLORS: Array[String] = ["#2456ff", "#e63946", "#ff7a1a", "#35b34a", "#6ec6ff", "#ffb000"]

static var _mat_toon: ShaderMaterial
static var _mat_road: ShaderMaterial
static var _outline_mat: ShaderMaterial


static func _init_materials() -> void:
	if _mat_toon != null:
		return
	_mat_toon = ShaderMaterial.new()
	_mat_toon.shader = load("res://shaders/toon.gdshader")
	_outline_mat = ShaderMaterial.new()
	_outline_mat.shader = load("res://shaders/outline.gdshader")
	_mat_road = ShaderMaterial.new()
	_mat_road.shader = load("res://shaders/road.gdshader")
	_mat_road.set_shader_parameter("ambient_boost", 0.42)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color, uva: Vector2 = Vector2.ZERO, uvb: Vector2 = Vector2.ZERO, uvc: Vector2 = Vector2.ZERO) -> void:
	# Godot front faces are clockwise from outside: (b-a)x(c-a) must oppose the normal.
	var cr: Vector3 = (b - a).cross(c - a)
	if cr.dot(n) > 0.0:
		var tmp: Vector3 = b
		b = c
		c = tmp
		var tmpuv: Vector2 = uvb
		uvb = uvc
		uvc = tmpuv
	st.set_normal(n)
	st.set_color(col)
	st.set_uv(uva)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_color(col)
	st.set_uv(uvb)
	st.add_vertex(b)
	st.set_normal(n)
	st.set_color(col)
	st.set_uv(uvc)
	st.add_vertex(c)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color, uva: Vector2 = Vector2.ZERO, uvb: Vector2 = Vector2.ZERO, uvc: Vector2 = Vector2.ZERO, uvd: Vector2 = Vector2.ZERO) -> void:
	_tri(st, a, b, c, n, col, uva, uvb, uvc)
	_tri(st, a, c, d, n, col, uva, uvc, uvd)


static func _obox(st: SurfaceTool, center: Vector3, ax: Vector3, ay: Vector3, az: Vector3, half: Vector3, col: Color) -> void:
	var hx: Vector3 = ax * half.x
	var hy: Vector3 = ay * half.y
	var hz: Vector3 = az * half.z
	# +ax / -ax
	_quad(st, center + hx + hy + hz, center + hx + hy - hz, center + hx - hy - hz, center + hx - hy + hz, ax, col)
	_quad(st, center - hx + hy + hz, center - hx + hy - hz, center - hx - hy - hz, center - hx - hy + hz, -ax, col)
	# +ay / -ay
	_quad(st, center + hy + hx + hz, center + hy + hx - hz, center + hy - hx - hz, center + hy - hx + hz, ay, col)
	_quad(st, center - hy + hx + hz, center - hy + hx - hz, center - hy - hx - hz, center - hy - hx + hz, -ay, col)
	# +az / -az
	_quad(st, center + hz + hx + hy, center + hz + hx - hy, center + hz - hx - hy, center + hz - hx + hy, az, col)
	_quad(st, center - hz + hx + hy, center - hz + hx - hy, center - hz - hx - hy, center - hz - hx + hy, -az, col)


static func _axis_box(st: SurfaceTool, center: Vector3, half: Vector3, col: Color) -> void:
	_obox(st, center, Vector3.RIGHT, Vector3.UP, Vector3.BACK, half, col)


static func _surface_y(track: TrackModel, i: int, lat: float) -> float:
	return lat * tan(track.bank[i])


static func _side_match(seg: Dictionary, side: int) -> bool:
	var s: int = int(seg.get("side", 0))
	return s == 0 or s == side


static func _kerb_at(track: TrackModel, t: float, side: int) -> bool:
	for seg in track.kerb_segments:
		if t >= float(seg.start_t) and t <= float(seg.end_t) and _side_match(seg, side):
			return true
	return false


static func _gravel_at(track: TrackModel, t: float, side: int) -> bool:
	for seg in track.gravel_ranges:
		if t >= float(seg.start_t) and t <= float(seg.end_t) and _side_match(seg, side):
			return true
	return false


static func _in_pit_span(track: TrackModel, s: float) -> bool:
	return track.pit_dist_from_entry(s) <= float(track.pit.span_len)


static func _col(hex: String, fallback: Color = Color(0.5, 0.5, 0.5)) -> Color:
	return Color.from_string(hex, fallback)


static func _commit(mesh: ArrayMesh, st: SurfaceTool, mat: Material) -> void:
	if st.get_aabb().size == Vector3.ZERO:
		return
	var idx: int = mesh.get_surface_count()
	st.commit(mesh)
	mesh.surface_set_material(idx, mat)


## Builds the full track scene. Returns the root Node3D.
## Metadata on the root: tunnel_spans (Array[Vector2] of s ranges),
## start_lights (Array[MeshInstance3D]), start_light_mat (StandardMaterial3D).
static func build(track: TrackModel, env: Dictionary, quality: Dictionary) -> Node3D:
	_init_materials()
	var root := Node3D.new()
	root.name = "Track"
	var n: int = track.count
	var ds: float = track.ds
	if n < 4:
		return root
	var avg_hw: float = 0.0
	for i in n:
		avg_hw += track.half_width[i]
	avg_hw /= float(n)
	_mat_road.set_shader_parameter("base_color", _col(str(env.get("asphalt", "#4a4f5e")), Color(0.29, 0.31, 0.37)))
	_mat_road.set_shader_parameter("patch_color", _col(str(env.get("asphalt", "#4a4f5e")), Color(0.29, 0.31, 0.37)).darkened(0.16))
	_mat_road.set_shader_parameter("half_width", avg_hw)
	var grass := _col(str(env.get("grass", "#57c94f")), Color(0.34, 0.79, 0.31))
	var gravel_col := Color(0.86, 0.74, 0.48)
	var wall_a := _col(str(env.get("barrier_a", "#ffd23f")))
	var wall_b := _col(str(env.get("barrier_b", "#22243a")))
	var kerb_a := _col(str(env.get("kerb_a", "#ff3b4e")))
	var kerb_b := _col(str(env.get("kerb_b", "#fff7ec")))

	var view_dist: float = float(quality.get("view_distance_m", 600.0))
	var prop_density: float = clampf(float(quality.get("prop_density", 1.0)), 0.2, 1.0)
	var bump_amp: float = float(env.get("bump_amplitude", 0.0))

	# ---------------- Chunked road, kerbs, run-off and walls
	var chunks_node := Node3D.new()
	chunks_node.name = "Chunks"
	root.add_child(chunks_node)
	var spc: int = maxi(16, int(round(CHUNK_M / ds)))
	var chunk_count: int = int(ceil(float(n) / float(spc)))
	for c in chunk_count:
		var i0: int = c * spc
		var i1: int = mini(n, (c + 1) * spc)
		var road_st := SurfaceTool.new()
		road_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var grass_st := SurfaceTool.new()
		grass_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var kerb_st := SurfaceTool.new()
		kerb_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var gravel_st := SurfaceTool.new()
		gravel_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var wall_st := SurfaceTool.new()
		wall_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var has_kerb: bool = false
		var has_gravel: bool = false
		var has_wall: bool = false
		for i in range(i0, i1):
			var j: int = (i + 1) % n
			var s_i: float = float(i) * ds
			var s_j: float = (float(i) + 1.0) * ds
			var t_i: float = s_i / track.length
			var pi: Vector3 = track.pos[i]
			var pj: Vector3 = track.pos[j]
			var ri: Vector3 = track.right[i]
			var rj: Vector3 = track.right[j]
			var hwi: float = track.half_width[i]
			var hwj: float = track.half_width[j]
			var bump_i: float = sin(float(i) * 0.7) * bump_amp
			var bump_j: float = sin(float(j) * 0.7) * bump_amp

			# Road
			var rl_i: Vector3 = pi - ri * hwi + Vector3.UP * (_surface_y(track, i, -hwi) + 0.02 + bump_i)
			var rr_i: Vector3 = pi + ri * hwi + Vector3.UP * (_surface_y(track, i, hwi) + 0.02 + bump_i)
			var rl_j: Vector3 = pj - rj * hwj + Vector3.UP * (_surface_y(track, j, -hwj) + 0.02 + bump_j)
			var rr_j: Vector3 = pj + rj * hwj + Vector3.UP * (_surface_y(track, j, hwj) + 0.02 + bump_j)
			_quad(road_st, rl_i, rr_i, rr_j, rl_j, Vector3.UP, Color.WHITE,
				Vector2(-hwi, s_i), Vector2(hwi, s_i), Vector2(hwj, s_j), Vector2(-hwj, s_j))

			# Sides: run-off, walls, kerbs, gravel
			for side in [-1, 1]:
				var sd: int = side
				var sgn: float = float(side)
				var hw_i_s: float = hwi
				var hw_j_s: float = hwj
				var wall_i: float = track.wall_limit_at(s_i, sd)
				var wall_j: float = track.wall_limit_at(s_j, sd)
				var kerb_i: float = track.kerb_width
				var kerb_j: float = track.kerb_width
				var base_i: Vector3 = pi + ri * (sgn * hw_i_s)
				var base_j: Vector3 = pj + rj * (sgn * hw_j_s)
				var y_off: float = _surface_y(track, i, sgn * hw_i_s) - 0.02
				var y_off_j: float = _surface_y(track, j, sgn * hw_j_s) - 0.02
				# Grass run-off from track edge to the wall
				var g_outer_i: Vector3 = pi + ri * (sgn * wall_i) + Vector3.UP * (_surface_y(track, i, sgn * wall_i) - 0.06 + bump_i)
				var g_outer_j: Vector3 = pj + rj * (sgn * wall_j) + Vector3.UP * (_surface_y(track, j, sgn * wall_j) - 0.06 + bump_j)
				var g_col: Color = grass.darkened(0.04) if ((i / 2) % 2 == 0) else grass.lightened(0.04)
				_quad(grass_st, base_i + Vector3.UP * y_off, g_outer_i, g_outer_j, base_j + Vector3.UP * y_off_j, Vector3.UP, g_col)
				# Extra apron beyond the wall sloping gently down
				var apron_w: float = 46.0
				var a_outer_i: Vector3 = pi + ri * (sgn * (wall_i + apron_w)) + Vector3.UP * (_surface_y(track, i, sgn * (wall_i + apron_w)) - 2.8)
				var a_outer_j: Vector3 = pj + rj * (sgn * (wall_j + apron_w)) + Vector3.UP * (_surface_y(track, j, sgn * (wall_j + apron_w)) - 2.8)
				var a_col: Color = grass.darkened(0.1)
				_quad(grass_st, g_outer_i, a_outer_i, a_outer_j, g_outer_j, Vector3.UP, a_col)
				# Kerb
				if _kerb_at(track, t_i, sd):
					has_kerb = true
					var kc: Color = kerb_a if ((i / 2) % 2 == 0) else kerb_b
					var k_in_i: Vector3 = pi + ri * (sgn * hwi) + Vector3.UP * (_surface_y(track, i, sgn * hwi) + 0.07 + bump_i)
					var k_in_j: Vector3 = pj + rj * (sgn * hwj) + Vector3.UP * (_surface_y(track, j, sgn * hwj) + 0.07 + bump_j)
					var k_out_i: Vector3 = pi + ri * (sgn * (hwi + kerb_i)) + Vector3.UP * (_surface_y(track, i, sgn * (hwi + kerb_i)) + 0.04 + bump_i)
					var k_out_j: Vector3 = pj + rj * (sgn * (hwj + kerb_j)) + Vector3.UP * (_surface_y(track, j, sgn * (hwj + kerb_j)) + 0.04 + bump_j)
					_quad(kerb_st, k_in_i, k_out_i, k_out_j, k_in_j, Vector3.UP, kc)
				# Gravel trap overlay
				if _gravel_at(track, t_i, sd):
					has_gravel = true
					var gw_i: float = hwi + kerb_i
					var gw_j: float = hwj + kerb_j
					var ge_i: float = minf(wall_i, gw_i + track.gravel_width)
					var ge_j: float = minf(wall_j, gw_j + track.gravel_width)
					var gv_in_i: Vector3 = pi + ri * (sgn * gw_i) + Vector3.UP * (_surface_y(track, i, sgn * gw_i) - 0.005 + bump_i)
					var gv_in_j: Vector3 = pj + rj * (sgn * gw_j) + Vector3.UP * (_surface_y(track, j, sgn * gw_j) - 0.005 + bump_j)
					var gv_out_i: Vector3 = pi + ri * (sgn * ge_i) + Vector3.UP * (_surface_y(track, i, sgn * ge_i) - 0.035 + bump_i)
					var gv_out_j: Vector3 = pj + rj * (sgn * ge_j) + Vector3.UP * (_surface_y(track, j, sgn * ge_j) - 0.035 + bump_j)
					var gv_col: Color = gravel_col.darkened(0.05) if ((i / 3) % 2 == 0) else gravel_col
					_quad(gravel_st, gv_in_i, gv_out_i, gv_out_j, gv_in_j, Vector3.UP, gv_col)
				# Wall ribbon (skipped on the pit side through the pit lane span)
				var is_pit_side: bool = sd == int(track.pit.side_sign)
				if is_pit_side and _in_pit_span(track, s_i):
					continue
				has_wall = true
				var wcol: Color = wall_a if ((i / 2) % 2 == 0) else wall_b
				var wb_i: Vector3 = pi + ri * (sgn * wall_i) + Vector3.UP * (_surface_y(track, i, sgn * wall_i) - 0.05)
				var wb_j: Vector3 = pj + rj * (sgn * wall_j) + Vector3.UP * (_surface_y(track, j, sgn * wall_j) - 0.05)
				var wh: float = 1.05
				var wt_i: Vector3 = wb_i + Vector3.UP * wh
				var wt_j: Vector3 = wb_j + Vector3.UP * wh
				var inward: Vector3 = -ri * sgn
				_quad(wall_st, wb_i, wt_i, wt_j, wb_j, inward, wcol)
				# Top cap
				var w_out_i: Vector3 = pi + ri * (sgn * (wall_i + 0.22)) + Vector3.UP * (_surface_y(track, i, sgn * wall_i) + wh - 0.05)
				var w_out_j: Vector3 = pj + rj * (sgn * (wall_j + 0.22)) + Vector3.UP * (_surface_y(track, j, sgn * wall_j) + wh - 0.05)
				_quad(wall_st, wt_i, w_out_i, w_out_j, wt_j, Vector3.UP, Color(0.95, 0.95, 0.92))
		var mesh := ArrayMesh.new()
		_commit(mesh, road_st, _mat_road)
		_commit(mesh, grass_st, _mat_toon)
		if has_kerb:
			_commit(mesh, kerb_st, _mat_toon)
		if has_gravel:
			_commit(mesh, gravel_st, _mat_toon)
		if has_wall:
			_commit(mesh, wall_st, _mat_toon)
		if mesh.get_surface_count() > 0:
			var mi := MeshInstance3D.new()
			mi.name = "Chunk_%02d" % c
			mi.mesh = mesh
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = view_dist + CHUNK_M
			chunks_node.add_child(mi)

	# ---------------- Ground plane, hills, start line and grid boxes
	var props := Node3D.new()
	props.name = "Props"
	root.add_child(props)
	var min_y: float = 1e9
	var bx0: float = 1e9
	var bx1: float = -1e9
	var bz0: float = 1e9
	var bz1: float = -1e9
	for i in n:
		min_y = minf(min_y, track.pos[i].y)
		bx0 = minf(bx0, track.pos[i].x)
		bx1 = maxf(bx1, track.pos[i].x)
		bz0 = minf(bz0, track.pos[i].z)
		bz1 = maxf(bz1, track.pos[i].z)
	var cx: float = (bx0 + bx1) * 0.5
	var cz: float = (bz0 + bz1) * 0.5
	var radius: float = maxf(bx1 - bx0, bz1 - bz0) * 0.5
	# Ground
	var gst := SurfaceTool.new()
	gst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gy: float = min_y - 2.6
	var g_ext: float = 1600.0
	_quad(gst, Vector3(cx - g_ext, gy, cz - g_ext), Vector3(cx + g_ext, gy, cz - g_ext), Vector3(cx + g_ext, gy, cz + g_ext), Vector3(cx - g_ext, gy, cz + g_ext), Vector3.UP, grass.darkened(0.22))
	var gmesh := ArrayMesh.new()
	_commit(gmesh, gst, _mat_toon)
	var gmi := MeshInstance3D.new()
	gmi.name = "Ground"
	gmi.mesh = gmesh
	gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	props.add_child(gmi)
	# Distant hills (cartoon pyramids)
	var hst := SurfaceTool.new()
	hst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(track.id) + 77
	var hill_cols: Array[Color] = [Color(0.24, 0.46, 0.56), Color(0.2, 0.55, 0.47), Color(0.3, 0.4, 0.62), Color(0.22, 0.5, 0.4)]
	for k in 12:
		var ang: float = TAU * float(k) / 12.0 + rng.randf_range(-0.18, 0.18)
		var dist: float = radius + 230.0 + rng.randf_range(0.0, 190.0)
		var hc := Vector3(cx + cos(ang) * dist, gy - 1.0, cz + sin(ang) * dist)
		var hw: float = rng.randf_range(95.0, 190.0)
		var hh: float = rng.randf_range(55.0, 150.0)
		var col: Color = hill_cols[k % hill_cols.size()].darkened(rng.randf_range(0.0, 0.12))
		var apex: Vector3 = hc + Vector3(0, hh, 0)
		var segs: int = 7
		for si in segs:
			var a0: float = TAU * float(si) / float(segs)
			var a1: float = TAU * float(si + 1) / float(segs)
			var p0: Vector3 = hc + Vector3(cos(a0) * hw * rng.randf_range(0.8, 1.15), 0, sin(a0) * hw * rng.randf_range(0.8, 1.15))
			var p1: Vector3 = hc + Vector3(cos(a1) * hw * rng.randf_range(0.8, 1.15), 0, sin(a1) * hw * rng.randf_range(0.8, 1.15))
			var fn: Vector3 = (p1 - p0).cross(apex - p0).normalized()
			if fn.y < 0.0:
				fn = -fn
			_tri(hst, p0, p1, apex, fn, col if si % 2 == 0 else col.lightened(0.07))
	var hmesh := ArrayMesh.new()
	_commit(hmesh, hst, _mat_toon)
	var hmi := MeshInstance3D.new()
	hmi.name = "Hills"
	hmi.mesh = hmesh
	hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	props.add_child(hmi)

	# Start line (checkers) + grid boxes
	var sl_st := SurfaceTool.new()
	sl_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	sl_st.set_uv(Vector2.ZERO)
	var cols_n: int = 14
	var sl_center: Vector3 = track.pos_at(0.0)
	var sl_right: Vector3 = track.right_at(0.0).normalized()
	var sl_fwd: Vector3 = Vector3(track.flat_tangent[0].x, 0.0, track.flat_tangent[0].z).normalized()
	var sl_hw: float = track.half_width_at(0.0)
	for row in 2:
		for col in 14:
			var l0: float = -sl_hw + 2.0 * sl_hw * float(col) / float(cols_n)
			var l1: float = -sl_hw + 2.0 * sl_hw * float(col + 1) / float(cols_n)
			var f0: float = -1.4 + float(row) * 1.4
			var f1: float = f0 + 1.4
			var p_a: Vector3 = sl_center + sl_right * l0 + sl_fwd * f0 + Vector3.UP * 0.065
			var p_b: Vector3 = sl_center + sl_right * l1 + sl_fwd * f0 + Vector3.UP * 0.065
			var p_c: Vector3 = sl_center + sl_right * l1 + sl_fwd * f1 + Vector3.UP * 0.065
			var p_d: Vector3 = sl_center + sl_right * l0 + sl_fwd * f1 + Vector3.UP * 0.065
			var cc: Color = Color(0.95, 0.95, 0.92) if (row + col) % 2 == 0 else Color(0.06, 0.06, 0.1)
			_quad(sl_st, p_a, p_b, p_c, p_d, Vector3.UP, cc)
	var sl_mesh := ArrayMesh.new()
	_commit(sl_mesh, sl_st, _mat_toon)
	var sl_mi := MeshInstance3D.new()
	sl_mi.name = "StartLine"
	sl_mi.mesh = sl_mesh
	sl_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	props.add_child(sl_mi)

	var gb_st := SurfaceTool.new()
	gb_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for g in 12:
		var gs: float = track.wrap_s(track.length - 8.0 - 8.0 * float(g))
		var gc: Vector3 = track.pos_at(gs)
		var gr: Vector3 = track.right_at(gs).normalized()
		var gf: Vector3 = Vector3(track.flat_tangent[int(gs / ds) % n].x, 0.0, track.flat_tangent[int(gs / ds) % n].z).normalized()
		var glat: float = -1.8 if g % 2 == 0 else 1.8
		var gcol := Color(0.92, 0.92, 0.88, 1.0)
		var w2: float = 0.09
		var half_l: float = 1.05
		var half_f: float = 2.1
		var base: Vector3 = gc + gr * glat + Vector3.UP * 0.07
		# front bar
		_obox(gb_st, base + gf * half_f, gr, Vector3.UP, gf, Vector3(half_l, 0.01, w2), gcol)
		_obox(gb_st, base - gf * half_f, gr, Vector3.UP, gf, Vector3(half_l, 0.01, w2), gcol)
		_obox(gb_st, base + gr * half_l, gr, Vector3.UP, gf, Vector3(w2, 0.01, half_f), gcol)
		_obox(gb_st, base - gr * half_l, gr, Vector3.UP, gf, Vector3(w2, 0.01, half_f), gcol)
	var gb_mesh := ArrayMesh.new()
	_commit(gb_mesh, gb_st, _mat_toon)
	var gb_mi := MeshInstance3D.new()
	gb_mi.name = "GridBoxes"
	gb_mi.mesh = gb_mesh
	gb_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	props.add_child(gb_mi)

	# ---------------- Pit lane, pit wall, garage building (one merged mesh)
	_build_pit(track, props, grass, wall_a, wall_b)

	# ---------------- Decoration anchors: gantries, bridges, tunnels, grandstands
	var tunnel_spans: Array = []
	var start_lights: Array = []
	var start_light_mat: StandardMaterial3D = null
	var start_light_mesh: Mesh = null
	for anc in track.anchors:
		var atype: String = str(anc.get("type", "gantry"))
		var as_: float = float(anc.get("s", 0.0))
		if atype == "gantry":
			if as_ < 24.0 or as_ > track.length - 24.0:
				if start_light_mat == null:
					var built: Dictionary = _build_start_gantry(track, as_, env, wall_a, wall_b, prop_density)
					var gmi2: MeshInstance3D = built.mesh
					props.add_child(gmi2)
					start_light_mat = built.light_mat
					start_light_mesh = built.light_mesh
					for lm in built.lights:
						props.add_child(lm)
						start_lights.append(lm)
			else:
				props.add_child(_build_gantry(track, as_, env, wall_a, wall_b))
		elif atype == "bridge":
			props.add_child(_build_bridge(track, as_, env, wall_a, wall_b))
		elif atype == "tunnel":
			var length_m: float = float(anc.get("length_m", 50.0))
			var s0: float = as_ - length_m * 0.5
			var s1: float = as_ + length_m * 0.5
			tunnel_spans.append([s0, s1])
			props.add_child(_build_tunnel(track, s0, s1))
		elif atype == "grandstand":
			props.add_child(_build_grandstand(track, as_, int(anc.get("side", 1)), float(anc.get("offset", 12.0)), float(anc.get("length_m", 50.0)), env, prop_density))
	root.set_meta("tunnel_spans", tunnel_spans)
	if start_light_mat != null:
		root.set_meta("start_light_mat", start_light_mat)
		root.set_meta("start_light_mesh", start_light_mesh)
		root.set_meta("start_lights", start_lights)

	# ---------------- Distance boards at the three heaviest braking zones
	props.add_child(_build_boards(track, prop_density))
	# ---------------- Posts, banners, trees
	props.add_child(_build_posts_and_banners(track, env, wall_a, wall_b, prop_density))
	props.add_child(_build_trees(track, env, prop_density))
	return root


# ------------------------------------------------------------------ pit lane
static func _build_pit(track: TrackModel, parent: Node3D, grass: Color, wall_a: Color, wall_b: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var entry_s: float = float(track.pit.entry_s)
	var span: float = float(track.pit.span_len)
	var width: float = float(track.pit.width)
	var ramp: float = float(track.pit.ramp_m)
	var side: float = float(track.pit.side_sign)
	var step: float = 2.0
	var n_steps: int = maxi(2, int(span / step))
	var asphalt := Color(0.36, 0.38, 0.47)
	var box_col := Color(0.95, 0.9, 0.75)
	var prev_left: Vector3 = Vector3.ZERO
	var prev_right: Vector3 = Vector3.ZERO
	var prev_center_lat: float = 0.0
	var prev_hw: float = 7.0
	var prev_s: float = 0.0
	for k in n_steps + 1:
		var d: float = span * float(k) / float(n_steps)
		var s: float = fposmod(entry_s + d, track.length)
		var c_lat: float = track.pit_lane_lateral(s)
		var hw: float = track.half_width_at(s)
		var p: Vector3 = track.pos_at(s)
		var r: Vector3 = track.right_at(s).normalized()
		var l_pt: Vector3 = p + r * (c_lat - width * 0.5) + Vector3.UP * 0.045
		var r_pt: Vector3 = p + r * (c_lat + width * 0.5) + Vector3.UP * 0.045
		if k > 0:
			_quad(st, prev_left, prev_right, r_pt, l_pt, Vector3.UP, asphalt)
			# Edge strips (0.28 m)
			var r_prev: Vector3 = track.right_at(prev_s).normalized()
			var l_in_prev: Vector3 = prev_left + r_prev * 0.28 + Vector3.UP * 0.01
			var l_in_now: Vector3 = l_pt + r * 0.28 + Vector3.UP * 0.01
			var r_in_prev: Vector3 = prev_right - r_prev * 0.28 + Vector3.UP * 0.01
			var r_in_now: Vector3 = r_pt - r * 0.28 + Vector3.UP * 0.01
			_quad(st, prev_left + Vector3.UP * 0.01, l_in_prev, l_in_now, l_pt + Vector3.UP * 0.01, Vector3.UP, box_col)
			_quad(st, prev_right + Vector3.UP * 0.01, r_in_prev, r_in_now, r_pt + Vector3.UP * 0.01, Vector3.UP, box_col)
			# Pit boxes every 10 m in the middle part of the lane
			if d > ramp + 2.0 and d < span - ramp - 2.0 and k % 5 == 0:
				var in_prev: Vector3 = (prev_left + prev_right) * 0.5
				var in_now: Vector3 = (l_pt + r_pt) * 0.5
				var fwd_prev: Vector3 = (in_now - in_prev).normalized()
				var length_b: float = 3.2
				var p0: Vector3 = in_prev + Vector3.UP * 0.02
				var p1: Vector3 = in_prev + r_prev * side * (width * 0.5 - 0.6) + Vector3.UP * 0.02
				var p2: Vector3 = in_prev + r_prev * side * (width * 0.5 - 0.6) + fwd_prev * length_b + Vector3.UP * 0.02
				var p3: Vector3 = in_prev + fwd_prev * length_b + Vector3.UP * 0.02
				var bar_w: float = 0.16
				var lat_v: Vector3 = r_prev * side
				_quad(st, p1, p2, p2 + lat_v * bar_w, p1 + lat_v * bar_w, Vector3.UP, box_col)
				_quad(st, p3, p3 + fwd_prev * bar_w, p2 + fwd_prev * bar_w, p2, Vector3.UP, box_col)
				_quad(st, p0, p0 + fwd_prev * bar_w, p1 + fwd_prev * bar_w, p1, Vector3.UP, box_col)
			# Pit wall on the track side of the lane (from end of entry ramp to start of exit ramp)
			if d > ramp and d < span - ramp:
				var wall_lat_c: float = side * (hw + 0.9)
				var w_prev: Vector3 = track.pos_at(prev_s) + track.right_at(prev_s).normalized() * wall_lat_c
				var w_now: Vector3 = p + r * wall_lat_c
				var wcol: Color = wall_a if (k / 3) % 2 == 0 else wall_b
				var h_wall: float = 0.95
				var inward: Vector3 = -r * side
				_quad(st, w_prev - Vector3.UP * 0.05, w_prev + Vector3.UP * h_wall, w_now + Vector3.UP * h_wall, w_now - Vector3.UP * 0.05, inward, wcol)
				_quad(st, w_prev + Vector3.UP * h_wall, w_prev + Vector3.UP * h_wall + r * side * 0.3, w_now + Vector3.UP * h_wall + r * side * 0.3, w_now + Vector3.UP * h_wall, Vector3.UP, Color(0.95, 0.95, 0.92))
			# Garage building on the far side of the lane
			if d > ramp * 0.5 and d < span - ramp * 0.5:
				var g_prev_c: float = prev_center_lat + float(track.pit.side_sign) * (width * 0.5 + 0.5)
				var g_now_c: float = c_lat + side * (width * 0.5 + 0.5)
				var g_prev: Vector3 = track.pos_at(prev_s) + track.right_at(prev_s).normalized() * g_prev_c
				var g_now: Vector3 = p + r * g_now_c
				var g_h: float = 4.2
				var team_idx: int = (k / 6) % TEAM_COLORS.size()
				var g_col: Color = _col(TEAM_COLORS[team_idx]).darkened(0.05)
				var g_inward: Vector3 = -r * side
				_quad(st, g_prev, g_prev + Vector3.UP * g_h, g_now + Vector3.UP * g_h, g_now, g_inward, g_col)
				# dark garage door stripe
				if k % 6 < 3:
					var door_col := Color(0.08, 0.09, 0.16)
					var d_in_prev: Vector3 = g_prev + g_inward * 0.06
					var d_in_now: Vector3 = g_now + g_inward * 0.06
					_quad(st, d_in_prev + Vector3.UP * 0.05, d_in_prev + Vector3.UP * 2.5, d_in_now + Vector3.UP * 2.5, d_in_now + Vector3.UP * 0.05, g_inward, door_col)
				# roof
				var g_out_prev: Vector3 = g_prev + r * side * 4.0
				var g_out_now: Vector3 = g_now + r * side * 4.0
				_quad(st, g_prev + Vector3.UP * g_h, g_out_prev + Vector3.UP * g_h, g_out_now + Vector3.UP * g_h, g_now + Vector3.UP * g_h, Vector3.UP, Color(0.72, 0.75, 0.82))
		prev_left = l_pt
		prev_right = r_pt
		prev_center_lat = c_lat
		prev_hw = hw
		prev_s = s
	var mesh := ArrayMesh.new()
	_commit(mesh, st, _mat_toon)
	var mi := MeshInstance3D.new()
	mi.name = "PitLane"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var _unused_hw: float = prev_hw
	var _unused_prev_c: float = prev_center_lat


# ------------------------------------------------------------------ structures
static func _frame_at(track: TrackModel, s: float) -> Dictionary:
	var p: Vector3 = track.pos_at(s)
	var r: Vector3 = track.right_at(s).normalized()
	var ft: Vector3 = Vector3(track.flat_tangent[int(track.wrap_s(s) / track.ds) % track.count].x, 0.0, track.flat_tangent[int(track.wrap_s(s) / track.ds) % track.count].z).normalized()
	return {"p": p, "r": r, "f": ft}


static func _box_mesh(st: SurfaceTool, mat: Material) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	_commit(mesh, st, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	return mi


static func _build_gantry(track: TrackModel, s: float, env: Dictionary, wall_a: Color, wall_b: Color) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fr: Dictionary = _frame_at(track, s)
	var p: Vector3 = fr.p
	var r: Vector3 = fr.r
	var f: Vector3 = fr.f
	var hw: float = track.half_width_at(s) + 4.2
	var post_col := Color(0.86, 0.88, 0.94)
	var beam_col := wall_a
	var banner_col: Color = _col(TEAM_COLORS[absi(int(s / 37.0)) % TEAM_COLORS.size()])
	for sd in [-1.0, 1.0]:
		_obox(st, p + r * sd * hw + Vector3.UP * 3.0, r, Vector3.UP, f, Vector3(0.28, 3.4, 0.28), post_col)
		_obox(st, p + r * sd * hw + Vector3.UP * 0.45, r, Vector3.UP, f, Vector3(0.38, 0.45, 0.38), wall_b)
	_obox(st, p + Vector3.UP * 6.3, r, Vector3.UP, f, Vector3(hw + 0.3, 0.42, 0.34), beam_col)
	_obox(st, p + Vector3.UP * 5.6, r, Vector3.UP, f, Vector3(hw * 0.72, 0.34, 0.24), banner_col)
	# White stripe blocks on the beam for a chunky cartoon look
	for k in 5:
		var lat: float = -hw + 1.6 + float(k) * (hw * 2.0 - 3.2) / 4.0
		_obox(st, p + r * lat + Vector3.UP * 6.3, r, Vector3.UP, f, Vector3(0.45, 0.43, 0.36), Color(0.96, 0.96, 0.92))
	var mi: MeshInstance3D = _box_mesh(st, _mat_toon)
	mi.name = "Gantry"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = float(env.get("view_distance_m", 800.0))
	return mi


static func _build_start_gantry(track: TrackModel, s: float, env: Dictionary, wall_a: Color, wall_b: Color, _density: float) -> Dictionary:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fr: Dictionary = _frame_at(track, s)
	var p: Vector3 = fr.p
	var r: Vector3 = fr.r
	var f: Vector3 = fr.f
	var hw: float = track.half_width_at(s) + 4.6
	var post_col := Color(0.86, 0.88, 0.94)
	for sd in [-1.0, 1.0]:
		_obox(st, p + r * sd * hw + Vector3.UP * 3.4, r, Vector3.UP, f, Vector3(0.32, 3.8, 0.32), post_col)
		_obox(st, p + r * sd * hw + Vector3.UP * 0.5, r, Vector3.UP, f, Vector3(0.42, 0.5, 0.42), wall_a)
	_obox(st, p + Vector3.UP * 7.1, r, Vector3.UP, f, Vector3(hw + 0.3, 0.5, 0.42), wall_b)
	_obox(st, p + Vector3.UP * 7.1, r, Vector3.UP, f, Vector3(hw - 1.5, 0.22, 0.5), Color(0.95, 0.95, 0.92))
	# Light housing
	_obox(st, p + Vector3.UP * 6.1, r, Vector3.UP, f, Vector3(3.2, 0.5, 0.32), Color(0.06, 0.06, 0.1))
	var mi: MeshInstance3D = _box_mesh(st, _mat_toon)
	mi.name = "StartGantry"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Five start lights (separate instances sharing one material so they can switch red/green/off)
	var light_mat := StandardMaterial3D.new()
	light_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light_mat.albedo_color = Color(0.16, 0.04, 0.06)
	var light_mesh := BoxMesh.new()
	light_mesh.size = Vector3(0.62, 0.62, 0.16)
	var lights: Array = []
	for k in 5:
		var lat: float = -2.0 + float(k) * 1.0
		var lm := MeshInstance3D.new()
		lm.name = "StartLight_%d" % k
		lm.mesh = light_mesh
		lm.material_override = light_mat
		lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lm.transform = Transform3D(Basis(r, Vector3.UP, f), p + r * lat + Vector3.UP * 6.1 - f * 0.38)
		lights.append(lm)
	return {"mesh": mi, "lights": lights, "light_mat": light_mat, "light_mesh": light_mesh}


static func _build_bridge(track: TrackModel, s: float, env: Dictionary, wall_a: Color, wall_b: Color) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fr: Dictionary = _frame_at(track, s)
	var p: Vector3 = fr.p
	var r: Vector3 = fr.r
	var f: Vector3 = fr.f
	var hw: float = track.half_width_at(s) + 4.4
	var conc := Color(0.78, 0.8, 0.88)
	var banner: Color = _col(TEAM_COLORS[absi(int(s / 53.0)) % TEAM_COLORS.size()])
	for sd in [-1.0, 1.0]:
		_obox(st, p + r * sd * hw + Vector3.UP * 2.6, r, Vector3.UP, f, Vector3(0.55, 3.0, 0.9), conc)
		_obox(st, p + r * sd * hw + Vector3.UP * 0.6, r, Vector3.UP, f, Vector3(0.7, 0.6, 1.1), wall_b)
	_obox(st, p + Vector3.UP * 5.9, r, Vector3.UP, f, Vector3(hw + 0.3, 0.75, 1.2), conc)
	_obox(st, p + Vector3.UP * 5.9 + f * 1.22, r, Vector3.UP, f, Vector3(hw - 0.8, 0.5, 0.06), banner)
	_obox(st, p + Vector3.UP * 5.9 - f * 1.22, r, Vector3.UP, f, Vector3(hw - 0.8, 0.5, 0.06), banner)
	for k in 6:
		var lat: float = -hw + 1.8 + float(k) * (hw * 2.0 - 3.6) / 5.0
		_obox(st, p + r * lat + Vector3.UP * 6.72, r, Vector3.UP, f, Vector3(0.3, 0.08, 1.15), wall_a)
	var mi: MeshInstance3D = _box_mesh(st, _mat_toon)
	mi.name = "Bridge"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = float(env.get("view_distance_m", 800.0)) + 100.0
	return mi


static func _build_tunnel(track: TrackModel, s0: float, s1: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var brick_a := Color(0.3, 0.27, 0.48)
	var brick_b := Color(0.26, 0.24, 0.42)
	var roof_col := Color(0.2, 0.19, 0.34)
	var n: int = track.count
	var ds: float = track.ds
	var span: float = s1 - s0
	var steps: int = maxi(2, int(span / 4.0))
	var ceiling: float = 5.9
	for k in steps + 1:
		var s: float = track.wrap_s(s0 + span * float(k) / float(steps))
		var idx: int = int(s / ds) % n
		var p: Vector3 = track.pos_at(s)
		var r: Vector3 = track.right_at(s).normalized()
		var hw: float = track.half_width_at(s) + 4.0
		if k == 0:
			continue
		var prev_s: float = track.wrap_s(s0 + span * float(k - 1) / float(steps))
		var pp: Vector3 = track.pos_at(prev_s)
		var pr: Vector3 = track.right_at(prev_s).normalized()
		var phw: float = track.half_width_at(prev_s) + 4.0
		var band: Color = brick_a if (k / 4) % 2 == 0 else brick_b
		for sd in [-1.0, 1.0]:
			var a0: Vector3 = pp + pr * sd * phw + Vector3.UP * (-0.1)
			var a1: Vector3 = pp + pr * sd * phw + Vector3.UP * ceiling
			var b0: Vector3 = p + r * sd * hw + Vector3.UP * (-0.1)
			var b1: Vector3 = p + r * sd * hw + Vector3.UP * ceiling
			_quad(st, a0, a1, b1, b0, -r * sd, band)
			# Doorway light strips at the base
			_quad(st, a0 + Vector3.UP * 0.35 - r * sd * 0.04, a0 + Vector3.UP * 0.65 - r * sd * 0.04, b0 + Vector3.UP * 0.65 - r * sd * 0.04, b0 + Vector3.UP * 0.35 - r * sd * 0.04, -r * sd, Color(1.0, 0.86, 0.4))
		# Roof underside
		_quad(st, pp - pr * phw + Vector3.UP * ceiling, pp + pr * phw + Vector3.UP * ceiling, p + r * hw + Vector3.UP * ceiling, p - r * hw + Vector3.UP * ceiling, Vector3.DOWN, roof_col)
		# Roof outer top (seen from outside hills / far away)
		_quad(st, pp - pr * (phw + 0.4) + Vector3.UP * (ceiling + 0.45), pp + pr * (phw + 0.4) + Vector3.UP * (ceiling + 0.45), p + r * (hw + 0.4) + Vector3.UP * (ceiling + 0.45), p - r * (hw + 0.4) + Vector3.UP * (ceiling + 0.45), Vector3.UP, Color(0.24, 0.3, 0.36))
		# Ceiling lamps every 8 m
		if k % 2 == 0:
			var fc: Vector3 = (pp + p) * 0.5 + Vector3.UP * (ceiling - 0.12)
			var fr_vec: Vector3 = (p - pp)
			var f_len: float = maxf(0.5, fr_vec.length())
			var ff: Vector3 = fr_vec / f_len
			var rr: Vector3 = r
			_obox(st, fc - rr * (hw * 0.45), rr, Vector3.UP, ff, Vector3(0.7, 0.06, 1.2), Color(1.0, 0.93, 0.6))
			_obox(st, fc + rr * (hw * 0.45), rr, Vector3.UP, ff, Vector3(0.7, 0.06, 1.2), Color(1.0, 0.93, 0.6))
	var mi: MeshInstance3D = _box_mesh(st, _mat_toon)
	mi.name = "Tunnel"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _build_grandstand(track: TrackModel, s_center: float, side: int, offset: float, length_m: float, env: Dictionary, density: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = track.count
	var ds: float = track.ds
	var rng := RandomNumberGenerator.new()
	rng.seed = int(s_center * 13.0) + side * 7
	var rows: int = 5
	var concrete := Color(0.74, 0.76, 0.84)
	var roof_col: Color = _col(TEAM_COLORS[rng.randi_range(0, TEAM_COLORS.size() - 1)])
	var crowd_cols: Array[Color] = [Color(1.0, 0.82, 0.25), Color(1.0, 0.31, 0.64), Color(0.09, 0.78, 0.72), Color(0.14, 0.34, 1.0), Color(1.0, 0.97, 0.92), Color(1.0, 0.45, 0.2)]
	var steps: int = maxi(2, int(length_m / 4.0))
	var prev_frame: Dictionary = {}
	for k in steps + 1:
		var s: float = track.wrap_s(s_center - length_m * 0.5 + length_m * float(k) / float(steps))
		var p: Vector3 = track.pos_at(s)
		var r: Vector3 = track.right_at(s).normalized()
		var hw: float = track.half_width_at(s)
		var fr: Dictionary = {"p": p, "r": r, "hw": hw, "idx": 0}
		if k > 0:
			if rng.randf() < 0.75 or k == 1:
				var pp: Vector3 = prev_frame.p
				var pr: Vector3 = prev_frame.r
				var phw: float = prev_frame.hw
				for row in rows:
					var l_in: float = hw + offset + 0.6 + float(row) * 2.3
					var l_out: float = l_in + 2.3
					var h_prev: float = 1.2 + float(row) * 0.95
					var h_now: float = h_prev + 0.16
					var sd_f: float = float(side)
					# Riser facing the track
					var r0a: Vector3 = pp + pr * sd_f * l_in + Vector3.UP * (h_prev - 0.85)
					var r0b: Vector3 = pp + pr * sd_f * l_in + Vector3.UP * h_prev
					var r1a: Vector3 = p + r * sd_f * l_in + Vector3.UP * (h_now - 0.85)
					var r1b: Vector3 = p + r * sd_f * l_in + Vector3.UP * h_now
					_quad(st, r0a, r0b, r1b, r1a, -r * sd_f, concrete.darkened(0.08))
					# Seat top
					var t0a: Vector3 = r0b
					var t0b: Vector3 = pp + pr * sd_f * l_out + Vector3.UP * h_prev
					var t1a: Vector3 = r1b
					var t1b: Vector3 = p + r * sd_f * l_out + Vector3.UP * h_now
					_quad(st, t0a, t0b, t1b, t1a, Vector3.UP, concrete)
					# Crowd blobs on the seats
					if rng.randf() < 0.55 + density * 0.35:
						var c_lat0: float = l_in + 0.55
						var c_lat1: float = l_in + 1.55
						var cc: Color = crowd_cols[rng.randi_range(0, crowd_cols.size() - 1)]
						var hump: Color = Color(0.95, 0.78, 0.68).lerp(cc, 0.25)
						var hbase: float = h_prev + 0.62
						var ha: Vector3 = pp + pr * sd_f * c_lat0 + Vector3.UP * hbase
						var hb: Vector3 = pp + pr * sd_f * c_lat1 + Vector3.UP * hbase
						var hc: Vector3 = p + r * sd_f * c_lat0 + Vector3.UP * (hbase + 0.1)
						var hd: Vector3 = p + r * sd_f * c_lat1 + Vector3.UP * (hbase + 0.1)
						_quad(st, ha, hb, hd, hc, Vector3.UP, cc)
						_obox(st, (ha + hd) * 0.5 + Vector3.UP * 0.34, r, Vector3.UP, (p - pp).normalized() if (p - pp).length() > 0.001 else Vector3.FORWARD, Vector3(0.34, 0.34, 0.5), hump)
				# Back wall and roof
				var l_back: float = hw + offset + 0.6 + float(rows) * 2.3
				var back_h: float = 8.4
				var b0: Vector3 = pp + pr * float(side) * l_back + Vector3.UP * 0.0
				var b1: Vector3 = pp + pr * float(side) * l_back + Vector3.UP * back_h
				var b2: Vector3 = p + r * float(side) * l_back + Vector3.UP * back_h
				var b3: Vector3 = p + r * float(side) * l_back + Vector3.UP * 0.0
				_quad(st, b0, b1, b2, b3, -r * float(side), roof_col.darkened(0.35))
				var roof_in: float = hw + offset - 2.5
				var rf0: Vector3 = pp + pr * float(side) * roof_in + Vector3.UP * (back_h - 0.6)
				var rf1: Vector3 = pp + pr * float(side) * (l_back + 0.5) + Vector3.UP * back_h
				var rf2: Vector3 = p + r * float(side) * (l_back + 0.5) + Vector3.UP * back_h
				var rf3: Vector3 = p + r * float(side) * roof_in + Vector3.UP * (back_h - 0.6)
				_quad(st, rf0, rf1, rf2, rf3, Vector3.UP, roof_col)
				_quad(st, rf0, rf3, rf2, rf1, Vector3.DOWN, roof_col.darkened(0.25))
		prev_frame = fr
	var mi: MeshInstance3D = _box_mesh(st, _mat_toon)
	mi.name = "Grandstand"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = float(env.get("view_distance_m", 800.0)) + 150.0
	return mi


# ------------------------------------------------------------------ braking boards, posts, banners, trees
static func _find_braking_zones(track: TrackModel) -> Array:
	# Pick corners with the highest smoothed curvature that are separated along the track,
	# then place 150 / 100 / 50 m boards before the corner entry.
	var n: int = track.count
	var cands: Array = []
	for i in n:
		var k: float = absf(track.merged_curvature[i])
		if k > 0.004:
			cands.append([k, i])
	cands.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	var picked: Array = []
	for c_obj in cands:
		var ci: int = int(c_obj[1])
		var ok: bool = true
		for p_obj in picked:
			var pi: int = int(p_obj)
			var d: int = absi(ci - pi)
			d = mini(d, n - d)
			if d < int(220.0 / track.ds):
				ok = false
				break
		if ok:
			picked.append(ci)
		if picked.size() >= 3:
			break
	# Find entry: walk backwards from the peak to where curvature drops below 35%.
	var zones: Array = []
	for p_obj in picked:
		var pi: int = int(p_obj)
		var peak: float = absf(track.merged_curvature[pi])
		var idx: int = pi
		for step in 80:
			var prev: int = (idx - 1 + n) % n
			if absf(track.merged_curvature[prev]) < peak * 0.35:
				break
			idx = prev
		zones.append(float(idx) * track.ds)
	return zones


static func _build_boards(track: TrackModel, _density: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var zones: Array = _find_braking_zones(track)
	var dists: Array = [[150.0, Color(0.2, 0.8, 0.4)], [100.0, Color(1.0, 0.82, 0.25)], [50.0, Color(1.0, 0.23, 0.31)]]
	for z_obj in zones:
		var corner_s: float = float(z_obj)
		for d_obj in dists:
			var ds_back: float = float(d_obj[0])
			var s: float = track.wrap_s(corner_s - ds_back)
			var fr: Dictionary = _frame_at(track, s)
			var p: Vector3 = fr.p
			var r: Vector3 = fr.r
			var f: Vector3 = fr.f
			var hw: float = track.half_width_at(s)
			var lat: float = -(hw + 3.4)
			var base: Vector3 = p + r * lat
			_obox(st, base + Vector3.UP * 1.1, r, Vector3.UP, f, Vector3(0.09, 1.1, 0.09), Color(0.3, 0.32, 0.4))
			if ds_back >= 100.0:
				# Mirror post on the right side for two-sided visibility
				_obox(st, p + r * (hw + 3.4) + Vector3.UP * 1.1, r, Vector3.UP, f, Vector3(0.09, 1.1, 0.09), Color(0.3, 0.32, 0.4))
			var bcol: Color = d_obj[1]
			_obox(st, base + Vector3.UP * 2.5, r, Vector3.UP, f, Vector3(0.72, 0.55, 0.07), Color(0.96, 0.96, 0.92))
			_obox(st, base + Vector3.UP * 2.5 - r * 0.02, r, Vector3.UP, f, Vector3(0.6, 0.42, 0.09), bcol)
			# Distance pips: 3, 2, 1 small blocks
			var pips: int = int(ds_back / 50.0)
			for k in pips:
				_obox(st, base + Vector3.UP * 2.5 + r * 0.42 + Vector3.UP * (-0.25 + float(k) * 0.25), r, Vector3.UP, f, Vector3(0.1, 0.08, 0.1), Color(0.06, 0.06, 0.1))
	var mi: MeshInstance3D = _box_mesh(st, _mat_toon)
	mi.name = "Boards"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = float(track.length)
	return mi


static func _build_posts_and_banners(track: TrackModel, env: Dictionary, wall_a: Color, wall_b: Color, density: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = track.count
	var ds: float = track.ds
	var post_a := Color(0.96, 0.96, 0.92)
	var post_b: Color = wall_a
	var post_every: int = maxi(1, int(round((24.0 / ds) / maxf(0.3, density))))
	var banner_every: int = maxi(1, int(round(34.0 / ds)))
	for i in range(0, n, post_every):
		var s: float = float(i) * ds
		var p: Vector3 = track.pos[i]
		var r: Vector3 = track.right[i]
		var f: Vector3 = Vector3(track.flat_tangent[i].x, 0.0, track.flat_tangent[i].z).normalized()
		for sd in [-1, 1]:
			var is_pit_side: bool = sd == int(track.pit.side_sign)
			if is_pit_side and _in_pit_span(track, s):
				continue
			var lat: float = track.wall_limit_at(s, sd) + 0.55
			var base: Vector3 = p + r * float(sd) * lat + Vector3.UP * 0.6
			var col: Color = post_a if ((i / post_every) % 2 == 0) else post_b
			_obox(st, base + Vector3.UP * 0.3, r, Vector3.UP, f, Vector3(0.09, 0.9, 0.09), col)
	for i in range(banner_every / 2, n, banner_every):
		var s2: float = float(i) * ds
		var p2: Vector3 = track.pos[i]
		var r2: Vector3 = track.right[i]
		var f2: Vector3 = Vector3(track.flat_tangent[i].x, 0.0, track.flat_tangent[i].z).normalized()
		var band_idx: int = (i / banner_every) % 2
		for sd2 in [-1, 1]:
			var is_pit_side2: bool = sd2 == int(track.pit.side_sign)
			if is_pit_side2 and _in_pit_span(track, s2):
				continue
			var lat2: float = track.wall_limit_at(s2, sd2) + 0.55
			var col2: Color = _col(TEAM_COLORS[(i / banner_every + band_idx * 3 + (0 if sd2 < 0 else 2)) % TEAM_COLORS.size()])
			var bpos: Vector3 = p2 + r2 * float(sd2) * lat2 + Vector3.UP * 2.15
			_obox(st, bpos, r2, Vector3.UP, f2, Vector3(0.06, 0.5, 4.2), col2)
			_obox(st, bpos - r2 * float(sd2) * 0.07, r2, Vector3.UP, f2, Vector3(0.05, 0.14, 4.2), Color(0.96, 0.96, 0.92))
	var mi: MeshInstance3D = _box_mesh(st, _mat_toon)
	mi.name = "PostsBanners"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = float(env.get("view_distance_m", 800.0)) + 120.0
	return mi


static func _tree_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_obox(st, Vector3(0, 1.0, 0), Vector3.RIGHT, Vector3.UP, Vector3.BACK, Vector3(0.22, 1.0, 0.22), Color(0.42, 0.27, 0.16))
	# Two low-poly foliage blobs (6-sided bipyramids)
	for blob in [[3.0, 2.2, 1.5], [4.9, 1.5, 1.15]]:
		var cy: float = float(blob[0])
		var rad: float = float(blob[1])
		var hh: float = float(blob[2])
		var col := Color(0.2, 0.62, 0.3) if rad > 1.8 else Color(0.28, 0.72, 0.34)
		var top: Vector3 = Vector3(0, cy + hh, 0)
		var bot: Vector3 = Vector3(0, cy - hh, 0)
		var segs: int = 6
		for k in segs:
			var a0: float = TAU * float(k) / float(segs)
			var a1: float = TAU * float(k + 1) / float(segs)
			var p0: Vector3 = Vector3(cos(a0) * rad, cy, sin(a0) * rad)
			var p1: Vector3 = Vector3(cos(a1) * rad, cy, sin(a1) * rad)
			var fn_top: Vector3 = (p1 - p0).cross(top - p0).normalized()
			if fn_top.y < 0.0:
				fn_top = -fn_top
			_tri(st, p0, p1, top, fn_top, col.lightened(0.06) if k % 2 == 0 else col)
			_tri(st, p0, bot, p1, Vector3(cos((a0 + a1) * 0.5), -0.6, sin((a0 + a1) * 0.5)).normalized(), col.darkened(0.22))
	var mesh := ArrayMesh.new()
	_commit(mesh, st, _mat_toon)
	return mesh


static func _build_trees(track: TrackModel, env: Dictionary, density: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var mesh: ArrayMesh = _tree_mesh()
	mm.mesh = mesh
	var n: int = track.count
	var ds: float = track.ds
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(track.id) + 4242
	var transforms: Array[Transform3D] = []
	var step_m: float = 15.0
	var spacing_i: int = maxi(1, int(round(step_m / ds)))
	for i in range(0, n, spacing_i):
		for sd in [-1, 1]:
			if rng.randf() > density * 0.85 + 0.1:
				continue
			var s: float = float(i) * ds
			var is_pit_side: bool = sd == int(track.pit.side_sign)
			if is_pit_side and _in_pit_span(track, s):
				continue
			if not is_pit_side and rng.randf() > 0.45 + 0.4 * density:
				continue
			var wall_lat: float = track.wall_limit_at(s, sd)
			var lat: float = (wall_lat + 9.0 + rng.randf_range(0.0, 26.0)) * float(sd)
			var p: Vector3 = track.pos[i] + track.right[i] * lat + Vector3.UP * (-1.6)
			var sc: float = rng.randf_range(0.85, 1.7)
			var yaw: float = rng.randf_range(0.0, TAU)
			transforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * rng.randf_range(0.9, 1.25), sc)), p))
	mm.instance_count = transforms.size()
	for k in transforms.size():
		mm.set_instance_transform(k, transforms[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Trees"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = float(env.get("view_distance_m", 800.0)) + 220.0
	return mmi
