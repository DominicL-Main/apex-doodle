class_name TouchControls
extends Control
## Two-thumb touch controls: absolute steering slider (left), vertical analog throttle
## pedal (right), brake pedal and ERS hold button. Also supports tilt and button modes,
## a left-handed mirror, keyboard input for desktop testing, and draws its own pads.

var steer_mode: String = "touch"
var left_handed: bool = false
var steer_sensitivity: float = 1.0
var tilt_sensitivity: float = 1.0
var invert_tilt: bool = false
var auto_throttle: bool = false
var tilt := TiltSteering.new()

var steer: float = 0.0
var throttle: float = 0.0
var brake: float = 0.0
var ers: bool = false

var _steer_t: float = 0.0
var _throttle_t: float = 0.0
var _brake_t: float = 0.0
var _steer_finger: int = -1
var _throttle_finger: int = -1
var _brake_finger: int = -1
var _ers_finger: int = -1
var _detent: int = 0
var _t: float = 0.0
var _enabled: bool = true
var _kb_steer: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	set_process(true)


func configure(settings: Dictionary) -> void:
	steer_mode = str(settings.get("steering_mode", "touch"))
	if steer_mode not in ["touch", "tilt", "buttons"]:
		steer_mode = "touch"
	left_handed = bool(settings.get("left_handed", false))
	steer_sensitivity = clampf(float(settings.get("steer_sensitivity", 1.0)), 0.5, 2.0)
	tilt_sensitivity = clampf(float(settings.get("tilt_sensitivity", 1.0)), 0.4, 2.0)
	invert_tilt = bool(settings.get("invert_tilt", false))
	auto_throttle = bool(settings.get("auto_throttle", false))
	tilt.calibrate()
	reset()


func reset() -> void:
	_steer_finger = -1
	_throttle_finger = -1
	_brake_finger = -1
	_ers_finger = -1
	_steer_t = 0.0
	_throttle_t = 0.0
	_brake_t = 0.0
	steer = 0.0
	throttle = 0.0
	brake = 0.0
	ers = false
	_detent = 0
	_kb_steer = 0.0


func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	if not enabled:
		reset()


# ------------------------------------------------------------------ layout
func _mx(x: float) -> float:
	return size.x - x if left_handed else x


func _rect(l: float, t: float, r: float, b: float) -> Rect2:
	# Coordinates given in right-handed layout space (x from left).
	var x0: float = _mx(l)
	var x1: float = _mx(r)
	return Rect2(minf(x0, x1), t, absf(x1 - x0), b - t)


func _steer_pad() -> Rect2:
	return _rect(22, size.y * 0.56, size.x * 0.47, size.y - 18)


func _btn_left_rect() -> Rect2:
	return _rect(36, size.y - 250, 220, size.y - 66)


func _btn_right_rect() -> Rect2:
	return _rect(244, size.y - 250, 428, size.y - 66)


func _throttle_rect() -> Rect2:
	return _rect(size.x * 0.805, size.y * 0.31, size.x - 14, size.y - 16)


func _brake_rect() -> Rect2:
	return _rect(size.x * 0.63, size.y * 0.62, size.x * 0.79, size.y - 16)


func _ers_rect() -> Rect2:
	return _rect(size.x * 0.655, size.y * 0.44, size.x * 0.765, size.y * 0.60)


# ------------------------------------------------------------------ input
func _gui_input(event: InputEvent) -> void:
	if not _enabled:
		return
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		_handle_touch(st.index, st.position, st.pressed)
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		_handle_drag(sd.index, sd.position)


func _handle_touch(index: int, screen_pos: Vector2, pressed: bool) -> void:
	if not pressed:
		if index == _steer_finger:
			_steer_finger = -1
			_set_steer_target(0.0)
		if index == _throttle_finger:
			_throttle_finger = -1
			_throttle_t = 0.0
		if index == _brake_finger:
			_brake_finger = -1
			_brake_t = 0.0
		if index == _ers_finger:
			_ers_finger = -1
		return
	if screen_pos.y < 66.0:
		return  # top bar belongs to HUD buttons
	if _ers_rect().has_point(screen_pos):
		_ers_finger = index
		return
	if _brake_rect().has_point(screen_pos):
		_brake_finger = index
		_brake_t = 1.0
		return
	if _throttle_rect().has_point(screen_pos):
		_throttle_finger = index
		_update_throttle(screen_pos.y)
		return
	if steer_mode == "touch":
		if _steer_pad().grow(30.0).has_point(screen_pos):
			_steer_finger = index
			_update_steer(screen_pos.x)
	elif steer_mode == "buttons":
		if _btn_left_rect().has_point(screen_pos):
			_steer_finger = index
			_set_steer_target(-1.0)
		elif _btn_right_rect().has_point(screen_pos):
			_steer_finger = index
			_set_steer_target(1.0)


