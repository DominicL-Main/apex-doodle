class_name RaceSession
extends RefCounted
## Deterministic race simulation. Owns all race state and exposes one entry point:
##
##   var session := RaceSession.new(config, track, grid, seed)
##   session.step(inputs, 1.0 / 60.0)
##   var snap := session.snapshot
##
## Pure GDScript (RefCounted). No Nodes, no autoloads, no wall-clock reads.

const TICK_RATE: int = 60
const DT: float = 1.0 / 60.0
const GRID_SPACING_M: float = 8.0
const GRID_FIRST_OFFSET_M: float = 8.0
const PIT_BOX_ZONE_M: float = 9.0

# Session pacing values. Loaded from rules.json "session"; the constants above are fallbacks.
var grid_spacing_m: float = GRID_SPACING_M
var grid_first_offset_m: float = GRID_FIRST_OFFSET_M
var pit_box_zone_m: float = PIT_BOX_ZONE_M
var pit_stop_speed_mps: float = 2.5
var stuck_recover_s: float = 6.0
var stuck_speed_mps: float = 1.2
var recover_speed_mps: float = 10.0
var recover_grace_s: float = 2.0

var config: Dictionary = {}
var car_cfg: Dictionary = {}
var tyres_cfg: Dictionary = {}
var rules_cfg: Dictionary = {}
var ai_cfg: Dictionary = {}
var race_settings: Dictionary = {}
var track: TrackModel
var seed_value: int = 1
var rng := RandomNumberGenerator.new()

var mode: String = "race"
var total_laps: int = 3
var difficulty: String = "pro"
var strictness: String = "standard"
var auto_pit: bool = true
var max_race_time: float = 600.0

var cars: Array[CarState] = []
var car_by_id: Dictionary = {}
var players: Array[CarState] = []

var tick: int = 0
var race_time: float = 0.0
var phase: String = "grid"       # grid, racing, finished
var lights_on: int = 0
var lights_out: bool = false
var phase_timer: float = 0.0
var light_interval: float = 0.85
var lights_hold: float = 1.0

var stewards: Stewards
var race_control: RaceControl
var steward_events: Array[StewardEvent] = []
var events_this_tick: Array[StewardEvent] = []
var total_penalty_points: int = 0
var repeat_flagged: Dictionary = {}
var lap_deleted: Dictionary = {}
var collision_cooldowns: Dictionary = {}
var grid_jump_watch: Dictionary = {}
var grid_travel: Dictionary = {}
var finish_order: Array[String] = []
var classification: Array[Dictionary] = []
var fastest_lap_id: String = ""
var fastest_lap_time: float = 0.0
var race_finished: bool = false
var snapshot: Dictionary = {}


