extends Node
## Autoload "App": config, tracks, settings, saves, navigation and race launching.
## The scene tree (main.gd) owns all UI; this node only holds shared services.

signal settings_changed

const TRACK_IDS: Array[String] = ["sunny_side", "twisty_creek", "thunder_mile"]
const QUICK_TEAMS: Array[String] = ["zephyr", "comet", "solstice", "verde", "polarbyte", "rustbucket"]
const DEFAULT_RECORDS: Dictionary = {
	"best_laps": {}, "time_trials": {}, "quick_races": 0, "wins": 0, "podiums": 0,
	"career_races": 0, "top_speed_kmh": 0.0, "time_trial_best": {},
}

var store: SaveStore
var settings: Dictionary = {}
var records: Dictionary = {}
var career: CareerState = null
var main: Node = null
var audio: Node = null
var pending_race: Dictionary = {}
var last_results: Dictionary = {}
var last_career_payload: Dictionary = {}
var toast_message: String = ""
var toast_time: float = 0.0

# Configs (loaded once in _ready)
var car_cfg: Dictionary = {}
var tyres_cfg: Dictionary = {}
var rules_cfg: Dictionary = {}
var ai_cfg: Dictionary = {}
var career_cfg: Dictionary = {}
var teams_cfg: Dictionary = {}
var shop_cfg: Dictionary = {}
var speed_feel_cfg: Dictionary = {}
var quality_cfg: Dictionary = {}

var _tracks: Dictionary = {}


func _ready() -> void:
	store = SaveStore.new("user://")
	settings = store.load_settings()
	_load_configs()
	records = store.load_records()
	for k in DEFAULT_RECORDS.keys():
		if not records.has(k):
			var dv: Variant = DEFAULT_RECORDS[k]
			records[k] = dv.duplicate(true) if (dv is Dictionary or dv is Array) else dv
		elif records[k] is Dictionary and (records[k] as Dictionary).is_read_only():
			records[k] = (records[k] as Dictionary).duplicate(true)
	apply_graphics()


func _process(delta: float) -> void:
	if toast_time > 0.0:
		toast_time = maxf(0.0, toast_time - delta)


func _load_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return parsed
	push_error("App: could not load %s" % path)
	return {}


func _load_configs() -> void:
	car_cfg = _load_json("res://config/car.json")
	tyres_cfg = _load_json("res://config/tyres.json")
	rules_cfg = _load_json("res://config/rules.json")
	ai_cfg = _load_json("res://config/ai.json")
	career_cfg = _load_json("res://config/career.json")
	teams_cfg = _load_json("res://config/teams.json")
	shop_cfg = _load_json("res://config/shop.json")
	speed_feel_cfg = _load_json("res://config/speed_feel.json")
	quality_cfg = _load_json("res://config/quality.json")


func register_main(m: Node) -> void:
	main = m


func get_track(track_id: String) -> TrackModel:
	if not _tracks.has(track_id):
		_tracks[track_id] = TrackModel.load_file("res://tracks/%s.json" % track_id)
	return _tracks[track_id]


func track_name(track_id: String) -> String:
	var t: TrackModel = get_track(track_id)
	return t.name if t != null else track_id


func team_base(team_id: String) -> Dictionary:
	for t in teams_cfg.get("teams", []):
		if str(t.get("id", "")) == team_id:
			return t
	return {}


func toast(text: String) -> void:
	toast_message = text
	toast_time = 2.5


func update_setting(key: String, value: Variant) -> void:
	settings[key] = value
	store.save_settings(settings)
	if key in ["quality", "adaptive_quality"]:
		apply_graphics()
	if audio != null and audio.has_method("apply_settings"):
		audio.call("apply_settings", settings)
	settings_changed.emit()


func apply_graphics() -> void:
	var presets: Dictionary = quality_cfg.get("presets", {})
	var preset: Dictionary = presets.get(str(settings.get("quality", "medium")), presets.get("medium", {}))
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.scaling_3d_scale = float(preset.get("render_scale", 1.0))
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	var cap: int = int(preset.get("fps_cap", 60))
	Engine.max_fps = maxi(30, cap)
	if audio != null and audio.has_method("apply_settings"):
		audio.call("apply_settings", settings)


func preset() -> Dictionary:
	var presets: Dictionary = quality_cfg.get("presets", {})
	return presets.get(str(settings.get("quality", "medium")), presets.get("medium", {}))


