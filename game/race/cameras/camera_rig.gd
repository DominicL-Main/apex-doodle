class_name CameraRig
extends Node3D
## Chase / cockpit / top-down camera with speed-feel FOV, pull-back, shake and roll.

var cam: Camera3D
var camera_cfg: Dictionary = {}
var fov_cfg: Dictionary = {}
var vibe_cfg: Dictionary = {}
var mode: String = "chase"
var level: float = 1.0
var reduce_motion: bool = false
var _fov: float = 64.0
var _pos: Vector3 = Vector3.ZERO
var _look: Vector3 = Vector3.ZERO
var _roll: float = 0.0
var _pull: float = 0.0
var _initialized: bool = false
var _t: float = 0.0
var _shake_seed: float = 0.0


func _ready() -> void:
	cam = Camera3D.new()
	cam.name = "Camera3D"
	cam.near = 0.12
	cam.far = 1400.0
	cam.fov = 68.0
	cam.current = true
	add_child(cam)


func configure(speed_feel_cfg: Dictionary, p_mode: String, p_level: float, p_reduce_motion: bool) -> void:
	camera_cfg = speed_feel_cfg.get("camera", {})
	fov_cfg = speed_feel_cfg.get("fov", {})
	vibe_cfg = speed_feel_cfg.get("vibration", {})
	mode = p_mode if p_mode in ["chase", "cockpit", "top"] else "chase"
	level = p_level
	reduce_motion = p_reduce_motion
	_initialized = false


func cycle_mode() -> String:
	mode = "cockpit" if mode == "chase" else ("top" if mode == "cockpit" else "chase")
	_initialized = false
	return mode


