extends Node3D
## Procedural cartoon F1 car driven by snapshots. Node names follow the asset
## convention: body, wheel_FL, wheel_FR, wheel_RL, wheel_RR, cam_cockpit.

const WHEEL_RADIUS: float = 0.46

var entry: Dictionary = {}
var is_player: bool = false
var body: MeshInstance3D
var wheel_fl: MeshInstance3D
var wheel_fr: MeshInstance3D
var wheel_rl: MeshInstance3D
var wheel_rr: MeshInstance3D
var cam_cockpit: Marker3D
var shadow: MeshInstance3D
var flame: MeshInstance3D

var _has_cur: bool = false
var _prev_pos: Vector2 = Vector2.ZERO
var _cur_pos: Vector2 = Vector2.ZERO
var _prev_height: float = 0.0
var _cur_height: float = 0.0
var _prev_heading: float = 0.0
var _cur_heading: float = 0.0
var _prev_bank: float = 0.0
var _cur_bank: float = 0.0
var _prev_pitch: float = 0.0
var _cur_pitch: float = 0.0
var _spin: float = 0.0
var _t: float = 0.0
var _body_pitch: float = 0.0
var _body_roll: float = 0.0
var _blob_mat: ShaderMaterial
var _flame_mat: StandardMaterial3D
var _outline_body: ShaderMaterial


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	var cr: Vector3 = (b - a).cross(c - a)
	if cr.dot(n) > 0.0:
		var tmp: Vector3 = b
		b = c
		c = tmp
	st.set_normal(n)
	st.set_color(col)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_color(col)
	st.add_vertex(b)
	st.set_normal(n)
	st.set_color(col)
	st.add_vertex(c)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	_tri(st, a, b, c, n, col)
	_tri(st, a, c, d, n, col)


static func _box(st: SurfaceTool, center: Vector3, half: Vector3, col: Color) -> void:
	var hx: Vector3 = Vector3(half.x, 0, 0)
	var hy: Vector3 = Vector3(0, half.y, 0)
	var hz: Vector3 = Vector3(0, 0, half.z)
	_quad(st, center + hx + hy + hz, center + hx + hy - hz, center + hx - hy - hz, center + hx - hy + hz, Vector3.RIGHT, col)
	_quad(st, center - hx + hy + hz, center - hx + hy - hz, center - hx - hy - hz, center - hx - hy + hz, Vector3.LEFT, col)
	_quad(st, center + hy + hx + hz, center + hy + hx - hz, center + hy - hx - hz, center + hy - hx + hz, Vector3.UP, col)
	_quad(st, center - hy + hx + hz, center - hy + hx - hz, center - hy - hx - hz, center - hy - hx + hz, Vector3.DOWN, col)
	_quad(st, center + hz + hx + hy, center + hz + hx - hy, center + hz - hx - hy, center + hz - hx + hy, Vector3.BACK, col)
	_quad(st, center - hz + hx + hy, center - hz + hx - hy, center - hz - hx - hy, center - hz - hx + hy, Vector3.FORWARD, col)


static func _toon_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/toon.gdshader")
	m.set_shader_parameter("ambient_boost", 0.36)
	return m