func speed_effects_level() -> float:
	var levels: Dictionary = speed_feel_cfg.get("settings_levels", {"off": 0.0, "low": 0.45, "medium": 0.75, "high": 1.0})
	return float(levels.get(str(settings.get("speed_feel", "high")), 1.0))


# ------------------------------------------------------------------ navigation
func show_screen(screen_name: String, params: Dictionary = {}) -> void:
	if main != null:
		main.call("show_screen", screen_name, params)


# ------------------------------------------------------------------ career
func has_career() -> bool:
	return career != null or store.has_save()


func new_career(driver_info: Dictionary) -> void:
	var seed_val: int = int(Time.get_unix_time_from_system()) % 100000 + randi() % 100000
	career = CareerEngine.new_career(career_cfg, teams_cfg, driver_info, seed_val)
	save_career()
	save_records()


func load_career() -> bool:
	if career != null:
		return true
	var loaded: CareerState = store.load_career()
	if loaded == null:
		return false
	career = loaded
	if store.last_loaded_backup:
		toast("Save file was damaged — backup loaded")
	return true


func save_career() -> void:
	if career == null:
		return
	var res: Dictionary = store.save_career(career)
	if not bool(res.get("ok", false)):
		toast("Could not save career")
	save_records()


func save_records() -> void:
	store.save_records(records)


func delete_career() -> void:
	store.delete_save()
	career = null


# ------------------------------------------------------------------ quick race
func quick_defaults() -> Dictionary:
	return {
		"track_id": "sunny_side", "laps": 3, "difficulty": str(settings.get("difficulty", "pro")),
		"strictness": str(settings.get("rules_strictness", "standard")), "compound": "medium",
		"mode": "race", "night": false, "classic_car": false, "team_id": "comet",
	}


func free_play_unlocked(unlock_id: String) -> bool:
	return career != null and career.free_play_unlocks.has(unlock_id)


func _player_entry_from_grid(grid: Array) -> Dictionary:
	for e in grid:
		if bool(e.get("is_player", false)):
			return e
	return {}


func start_quick_race(setup: Dictionary) -> void:
	var track_id: String = str(setup.get("track_id", "sunny_side"))
	var mode: String = str(setup.get("mode", "race"))
	var difficulty: String = str(setup.get("difficulty", "pro"))
	var strictness: String = str(setup.get("strictness", "standard"))
	var compound: String = str(setup.get("compound", "medium"))
	var team_id: String = str(setup.get("team_id", "comet"))
	var max_laps: int = 10 if free_play_unlocked("long_races") else 5
	var laps: int = clampi(int(setup.get("laps", 3)), 1, max_laps)
	var seed_val: int = randi() % 1000000
	var grid: Array = GridBuilder.build(teams_cfg, {
		"all_ai": false, "player_team_id": team_id, "player_name": str(settings.get("player_name", "Rookie")),
		"player_number": int(settings.get("player_number", 27)), "player_compound": compound,
		"player_is_ai": false, "difficulty": difficulty,
	})
	if mode == "time_trial":
		var only: Array = []
		var pe: Dictionary = _player_entry_from_grid(grid)
		if not pe.is_empty():
			pe["grid_pos"] = 0
			only.append(pe)
		grid = only
	var race_rules: Dictionary = rules_cfg.duplicate(true)
	if mode == "time_trial":
		race_rules["mandatory_tyres"]["min_race_laps"] = 999
		race_rules["safety_car"]["enabled"] = false
		race_rules["yellow_flag"]["overtake_penalty_seconds"] = 0.0
		race_rules["blue_flag"]["penalty_seconds"] = 0.0
	var config := {
		"car": car_cfg, "tyres": tyres_cfg, "rules": race_rules, "ai": ai_cfg,
		"race": {"laps": laps, "difficulty": difficulty, "mode": mode, "strictness": strictness, "auto_pit": mode == "race"},
	}
	var t: TrackModel = get_track(track_id)
	pending_race = {
		"mode": "time_trial" if mode == "time_trial" else "quick",
		"track_id": track_id, "race_name": t.name if t != null else track_id,
		"config": config, "grid": grid, "seed": seed_val, "setup": setup.duplicate(true),
		"laps": laps, "difficulty": difficulty, "strictness": strictness, "player_compound": compound,
		"night": bool(setup.get("night", false)) and free_play_unlocked("night_race"),
		"classic_car": bool(setup.get("classic_car", false)) and free_play_unlocked("classic_car"),
		"team_id": team_id, "player_id": "__player__",
	}
	show_screen("race")