func _init(p_config: Dictionary, p_track: TrackModel, p_grid: Array, p_seed: int = 1) -> void:
	config = p_config
	car_cfg = p_config.get("car", {})
	tyres_cfg = p_config.get("tyres", {})
	rules_cfg = p_config.get("rules", {})
	ai_cfg = p_config.get("ai", {})
	race_settings = p_config.get("race", {})
	track = p_track
	seed_value = p_seed
	rng.seed = p_seed
	mode = str(race_settings.get("mode", "race"))
	total_laps = maxi(1, int(race_settings.get("laps", 3)))
	difficulty = str(race_settings.get("difficulty", "pro"))
	strictness = str(race_settings.get("strictness", "standard"))
	auto_pit = bool(race_settings.get("auto_pit", true))
	max_race_time = float(total_laps) * 170.0 + 150.0
	var sess_cfg: Dictionary = rules_cfg.get("session", {})
	grid_spacing_m = float(sess_cfg.get("grid_spacing_m", GRID_SPACING_M))
	grid_first_offset_m = float(sess_cfg.get("grid_first_offset_m", GRID_FIRST_OFFSET_M))
	pit_box_zone_m = float(sess_cfg.get("pit_box_zone_m", PIT_BOX_ZONE_M))
	pit_stop_speed_mps = float(sess_cfg.get("pit_stop_speed_mps", 2.5))
	stuck_recover_s = float(sess_cfg.get("stuck_recover_s", 6.0))
	stuck_speed_mps = float(sess_cfg.get("stuck_speed_mps", 1.2))
	recover_speed_mps = float(sess_cfg.get("recover_speed_mps", 10.0))
	recover_grace_s = float(sess_cfg.get("recover_grace_s", 2.0))
	var li_range: Array = sess_cfg.get("light_interval_s", [0.72, 0.95])
	var lh_range: Array = sess_cfg.get("lights_hold_s", [0.7, 1.5])
	light_interval = rng.randf_range(float(li_range[0]), float(li_range[1]))
	lights_hold = rng.randf_range(float(lh_range[0]), float(lh_range[1]))

	stewards = Stewards.new(rules_cfg, strictness)
	race_control = RaceControl.new(rules_cfg, track)

	var min_laps_for_stop: int = int(rules_cfg.get("mandatory_tyres", {}).get("min_race_laps", 3))
	var sorted_grid: Array = p_grid.duplicate()
	sorted_grid.sort_custom(func(a, b): return int(a.get("grid_pos", 0)) < int(b.get("grid_pos", 0)))
	for entry_obj in sorted_grid:
		var entry: Dictionary = entry_obj
		var car := CarState.new()
		car.id = str(entry.get("id", "car_%d" % cars.size()))
		car.name = str(entry.get("name", car.id))
		car.number = int(entry.get("number", 0))
		car.team_id = str(entry.get("team_id", ""))
		car.team_name = str(entry.get("team_name", ""))
		car.primary_color = Color.from_string(str(entry.get("primary_color", "#ff7a1a")), Color(1.0, 0.48, 0.1))
		car.secondary_color = Color.from_string(str(entry.get("secondary_color", "#1d1d2b")), Color(0.12, 0.12, 0.17))
		car.accent_color = Color.from_string(str(entry.get("accent_color", "#ffffff")), Color.WHITE)
		car.is_player = bool(entry.get("is_player", false))
		car.is_ai = bool(entry.get("is_ai", not car.is_player))
		var spec_val: Variant = entry.get("spec", null)
		if spec_val is CarSpec:
			car.spec = spec_val
		else:
			car.spec = CarSpec.from_team(entry, {})
		var mods_in: Dictionary = entry.get("mods", {})
		for k in ["grip_mult", "brake_mult", "launch_mult", "wear_mult"]:
			car.mods[k] = float(mods_in.get(k, 1.0))
		car.mods["assist_delta"] = float(mods_in.get("assist_delta", 0.0))
		car.tyres = TyreSet.new()
		var compound: String = str(entry.get("compound", "medium"))
		if not tyres_cfg.get("compounds", {}).has(compound):
			compound = "medium"
		car.tyres.reset(compound, tyres_cfg)
		car.compounds_used[compound] = true
		if compound == "soft":
			car.pit_compound = "medium"
		elif compound == "medium":
			car.pit_compound = "hard"
		else:
			car.pit_compound = "medium"
		car.ers_energy = float(car_cfg.get("ers", {}).get("start_energy", 0.6))
		car.setup_drag(car_cfg)
		car.grid_pos = int(entry.get("grid_pos", cars.size()))
		var start_dist: float = track.length - grid_first_offset_m - float(car.grid_pos) * grid_spacing_m
		car.s = track.wrap_s(start_dist)
		car.laps_done = 0
		car.started_lap = false
		car.distance = car.s - track.length
		var hw_s: float = track.half_width_at(car.s)
		var grid_lat: float = -1.8 if car.grid_pos % 2 == 0 else 1.8
		car.lateral = clampf(grid_lat, -(hw_s - 2.2), hw_s - 2.2)
		var p: Vector3 = track.pos_at(car.s)
		var r: Vector3 = track.right_at(car.s)
		car.pos = Vector2(p.x + r.x * car.lateral, p.z + r.z * car.lateral)
		car.grid_start_pos = car.pos
		var tan: Vector3 = track.tangent_at(car.s)
		car.heading = atan2(tan.z, tan.x)
		car.track_index = track.nearest_index(car.pos.x, car.pos.y)
		car.height = p.y
		car.half_width = hw_s
		car.track_bank = track.bank_at(car.s)
		car.slope_pitch = asin(clampf(tan.y, -1.0, 1.0))
		car.sector_index = track.sector_of(car.s)
		car.position = cars.size() + 1
		car.last_pos = car.position
		car.last_gear = 1
		if car.is_ai:
			car.ai = _make_ai(car, entry)
		else:
			players.append(car)
		if total_laps >= min_laps_for_stop:
			car.ai_pit_lap = clampi(total_laps - 3, 1, maxi(1, total_laps - 1))
		else:
			car.ai_pit_lap = 999
		cars.append(car)
		car_by_id[car.id] = car
	_update_order([])
	_update_snapshot()


func _make_ai(car: CarState, entry: Dictionary) -> DriverAI:
	var diff_key: String = str(entry.get("difficulty", difficulty))
	var diff_all: Dictionary = ai_cfg.get("difficulty", {})
	var diff: Dictionary = diff_all.get(diff_key, diff_all.get("pro", {}))
	var merged: Dictionary = ai_cfg.get("base", {}).duplicate(true)
	for k in diff.keys():
		merged[k] = diff[k]
	var ai_extra: Dictionary = entry.get("ai", {})
	for k in ai_extra.keys():
		merged[k] = ai_extra[k]
	var ai := DriverAI.new()
	var ai_seed: int = seed_value * 131 + absi(hash(car.id)) + 17
	ai.setup(track, merged, ai_cfg.get("strategy", {}), car.spec, car_cfg, ai_seed, car.id)
	return ai


func _attach_cruise_ai(car: CarState) -> void:
	var merged: Dictionary = ai_cfg.get("base", {}).duplicate(true)
	merged["pace"] = 0.62
	merged["error_probability"] = 0.0
	merged["overtake_willingness"] = 0.0
	merged["skill"] = 0.5
	merged["defend_gap_m"] = 0.0
	var ai := DriverAI.new()
	ai.setup(track, merged, {}, car.spec, car_cfg, seed_value + 999 + absi(hash(car.id)), car.id)
	ai.reaction_timer = 0.0
	car.ai_planned_pit = true
	car.ai = ai