static func _make_outline(width: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/outline.gdshader")
	m.set_shader_parameter("outline_width", width)
	return m


func setup(p_entry: Dictionary, style: Dictionary, quality: Dictionary) -> void:
	entry = p_entry
	is_player = bool(entry.get("is_player", false))
	var primary: Color = entry.get("primary_color", Color(1.0, 0.48, 0.1)) if entry.get("primary_color") is Color else Color.from_string(str(entry.get("primary_color", "#ff7a1a")), Color(1.0, 0.48, 0.1))
	var secondary: Color = entry.get("secondary_color", Color(0.12, 0.12, 0.2)) if entry.get("secondary_color") is Color else Color.from_string(str(entry.get("secondary_color", "#1d1d2b")), Color(0.12, 0.12, 0.2))
	var accent: Color = entry.get("accent_color", Color(0.95, 0.95, 0.92)) if entry.get("accent_color") is Color else Color.from_string(str(entry.get("accent_color", "#ffffff")), Color(0.95, 0.95, 0.92))
	var helmet: Color = Color.from_string(str(style.get("helmet", "#ff4d5a")), Color(1.0, 0.3, 0.35))
	var rim: Color = style.get("rim_color", Color(0.85, 0.86, 0.92))
	var sidewall: Color = style.get("sidewall", Color(0.08, 0.08, 0.14))
	var flame_col: Color = style.get("flame_color", Color(1.0, 0.55, 0.15))
	if bool(style.get("classic_car", false)):
		primary = Color(1.0, 0.8, 0.24)
		secondary = Color(0.36, 0.18, 0.1)
		accent = Color(0.98, 0.95, 0.85)
		rim = Color(0.96, 0.95, 0.9)
		sidewall = Color(0.34, 0.2, 0.12)
		helmet = Color(1.0, 0.82, 0.25)
	if style.has("accent"):
		accent = style["accent"]
	var dark := Color(0.06, 0.06, 0.12)
	var white := Color(0.96, 0.96, 0.94)

	# ---------------- body (single merged vertex-coloured mesh)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(0, 0.26, 0.05), Vector3(0.8, 0.07, 2.1), secondary.darkened(0.25))
	_box(st, Vector3(0, 0.5, -0.1), Vector3(0.48, 0.24, 1.7), primary)
	_box(st, Vector3(0, 0.46, -1.85), Vector3(0.26, 0.17, 0.72), primary)
	_box(st, Vector3(0, 0.42, -2.48), Vector3(0.14, 0.12, 0.16), secondary)
	_box(st, Vector3(0, 0.24, -2.32), Vector3(0.96, 0.045, 0.3), primary)
	_box(st, Vector3(-0.97, 0.34, -2.32), Vector3(0.045, 0.17, 0.34), secondary)
	_box(st, Vector3(0.97, 0.34, -2.32), Vector3(0.045, 0.17, 0.34), secondary)
	_box(st, Vector3(0, 0.34, -2.14), Vector3(0.9, 0.03, 0.18), secondary)
	_box(st, Vector3(-0.62, 0.5, 0.38), Vector3(0.24, 0.22, 0.95), primary)
	_box(st, Vector3(0.62, 0.5, 0.38), Vector3(0.24, 0.22, 0.95), primary)
	_box(st, Vector3(-0.62, 0.52, -0.6), Vector3(0.2, 0.16, 0.06), dark)
	_box(st, Vector3(0.62, 0.52, -0.6), Vector3(0.2, 0.16, 0.06), dark)
	_box(st, Vector3(-0.62, 0.725, 0.38), Vector3(0.25, 0.022, 0.9), accent)
	_box(st, Vector3(0.62, 0.725, 0.38), Vector3(0.25, 0.022, 0.9), accent)
	_box(st, Vector3(0, 0.82, 0.45), Vector3(0.26, 0.18, 1.05), primary)
	_box(st, Vector3(0, 1.0, -0.22), Vector3(0.16, 0.1, 0.16), dark)
	_box(st, Vector3(0, 1.06, 0.95), Vector3(0.03, 0.16, 0.55), secondary)
	_box(st, Vector3(0, 0.8, -0.35), Vector3(0.3, 0.05, 0.42), dark)
	_box(st, Vector3(0, 0.92, -0.32), Vector3(0.19, 0.15, 0.19), helmet)
	_box(st, Vector3(0, 0.94, -0.5), Vector3(0.15, 0.05, 0.04), dark)
	_box(st, Vector3(0, 1.06, -0.74), Vector3(0.3, 0.035, 0.05), dark)
	_box(st, Vector3(-0.3, 1.0, -0.4), Vector3(0.035, 0.035, 0.35), dark)
	_box(st, Vector3(0.3, 1.0, -0.4), Vector3(0.035, 0.035, 0.35), dark)
	_box(st, Vector3(-0.74, 0.94, 1.9), Vector3(0.045, 0.3, 0.38), secondary)
	_box(st, Vector3(0.74, 0.94, 1.9), Vector3(0.045, 0.3, 0.38), secondary)
	_box(st, Vector3(0, 1.1, 1.9), Vector3(0.78, 0.045, 0.32), secondary)
	_box(st, Vector3(0, 1.22, 1.98), Vector3(0.78, 0.035, 0.18), accent)
	_box(st, Vector3(0, 0.42, 2.1), Vector3(0.28, 0.16, 0.32), dark)
	_box(st, Vector3(0, 0.9, 0.2), Vector3(0.05, 0.05, 0.14), white)
	var body_mesh: ArrayMesh = st.commit()
	var body_mat := _toon_material()
	_outline_body = _make_outline(0.028)
	body_mat.next_pass = _outline_body
	body_mesh.surface_set_material(0, body_mat)
	body = MeshInstance3D.new()
	body.name = "body"
	body.mesh = body_mesh
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if str(quality.get("shadows", "blob")) != "blob" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body)

	# ---------------- wheels
	var wheel_mesh: ArrayMesh = _build_wheel_mesh(rim, sidewall)
	var wheel_mat := _toon_material()
	wheel_mat.next_pass = _make_outline(0.022)
	wheel_mesh.surface_set_material(0, wheel_mat)
	wheel_fl = _make_wheel("wheel_FL", wheel_mesh, Vector3(-0.88, WHEEL_RADIUS, -1.62), body.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	wheel_fr = _make_wheel("wheel_FR", wheel_mesh, Vector3(0.88, WHEEL_RADIUS, -1.62), body.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	wheel_rl = _make_wheel("wheel_RL", wheel_mesh, Vector3(-0.94, WHEEL_RADIUS + 0.04, 1.55), body.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	wheel_rr = _make_wheel("wheel_RR", wheel_mesh, Vector3(0.94, WHEEL_RADIUS + 0.04, 1.55), body.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	cam_cockpit = Marker3D.new()
	cam_cockpit.name = "cam_cockpit"
	cam_cockpit.position = Vector3(0, 1.2, -0.15)
	add_child(cam_cockpit)

	# ---------------- blob shadow
	shadow = MeshInstance3D.new()
	shadow.name = "shadow"
	var quad := QuadMesh.new()
	quad.size = Vector2(2.7, 5.4)
	shadow.mesh = quad
	shadow.rotation_degrees = Vector3(-90, 0, 0)
	shadow.position = Vector3(0, 0.035, 0.05)
	_blob_mat = ShaderMaterial.new()
	_blob_mat.shader = load("res://shaders/blob_shadow.gdshader")
	shadow.material_override = _blob_mat
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)

	# ---------------- exhaust flame (ERS / shifts)
	flame = MeshInstance3D.new()
	flame.name = "flame"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.13
	cone.height = 0.85
	cone.radial_segments = 6
	cone.rings = 1
	flame.mesh = cone
	_flame_mat = StandardMaterial3D.new()
	_flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flame_mat.albedo_color = flame_col
	flame.material_override = _flame_mat
	flame.rotation_degrees = Vector3(90, 0, 0)
	flame.position = Vector3(0, 0.66, 2.72)
	flame.visible = false
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flame)


func _make_wheel(node_name: String, mesh: ArrayMesh, pos: Vector3, cast: bool) -> MeshInstance3D:
	var w := MeshInstance3D.new()
	w.name = node_name
	w.mesh = mesh
	w.position = pos
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(w)
	return w


static func _build_wheel_mesh(rim_col: Color, sidewall_col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 16
	var r_tread: float = WHEEL_RADIUS
	var half_w: float = 0.22
	var tyre_col := Color(0.075, 0.075, 0.12)
	var rim_in: float = 0.26
	# Tread
	for k in segs:
		var a0: float = TAU * float(k) / float(segs)
		var a1: float = TAU * float(k + 1) / float(segs)
		var n0 := Vector3(0, cos(a0), sin(a0))
		var n1 := Vector3(0, cos(a1), sin(a1))
		var p00: Vector3 = Vector3(-half_w, cos(a0) * r_tread, sin(a0) * r_tread)
		var p01: Vector3 = Vector3(half_w, cos(a0) * r_tread, sin(a0) * r_tread)
		var p10: Vector3 = Vector3(-half_w, cos(a1) * r_tread, sin(a1) * r_tread)
		var p11: Vector3 = Vector3(half_w, cos(a1) * r_tread, sin(a1) * r_tread)
		var nm: Vector3 = (n0 + n1).normalized()
		# Two triangles with smooth-ish normals
		var cr: Vector3 = (p10 - p00).cross(p11 - p00)
		if cr.dot(nm) > 0.0:
			_wheel_tri(st, p00, nm, p11, nm, p10, nm, tyre_col)
			_wheel_tri(st, p00, nm, p01, nm, p11, nm, tyre_col)
		else:
			_wheel_tri(st, p00, nm, p10, nm, p11, nm, tyre_col)
			_wheel_tri(st, p00, nm, p11, nm, p01, nm, tyre_col)
	# Side discs (both sides): outer ring sidewall colour, then rim colour, then hub
	for side_sign in [-1.0, 1.0]:
		var x: float = half_w * side_sign
		var n := Vector3(side_sign, 0, 0)
		for ring in [[r_tread * 0.97, sidewall_col, 0.0], [r_tread * 0.62, rim_col, 0.012], [rim_in * 0.55, rim_col.darkened(0.35), 0.02]]:
			var rad: float = float(ring[0])
			var col: Color = ring[1]
			var off: float = float(ring[2]) * side_sign
			for k in segs:
				var a0: float = TAU * float(k) / float(segs)
				var a1: float = TAU * float(k + 1) / float(segs)
				var c: Vector3 = Vector3(x + off, 0, 0)
				var q0: Vector3 = Vector3(x + off, cos(a0) * rad, sin(a0) * rad)
				var q1: Vector3 = Vector3(x + off, cos(a1) * rad, sin(a1) * rad)
				var cr2: Vector3 = (q0 - c).cross(q1 - c)
				if cr2.dot(n) > 0.0:
					_wheel_tri(st, c, n, q1, n, q0, n, col)
				else:
					_wheel_tri(st, c, n, q0, n, q1, n, col)
	var mesh: ArrayMesh = st.commit()
	return mesh


static func _wheel_tri(st: SurfaceTool, a: Vector3, na: Vector3, b: Vector3, nb: Vector3, c: Vector3, nc: Vector3, col: Color) -> void:
	st.set_normal(na)
	st.set_color(col)
	st.add_vertex(a)
	st.set_normal(nb)
	st.set_color(col)
	st.add_vertex(b)
	st.set_normal(nc)
	st.set_color(col)
	st.add_vertex(c)


func push_snapshot(snap: Dictionary) -> void:
	if snap.is_empty():
		return
	var pos_v: Vector2 = snap.get("pos", Vector2.ZERO)
	if not _has_cur:
		_cur_pos = pos_v
		_cur_height = float(snap.get("height", 0.0))
		_cur_heading = float(snap.get("heading", 0.0))
		_cur_bank = float(snap.get("bank", 0.0))
		_cur_pitch = float(snap.get("slope_pitch", 0.0))
		_has_cur = true
	_prev_pos = _cur_pos
	_prev_height = _cur_height
	_prev_heading = _cur_heading
	_prev_bank = _cur_bank
	_prev_pitch = _cur_pitch
	_cur_pos = pos_v
	_cur_height = float(snap.get("height", 0.0))
	_cur_heading = float(snap.get("heading", 0.0))
	_cur_bank = float(snap.get("bank", 0.0))
	_cur_pitch = float(snap.get("slope_pitch", 0.0))
	# Snap directly on large jumps (teleports from marshal recovery or pit box).
	if _prev_pos.distance_to(_cur_pos) > 12.0:
		_prev_pos = _cur_pos
		_prev_height = _cur_height
		_prev_heading = _cur_heading


func render(alpha: float, dt: float, snap: Dictionary) -> void:
	if not _has_cur or not _is_visible():
		return
	_t += dt
	var p2: Vector2 = _prev_pos.lerp(_cur_pos, alpha)
	var h: float = lerpf(_prev_height, _cur_height, alpha)
	var heading: float = lerp_angle(_prev_heading, _cur_heading, alpha)
	var bank_v: float = lerpf(_prev_bank, _cur_bank, alpha)
	var pitch_v: float = lerpf(_prev_pitch, _cur_pitch, alpha)
	var yaw: float = heading - PI * 0.5
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch_v) * Basis(Vector3(0, 0, 1), -bank_v * 0.55)
	transform = Transform3D(basis, Vector3(p2.x, h + 0.02, p2.y))

	var speed: float = float(snap.get("speed", 0.0))
	var v_long: float = float(snap.get("v_long", 0.0))
	var steer: float = float(snap.get("steer", 0.0))
	var throttle: float = float(snap.get("throttle", 0.0))
	var brake: float = float(snap.get("brake", 0.0))
	var accel_long: float = float(snap.get("accel_long", 0.0))
	var accel_lat: float = float(snap.get("accel_lat", 0.0))
	var rumble: float = float(snap.get("rumble", 0.0))
	var on_kerb: bool = bool(snap.get("on_kerb", false))
	var wheelspin: float = float(snap.get("wheelspin", 0.0))
	var ers_active: bool = bool(snap.get("ers_active", false))
	var in_pit_stop: bool = bool(snap.get("pit_stop_active", false))

	# Wheel spin and steering
	_spin -= (v_long + wheelspin * 18.0) / WHEEL_RADIUS * dt
	if in_pit_stop:
		_spin = 0.0
	var wheel_yaw: float = -steer * 0.46
	wheel_fl.basis = Basis(Vector3.UP, wheel_yaw) * Basis(Vector3.RIGHT, _spin)
	wheel_fr.basis = Basis(Vector3.UP, wheel_yaw) * Basis(Vector3.RIGHT, _spin)
	wheel_rl.basis = Basis(Vector3.RIGHT, _spin)
	wheel_rr.basis = Basis(Vector3.RIGHT, _spin)

	# Body pitch, roll, squash & stretch, and kerb bounce
	var target_pitch: float = clampf(accel_long / 62.0, -0.085, 0.085)
	var target_roll: float = clampf(accel_lat / 48.0, -0.095, 0.095)
	_body_pitch = lerpf(_body_pitch, target_pitch, clampf(dt * 9.0, 0.0, 1.0))
	_body_roll = lerpf(_body_roll, target_roll, clampf(dt * 9.0, 0.0, 1.0))
	var bob: float = sin(_t * 52.0) * 0.022 * rumble * (1.0 if on_kerb else 0.35)
	var speed_vib: float = sin(_t * 34.0) * 0.004 * clampf(speed / 70.0, 0.0, 1.0)
	body.position = Vector3(0, bob + speed_vib, 0)
	body.rotation = Vector3(_body_pitch, 0, _body_roll)
	var sq: float = 1.0 - 0.045 * brake + 0.02 * throttle
	var st_: float = 1.0 + 0.07 * brake - 0.03 * throttle
	body.scale = Vector3(1.0 + 0.03 * brake, sq, st_)
	cam_cockpit.position = Vector3(0, 1.2 + bob * 0.6, -0.15)

	# Exhaust flame
	var show_flame: bool = ers_active and speed > 4.0 and not in_pit_stop
	flame.visible = show_flame
	if show_flame:
		var fk: float = 0.75 + 0.35 * absf(sin(_t * 41.0))
		flame.scale = Vector3(1.0, fk * (0.9 + 0.25 * throttle), 1.0)
	wheelspin = wheelspin


func _is_visible() -> bool:
	return is_visible_in_tree()