func _handle_drag(index: int, screen_pos: Vector2) -> void:
	if index == _throttle_finger:
		_update_throttle(screen_pos.y)
	elif index == _steer_finger and steer_mode == "touch":
		_update_steer(screen_pos.x)


func _update_throttle(y: float) -> void:
	var r: Rect2 = _throttle_rect()
	var top: float = r.position.y + r.size.y * 0.06
	var bottom: float = r.end.y - 10.0
	_throttle_t = clampf((bottom - y) / maxf(bottom - top, 1.0), 0.0, 1.0)


func _update_steer(x: float) -> void:
	var pad: Rect2 = _steer_pad()
	var cx: float = pad.position.x + pad.size.x * 0.5
	var travel: float = maxf(pad.size.x * 0.44 * steer_sensitivity, 1.0)
	_set_steer_target(clampf((x - cx) / travel, -1.0, 1.0))


func _set_steer_target(v: float) -> void:
	# Layout is mirrored for left-handed players, so invert the sign to keep
	# "move thumb toward the screen edge on that side" = turn that way.
	_steer_t = v


# ------------------------------------------------------------------ sampling
func sample(dt: float) -> DriverInput:
	_t += dt
	if not _enabled:
		return DriverInput.new()
	var kb_left: bool = Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
	var kb_right: bool = Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	var kb_thr: bool = Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
	var kb_brk: bool = Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	var kb_ers: bool = Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_E)
	var target_steer: float = _steer_t
	if steer_mode == "tilt":
		var t_steer: float = tilt.read(dt, tilt_sensitivity, invert_tilt, 0.0)
		if absf(t_steer) > 0.001:
			target_steer = t_steer
		else:
			target_steer = 0.0
	if kb_left or kb_right:
		_kb_steer = (1.0 if kb_right else 0.0) - (1.0 if kb_left else 0.0)
		target_steer = _kb_steer
	elif absf(_kb_steer) > 0.01:
		_kb_steer = 0.0
		target_steer = 0.0
		_steer_t = 0.0
	var target_thr: float = _throttle_t
	var target_brk: float = 1.0 if _brake_finger >= 0 else 0.0
	if kb_thr:
		target_thr = 1.0
	if kb_brk:
		target_brk = 1.0
		target_thr = 0.0
	if auto_throttle:
		target_thr = 0.0 if target_brk > 0.5 else 1.0
		if kb_thr:
			target_thr = 1.0
	# Smoothed analog outputs. Throttle rises smoothly and releases on a short curve.
	var thr_rate: float = 7.5 if target_thr > throttle else 11.0
	throttle = lerpf(throttle, target_thr, clampf(dt * thr_rate, 0.0, 1.0))
	if throttle < 0.004:
		throttle = 0.0
	var brk_rate: float = 18.0 if target_brk > brake else 14.0
	brake = lerpf(brake, target_brk, clampf(dt * brk_rate, 0.0, 1.0))
	if brake < 0.004:
		brake = 0.0
	var steer_rate: float = 13.0 if steer_mode == "touch" else 9.0
	if absf(target_steer) < 0.01 and absf(steer) > 0.01:
		steer_rate = 10.0
	steer = lerpf(steer, clampf(target_steer, -1.0, 1.0), clampf(dt * steer_rate, 0.0, 1.0))
	if absf(steer) < 0.004 and absf(target_steer) < 0.01:
		steer = 0.0
	ers = _ers_finger >= 0 or kb_ers
	# Haptic detents at 25 / 50 / 75 / 100 percent throttle.
	var detent: int = int(throttle * 4.0 + 0.03)
	if detent != _detent:
		if detent > _detent and App.audio != null:
			App.audio.call("pulse", 7)
		_detent = detent
	var out := DriverInput.new()
	out.steer = steer
	out.throttle = throttle
	out.brake = brake
	out.ers = ers
	return out


# ------------------------------------------------------------------ drawing
func _process(delta: float) -> void:
	if is_visible_in_tree():
		_t += delta * 0.0
		queue_redraw()