# ------------------------------------------------------------------ main loop
func step(inputs: Dictionary, dt: float = DT) -> void:
	events_this_tick.clear()
	tick += 1
	if phase == "finished":
		return
	if phase == "grid":
		_step_grid(inputs, dt)
		_update_snapshot()
		return
	race_time += dt

	# 1. Gather inputs: AI compute their own, human cars read the dictionary.
	var step_inputs: Dictionary = {}
	for car in cars:
		if car.ai != null:
			step_inputs[car.id] = car.ai.compute_input(car, _ai_context(car, false))
		else:
			var provided: Variant = inputs.get(car.id, null)
			if provided is DriverInput:
				step_inputs[car.id] = provided
			else:
				step_inputs[car.id] = DriverInput.new()
	# 2. Latch pit requests and compound selection.
	for car in cars:
		var inp: DriverInput = step_inputs[car.id]
		if inp.pit_request:
			car.pit_pending = true
		if inp.pit_compound != "" and tyres_cfg.get("compounds", {}).has(inp.pit_compound):
			car.pit_compound = inp.pit_compound
	if auto_pit:
		_ai_pit_strategy()
	# 3. Draft and DRS.
	_compute_aero_effects()
	# 4. Order before movement (for yellow-flag overtake checks).
	var order_before: Array = []
	for car in cars:
		order_before.append(car)
	order_before.sort_custom(_compare_cars)
	# 5. Move every car.
	for car in cars:
		_step_car(car, step_inputs[car.id], dt)
	# 6. Contact resolution.
	_resolve_collisions()
	# 7. Positions, flags, stewards.
	_update_order(order_before)
	_update_flags(dt)
	_run_stewards(dt)
	# 8. Race end.
	_check_finish()
	_update_snapshot()


func _step_grid(inputs: Dictionary, dt: float) -> void:
	phase_timer += dt
	var interval: float = light_interval
	lights_on = clampi(int(phase_timer / interval), 0, 5)
	if phase_timer >= interval * 5.0 + lights_hold:
		_finish_grid_and_start()
		return
	var jump_delay_ticks: int = 18
	var move_threshold: float = float(rules_cfg.get("false_start", {}).get("movement_threshold_m", 0.4))
	for car in cars:
		var inp: DriverInput
		if car.ai != null:
			inp = car.ai.compute_input(car, _ai_context(car, true))
		else:
			var provided: Variant = inputs.get(car.id, null)
			inp = provided if provided is DriverInput else DriverInput.new()
		var ctx := {"speed_limit": 0.0, "drs": false, "draft": 0.0, "guide_active": false, "guide_lateral": 0.0}
		var phys: Dictionary = CarPhysics.integrate(car, inp, track, car_cfg, tyres_cfg, dt, ctx)
		car.last_wall_impact = float(phys.impact) if bool(phys.wall_hit) else 0.0
		var travelled: float = float(grid_travel.get(car.id, 0.0))
		if car.speed > 0.2:
			travelled += car.speed * dt
			grid_travel[car.id] = travelled
		car.distance = car.s - track.length
		if not stewards.state(car.id).false_start_done and not grid_jump_watch.has(car.id):
			if inp.throttle > float(rules_cfg.get("false_start", {}).get("throttle_threshold", 0.15)) or car.speed > 0.5 or travelled > move_threshold:
				grid_jump_watch[car.id] = tick + jump_delay_ticks
		if grid_jump_watch.has(car.id) and tick >= int(grid_jump_watch[car.id]):
			grid_jump_watch.erase(car.id)
			if not bool(stewards.state(car.id).false_start_done):
				stewards.on_false_start(car, travelled, self)


func _finish_grid_and_start() -> void:
	var move_threshold: float = float(rules_cfg.get("false_start", {}).get("movement_threshold_m", 0.4))
	for car in cars:
		if not bool(stewards.state(car.id).false_start_done):
			var moved: float = float(grid_travel.get(car.id, 0.0))
			var inp_throttle: float = car.throttle
			if grid_jump_watch.has(car.id) or moved > move_threshold or inp_throttle > float(rules_cfg.get("false_start", {}).get("throttle_threshold", 0.15)):
				stewards.on_false_start(car, moved, self)
	grid_jump_watch.clear()
	grid_travel.clear()
	phase = "racing"
	lights_out = true
	lights_on = 0
	race_time = 0.0
	phase_timer = 0.0
	for car in cars:
		car.lap_start_time = 0.0
		car.sector_start_time = 0.0
		car.sector_index = track.sector_of(car.s)
		car.stuck_timer = 0.0
		car.throttle = 0.0
	_emit_system("flag", "flag", "LIGHTS OUT — GO!")


func _ai_context(car: CarState, grid_phase: bool) -> Dictionary:
	return {
		"dt": DT, "tick": tick, "phase": "grid" if grid_phase else "racing",
		"cars": cars, "track": track, "total_laps": total_laps,
		"sc_active": race_control.sc_active, "sc_speed_limit": race_control.sc_speed_limit,
		"sc_gap_m": float(rules_cfg.get("safety_car", {}).get("bunch_gap_m", 10.0)),
		"blue_flag": car.blue_flag, "cruise": car.finished, "race_time": race_time,
	}


func _ai_pit_strategy() -> void:
	for car in cars:
		if car.is_player or car.ai == null or car.finished or car.in_pit or car.pit_stop_active:
			continue
		if car.pit_pending or car.ai_planned_pit:
			continue
		var can_pit_lap: bool = car.laps_done >= 1 and car.laps_done <= total_laps - 1
		if not can_pit_lap:
			continue
		var wear_trigger: bool = car.tyres.wear > float(ai_cfg.get("strategy", {}).get("pit_window_wear", 0.78))
		var plan_trigger: bool = car.laps_done >= car.ai_pit_lap
		if plan_trigger or wear_trigger:
			car.pit_pending = true
			car.pit_compound = _choose_ai_compound(car, total_laps - car.laps_done)
			car.ai_planned_pit = true


