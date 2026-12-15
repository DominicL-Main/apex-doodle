class_name RaceControl
extends RefCounted
## Yellow flags, sector clears and the virtual safety car.
## Emits plain event dictionaries into `pending_events`; the session turns them
## into StewardEvents.

var cfg: Dictionary = {}
var track: TrackModel
var sectors: int = 3
var sector_yellow: Array[bool] = []
var sector_clear_timers: Array[float] = []
var stopped_timers: Dictionary = {}
var stopped_sector: Dictionary = {}

var sc_active: bool = false
var sc_phase: String = "inactive"   # inactive, deployed, returning
var sc_s: float = 0.0
var sc_timer: float = 0.0
var sc_clear_timer: float = 0.0
var sc_speed_limit: float = 46.0
var sc_return_armed: bool = false
var pending_events: Array = []
var had_safety_car: bool = false


func _init(rules_cfg: Dictionary, p_track: TrackModel) -> void:
	cfg = rules_cfg
	track = p_track
	sectors = maxi(2, track.sector_count())
	sector_yellow.resize(sectors)
	sector_clear_timers.resize(sectors)
	for i in sectors:
		sector_yellow[i] = false
		sector_clear_timers[i] = 0.0
	sc_speed_limit = minf(float(cfg.get("safety_car", {}).get("max_speed_mps", 46.0)),
		float(cfg.get("safety_car", {}).get("max_speed_mps", 46.0)))


func reset() -> void:
	for i in sectors:
		sector_yellow[i] = false
		sector_clear_timers[i] = 0.0
	stopped_timers.clear()
	stopped_sector.clear()
	sc_active = false
	sc_phase = "inactive"
	sc_timer = 0.0
	sc_clear_timer = 0.0
	pending_events.clear()


func _emit(type: String, message: String, sector: int = -1) -> void:
	pending_events.append({"type": type, "message": message, "sector": sector})


func deploy_safety_car(session: RefCounted) -> void:
	if sc_active or not bool(cfg.safety_car.get("enabled", true)):
		return
	var leader: CarState = null
	for car_obj in session.cars:
		var car: CarState = car_obj
		if car.finished or car.in_pit:
			continue
		if leader == null or car.distance > leader.distance:
			leader = car
	var base_s: float = leader.s if leader != null else 0.0
	sc_active = true
	sc_phase = "deployed"
	sc_s = track.wrap_s(base_s + 25.0)
	sc_timer = 0.0
	sc_clear_timer = 0.0
	sc_return_armed = false
	had_safety_car = true
	for i in sectors:
		sector_yellow[i] = true
	_emit("safety_car", "SAFETY CAR DEPLOYED")


func _end_safety_car() -> void:
	sc_active = false
	sc_phase = "inactive"
	sc_return_armed = false
	for i in sectors:
		sector_yellow[i] = false
		sector_clear_timers[i] = 0.0
	_emit("flag", "GREEN FLAG: SAFETY CAR IN, TRACK CLEAR")


func update(session: RefCounted, dt: float) -> void:
	if session.phase != "racing":
		return
	var sc_cfg: Dictionary = cfg.safety_car
	var yellow_cfg: Dictionary = cfg.yellow_flag
	var stop_speed: float = float(sc_cfg.get("stopped_speed_mps", 4.0))
	var yellow_after: float = float(sc_cfg.get("stopped_seconds_yellow", 1.0))
	var sc_after: float = float(sc_cfg.get("stopped_seconds_sc", 4.0))
	var any_stopped: bool = false

	for car_obj in session.cars:
		var car: CarState = car_obj
		if car.finished or car.in_pit:
			continue
		var stopped: bool = car.speed < stop_speed
		if stopped:
			any_stopped = true
			var prev: float = float(stopped_timers.get(car.id, 0.0))
			var now: float = prev + dt
			stopped_timers[car.id] = now
			var sec_idx: int = track.sector_of(car.s)
			stopped_sector[car.id] = sec_idx
			if not sc_active:
				if now >= yellow_after and not sector_yellow[sec_idx]:
					sector_yellow[sec_idx] = true
					sector_clear_timers[sec_idx] = 0.0
					_emit("flag", "YELLOW FLAG SECTOR %d" % (sec_idx + 1), sec_idx)
				if now >= sc_after and bool(sc_cfg.get("enabled", true)):
					deploy_safety_car(session)
		else:
			if stopped_timers.has(car.id):
				stopped_timers.erase(car.id)
				stopped_sector.erase(car.id)

	# Sector clears (only when no safety car)
	if not sc_active:
		var clear_after: float = float(yellow_cfg.get("sector_clear_seconds", 2.0))
		for sec_idx in sectors:
			if not sector_yellow[sec_idx]:
				continue
			var has_stopped: bool = false
			for id_obj in stopped_sector.keys():
				if int(stopped_sector[id_obj]) == sec_idx and stopped_timers.has(id_obj):
					has_stopped = true
					break
			if has_stopped:
				sector_clear_timers[sec_idx] = 0.0
			else:
				sector_clear_timers[sec_idx] += dt
				if sector_clear_timers[sec_idx] >= clear_after:
					sector_yellow[sec_idx] = false
					sector_clear_timers[sec_idx] = 0.0
					_emit("flag", "SECTOR %d CLEAR" % (sec_idx + 1), sec_idx)
	else:
		# Safety car running: move it along the track.
		var prev_sc_s: float = sc_s
		sc_timer += dt
		sc_s = track.wrap_s(sc_s + sc_speed_limit * dt)
		if not any_stopped:
			sc_clear_timer += dt
		else:
			sc_clear_timer = 0.0
		var min_time: float = float(sc_cfg.get("min_sc_seconds", 12.0))
		if sc_phase == "deployed" and sc_clear_timer >= float(sc_cfg.get("clear_seconds", 3.0)) and sc_timer >= min_time:
			sc_phase = "returning"
			sc_return_armed = true
			_emit("safety_car", "SAFETY CAR IN THIS LAP")
		if sc_phase == "returning" and prev_sc_s > sc_s:
			# The safety car crossed the start/finish line and comes in.
			_end_safety_car()


func is_sector_yellow(s: float) -> bool:
	return sector_yellow[track.sector_of(s)]


func drain_events() -> Array:
	var out: Array = pending_events.duplicate()
	pending_events.clear()
	return out