func update(dt: float, snap: Dictionary, car_xform: Transform3D, _alpha: float) -> void:
	if cam == null or snap.is_empty():
		return
	_t += dt
	var speed_mps: float = float(snap.get("speed", 0.0))
	var speed_kmh: float = speed_mps * 3.6
	var start_kmh: float = float(fov_cfg.get("start_kmh", 100.0))
	var full_kmh: float = float(fov_cfg.get("full_kmh", 330.0))
	var speed_t: float = clampf((speed_kmh - start_kmh) / maxf(full_kmh - start_kmh, 1.0), 0.0, 1.0)
	var pos2: Vector2 = snap.get("pos", Vector2.ZERO)
	var p := Vector3(pos2.x, float(snap.get("height", 0.0)), pos2.y)
	var heading: float = float(snap.get("heading", 0.0))
	var fwd := Vector3(cos(heading), 0.0, sin(heading))
	var right := Vector3(-sin(heading), 0.0, cos(heading))
	var steer: float = float(snap.get("steer", 0.0))
	var accel_long: float = float(snap.get("accel_long", 0.0))
	var rumble: float = float(snap.get("rumble", 0.0))
	var on_kerb: bool = bool(snap.get("on_kerb", false))

	var target_fov: float = float(fov_cfg.get("min_deg", 62.0)) + (float(fov_cfg.get("max_deg", 88.0)) - float(fov_cfg.get("min_deg", 62.0))) * speed_t * level
	var cam_pos: Vector3 = _pos
	var look_at_pos: Vector3 = _look
	var roll_target: float = 0.0
	var near_clip: float = 0.12
	match mode:
		"chase":
			var chase_dist: float = float(camera_cfg.get("chase_distance", 5.6))
			var chase_height: float = float(camera_cfg.get("chase_height", 1.75))
			var accel_factor: float = clampf(accel_long / 16.0, -1.0, 1.0)
			var dist_target: float = chase_dist + float(camera_cfg.get("pullback_on_accel", 0.9)) * maxf(accel_factor, 0.0) - float(camera_cfg.get("pushin_on_brake", 1.1)) * maxf(-accel_factor, 0.0)
			var lag: float = maxf(0.02, float(camera_cfg.get("accel_lag", 0.18)))
			_pull = lerpf(_pull, dist_target, clampf(dt / lag, 0.0, 1.0)) if _initialized else dist_target
			cam_pos = p - fwd * _pull + Vector3.UP * chase_height
			var ahead: float = 3.2 + float(camera_cfg.get("chase_look_ahead", 0.2)) * speed_t * 10.0
			var look_lat: float = steer * float(camera_cfg.get("look_into_corner", 0.36)) * speed_t * 9.0 * level
			look_at_pos = p + fwd * ahead + right * look_lat + Vector3.UP * 1.0
			roll_target = -steer * float(camera_cfg.get("roll_into_corner", 0.045)) * (0.35 + 0.65 * speed_t) * level
		"cockpit":
			cam_pos = car_xform * Vector3(0.0, 1.24, -0.12)
			var dir: Vector3 = (car_xform.basis * Vector3(0.0, 0.04, -1.0)).normalized()
			look_at_pos = cam_pos + dir * 14.0 + right * steer * float(camera_cfg.get("look_into_corner", 0.36)) * 3.5 * level
			roll_target = -steer * float(camera_cfg.get("roll_into_corner", 0.045)) * 0.8 * level
			target_fov += float(camera_cfg.get("cockpit_fov_bonus", 4.0))
			near_clip = 0.08
		"top":
			var top_h: float = float(camera_cfg.get("topdown_height", 58.0))
			cam_pos = p - fwd * 9.0 + Vector3.UP * top_h
			look_at_pos = p + fwd * 5.0
			target_fov = 52.0 + 8.0 * speed_t * level
	if not _initialized:
		_pos = cam_pos
		_look = look_at_pos
		_fov = target_fov
		_initialized = true
	else:
		var follow: float = clampf(dt * 14.0, 0.0, 1.0)
		_pos = _pos.lerp(cam_pos, follow)
		_look = _look.lerp(look_at_pos, follow)
		_fov = lerpf(_fov, target_fov, clampf(dt * float(fov_cfg.get("smooth", 4.0)), 0.0, 1.0))
	_roll = lerpf(_roll, roll_target, clampf(dt * 8.0, 0.0, 1.0))
	cam.fov = _fov
	cam.near = near_clip
	cam.position = _pos
	if (_look - _pos).length_squared() > 0.0001:
		cam.look_at(_look, Vector3.UP)
	if absf(_roll) > 0.0002:
		cam.rotate_object_local(Vector3(0, 0, 1), _roll)
	# Kerb jolt
	if on_kerb and rumble > 0.05:
		var jolt: float = float(camera_cfg.get("kerb_jolt", 0.14)) * rumble * (0.35 if reduce_motion else 1.0)
		cam.position.y += sin(_t * 55.0) * jolt * 0.6
	# Speed shake
	if not reduce_motion and level > 0.0:
		var shake_start: float = float(camera_cfg.get("shake_start_kmh", 150.0))
		var shake_full: float = float(camera_cfg.get("shake_full_kmh", 330.0))
		var shake_t: float = clampf((speed_kmh - shake_start) / maxf(shake_full - shake_start, 1.0), 0.0, 1.0)
		if shake_t > 0.0:
			var amp: float = float(camera_cfg.get("shake_amplitude", 0.05)) * pow(shake_t, 1.5) * level
			var freq: float = float(camera_cfg.get("shake_frequency", 26.0))
			var sx: float = sin(_t * freq + 1.3) * amp
			var sy: float = sin(_t * freq * 1.37 + 4.1) * amp * 0.7
			cam.position += cam.global_transform.basis.x * sx + cam.global_transform.basis.y * sy
			var v_amp: float = float(vibe_cfg.get("amplitude", 0.012)) * clampf((speed_kmh - float(vibe_cfg.get("min_kmh", 120.0))) / maxf(float(vibe_cfg.get("max_kmh", 330.0)) - float(vibe_cfg.get("min_kmh", 120.0)), 1.0), 0.0, 1.0)
			cam.position += cam.global_transform.basis.y * sin(_t * float(vibe_cfg.get("frequency", 38.0))) * v_amp * 4.0
	var _unused: float = _shake_seed
