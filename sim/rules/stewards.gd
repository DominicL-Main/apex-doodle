class_name Stewards
extends RefCounted
## Data-driven virtual stewards. Every rule reads config/rules.json and emits
## StewardEvent objects through the session (banners, penalty clock, report).

var cfg: Dictionary = {}
var strictness: String = "standard"
var penalty_scale: float = 1.0
var extra_warnings: int = 0
var states: Dictionary = {}


func _init(rules_cfg: Dictionary, strictness_name: String = "standard") -> void:
	cfg = rules_cfg
	var st_all: Dictionary = rules_cfg.get("strictness", {})
	if st_all.has(strictness_name):
		strictness = strictness_name
	else:
		strictness = "standard"
	var st: Dictionary = st_all.get(strictness, {"extra_warnings": 0, "penalty_scale": 1.0})
	extra_warnings = int(st.get("extra_warnings", 0))
	penalty_scale = float(st.get("penalty_scale", 1.0))


func state(car_id: String) -> Dictionary:
	if not states.has(car_id):
		states[car_id] = {
			"warnings": 0,
			"was_off": false,
			"last_off_tick": -100000,
			"off_pos": 1,
			"pending_giveback": false,
			"giveback_target": 1,
			"giveback_deadline_tick": 0,
			"pit_overspeed_kph": 0.0,
			"false_start_done": false,
			"yellow_penalty_tick": -100000,
			"blue_timer": 0.0,
			"blue_warned": false,
			"collision_tick": -100000,
		}
	return states[car_id]


func _scaled(seconds: float) -> float:
	return snappedf(seconds * penalty_scale, 0.5)


func _emit(session: RefCounted, car: CarState, type: String, kind: String, message: String,
		seconds: float = 0.0, points: int = 0, sector: int = -1) -> StewardEvent:
	var ev := StewardEvent.new()
	ev.tick = session.tick
	ev.time = session.race_time
	ev.car_id = car.id
	ev.car_name = car.name
	ev.type = type
	ev.kind = kind
	ev.message = message
	ev.penalty_seconds = seconds
	ev.penalty_points = points
	ev.lap = car.laps_done
	ev.sector = sector
	session.add_steward_event(ev)
	return ev


# ---------------------------------------------------------------- track limits
func check_track_limits(car: CarState, session: RefCounted) -> void:
	if session.phase != "racing" or car.finished or car.in_pit:
		return
	var st: Dictionary = state(car.id)
	var tl: Dictionary = cfg.track_limits
	var cooldown_ticks: float = float(tl.get("cooldown_seconds", 1.5)) * 60.0
	if not car.on_track:
		if not st.was_off and float(session.tick - int(st.last_off_tick)) > cooldown_ticks:
			st.was_off = true
			st.last_off_tick = session.tick
			st.warnings = int(st.warnings) + 1
			st.off_pos = car.position
			car.warnings = int(st.warnings)
			var allowed: int = maxi(0, int(tl.get("warnings_before_penalty", 2)) + extra_warnings)
			if int(st.warnings) <= allowed:
				_emit(session, car, "track_limits", "warning",
					"TRACK LIMITS: WARNING %d of %d" % [int(st.warnings), allowed])
			else:
				if session.mode == "qualifying":
					_emit(session, car, "track_limits", "penalty", "TRACK LIMITS: LAP TIME DELETED")
					session.mark_lap_deleted(car.id)
				else:
					var sec: float = _scaled(float(tl.get("penalty_seconds", 5.0)))
					_emit(session, car, "track_limits", "penalty",
						"%.0f SECOND PENALTY: TRACK LIMITS" % sec, sec, 0)
	else:
		st.was_off = false


# ---------------------------------------------------------------- corner cutting
func check_corner_cuts(car: CarState, session: RefCounted) -> void:
	if session.phase != "racing" or car.finished or car.in_pit:
		return
	var cc: Dictionary = cfg.corner_cut
	if not bool(cc.get("enabled", true)):
		return
	var st: Dictionary = state(car.id)
	if bool(st.pending_giveback):
		if car.position >= int(st.giveback_target):
			st.pending_giveback = false
			st.off_pos = car.position
			_emit(session, car, "corner_cut", "info", "POSITION GIVEN BACK")
		elif session.tick >= int(st.giveback_deadline_tick):
			st.pending_giveback = false
			var sec_cut: float = _scaled(float(cc.get("penalty_seconds", 5.0)))
			_emit(session, car, "corner_cut", "penalty",
				"%.0f SECOND PENALTY: CUTTING THE CORNER" % sec_cut, sec_cut, 0)
	elif not car.on_track and car.position < int(st.off_pos):
		# Gained a place while off the track: must give it back.
		st.pending_giveback = true
		st.giveback_target = int(st.off_pos)
		st.giveback_deadline_tick = session.tick + int(float(cc.get("give_back_seconds", 4.0)) * 60.0)
		_emit(session, car, "corner_cut", "warning", "GIVE BACK POSITION OR FACE A PENALTY")