func _choose_ai_compound(car: CarState, remaining_laps: int) -> String:
	var priority: Array = ["medium", "hard", "soft"]
	if remaining_laps <= 1:
		priority = ["soft", "medium", "hard"]
	elif remaining_laps <= 2:
		priority = ["medium", "soft", "hard"]
	for c_obj in priority:
		var c: String = str(c_obj)
		if not car.compounds_used.has(c):
			return c
	return str(priority[0])


func _compute_aero_effects() -> void:
	var draft_cfg: Dictionary = car_cfg.get("draft", {})
	var max_gap: float = float(draft_cfg.get("max_gap_m", 30.0))
	var lat_win: float = float(draft_cfg.get("lateral_window_m", 2.6))
	var drs_gap_s: float = float(car_cfg.get("drs", {}).get("max_gap_seconds", 1.0))
	for car in cars:
		car.draft = 0.0
		car.drs_eligible = false
		car.drs_active = false
		if car.in_pit or car.finished:
			continue
		var best_gap: float = 1e9
		var nearest_ahead: float = 1e9
		for other_obj in cars:
			var other: CarState = other_obj
			if other == car or other.in_pit:
				continue
			var gap: float = fposmod(other.s - car.s, track.length)
			if gap < 0.5 or gap > track.length * 0.5:
				continue
			if gap < nearest_ahead:
				nearest_ahead = gap
			if gap < max_gap and absf(other.lateral - car.lateral) < lat_win and gap < best_gap:
				best_gap = gap
		if best_gap < 1e8:
			car.draft = clampf((max_gap - best_gap) / maxf(max_gap - 4.0, 1.0), 0.0, 1.0)
		if track.in_drs(car.s) and car.throttle > 0.75 and nearest_ahead < 1e8:
			var gap_time: float = nearest_ahead / maxf(car.speed, 15.0)
			if gap_time <= drs_gap_s:
				car.drs_eligible = true
				car.drs_active = true


func _step_car(car: CarState, inp: DriverInput, dt: float) -> void:
	car.last_wall_impact = 0.0
	if car.recovery_grace > 0.0:
		car.recovery_grace = maxf(0.0, car.recovery_grace - dt)
	if car.pit_stop_active:
		car.pit_stop_timer -= dt
		car.vel = Vector2.ZERO
		car.speed = 0.0
		car.v_long = 0.0
		car.v_lat = 0.0
		car.throttle = 0.0
		car.brake = 1.0
		car.steer_in = 0.0
		car.accel_long = 0.0
		car.accel_lat = 0.0
		car.rumble = 0.0
		if car.pit_stop_timer <= 0.0:
			car.pit_stop_active = false
			car.pit_stop_timer = 0.0
			car.tyres.reset(car.pit_compound, tyres_cfg)
			car.compounds_used[car.pit_compound] = true
			car.pit_stop_count += 1
			car.pit_stopped_this_visit = true
			var cname: String = str(tyres_cfg.get("compounds", {}).get(car.pit_compound, {}).get("name", car.pit_compound))
			_emit_car_event(car, "info", "pit", "PIT STOP COMPLETE — %s TYRES" % cname.to_upper())
		return

	var prev_s: float = car.s
	var d_prev: float = track.pit_dist_from_entry(prev_s)
	var ctx := {
		"speed_limit": float(track.pit.limit_mps) if car.in_pit else 0.0,
		"drs": car.drs_active,
		"draft": car.draft,
		"guide_active": car.in_pit,
		"guide_lateral": track.pit_lane_lateral(car.s) if car.in_pit else 0.0,
	}
	var phys: Dictionary = CarPhysics.integrate(car, inp, track, car_cfg, tyres_cfg, dt, ctx)
	if bool(phys.wall_hit):
		car.last_wall_impact = float(phys.impact)
	car.in_yellow_sector = race_control.is_sector_yellow(car.s)

	# --- Pit lane entry, box stop and exit
	if phase == "racing":
		if not car.in_pit and car.pit_pending and not car.finished:
			var d_now_e: float = track.pit_dist_from_entry(car.s)
			if d_prev > track.length * 0.5 and d_now_e < track.length * 0.5 and (d_prev - d_now_e) > track.length * 0.5:
				car.in_pit = true
				car.pit_pending = false
				car.pit_stopped_this_visit = false
				car.pit_stop_active = false
				car.stuck_timer = 0.0
				_emit_car_event(car, "info", "pit", "PIT LANE: LIMIT %.0f km/h" % float(track.pit.limit_kph))
		elif car.in_pit:
			var d_now: float = track.pit_dist_from_entry(car.s)
			var span: float = float(track.pit.span_len)
			if not car.pit_stop_active and not car.pit_stopped_this_visit:
				var box_delta: float = wrapf(car.s - float(track.pit.box_s), -track.length * 0.5, track.length * 0.5)
				if absf(box_delta) < pit_box_zone_m and car.speed < pit_stop_speed_mps:
					_begin_pit_stop(car)
			if car.in_pit and not car.pit_stop_active:
				if d_prev <= span and d_now > span and (d_now - d_prev) < 100.0:
					car.in_pit = false
					stewards.on_pit_exit(car, self)
					_emit_car_event(car, "info", "pit", "PIT LANE EXIT")

	# --- Lap crossing and sector timing
	if not car.finished:
		var ds_step: float = car.s - prev_s
		var crossed: bool = false
		if ds_step < -track.length * 0.5:
			_cross_start_line(car)
			crossed = true
		elif ds_step > track.length * 0.5:
			if car.started_lap and car.laps_done > 0:
				car.laps_done -= 1
			crossed = true
		if not crossed:
			var sec_now: int = track.sector_of(car.s)
			if sec_now > car.sector_index and not car.in_pit and car.speed > 1.0:
				var st: float = race_time - car.sector_start_time
				if st > 0.0:
					car.last_sectors[car.sector_index] = st
					if car.best_sectors[car.sector_index] <= 0.0 or st < car.best_sectors[car.sector_index]:
						car.best_sectors[car.sector_index] = st
				car.sector_index = sec_now
				car.sector_start_time = race_time
		car.distance = float(car.laps_done) * track.length + car.s
		car.current_lap_time = race_time - car.lap_start_time

	# --- Automatic recovery when stuck (marshal pulls the car back on track)
	if phase == "racing" and not car.in_pit and not car.pit_stop_active:
		if car.speed < stuck_speed_mps:
			car.stuck_timer += dt
			if car.stuck_timer > stuck_recover_s:
				_recover_car(car)
		else:
			car.stuck_timer = 0.0


