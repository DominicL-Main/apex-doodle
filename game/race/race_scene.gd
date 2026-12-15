extends Node3D
## Race scene: builds the 3D world, runs the deterministic RaceSession at a fixed
## 60 Hz step, feeds player input from TouchControls, interpolates car views,
## updates camera / speed effects / HUD / audio and sends the payload to App.

const DT: float = 1.0 / 60.0
const CAR_VIEW_SCENE: PackedScene = preload("res://game/race/car_view.tscn")

var spec: Dictionary = {}
var session: RaceSession
var track: TrackModel
var config: Dictionary = {}
var player_id: String = "__player__"
var player_car: CarState
var payload_mode: String = "quick"
var race_mode: String = "race"
var is_career: bool = false
var aids: Dictionary = {}

var views: Dictionary = {}
var _snap_by_id: Dictionary = {}
var rig: CameraRig
var hud: RaceHud
var fx: SpeedEffects
var env_node: WorldEnvironment
var sun: DirectionalLight3D
var world_env: Environment
var track_root: Node3D
var _light_mats: Array = []
var _tunnel_spans: Array = []
var _start_lights_present: bool = false

var accum: float = 0.0
var _is_paused: bool = false
var _is_finishing: bool = false
var _result_sent: bool = false
var _finish_delay: float = 0.0
var _go_flash: float = 0.0
var _pit_request_queued: bool = false
var _pit_compound_queued: String = "medium"
var _prev_laps_done: int = 0
var _prev_phase: String = "grid"
var _prev_warnings: int = 0
var _tunnel_t: float = 0.0
var _base_sun_energy: float = 1.0
var _base_amb_energy: float = 0.6
var _last_light_sig: String = ""
var _last_player_gear: int = 1
var _haptic_cd: float = 0.0

# Adaptive quality (runtime only; the saved preset is restored after the race)
var _adaptive_index: int = 1
var _adaptive_base_index: int = 1
var _adaptive_initialized: bool = false
var _frame_ms: float = 0.0
var _slow_time: float = 0.0
var _fast_time: float = 0.0

# Telemetry
var _tel_top_kmh: float = 0.0
var _tel_speed_sum: float = 0.0
var _tel_time: float = 0.0
var _tel_throttle_time: float = 0.0
var _tel_brake_time: float = 0.0
var _tel_active: bool = false
var _records_cache: Dictionary = {}


func configure(p_spec: Dictionary) -> void:
	spec = p_spec
	payload_mode = str(spec.get("mode", "quick"))
	is_career = payload_mode == "career"
	race_mode = "time_trial" if payload_mode == "time_trial" else "race"
	player_id = str(spec.get("player_id", "__player__"))
	config = spec.get("config", {})
	track = App.get_track(str(spec.get("track_id", "sunny_side")))
	if track == null:
		push_error("RaceScene: unknown track")
		return
	session = RaceSession.new(config, track, spec.get("grid", []), int(spec.get("seed", 1)))
	player_car = session.player_car()
	if is_career and App.career != null:
		aids = CareerEngine.aid_flags(App.career)
	var quality: Dictionary = App.preset()
	var settings: Dictionary = App.settings
	var feel_mult: float = float(App.speed_feel_cfg.get("speed_feel_multiplier", 1.0))
	var q_order: Array = ["low", "medium", "high"]
	_adaptive_base_index = maxi(0, q_order.find(str(settings.get("quality", "medium"))))
	_adaptive_index = _adaptive_base_index
	_adaptive_initialized = false
	_slow_time = 0.0
	_fast_time = 0.0
	_last_player_gear = 1
	_haptic_cd = 0.0

	# ---- World
	_build_environment(quality)
	track_root = TrackMeshBuilder.build(track, track.environment, quality)
	add_child(track_root)
	_tunnel_spans = track_root.get_meta("tunnel_spans", [])
	_setup_start_lights()

	# ---- Car views
	var style: Dictionary = _player_style(quality)
	for car_obj in session.cars:
		var car: CarState = car_obj
		var entry: Dictionary = {
			"is_player": car.is_player, "primary_color": car.primary_color, "secondary_color": car.secondary_color,
			"accent_color": car.accent_color, "number": car.number, "name": car.name, "team_id": car.team_id,
		}
		var v: Node3D = CAR_VIEW_SCENE.instantiate()
		add_child(v)
		var cstyle: Dictionary = style if car.is_player else {"helmet": "#ff4d5a"}
		v.call("setup", entry, cstyle, quality)
		views[car.id] = v
	for cs_obj in session.snapshot.get("cars", []):
		var cs: Dictionary = cs_obj
		var cid: String = str(cs.get("id", ""))
		_snap_by_id[cid] = cs
		if views.has(cid):
			views[cid].call("push_snapshot", cs)
			views[cid].call("render", 0.0, 0.0, cs)

	# ---- Camera + speed effects
	var reduce_motion: bool = bool(settings.get("reduce_motion", false))
	var fx_level: float = _effects_level(quality, settings)
	rig = CameraRig.new()
	rig.name = "CameraRig"
	add_child(rig)
	rig.configure(App.speed_feel_cfg, str(settings.get("camera_mode", "chase")), feel_mult, reduce_motion)
	fx = SpeedEffects.new()
	fx.name = "SpeedEffects"
	add_child(fx)
	fx.configure(App.speed_feel_cfg, fx_level * feel_mult, reduce_motion)

	# ---- HUD + touch controls
	hud = RaceHud.new()
	hud.name = "RaceHud"
	hud.set_meta("race", self)
	hud.configure({
		"track": track, "settings": settings, "aids": aids, "tyres_cfg": App.tyres_cfg,
		"car_cfg": App.car_cfg, "player_id": player_id, "mode": "time_trial" if race_mode == "time_trial" else "race",
		"laps_total": session.total_laps, "pit_limit_kph": float(track.pit.get("limit_kph", 60.0)),
	})
	add_child(hud)
	hud.restart_requested.connect(_on_restart)
	hud.quit_requested.connect(_on_quit)

	_prev_phase = session.phase
	_prev_laps_done = 0
	_tel_active = false
	_last_light_sig = ""
	if App.audio != null:
		App.audio.call("set_menu_mode", false)
		App.audio.call("set_race_active", true)


