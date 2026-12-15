extends GutTest
## Milestone M8 checks: stuck-car recovery, yellow flags, the safety car period,
## DRS and ERS. Uses wide synthetic ovals so the checks do not depend on a real
## track layout, plus Sunny Side for the DRS zone.

const Fixtures = preload("res://tests/support/fixtures.gd")
const DT: float = 1.0 / 60.0

var track: TrackModel


func before_each() -> void:
	track = Fixtures.oval_track(150.0)


func _make_session(seed_value: int = 7) -> RaceSession:
	return RaceSession.new(Fixtures.race_config(3, "pro", "race", "standard", false), track, Fixtures.solo_player_grid(), seed_value)


func _two_player_grid() -> Array:
	var base: Dictionary = (Fixtures.solo_player_grid() as Array)[0]
	var a: Dictionary = base.duplicate(true)
	a["id"] = "p1"
	a["name"] = "Car One"
	a["grid_pos"] = 0
	a["is_player"] = true
	a["is_ai"] = false
	var b: Dictionary = base.duplicate(true)
	b["id"] = "p2"
	b["name"] = "Car Two"
	b["grid_pos"] = 1
	b["is_player"] = true
	b["is_ai"] = false
	return [a, b]


func _make_two_player_session(seed_value: int = 7) -> RaceSession:
	return RaceSession.new(Fixtures.race_config(3, "pro", "race", "standard", false), track, _two_player_grid(), seed_value)


func _place(car: CarState, s: float, lateral: float, speed: float) -> void:
	var p: Vector3 = track.pos_at(s)
	var r: Vector3 = track.right_at(s)
	var tan: Vector3 = track.tangent_at(s)
	car.s = s
	car.lateral = lateral
	car.pos = Vector2(p.x + r.x * lateral, p.z + r.z * lateral)
	car.heading = atan2(tan.z, tan.x)
	car.track_index = track.nearest_index(car.pos.x, car.pos.y)
	car.vel = Vector2(cos(car.heading), sin(car.heading)) * speed
	car.speed = speed
	car.v_long = speed
	car.v_lat = 0.0
	car.height = p.y


## Steering controller that aims at a point ahead on the track at a target lateral offset.
func _line_input(car: CarState, lat_target: float, throttle: float, brake: float = 0.0) -> DriverInput:
	var look: float = 10.0 + car.speed * 0.4
	var s_look: float = track.wrap_s(car.s + look)
	var p: Vector3 = track.pos_at(s_look)
	var r: Vector3 = track.right_at(s_look)
	var target := Vector2(p.x + r.x * lat_target, p.z + r.z * lat_target)
	var to_t: Vector2 = target - car.pos
	var err: float = wrapf(atan2(to_t.y, to_t.x) - car.heading, -PI, PI)
	return Fixtures.make_input(clampf(err * 1.9, -1.0, 1.0), throttle, brake)


func _events_of(session: RaceSession, car_id: String, type_name: String) -> int:
	var n: int = 0
	for ev_obj in session.steward_events:
		var ev: StewardEvent = ev_obj
		if ev.car_id == car_id and ev.type == type_name:
			n += 1
	return n


func _has_message(session: RaceSession, prefix: String) -> float:
	for ev_obj in session.steward_events:
		var ev: StewardEvent = ev_obj
		if ev.message.begins_with(prefix):
			return ev.time
	return -1.0


# ---------------------------------------------------------------- stuck recovery
func test_stuck_car_is_recovered_by_marshal() -> void:
	var session: RaceSession = _make_session(7)
	Fixtures.skip_grid(session)
	var car: CarState = session.player_car()
	assert_eq(session.phase, "racing", "race is running")
	for i in 120:
		var a: Array = Fixtures.autopilot_inputs(car, track)
		session.step({car.id: Fixtures.make_input(float(a[0]), float(a[1]), float(a[2]))}, DT)
	assert_gt(car.speed, 15.0, "car is moving before the stop")
	var braking: DriverInput = Fixtures.make_input(0.0, 0.0, 1.0)
	for i in 180:
		session.step({car.id: braking}, DT)
	assert_lt(car.speed, 1.2, "car is stopped on track")
	var recovered: bool = false
	for i in 300:
		session.step({car.id: braking}, DT)
		if car.recovery_grace > 0.0:
			recovered = true
			break
	assert_true(recovered, "stopped car is recovered after stuck_recover_s")
	assert_almost_eq(car.speed, 10.0, 0.5, "recovered car rejoins at recovery speed")
	assert_eq(car.lateral, 0.0, "recovered car is back on the centre line")
	assert_eq(car.stuck_timer, 0.0, "stuck timer resets after recovery")