func _begin_pit_stop(car: CarState) -> void:
	car.pit_stop_active = true
	car.pit_stop_duration = float(tyres_cfg.get("pit_stop_base_s", 2.2)) + rng.randf() * float(tyres_cfg.get("pit_stop_variance_s", 0.7))
	car.pit_stop_timer = car.pit_stop_duration
	car.vel = Vector2.ZERO
	car.yaw_rate = 0.0
	car.speed = 0.0
	car.v_long = 0.0
	car.v_lat = 0.0
	car.accel_long = 0.0
	car.accel_lat = 0.0
	var target_lat: float = track.pit_lane_lateral(car.s)
	var p: Vector3 = track.pos_at(car.s)
	var r: Vector3 = track.right_at(car.s)
	car.lateral = target_lat
	car.pos = Vector2(p.x + r.x * target_lat, p.z + r.z * target_lat)
	var cname: String = str(tyres_cfg.get("compounds", {}).get(car.pit_compound, {}).get("name", car.pit_compound))
	_emit_car_event(car, "info", "pit", "PIT STOP: FITTING %s TYRES" % cname.to_upper())


func _cross_start_line(car: CarState) -> void:
	if not car.started_lap:
		# First crossing: this starts lap 1 (the grid is behind the line).
		car.started_lap = true
		car.lap_start_time = race_time
		car.sector_index = 0
		car.sector_start_time = race_time
		car.current_lap_time = 0.0
		return
	var lap_time: float = race_time - car.lap_start_time
	car.laps_done += 1
	if lap_time > 0.5:
		car.last_lap = lap_time
		car.lap_times.append(lap_time)
		if not lap_deleted.has(car.id) and (car.best_lap <= 0.0 or lap_time < car.best_lap):
			car.best_lap = lap_time
		if car.best_lap > 0.0 and (fastest_lap_id == "" or car.best_lap < fastest_lap_time - 0.0001):
			fastest_lap_time = car.best_lap
			fastest_lap_id = car.id
	if lap_deleted.has(car.id):
		_emit_car_event(car, "info", "lap", "%s LAP TIME DELETED" % car.name.to_upper())
	lap_deleted.erase(car.id)
	car.lap_start_time = race_time
	car.sector_index = 0
	car.sector_start_time = race_time
	car.current_lap_time = 0.0
	if car.laps_done >= total_laps:
		car.finished = true
		car.finish_time = race_time
		car.classified_time = race_time + car.penalty_seconds
		finish_order.append(car.id)
		if finish_order.size() == 1:
			_emit_system("finish", "info", "%s TAKES THE CHEQUERED FLAG!" % car.name.to_upper())
		else:
			_emit_car_event(car, "info", "finish", "%s FINISHED P%d" % [car.name.to_upper(), finish_order.size()])
		if car.ai == null:
			_attach_cruise_ai(car)


func _recover_car(car: CarState) -> void:
	var p: Vector3 = track.pos_at(car.s)
	var tan: Vector3 = track.tangent_at(car.s)
	var dir := Vector2(tan.x, tan.z)
	if dir.length_squared() < 0.001:
		dir = Vector2(1, 0)
	dir = dir.normalized()
	car.pos = Vector2(p.x, p.z)
	car.lateral = 0.0
	car.heading = atan2(dir.y, dir.x)
	car.vel = dir * recover_speed_mps
	car.yaw_rate = 0.0
	car.speed = recover_speed_mps
	car.track_index = track.nearest_index(car.pos.x, car.pos.y)
	car.stuck_timer = 0.0
	car.recovery_grace = recover_grace_s
	car.surface = "asphalt"
	car.on_kerb = false
	car.rumble = 0.0
	car.wrong_way = false