# ------------------------------------------------------------------ setup helpers
func _build_environment(_quality: Dictionary) -> void:
	var tenv: Dictionary = track.environment
	var night: bool = bool(spec.get("night", false))
	var top: Color = Color.from_string(str(tenv.get("sky_top", "#2f7dff")), Color(0.2, 0.5, 1.0))
	var hor: Color = Color.from_string(str(tenv.get("sky_horizon", "#c8ecff")), Color(0.8, 0.9, 1.0))
	var sun_e: float = float(tenv.get("sun_energy", 1.2))
	var amb_e: float = float(tenv.get("ambient_energy", 0.6))
	var fog_d: float = float(tenv.get("fog_density", 0.0012))
	var amb_col := Color(0.72, 0.8, 1.0)
	var sun_col := Color(1.0, 0.96, 0.88)
	if night:
		top = Color(0.02, 0.03, 0.1)
		hor = Color(0.09, 0.11, 0.28)
		sun_e *= 0.4
		amb_e *= 0.85
		fog_d *= 1.6
		amb_col = Color(0.42, 0.48, 0.8)
		sun_col = Color(0.6, 0.68, 1.0)
	_base_sun_energy = sun_e
	_base_amb_energy = amb_e
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = top
	sky_mat.sky_horizon_color = hor
	sky_mat.sky_curve = 0.12
	sky_mat.ground_bottom_color = Color(0.12, 0.16, 0.26)
	sky_mat.ground_horizon_color = hor
	sky.sky_material = sky_mat
	world_env = Environment.new()
	world_env.background_mode = Environment.BG_SKY
	world_env.sky = sky
	world_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world_env.ambient_light_color = amb_col
	world_env.ambient_light_energy = amb_e
	world_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_env.fog_enabled = true
	world_env.fog_light_color = hor
	world_env.fog_density = fog_d
	world_env.fog_sky_affect = 0.25
	world_env.adjustment_enabled = true
	world_env.adjustment_saturation = 1.12
	env_node = WorldEnvironment.new()
	env_node.name = "WorldEnvironment"
	env_node.environment = world_env
	add_child(env_node)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
	sun.light_energy = sun_e
	sun.light_color = sun_col
	var q: Dictionary = App.preset()
	var cascades: int = int(q.get("shadow_cascades", 1))
	if cascades >= 1 and str(q.get("shadows", "one_cascade")) != "blob":
		sun.shadow_enabled = true
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if cascades >= 2 else DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = float(q.get("shadow_distance_m", 80.0))
		sun.shadow_bias = 0.04
	add_child(sun)