# ---------------------------------------------------------------- yellow flag and safety car
func test_stopped_car_brings_yellow_then_safety_car_and_green() -> void:
	var session: RaceSession = _make_session(8)
	Fixtures.skip_grid(session)
	var car: CarState = session.player_car()
	var yellow_at: float = -1.0
	var sc_at: float = -1.0
	var holding: DriverInput = Fixtures.make_input(0.0, 0.0, 1.0)
	for i in 60 * 45:
		var inp: DriverInput = holding
		if sc_at > 0.0:
			# After the recovery the driver gets going again so the track can clear.
			inp = _line_input(car, 0.0, 0.5)
			if car.speed > 30.0:
				inp.throttle = 0.0
				inp.brake = 0.3
		session.step({car.id: inp}, DT)
		if yellow_at < 0.0 or sc_at < 0.0:
			for ev_obj in session.events_this_tick:
				var ev: StewardEvent = ev_obj
				if ev.message.begins_with("YELLOW FLAG SECTOR") and yellow_at < 0.0:
					yellow_at = ev.time
				if ev.message == "SAFETY CAR DEPLOYED" and sc_at < 0.0:
					sc_at = ev.time
		if sc_at > 0.0 and _has_message(session, "GREEN FLAG") > 0.0:
			break
	var sc_in_at: float = _has_message(session, "SAFETY CAR IN THIS LAP")
	var green_at: float = _has_message(session, "GREEN FLAG")
	assert_gt(yellow_at, 0.0, "yellow flag is shown for a car stopped on track")
	assert_gt(sc_at, yellow_at, "safety car is deployed after the stopped car")
	assert_gt(sc_in_at, sc_at, "safety car is called in once the track clears")
	assert_gt(green_at, sc_in_at, "green flag follows when the safety car crosses the line")
	assert_gte(green_at - sc_at, 11.0, "safety car period lasts at least min_sc_seconds")
	assert_false(session.race_control.sc_active, "safety car is back in at the end")


# ---------------------------------------------------------------- yellow flag overtakes
func test_passing_a_stopped_car_under_yellow_is_not_penalised() -> void:
	track = Fixtures.oval_track(500.0)
	var session: RaceSession = _make_two_player_session(21)
	Fixtures.skip_grid(session)
	var stopped: CarState = session.get_car("p1")
	var mover: CarState = session.get_car("p2")
	_place(stopped, 390.0, 3.0, 0.0)
	_place(mover, 300.0, -3.0, 24.0)
	var saw_yellow: bool = false
	for i in 360:
		var in1: DriverInput = Fixtures.make_input(0.0, 0.0, 1.0)
		var in2: DriverInput = _line_input(mover, -3.0, 0.45)
		if mover.speed > 27.0:
			in2.throttle = 0.0
			in2.brake = 0.3
		session.step({stopped.id: in1, mover.id: in2}, DT)
		for y_obj in session.snapshot.get("yellow_sectors", []):
			if bool(y_obj):
				saw_yellow = true
	assert_true(saw_yellow, "yellow flag is active while the car is stopped")
	assert_gte(mover.overtakes, 1, "moving car passed the stopped car")
	assert_eq(_events_of(session, "p2", "yellow_flag"), 0, "no yellow-flag penalty for passing a stopped or recovered car")