# ------------------------------------------------------------------ collisions
func _resolve_collisions() -> void:
	var col_cfg: Dictionary = car_cfg.get("collision", {})
	var restitution: float = float(col_cfg.get("restitution", 0.25))
	var mass: float = float(car_cfg.get("mass_kg", 820.0))
	var min_rel: float = float(col_cfg.get("min_relative_speed", 0.6))
	var n_cars: int = cars.size()
	for i in n_cars:
		var a: CarState = cars[i]
		if a.in_pit:
			continue
		for j in range(i + 1, n_cars):
			var b: CarState = cars[j]
			if b.in_pit:
				continue
			if (a.pos - b.pos).length_squared() > 36.0:
				continue
			var res: Dictionary = _obb_overlap(a, b)
			if not bool(res.hit):
				continue
			var normal: Vector2 = res.normal
			var overlap: float = float(res.overlap)
			a.pos -= normal * (overlap * 0.5)
			b.pos += normal * (overlap * 0.5)
			var rel_v: float = (b.vel - a.vel).dot(normal)
			if rel_v < -min_rel:
				var jmag: float = -(1.0 + restitution) * rel_v * 0.5
				a.vel -= normal * jmag
				b.vel += normal * jmag
				var impulse: float = mass * absf(rel_v) * (1.0 + restitution) * 0.5
				var key_a: String = a.id if a.id < b.id else b.id
				var key_b: String = b.id if a.id < b.id else a.id
				var key: String = key_a + "|" + key_b
				var last_tick: int = int(collision_cooldowns.get(key, -1000))
				if phase == "racing" and tick - last_tick > 75 and not a.finished and not b.finished and impulse >= float(rules_cfg.get("collisions", {}).get("racing_incident_impulse", 800.0)):
					collision_cooldowns[key] = tick
					var rel_s: float = fposmod(b.s - a.s + track.length * 0.5, track.length) - track.length * 0.5
					var front: CarState = b if rel_s > 0.0 else a
					var rear: CarState = a if rel_s > 0.0 else b
					var info := {
						"front_id": front.id, "rear_id": rear.id,
						"front_steer": front.steer_in, "rear_steer": rear.steer_in,
						"front_lateral": front.lateral, "rear_lateral": rear.lateral,
						"front_decel": front.brake * front.spec.brake_decel * float(front.mods.get("brake_mult", 1.0)),
						"impulse": impulse,
						"gap_m": absf(rel_s),
						"curvature": track.curvature_at(front.s),
					}
					stewards.on_collision(info, self)
					if impulse >= float(rules_cfg.get("safety_car", {}).get("big_crash_impulse", 16000.0)):
						race_control.deploy_safety_car(self)
			# Push the cars' state back onto the track frame.
			for car_obj in [a, b]:
				var c: CarState = car_obj
				var hit: Dictionary = track.project(Vector3(c.pos.x, 0.0, c.pos.y), c.track_index)
				c.s = hit.s
				c.lateral = hit.lateral
				c.track_index = hit.index


func _obb_overlap(a: CarState, b: CarState) -> Dictionary:
	var half_len: float = 2.25
	var half_wid: float = 0.92
	var a_fwd := Vector2(cos(a.heading), sin(a.heading))
	var a_right := Vector2(-sin(a.heading), cos(a.heading))
	var b_fwd := Vector2(cos(b.heading), sin(b.heading))
	var b_right := Vector2(-sin(b.heading), cos(b.heading))
	var axes: Array = [a_fwd, a_right, b_fwd, b_right]
	var d: Vector2 = b.pos - a.pos
	var min_overlap: float = 1e9
	var normal := Vector2.ZERO
	for axis_obj in axes:
		var axis: Vector2 = axis_obj
		var ra: float = half_len * absf(a_fwd.dot(axis)) + half_wid * absf(a_right.dot(axis))
		var rb: float = half_len * absf(b_fwd.dot(axis)) + half_wid * absf(b_right.dot(axis))
		var dist: float = absf(d.dot(axis))
		var overlap: float = ra + rb - dist
		if overlap <= 0.0:
			return {"hit": false, "overlap": 0.0, "normal": Vector2.ZERO}
		if overlap < min_overlap:
			min_overlap = overlap
			normal = axis if d.dot(axis) >= 0.0 else -axis
	return {"hit": true, "overlap": min_overlap, "normal": normal}


# ------------------------------------------------------------------ ordering and flags
func _compare_cars(a: CarState, b: CarState) -> bool:
	if a.finished and b.finished:
		return finish_order.find(a.id) < finish_order.find(b.id)
	if a.finished != b.finished:
		return a.finished
	if a.distance != b.distance:
		return a.distance > b.distance
	return a.grid_pos < b.grid_pos


func _update_order(order_before: Array) -> void:
	var order: Array = []
	for car in cars:
		order.append(car)
	order.sort_custom(_compare_cars)
	var prev_rank: Dictionary = {}
	for i in order_before.size():
		prev_rank[order_before[i].id] = i
	var new_rank: Dictionary = {}
	for i in order.size():
		var car: CarState = order[i]
		car.position = i + 1
		new_rank[car.id] = i
	for i in order.size():
		var car: CarState = order[i]
		if i == 0:
			car.gap_ahead = 0.0
			car.gap_leader = 0.0
		else:
			var ahead: CarState = order[i - 1]
			car.gap_ahead = maxf(0.0, ahead.distance - car.distance) / maxf(car.speed, 12.0)
			car.gap_leader = maxf(0.0, order[0].distance - car.distance) / maxf(car.speed, 12.0)
		if i + 1 < order.size():
			var behind: CarState = order[i + 1]
			car.gap_behind = maxf(0.0, car.distance - behind.distance) / maxf(behind.speed, 12.0)
		else:
			car.gap_behind = 0.0
	# Overtake counting and yellow-flag overtakes.
	if phase == "racing" and prev_rank.size() == order.size():
		for i in order.size():
			var car: CarState = order[i]
			var old_i: int = int(prev_rank.get(car.id, i))
			if i < old_i and not car.in_pit and not car.finished:
				var yellow_overtake: bool = car.in_yellow_sector
				var min_pass_speed: float = float(rules_cfg.get("safety_car", {}).get("stopped_speed_mps", 4.0))
				for j in range(i + 1, old_i + 1):
					var passed: CarState = order[j]
					if not passed.in_pit and not passed.finished:
						car.overtakes += 1
						# Passing a stopped, limping or just-recovered car is not a yellow-flag overtake.
						var passed_at_pace: bool = passed.speed >= min_pass_speed and passed.recovery_grace <= 0.0
						if passed.in_yellow_sector and yellow_overtake and passed_at_pace:
							stewards.on_yellow_overtake(car, self)
							yellow_overtake = false