func _setup_start_lights() -> void:
	if not track_root.has_meta("start_lights"):
		return
	var lights: Array = track_root.get_meta("start_lights")
	_start_lights_present = lights.size() > 0
	for lm_obj in lights:
		var lm: MeshInstance3D = lm_obj
		var base_mat: StandardMaterial3D = lm.material_override
		if base_mat != null:
			var m: StandardMaterial3D = base_mat.duplicate()
			lm.material_override = m
			_light_mats.append(m)


func _effects_level(quality: Dictionary, _settings: Dictionary) -> float:
	var lvl: float = App.speed_effects_level()
	if lvl <= 0.0:
		return 0.0
	var q_name: String = str(quality.get("speed_effects", "medium"))
	var q_level: Dictionary = {"low": 0.45, "medium": 0.75, "high": 1.0}
	return minf(lvl, float(q_level.get(q_name, 0.75)))


func _player_style(_quality: Dictionary) -> Dictionary:
	var style: Dictionary = {"helmet": "#ff4d5a"}
	if bool(spec.get("classic_car", false)):
		style["classic_car"] = true
		return style
	if is_career and App.career != null:
		var st: CareerState = App.career
		style["helmet"] = CareerEngine.cosmetic(st, "helmet_color", "#ff4d5a")
		var accent_hex: String = CareerEngine.cosmetic(st, "livery_accent", "")
		if accent_hex != "":
			style["accent"] = Color.from_string(accent_hex, Color(0.95, 0.95, 0.92))
		var rim_hex: String = CareerEngine.cosmetic(st, "rim_color", "")
		if rim_hex != "":
			style["rim_color"] = Color.from_string(rim_hex, Color(0.85, 0.86, 0.92))
		var side_hex: String = CareerEngine.cosmetic(st, "tyre_sidewall", "")
		if side_hex != "":
			style["sidewall"] = Color.from_string(side_hex, Color(0.08, 0.08, 0.14))
		var flame_hex: String = CareerEngine.cosmetic(st, "flame_color", "")
		if flame_hex != "":
			style["flame_color"] = Color.from_string(flame_hex, Color(1.0, 0.55, 0.15))
	return style


# ------------------------------------------------------------------ simulation
func _physics_process(delta: float) -> void:
	if session == null or _is_paused or _result_sent:
		return
	accum += delta
	var steps: int = 0
	while accum >= DT and steps < 5:
		accum -= DT
		steps += 1
		_sim_step()


func _sim_step() -> void:
	var inp := DriverInput.new()
	if hud != null and not _is_paused and session.phase != "finished":
		inp = hud.touch.sample(DT)
	if _pit_request_queued:
		inp.pit_request = true
		inp.pit_compound = _pit_compound_queued
		_pit_request_queued = false
	var inputs: Dictionary = {player_id: inp}
	session.step(inputs, DT)
	# Events
	for ev_obj in session.events_this_tick:
		var ev: StewardEvent = ev_obj
		_on_event(ev)
	# Snapshots into views
	for cs_obj in session.snapshot.get("cars", []):
		var cs: Dictionary = cs_obj
		var cid: String = str(cs.get("id", ""))
		_snap_by_id[cid] = cs
		if views.has(cid):
			views[cid].call("push_snapshot", cs)
	# Telemetry + lap detection
	if player_car != null:
		if session.phase == "racing" and not player_car.finished:
			_tel_active = true
			var kmh: float = player_car.speed * 3.6
			if kmh > _tel_top_kmh:
				_tel_top_kmh = kmh
			_tel_speed_sum += kmh * DT
			_tel_time += DT
			if player_car.throttle > 0.85:
				_tel_throttle_time += DT
			if player_car.brake > 0.1:
				_tel_brake_time += DT
		if player_car.laps_done > _prev_laps_done and not player_car.finished and session.phase == "racing":
			if player_car.laps_done == session.total_laps - 1:
				hud.show_big("FINAL LAP", UIKit.COL_YELLOW, 1.8)
				if App.audio != null:
					App.audio.call("sfx", "lap")
		_prev_laps_done = player_car.laps_done
		if session.phase == "racing" and player_car.warnings > _prev_warnings:
			if App.audio != null:
				App.audio.call("sfx", "beep", 0.8)
		_prev_warnings = player_car.warnings
	# Phase transitions
	var phase: String = session.phase
	if _prev_phase == "grid" and phase == "racing":
		_go_flash = 1.5
		hud.show_big("GO!", UIKit.COL_GREEN, 0.9)
		if App.audio != null:
			App.audio.call("sfx", "go")
	_prev_phase = phase
	if not _is_finishing and (session.player_finished() or session.phase == "finished"):
		_begin_finish()