func _draw() -> void:
	var f: Font = UIKit.font()
	var w: float = size.x
	var h: float = size.y
	# ---- Throttle pedal
	var tr: Rect2 = _throttle_rect()
	_draw_pad(tr, Color(0.2, 0.85, 0.5), throttle, true, "GAS", f)
	# fill from bottom
	if throttle > 0.01:
		var fh: float = tr.size.y * throttle * 0.94
		draw_rect(Rect2(tr.position.x + 5, tr.end.y - 5 - fh, tr.size.x - 10, fh), Color(0.25, 0.9, 0.5, 0.34))
	# thumb marker line at current throttle level
	var fy: float = tr.end.y - 10.0 - (tr.size.y * 0.94 - 5.0) * throttle
	draw_line(Vector2(tr.position.x + 8, fy), Vector2(tr.end.x - 8, fy), Color(0.75, 1.0, 0.85, 0.85), 4.0, true)
	# ---- Brake pedal
	var br: Rect2 = _brake_rect()
	_draw_pad(br, Color(1.0, 0.28, 0.34), brake, false, "BRAKE", f)
	if brake > 0.01:
		draw_rect(Rect2(br.position.x + 5, br.position.y + 5, br.size.x - 10, (br.size.y - 10) * brake), Color(1.0, 0.28, 0.34, 0.42))
	# ---- ERS button
	var er: Rect2 = _ers_rect()
	_draw_pad(er, Color(1.0, 0.8, 0.25), 1.0 if ers else 0.0, false, "ERS", f)
	if ers:
		draw_rect(Rect2(er.position.x + 5, er.position.y + 5, er.size.x - 10, er.size.y - 10), Color(1.0, 0.8, 0.25, 0.35))
	# ---- Steering
	if steer_mode == "touch":
		var pr: Rect2 = _steer_pad()
		draw_rect(pr, Color(0.05, 0.06, 0.16, 0.34))
		draw_rect(pr, Color(1, 1, 1, 0.3), false, 3.0)
		var cx: float = pr.position.x + pr.size.x * 0.5
		var cy: float = pr.position.y + pr.size.y * 0.5
		var half_w: float = pr.size.x * 0.42
		# rail
		draw_line(Vector2(cx - half_w, cy), Vector2(cx + half_w, cy), Color(1, 1, 1, 0.35), 8.0, true)
		draw_line(Vector2(cx, cy - 16), Vector2(cx, cy + 16), Color(1, 1, 1, 0.35), 3.0, true)
		var kx: float = cx + clampf(steer, -1.0, 1.0) * half_w
		for k in [-1.0, -0.5, 0.5, 1.0]:
			var tx: float = cx + k * half_w
			draw_line(Vector2(tx, cy - 6), Vector2(tx, cy + 6), Color(1, 1, 1, 0.25), 2.0)
		draw_circle(Vector2(kx, cy), 30.0, Color(0.06, 0.07, 0.18, 0.9))
		draw_circle(Vector2(kx, cy), 25.0, Color(0.14, 0.34, 1.0) if absf(steer) > 0.05 else Color(0.45, 0.52, 0.78))
		draw_arc(Vector2(kx, cy), 25.0, 0.0, TAU, 24, Color(1, 1, 1, 0.7), 3.0, true)
		draw_string(f, Vector2(pr.position.x + 14, pr.position.y + 26), "STEER", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.55))
	elif steer_mode == "buttons":
		_draw_arrow_btn(_btn_left_rect(), true, steer < -0.1, f)
		_draw_arrow_btn(_btn_right_rect(), false, steer > 0.1, f)
	elif steer_mode == "tilt":
		draw_string(f, Vector2(w * 0.08, h - 40.0), "TILT STEERING ACTIVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.45))


func _draw_pad(r: Rect2, accent: Color, fill_t: float, _vertical_level: bool, text: String, f: Font) -> void:
	var bg_alpha: float = 0.22 + 0.2 * fill_t
	draw_rect(r, Color(0.05, 0.06, 0.16, 0.42))
	draw_rect(r, Color(accent.r, accent.g, accent.b, 0.35 + 0.45 * fill_t), false, 4.0)
	var fs: int = 18
	var tw: float = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, Vector2(r.position.x + (r.size.x - tw) * 0.5, r.position.y + 28.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.78))
	var _u: float = bg_alpha


func _draw_arrow_btn(r: Rect2, left: bool, active: bool, f: Font) -> void:
	var col: Color = Color(0.3, 0.55, 1.0, 0.55) if active else Color(0.1, 0.12, 0.28, 0.5)
	draw_circle(r.get_center(), r.size.x * 0.42, col)
	draw_arc(r.get_center(), r.size.x * 0.42, 0.0, TAU, 32, Color(1, 1, 1, 0.6), 4.0, true)
	var c: Vector2 = r.get_center()
	var s: float = r.size.x * 0.16
	var tip: Vector2 = c + (Vector2(-s * 1.3, 0) if left else Vector2(s * 1.3, 0))
	var a: Vector2 = c + Vector2(s * 0.8, -s) * (-1.0 if left else 1.0)
	var b: Vector2 = c + Vector2(s * 0.8, s) * (-1.0 if left else 1.0)
	draw_colored_polygon(PackedVector2Array([tip, a, b]), Color(1, 1, 1, 0.9))
	var _unused: Font = f