func _update_flags(dt: float) -> void:
	race_control.update(self, dt)
	for ev_obj in race_control.drain_events():
		var ev: Dictionary = ev_obj
		var etype: String = str(ev.get("type", "flag"))
		var kind: String = "safety_car" if etype == "safety_car" else "flag"
		_emit_system(etype, kind, str(ev.get("message", "")), int(ev.get("sector", -1)))
	# Blue flags
	var trigger_gap: float = float(rules_cfg.get("blue_flag", {}).get("trigger_gap_m", 30.0))
	for car in cars:
		car.in_yellow_sector = race_control.is_sector_yellow(car.s)
		car.blue_flag = false
		car.lapped_by_id = ""
	for y_obj in cars:
		var y: CarState = y_obj
		if y.finished or y.in_pit:
			continue
		for x_obj in cars:
			var x: CarState = x_obj
			if x == y or x.finished or x.in_pit:
				continue
			if x.laps_done > y.laps_done:
				var behind_gap: float = fposmod(y.s - x.s, track.length)
				var ahead_gap: float = fposmod(x.s - y.s, track.length)
				if behind_gap <= trigger_gap or ahead_gap <= 12.0:
					y.blue_flag = true
					y.lapped_by_id = x.id
					break


func _run_stewards(dt: float) -> void:
	for car in cars:
		if car.finished:
			continue
		stewards.check_track_limits(car, self)
		stewards.check_corner_cuts(car, self)
		stewards.check_pit(car, self, dt)
		stewards.check_blue(car, self, dt)


func _check_finish() -> void:
	if phase != "racing":
		return
	var all_finished: bool = true
	for car in cars:
		if not car.finished:
			all_finished = false
			break
	if all_finished or race_time >= max_race_time:
		finish_race()


func finish_race() -> void:
	if phase == "finished":
		return
	phase = "finished"
	race_control.sc_active = false
	race_control.sc_phase = "inactive"
	stewards.finalize(self)
	for car in cars:
		if car.finished:
			car.classified_time = car.finish_time + car.penalty_seconds
		else:
			car.classified_time = race_time + car.penalty_seconds
	var arr: Array = []
	for car in cars:
		arr.append(car)
	arr.sort_custom(_compare_classification)
	classification.clear()
	for i in arr.size():
		var car: CarState = arr[i]
		classification.append({
			"position": i + 1,
			"car_id": car.id,
			"name": car.name,
			"number": car.number,
			"team_id": car.team_id,
			"team_name": car.team_name,
			"is_player": car.is_player,
			"grid_pos": car.grid_pos,
			"laps_done": car.laps_done,
			"finished": car.finished,
			"finish_time": car.finish_time,
			"classified_time": car.classified_time,
			"penalty_seconds": car.penalty_seconds,
			"penalty_points": car.penalty_points,
			"best_lap": car.best_lap,
			"last_lap": car.last_lap,
			"lap_times": car.lap_times.duplicate(),
			"compounds": car.compounds_used.keys(),
			"pit_stops": car.pit_stop_count,
		})
	race_finished = true


func _compare_classification(a: CarState, b: CarState) -> bool:
	if a.finished and b.finished:
		if a.classified_time != b.classified_time:
			return a.classified_time < b.classified_time
		return finish_order.find(a.id) < finish_order.find(b.id)
	if a.finished != b.finished:
		return a.finished
	if a.distance != b.distance:
		return a.distance > b.distance
	return a.grid_pos < b.grid_pos


## Fast-forwards the rest of the race after the player has finished.
func finish_race_fast(max_sim_seconds: float = 240.0) -> void:
	if phase == "finished":
		return
	var steps: int = 0
	var max_steps: int = int(max_sim_seconds * TICK_RATE)
	while phase != "finished" and steps < max_steps:
		step({}, DT)
		steps += 1
	if phase != "finished":
		finish_race()


func player_finished() -> bool:
	if players.is_empty():
		return false
	for p in players:
		if not p.finished:
			return false
	return true


# ------------------------------------------------------------------ events
func add_steward_event(ev: StewardEvent) -> void:
	steward_events.append(ev)
	events_this_tick.append(ev)
	if ev.car_id != "" and car_by_id.has(ev.car_id):
		var car: CarState = car_by_id[ev.car_id]
		if ev.penalty_seconds > 0.0:
			car.penalty_seconds += ev.penalty_seconds
			if car.finished:
				car.classified_time = car.finish_time + car.penalty_seconds
		if ev.penalty_points > 0:
			car.penalty_points += ev.penalty_points
			if not car.finished:
				total_penalty_points += ev.penalty_points
			var ro: Dictionary = rules_cfg.get("repeat_offender", {})
			var thr: int = int(ro.get("points_threshold", 12))
			if car.penalty_points >= thr and not repeat_flagged.has(car.id):
				repeat_flagged[car.id] = true
				var drop: int = int(ro.get("grid_drop", 5))
				var ev2 := StewardEvent.new()
				ev2.tick = tick
				ev2.time = race_time
				ev2.car_id = car.id
				ev2.car_name = car.name
				ev2.type = "repeat_offender"
				ev2.kind = "points"
				ev2.message = "PENALTY POINTS: %d — %d PLACE GRID DROP NEXT RACE" % [car.penalty_points, drop]
				ev2.lap = car.laps_done
				steward_events.append(ev2)
				events_this_tick.append(ev2)