# ---------------------------------------------------------------- collisions
func on_collision(info: Dictionary, session: RefCounted) -> void:
	var cc: Dictionary = cfg.collisions
	var impulse: float = float(info.get("impulse", 0.0))
	if impulse < float(cc.get("racing_incident_impulse", 800.0)):
		return
	var by_id: Dictionary = session.car_by_id
	if not by_id.has(info.front_id) or not by_id.has(info.rear_id):
		return
	var a: CarState = by_id[info.front_id]
	var b: CarState = by_id[info.rear_id]
	var gap_m: float = float(info.get("gap_m", 0.0))
	var lat_front: float = float(info.get("front_lateral", 0.0))
	var lat_rear: float = float(info.get("rear_lateral", 0.0))
	var steer_front: float = float(info.get("front_steer", 0.0))
	var steer_rear: float = float(info.get("rear_steer", 0.0))
	var thr: float = float(cc.get("side_by_side_steer_delta", 0.35))
	var side_by_side: bool = gap_m < 1.6 and absf(lat_front - lat_rear) < 3.0
	var fault: CarState = null
	var fault_desc: String = ""
	if side_by_side:
		# The car that steers into the other is at fault.
		if lat_front < lat_rear and steer_front > thr:
			fault = a
		elif lat_front > lat_rear and steer_front < -thr:
			fault = a
		elif lat_rear < lat_front and steer_rear > thr:
			fault = b
		elif lat_rear > lat_front and steer_rear < -thr:
			fault = b
		if fault != null:
			fault_desc = "steered into the other car"
	else:
		var front_abnormal: bool = float(info.get("front_decel", 0.0)) > float(cc.get("abnormal_brake_decel", 26.0)) \
			and absf(float(info.get("curvature", 0.0))) < float(cc.get("abnormal_brake_curvature", 0.0045))
		if front_abnormal:
			fault = a
			fault_desc = "braked abnormally hard"
		else:
			fault = b
			fault_desc = "ran into the car ahead"
	if fault == null:
		_emit(session, a, "collision", "incident",
			"RACING INCIDENT: CONTACT BETWEEN %s AND %s" % [a.name, b.name])
		return
	var fs: Dictionary = state(fault.id)
	if session.tick - int(fs.collision_tick) < int(float(cc.get("cooldown_seconds", 1.0)) * 60.0):
		return
	fs.collision_tick = session.tick
	var major: bool = impulse >= float(cc.get("major_impulse", 9000.0))
	var sec: float = _scaled(float(cc.get("major_penalty_seconds", 10.0)) if major else float(cc.get("minor_penalty_seconds", 5.0)))
	var pts: int = int(cc.get("major_points", 2)) if major else int(cc.get("minor_points", 1))
	var msg: String = "%.0f SECOND PENALTY: CAUSING A COLLISION%s" % [sec, " (MAJOR)" if major else ""]
	_emit(session, fault, "collision", "penalty", msg, sec, pts)


# ---------------------------------------------------------------- pit lane speeding
func check_pit(car: CarState, session: RefCounted, _dt: float) -> void:
	if not car.in_pit or car.pit_stop_active:
		return
	var ps: Dictionary = cfg.pit_speeding
	var limit_mps: float = float(session.track.pit.limit_mps)
	var tolerance_kph: float = float(ps.get("tolerance_kph", 0.5))
	var overspeed_kph: float = (car.speed - limit_mps) * 3.6
	if overspeed_kph > tolerance_kph:
		var st: Dictionary = state(car.id)
		st.pit_overspeed_kph = maxf(float(st.pit_overspeed_kph), overspeed_kph)