func _on_event(ev: StewardEvent) -> void:
	if hud != null:
		hud.push_event(ev)
	if ev.car_id == player_id and ev.type == "lap" and ev.kind == "info" and ev.message.contains("DELETED"):
		if App.audio != null:
			App.audio.call("sfx", "penalty", 1.15)
	if ev.kind == "penalty" or ev.kind == "stop_go":
		if ev.car_id == player_id and not ev.message.contains("GRID DROP"):
			if App.audio != null:
				App.audio.call("sfx", "penalty")
				App.audio.call("pulse", 70)
	elif ev.car_id == player_id and ev.type == "collision" and App.audio != null:
		App.audio.call("pulse", 45)


func _begin_finish() -> void:
	_is_finishing = true
	_finish_delay = 2.4
	var pos: int = 1
	if player_car != null:
		pos = player_car.position
	for c_obj in session.classification:
		var c: Dictionary = c_obj
		if str(c.get("car_id", "")) == player_id:
			pos = int(c.get("position", pos))
			break
	if race_mode == "time_trial":
		hud.show_big("TIME TRIAL COMPLETE", UIKit.COL_YELLOW, 2.3)
	else:
		hud.show_big("FINISH!  P%d" % pos, UIKit.COL_YELLOW, 2.3)
		if App.audio != null:
			App.audio.call("sfx", "fanfare")


func _finish() -> void:
	_result_sent = true
	if session.phase != "finished":
		session.finish_race_fast()
	var events_out: Array = []
	for ev_obj in session.steward_events:
		var ev: StewardEvent = ev_obj
		events_out.append(ev.to_dict())
	var team_colors: Dictionary = {}
	for t_obj in App.teams_cfg.get("teams", []):
		var t: Dictionary = t_obj
		team_colors[str(t.get("id", ""))] = str(t.get("primary_color", "#ffffff"))
	if player_car != null:
		team_colors[player_car.team_id] = "#" + player_car.primary_color.to_html(false)
		var team_name: String = player_car.team_name
		var overtakes: int = player_car.overtakes
		var top_kmh: float = _tel_top_kmh
		var avg_kmh: float = _tel_speed_sum / maxf(_tel_time, 0.001)
		var thr_pct: float = 100.0 * _tel_throttle_time / maxf(_tel_time, 0.001)
		var brake_s: float = _tel_brake_time
		var pit_stops: int = player_car.pit_stop_count
		var payload: Dictionary = {
			"mode": payload_mode, "race_name": str(spec.get("race_name", track.name)), "track_id": track.id,
			"laps": session.total_laps, "difficulty": str(spec.get("difficulty", "pro")),
			"strictness": str(spec.get("strictness", "standard")), "setup": spec.get("setup", {}),
			"classification": session.classification.duplicate(true), "steward_events": events_out,
			"fastest_lap_id": session.fastest_lap_id, "fastest_lap_time": session.fastest_lap_time,
			"player_id": player_id, "player_overtakes": overtakes, "player_top_speed_kmh": top_kmh,
			"team_name": team_name, "team_colors": team_colors, "player_color": "#" + player_car.primary_color.to_html(false),
			"player_telemetry": {
				"top_speed_kmh": top_kmh, "avg_speed_kmh": avg_kmh, "full_throttle_pct": thr_pct,
				"brake_time_s": brake_s, "pit_stops": pit_stops,
			},
		}
		if App.audio != null:
			App.audio.call("set_race_active", false)
		App.apply_graphics()
		App.race_finished(payload)


# ------------------------------------------------------------------ per-frame visuals
func _process(delta: float) -> void:
	if session == null:
		return
	var alpha: float = clampf(accum / DT, 0.0, 1.0)
	for cid_obj in views.keys():
		var cid: String = str(cid_obj)
		var v: Node3D = views[cid]
		v.call("render", alpha, delta, _snap_by_id.get(cid, {}))
	var ps: Dictionary = _snap_by_id.get(player_id, {})
	if not ps.is_empty() and rig != null:
		var pxform: Transform3D = Transform3D.IDENTITY
		if views.has(player_id):
			pxform = (views[player_id] as Node3D).transform
		rig.update(delta, ps, pxform, alpha)
	var speed_kmh: float = float(ps.get("speed", 0.0)) * 3.6
	if fx != null:
		fx.update_speed(speed_kmh, delta)
	_update_tunnel(ps, delta)
	_update_start_lights(delta)
	if hud != null and not _result_sent and not session.snapshot.is_empty():
		hud.update_hud(session.snapshot, delta)
	if not ps.is_empty():
		_update_audio(ps, speed_kmh, delta)
		_update_haptics(ps, delta)
	_update_adaptive_quality(delta)
	if _is_finishing and not _result_sent:
		_finish_delay -= delta
		if _finish_delay <= 0.0:
			_finish()