func _emit_system(type: String, kind: String, message: String, sector: int = -1) -> void:
	var ev := StewardEvent.new()
	ev.tick = tick
	ev.time = race_time
	ev.type = type
	ev.kind = kind
	ev.message = message
	ev.sector = sector
	add_steward_event(ev)


func _emit_car_event(car: CarState, kind: String, type: String, message: String) -> void:
	var ev := StewardEvent.new()
	ev.tick = tick
	ev.time = race_time
	ev.car_id = car.id
	ev.car_name = car.name
	ev.type = type
	ev.kind = kind
	ev.message = message
	ev.lap = car.laps_done
	add_steward_event(ev)


func mark_lap_deleted(car_id: String) -> void:
	lap_deleted[car_id] = true


func get_car(car_id: String) -> CarState:
	return car_by_id.get(car_id, null)


func player_car() -> CarState:
	if players.is_empty():
		return null
	return players[0]


# ------------------------------------------------------------------ snapshot
func _update_snapshot() -> void:
	var car_snaps: Array = []
	for car in cars:
		car_snaps.append(_car_snapshot(car))
	snapshot = {
		"tick": tick,
		"phase": phase,
		"race_time": race_time,
		"lights_on": lights_on,
		"lights_out": lights_out,
		"mode": mode,
		"total_laps": total_laps,
		"player_id": players[0].id if players.size() > 0 else "",
		"fastest_lap_id": fastest_lap_id,
		"fastest_lap_time": fastest_lap_time,
		"yellow_sectors": race_control.sector_yellow.duplicate(),
		"sc_active": race_control.sc_active,
		"sc_phase": race_control.sc_phase,
		"sc_s": race_control.sc_s,
		"cars": car_snaps,
		"classification": classification.duplicate(true),
	}


func _car_snapshot(car: CarState) -> Dictionary:
	return {
		"id": car.id,
		"name": car.name,
		"number": car.number,
		"team_id": car.team_id,
		"team_name": car.team_name,
		"is_player": car.is_player,
		"primary_color": car.primary_color,
		"secondary_color": car.secondary_color,
		"accent_color": car.accent_color,
		"pos": car.pos,
		"heading": car.heading,
		"speed": car.speed,
		"v_long": car.v_long,
		"height": car.height,
		"slope_pitch": car.slope_pitch,
		"bank": car.track_bank,
		"lateral": car.lateral,
		"s": car.s,
		"surface": car.surface,
		"on_kerb": car.on_kerb,
		"rumble": car.rumble,
		"on_track": car.on_track,
		"wrong_way": car.wrong_way,
		"rpm": car.rpm,
		"gear": car.gear,
		"throttle": car.throttle,
		"brake": car.brake,
		"steer": car.steer_in,
		"ers_energy": car.ers_energy,
		"ers_active": car.ers_active,
		"drs_active": car.drs_active,
		"drs_eligible": car.drs_eligible,
		"draft": car.draft,
		"limiter_active": car.limiter_active,
		"wheelspin": car.wheelspin,
		"accel_long": car.accel_long,
		"accel_lat": car.accel_lat,
		"yaw_rate": car.yaw_rate,
		"wall_impact": car.last_wall_impact,
		"lap": car.laps_done,
		"laps_done": car.laps_done,
		"started_lap": car.started_lap,
		"position": car.position,
		"grid_pos": car.grid_pos,
		"distance": car.distance,
		"current_lap_time": car.current_lap_time,
		"last_lap": car.last_lap,
		"best_lap": car.best_lap,
		"lap_times": car.lap_times.duplicate(),
		"last_sectors": car.last_sectors.duplicate(),
		"best_sectors": car.best_sectors.duplicate(),
		"sector_index": car.sector_index,
		"gap_ahead": car.gap_ahead,
		"gap_behind": car.gap_behind,
		"gap_leader": car.gap_leader,
		"compound": car.tyres.compound,
		"wear": car.tyres.wear,
		"tyre_temp": car.tyres.temperature_c,
		"tyre_grip": car.tyres.grip_multiplier(tyres_cfg),
		"tyre_remaining_m": car.tyres.remaining_life_m(tyres_cfg),
		"tyre_in_window": car.tyres.is_in_window(tyres_cfg),
		"compounds_used": car.compounds_used.keys(),
		"finished": car.finished,
		"finish_time": car.finish_time,
		"classified_time": car.classified_time,
		"penalty_seconds": car.penalty_seconds,
		"penalty_points": car.penalty_points,
		"warnings": car.warnings,
		"overtakes": car.overtakes,
		"in_pit": car.in_pit,
		"pit_pending": car.pit_pending,
		"pit_stop_active": car.pit_stop_active,
		"pit_stop_timer": car.pit_stop_timer,
		"pit_compound": car.pit_compound,
		"pit_stopped_this_visit": car.pit_stopped_this_visit,
		"pit_box_s": float(track.pit.box_s),
		"blue_flag": car.blue_flag,
		"in_yellow_sector": car.in_yellow_sector,
		"lapped_by": car.lapped_by_id,
		"car_count": cars.size(),
	}