func test_passing_a_moving_car_under_yellow_gives_one_penalty() -> void:
	track = Fixtures.oval_track(500.0)
	var session: RaceSession = _make_two_player_session(22)
	Fixtures.skip_grid(session)
	var slow: CarState = session.get_car("p1")
	var fast: CarState = session.get_car("p2")
	_place(slow, 395.0, 3.5, 21.0)
	_place(fast, 380.0, -3.5, 30.0)
	var sec: int = track.sector_of(390.0)
	for i in 150:
		# Keep the sector yellow for the whole pass (no stopped car in this check).
		session.race_control.sector_yellow[sec] = true
		session.race_control.sector_clear_timers[sec] = 0.0
		var in1: DriverInput = _line_input(slow, 3.5, 0.25)
		if slow.speed > 22.0:
			in1.throttle = 0.0
			in1.brake = 0.2
		var in2: DriverInput = _line_input(fast, -3.5, 0.4)
		if fast.speed > 31.0:
			in2.throttle = 0.0
			in2.brake = 0.2
		session.step({slow.id: in1, fast.id: in2}, DT)
	assert_gte(fast.overtakes, 1, "faster car passed the slower car")
	assert_eq(_events_of(session, "p2", "yellow_flag"), 1, "overtaking a car at pace under yellow gives one penalty")
	assert_gt(fast.penalty_seconds, 0.0, "penalty seconds are added to the car")


# ---------------------------------------------------------------- ERS and DRS
func test_ers_boost_uses_energy_and_adds_speed() -> void:
	# ERS adds engine power, so it only shows at speeds where the car is power limited (above about 55 m/s).
	track = Fixtures.oval_track(1500.0)
	var with_ers: RaceSession = _make_session(5)
	var no_ers: RaceSession = _make_session(5)
	Fixtures.skip_grid(with_ers)
	Fixtures.skip_grid(no_ers)
	var c_on: CarState = with_ers.player_car()
	var c_off: CarState = no_ers.player_car()
	var e_start_on: float = c_on.ers_energy
	var e_start_off: float = c_off.ers_energy
	_place(c_on, 300.0, 0.0, 75.0)
	_place(c_off, 300.0, 0.0, 75.0)
	for i in 90:
		var i_on: DriverInput = _line_input(c_on, 0.0, 1.0)
		i_on.ers = true
		var i_off: DriverInput = _line_input(c_off, 0.0, 1.0)
		i_off.ers = false
		with_ers.step({c_on.id: i_on}, DT)
		no_ers.step({c_off.id: i_off}, DT)
	assert_true(c_on.ers_active, "ERS is active while held with full throttle")
	assert_lt(c_on.ers_energy, e_start_on - 0.2, "ERS drains energy while it is used")
	assert_gte(c_off.ers_energy, e_start_off - 0.001, "ERS energy does not drain when ERS is off")
	assert_gt(c_on.speed, c_off.speed + 0.15, "ERS boost makes the car faster")


func test_drs_activates_in_a_zone_within_one_second_of_a_car_ahead() -> void:
	track = Fixtures.real_track("sunny_side")
	var session: RaceSession = _make_two_player_session(33)
	Fixtures.skip_grid(session)
	var leader: CarState = session.get_car("p1")
	var follower: CarState = session.get_car("p2")
	var s_drs: float = -1.0
	for k in range(50, 4000):
		var s: float = track.length * float(k) / 4000.0
		if track.in_drs(s) and track.in_drs(track.wrap_s(s + 25.0)):
			s_drs = s
			break
	assert_ne(s_drs, -1.0, "sunny_side has a DRS stretch")
	_place(leader, track.wrap_s(s_drs + 18.0), 0.0, 45.0)
	_place(follower, s_drs, 0.0, 45.0)
	for i in 3:
		var i1: DriverInput = _line_input(leader, 0.0, 1.0)
		var i2: DriverInput = _line_input(follower, 0.0, 1.0)
		session.step({leader.id: i1, follower.id: i2}, DT)
	assert_true(follower.drs_eligible, "follower within one second of the car ahead is DRS eligible")
	assert_true(follower.drs_active, "DRS is active in the DRS zone at full throttle")