func _pit_speeding_penalty(car: CarState, session: RefCounted, overspeed_kph: float) -> void:
	var ps: Dictionary = cfg.pit_speeding
	var steps: float = floor(overspeed_kph / 10.0)
	var sec: float = minf(float(ps.get("cap_seconds", 15.0)),
		float(ps.get("base_seconds", 5.0)) + steps * float(ps.get("extra_per_10kph", 2.0)))
	sec = _scaled(sec)
	_emit(session, car, "pit_speeding", "penalty",
		"%.0f SECOND PENALTY: PIT LANE SPEEDING (+%.0f km/h)" % [sec, overspeed_kph], sec, 0)


func on_pit_exit(car: CarState, session: RefCounted) -> void:
	var st: Dictionary = state(car.id)
	var over: float = float(st.pit_overspeed_kph)
	st.pit_overspeed_kph = 0.0
	if over > float(cfg.pit_speeding.get("tolerance_kph", 0.5)):
		_pit_speeding_penalty(car, session, over)


# ---------------------------------------------------------------- false start
func on_false_start(car: CarState, jump_m: float, session: RefCounted) -> void:
	var st: Dictionary = state(car.id)
	if bool(st.false_start_done):
		return
	st.false_start_done = true
	var fs: Dictionary = cfg.false_start
	if jump_m > float(fs.get("big_jump_m", 2.5)):
		var sec_sg: float = float(fs.get("stop_go_seconds", 10.0))
		_emit(session, car, "false_start", "stop_go",
			"STOP-GO PENALTY: FALSE START (JUMPED THE START)", sec_sg, 0)
	else:
		var sec: float = _scaled(float(fs.get("penalty_seconds", 5.0)))
		_emit(session, car, "false_start", "penalty",
			"%.0f SECOND PENALTY: FALSE START" % sec, sec, 0)


# ---------------------------------------------------------------- yellow flag overtake
func on_yellow_overtake(car: CarState, session: RefCounted) -> void:
	var st: Dictionary = state(car.id)
	if session.tick - int(st.yellow_penalty_tick) < 180:
		return
	st.yellow_penalty_tick = session.tick
	var sec: float = _scaled(float(cfg.yellow_flag.get("overtake_penalty_seconds", 5.0)))
	_emit(session, car, "yellow_flag", "penalty",
		"%.0f SECOND PENALTY: OVERTAKING UNDER YELLOW FLAG" % sec, sec, 0)


# ---------------------------------------------------------------- blue flags
func check_blue(car: CarState, session: RefCounted, dt: float) -> void:
	if car.finished or session.phase != "racing":
		return
	var st: Dictionary = state(car.id)
	if car.blue_flag and not car.in_pit:
		st.blue_timer = float(st.blue_timer) + dt
		var bf: Dictionary = cfg.blue_flag
		if float(st.blue_timer) >= float(bf.get("yield_seconds", 4.0)):
			if bool(bf.get("warning_first", true)) and not bool(st.blue_warned):
				st.blue_warned = true
				st.blue_timer = 0.0
				_emit(session, car, "blue_flag", "warning", "BLUE FLAG: LET THE LAPPING CAR PASS")
			else:
				st.blue_warned = false
				st.blue_timer = 0.0
				var sec: float = _scaled(float(bf.get("penalty_seconds", 5.0)))
				_emit(session, car, "blue_flag", "penalty",
					"%.0f SECOND PENALTY: IGNORING BLUE FLAGS" % sec, sec, 0)
	else:
		st.blue_timer = 0.0
		st.blue_warned = false


# ---------------------------------------------------------------- end of race
func finalize(session: RefCounted) -> void:
	for car_obj in session.cars:
		var car: CarState = car_obj
		# Any pit lane overspeed still pending when the race ends.
		var st: Dictionary = state(car.id)
		if float(st.pit_overspeed_kph) > float(cfg.pit_speeding.get("tolerance_kph", 0.5)):
			var over: float = float(st.pit_overspeed_kph)
			st.pit_overspeed_kph = 0.0
			_pit_speeding_penalty(car, session, over)
		# Mandatory tyre rule.
		var mt: Dictionary = cfg.mandatory_tyres
		if session.total_laps >= int(mt.get("min_race_laps", 3)) and car.compounds_used.size() < int(mt.get("compounds_required", 2)):
			var sec: float = _scaled(float(mt.get("penalty_seconds", 10.0)))
			_emit(session, car, "mandatory_tyres", "penalty",
				"%.0f SECOND PENALTY: MANDATORY TYRE RULE (USE TWO COMPOUNDS)" % sec, sec, 0)
			if car.finished:
				car.classified_time = car.finish_time + car.penalty_seconds