func _update_tunnel(ps: Dictionary, delta: float) -> void:
	var target: float = 0.0
	if not ps.is_empty() and not _tunnel_spans.is_empty():
		var ss: float = track.wrap_s(float(ps.get("s", 0.0)))
		for sp_obj in _tunnel_spans:
			var sp: Array = sp_obj
			var a: float = track.wrap_s(float(sp[0]))
			var b: float = track.wrap_s(float(sp[1]))
			var inside: bool = (a <= b and ss >= a and ss <= b) or (a > b and (ss >= a or ss <= b))
			if inside:
				target = 1.0
				break
	_tunnel_t = lerpf(_tunnel_t, target, clampf(delta * 4.0, 0.0, 1.0))
	if world_env != null:
		world_env.ambient_light_energy = _base_amb_energy * (1.0 - 0.55 * _tunnel_t)
	if sun != null:
		sun.light_energy = _base_sun_energy * (1.0 - 0.65 * _tunnel_t)


func _update_start_lights(delta: float) -> void:
	if not _start_lights_present or _light_mats.is_empty():
		return
	if _go_flash > 0.0:
		_go_flash = maxf(0.0, _go_flash - delta)
	var phase: String = session.phase
	var lights_on: int = session.lights_on
	var green: bool = phase != "grid" and _go_flash > 0.0
	var sig: String = "%s|%d|%s" % [phase, lights_on, "g" if green else "x"]
	if sig == _last_light_sig:
		return
	_last_light_sig = sig
	var off_col := Color(0.16, 0.04, 0.06)
	var red_col := Color(1.0, 0.16, 0.22)
	var green_col := Color(0.2, 0.95, 0.45)
	for i in _light_mats.size():
		var m: StandardMaterial3D = _light_mats[i]
		if phase == "grid":
			m.albedo_color = red_col if i < lights_on else off_col
		elif green:
			m.albedo_color = green_col
		else:
			m.albedo_color = off_col
		m.emission_enabled = true
		m.emission = m.albedo_color
		m.emission_energy_multiplier = 1.4 if m.albedo_color != off_col else 0.0


func _update_audio(ps: Dictionary, speed_kmh: float, _delta: float) -> void:
	if App.audio == null:
		return
	var rpm: float = float(ps.get("rpm", 4200.0))
	var max_rpm: float = float(App.car_cfg.get("gearbox", {}).get("max_rpm", 12500.0))
	var load: float = clampf(float(ps.get("throttle", 0.0)) * 0.75 + (rpm / maxf(max_rpm, 1.0)) * 0.25, 0.0, 1.0)
	if not bool(ps.get("on_track", true)):
		load *= 0.6
	var speed_frac: float = clampf(speed_kmh / 340.0, 0.0, 1.0)
	var lat_slide: float = clampf((absf(float(ps.get("accel_lat", 0.0))) - 9.0) / 12.0, 0.0, 1.0) * clampf(1.0 - speed_kmh / 150.0, 0.0, 1.0)
	var squeal: float = clampf(lat_slide + float(ps.get("wheelspin", 0.0)) * 0.7, 0.0, 1.0)
	var kerb: float = float(ps.get("rumble", 0.0)) if bool(ps.get("on_kerb", false)) else 0.0
	App.audio.call("set_race_audio", rpm, load, speed_frac, squeal, kerb, _tunnel_t)


func _update_haptics(ps: Dictionary, delta: float) -> void:
	if App.audio == null:
		return
	_haptic_cd = maxf(0.0, _haptic_cd - delta)
	var gear: int = int(ps.get("gear", 1))
	var shifted: bool = gear != _last_player_gear
	_last_player_gear = gear
	if _haptic_cd > 0.0 or _is_paused:
		return
	var speed: float = float(ps.get("speed", 0.0))
	if bool(ps.get("on_kerb", false)) and float(ps.get("rumble", 0.0)) > 0.4 and speed > 8.0:
		App.audio.call("pulse", 14)
		_haptic_cd = 0.12
	elif shifted and speed > 5.0:
		App.audio.call("pulse", 18)
		_haptic_cd = 0.15


