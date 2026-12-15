extends RefCounted
## Shared helpers for the GUT tests: load JSON configs, build small synthetic
## tracks, race configs and grids. No test functions live here.

const CONFIG_DIR: String = "res://config/"


static func load_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return parsed
	return {}


static func cfg(name: String) -> Dictionary:
	return load_json(CONFIG_DIR + name + ".json")


static func car_cfg() -> Dictionary:
	return cfg("car")


static func tyres_cfg() -> Dictionary:
	return cfg("tyres")


static func rules_cfg() -> Dictionary:
	return cfg("rules")


static func ai_cfg() -> Dictionary:
	return cfg("ai")


static func teams_cfg() -> Dictionary:
	return cfg("teams")


static func career_cfg() -> Dictionary:
	return cfg("career")


static func shop_cfg() -> Dictionary:
	return cfg("shop")


## Builds a race config bundle the same way the game does.
static func race_config(laps: int = 3, difficulty: String = "pro", mode: String = "race",
		strictness: String = "standard", auto_pit: bool = true) -> Dictionary:
	return {
		"car": car_cfg(), "tyres": tyres_cfg(), "rules": rules_cfg(), "ai": ai_cfg(),
		"race": {
			"laps": laps, "difficulty": difficulty, "mode": mode,
			"strictness": strictness, "auto_pit": auto_pit,
		},
	}


## A wide, gently banked oval for physics and rules tests. 48 spline sections
## keep the curvature close to 1/radius so the loop drives like a smooth circle.
static func oval_track(radius: float = 420.0, width: float = 26.0, spacing: float = 2.0) -> TrackModel:
	var pts: Array = []
	var n: int = 48
	for i in n:
		var a: float = TAU * float(i) / float(n)
		pts.append({
			"x": cos(a) * radius, "y": sin(a * 2.0) * 1.5, "z": sin(a) * radius,
			"width": width, "banking": 0.0,
		})
	var data: Dictionary = {
		"id": "test_oval", "name": "Test Oval", "sample_spacing_m": spacing,
		"control_points": pts,
		"pit_lane": {"entry_t": 0.90, "exit_t": 0.04, "box_t": 0.93, "side": "left", "speed_limit_kph": 60.0, "ramp_m": 20.0},
	}
	return TrackModel.new(data)


static func real_track(track_id: String) -> TrackModel:
	return TrackModel.load_file("res://tracks/%s.json" % track_id)


## One human player (no AI) on the given team.
static func solo_player_grid(team_id: String = "rustbucket", compound: String = "medium") -> Array:
	var full: Array = GridBuilder.build(teams_cfg(), {
		"all_ai": false, "player_team_id": team_id, "player_name": "Test Rookie",
		"player_number": 27, "player_compound": compound, "player_is_ai": false, "difficulty": "pro",
	})
	var out: Array = []
	for e_obj in full:
		var e: Dictionary = e_obj
		if bool(e.get("is_player", false)):
			e["grid_pos"] = 0
			out.append(e)
	return out


## Twelve AI cars (no human player).
static func all_ai_grid(difficulty: String = "pro") -> Array:
	return GridBuilder.build(teams_cfg(), {"all_ai": true, "difficulty": difficulty})


## Steps a session until the start lights go out; returns the number of steps used.
static func skip_grid(session: RaceSession, max_steps: int = 900) -> int:
	var n: int = 0
	while session.phase == "grid" and n < max_steps:
		session.step({}, 1.0 / 60.0)
		n += 1
	return n


## Simple centre-line autopilot for a player car (used for physics and pit tests).
## Returns [steer, throttle, brake].
static func autopilot_inputs(car: CarState, track: TrackModel, max_corner_accel: float = 16.0, max_brake: float = 11.0) -> Array:
	var steer_t: float = 0.0
	var thr_t: float = 0.0
	var brk_t: float = 0.0
	var look: float = 10.0 + car.speed * 0.40
	var s_look: float = track.wrap_s(car.s + look)
	var p_ahead: Vector3 = track.pos_at(s_look)
	var target := Vector2(p_ahead.x, p_ahead.z)
	var to_t: Vector2 = target - car.pos
	var err: float = wrapf(atan2(to_t.y, to_t.x) - car.heading, -PI, PI)
	steer_t = clampf(err * 1.9, -1.0, 1.0)
	var vmax: float = 1.0e9
	var horizon: float = 20.0 + car.speed * 1.4
	var d: float = 0.0
	while d <= horizon:
		var kk: float = absf(track.curvature_at(track.wrap_s(car.s + 4.0 + d)))
		if kk > 0.0004:
			var vc: float = sqrt(max_corner_accel / kk)
			var v_allow: float = sqrt(vc * vc + 2.0 * max_brake * maxf(d, 0.0))
			vmax = minf(vmax, v_allow)
		d += 8.0
	if car.speed > vmax * 1.03:
		thr_t = 0.0
		brk_t = clampf((car.speed - vmax) / 6.0, 0.25, 1.0)
	elif car.speed > vmax * 0.95:
		thr_t = 0.25
	else:
		thr_t = 1.0
	return [steer_t, thr_t, brk_t]


static func make_input(steer: float, throttle: float, brake: float, pit: bool = false, pit_compound: String = "") -> DriverInput:
	var inp := DriverInput.new()
	inp.steer = clampf(steer, -1.0, 1.0)
	inp.throttle = clampf(throttle, 0.0, 1.0)
	inp.brake = clampf(brake, 0.0, 1.0)
	inp.pit_request = pit
	inp.pit_compound = pit_compound
	return inp


## Creates a temp directory under user:// and removes it afterwards.
static func temp_dir(name: String) -> String:
	var dir_path: String = "user://gut_tmp_" + name + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	return dir_path