# ------------------------------------------------------------------ career race weekend
func preview_career_weekend(compound: String, difficulty: String = "") -> Dictionary:
	if career == null:
		return {}
	var diff: String = difficulty if difficulty != "" else str(settings.get("difficulty", "pro"))
	return CareerEngine.build_race_grid(career, career_cfg, teams_cfg, ai_cfg, compound, diff)


func start_career_race(compound: String, strictness: String = "") -> void:
	if career == null:
		return
	var diff: String = str(settings.get("difficulty", "pro"))
	var gd: Dictionary = preview_career_weekend(compound, diff)
	if gd.is_empty():
		return
	var st: String = strictness if strictness != "" else str(settings.get("rules_strictness", "standard"))
	var config := {
		"car": car_cfg, "tyres": tyres_cfg, "rules": rules_cfg, "ai": ai_cfg,
		"race": {"laps": int(gd.laps), "difficulty": diff, "mode": "race", "strictness": st, "auto_pit": true},
	}
	pending_race = {
		"mode": "career", "track_id": str(gd.track_id), "race_name": str(gd.race_name),
		"config": config, "grid": gd.grid, "seed": int(gd.seed), "grid_data": gd,
		"laps": int(gd.laps), "difficulty": diff, "strictness": st, "player_compound": compound,
		"night": false, "classic_car": false, "team_id": str(gd.team_id), "player_id": "__player__",
	}
	show_screen("race")


# ------------------------------------------------------------------ race completion
func race_finished(payload: Dictionary) -> void:
	var mode: String = str(payload.get("mode", "quick"))
	var pid: String = str(payload.get("player_id", "__player__"))
	var cls: Array = payload.get("classification", [])
	var player_row: Dictionary = {}
	for c_obj in cls:
		var c: Dictionary = c_obj
		if str(c.get("car_id", "")) == pid:
			player_row = c
	payload["player_row"] = player_row
	var track_id: String = str(payload.get("track_id", "sunny_side"))
	# Records
	var best_laps: Dictionary = records.get("best_laps", {})
	var player_best: float = float(player_row.get("best_lap", 0.0))
	if player_best > 0.0:
		var prev: float = float((best_laps.get(track_id, {}) as Dictionary).get("lap", 0.0)) if best_laps.has(track_id) else 0.0
		if prev <= 0.0 or player_best < prev:
			best_laps[track_id] = {"lap": player_best, "car": str(payload.get("team_name", "")), "name": str(settings.get("player_name", "Rookie"))}
			records["best_laps"] = best_laps
	if mode == "time_trial":
		var tt: Dictionary = records.get("time_trials", {})
		var prev_tt: float = float(tt.get(track_id, 0.0))
		payload["new_time_trial_record"] = player_best > 0.0 and (prev_tt <= 0.0 or player_best < prev_tt)
		if bool(payload["new_time_trial_record"]):
			tt[track_id] = player_best
			records["time_trials"] = tt
	else:
		records["quick_races"] = int(records.get("quick_races", 0)) + 1
		var pos: int = int(player_row.get("position", 99))
		if pos == 1:
			records["wins"] = int(records.get("wins", 0)) + 1
		if pos <= 3:
			records["podiums"] = int(records.get("podiums", 0)) + 1
	var top_speed: float = float(payload.get("player_top_speed_kmh", 0.0))
	if top_speed > float(records.get("top_speed_kmh", 0.0)):
		records["top_speed_kmh"] = top_speed
	# Career progression
	if mode == "career" and career != null:
		var events: Array = []
		for ev_obj in payload.get("steward_events", []):
			if ev_obj is Dictionary:
				events.append(StewardEvent.from_dict(ev_obj))
		var result: Dictionary = CareerEngine.apply_race_result(career, career_cfg, teams_cfg, {
			"classification": cls, "fastest_lap_id": str(payload.get("fastest_lap_id", "")),
			"steward_events": events, "player_id": pid,
			"player_overtakes": int(payload.get("player_overtakes", 0)),
			"race_name": str(payload.get("race_name", "")), "track_id": track_id,
			"fastest_lap_time": float(payload.get("fastest_lap_time", 0.0)),
		})
		records["career_races"] = int(records.get("career_races", 0)) + 1
		payload["career_result"] = result
		payload["season_finished"] = bool(result.get("season_finished", false))
		payload["standings_after"] = CareerEngine.sorted_standings(career)
		payload["player_position_after"] = CareerEngine.player_position(career)
		save_career()
	save_records()
	last_results = payload
	show_screen("results", payload)