# ------------------------------------------------------------------ adaptive quality
func _update_adaptive_quality(delta: float) -> void:
	var cfg: Dictionary = App.quality_cfg.get("adaptive", {})
	if not bool(cfg.get("enabled", true)) or not bool(App.settings.get("adaptive_quality", true)):
		return
	if _is_paused or _result_sent or session == null or session.phase == "grid":
		return
	var ms: float = delta * 1000.0
	if ms <= 0.0:
		return
	if not _adaptive_initialized:
		_adaptive_initialized = true
		_frame_ms = ms
		return
	_frame_ms = lerpf(_frame_ms, ms, 0.05)
	var target: float = float(cfg.get("target_frame_ms", 20.0))
	if _frame_ms > target:
		_slow_time += delta
		_fast_time = 0.0
	elif _frame_ms < target * 0.8:
		_fast_time += delta
		_slow_time = 0.0
	else:
		_slow_time = maxf(0.0, _slow_time - delta * 0.5)
		_fast_time = 0.0
	var order: Array = ["low", "medium", "high"]
	if _slow_time >= float(cfg.get("downgrade_after_s", 4.0)) and _adaptive_index > 0:
		_adaptive_index -= 1
		_slow_time = 0.0
		_fast_time = 0.0
		_apply_runtime_quality(str(order[_adaptive_index]))
	elif _fast_time >= float(cfg.get("upgrade_after_s", 12.0)) and _adaptive_index < _adaptive_base_index:
		_adaptive_index += 1
		_slow_time = 0.0
		_fast_time = 0.0
		_apply_runtime_quality(str(order[_adaptive_index]))


## Drops or raises render scale, frame cap and speed-effect strength at runtime.
## Shadow cascades, view distance and prop density are fixed when the race scene is built.
func _apply_runtime_quality(preset_name: String) -> void:
	var presets: Dictionary = App.quality_cfg.get("presets", {})
	var preset: Dictionary = presets.get(preset_name, presets.get("medium", {}))
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.scaling_3d_scale = float(preset.get("render_scale", 1.0))
	Engine.max_fps = maxi(30, int(preset.get("fps_cap", 60)))
	if fx != null:
		var feel: float = float(App.speed_feel_cfg.get("speed_feel_multiplier", 1.0))
		fx.configure(App.speed_feel_cfg, _effects_level(preset, App.settings) * feel, bool(App.settings.get("reduce_motion", false)))
	if hud != null:
		hud.show_big("QUALITY: %s" % preset_name.to_upper(), UIKit.COL_TEAL, 1.6)


# ------------------------------------------------------------------ controls
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event
		if ke.pressed and not ke.echo:
			match ke.keycode:
				KEY_ESCAPE:
					toggle_pause()
				KEY_C:
					cycle_camera()
				KEY_P:
					if not _is_paused and race_mode != "time_trial" and hud != null and not _is_finishing:
						if hud.is_pit_menu_open():
							hud.close_pit_menu()
						else:
							hud.open_pit_menu()
				KEY_R:
					if _is_paused:
						_on_restart()


func toggle_pause() -> void:
	if _is_finishing or _result_sent or hud == null:
		return
	_is_paused = not _is_paused
	hud.toggle_pause(_is_paused)
	accum = 0.0


func resume() -> void:
	if not _is_paused:
		return
	_is_paused = false
	if hud != null:
		hud.toggle_pause(false)
	accum = 0.0


func cycle_camera() -> void:
	if rig == null:
		return
	var mode: String = rig.cycle_mode()
	App.update_setting("camera_mode", mode)
	if App.audio != null:
		App.audio.call("sfx", "click", 1.1)


func request_pit(compound: String) -> void:
	if race_mode == "time_trial" or player_car == null or session.phase != "racing" or player_car.finished or _is_finishing:
		return
	_pit_request_queued = true
	_pit_compound_queued = compound
	if App.audio != null:
		App.audio.call("sfx", "click")


func _on_restart() -> void:
	if App.audio != null:
		App.audio.call("set_race_active", false)
	App.apply_graphics()
	App.show_screen("race")


func _on_quit() -> void:
	if App.audio != null:
		App.audio.call("set_race_active", false)
	App.apply_graphics()
	if payload_mode == "career":
		App.show_screen("race_weekend")
	else:
		App.show_screen("main_menu")
