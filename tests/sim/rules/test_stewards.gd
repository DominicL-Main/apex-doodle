extends GutTest
## Stewards rule checks (Section 6 and Section 11 of the build plan):
## track limits warn -> warn -> time penalty, collision fault, pit speeding,
## false start, and strictness scaling.

const Fixtures = preload("res://tests/support/fixtures.gd")
const DT: float = 1.0 / 60.0


func _solo_session(track: TrackModel, strictness: String = "standard", mode: String = "race", laps: int = 3, auto_pit: bool = false) -> RaceSession:
	var cfg: Dictionary = Fixtures.race_config(laps, "pro", mode, strictness, auto_pit)
	var grid: Array = Fixtures.solo_player_grid("rustbucket", "medium")
	var session := RaceSession.new(cfg, track, grid, 777)
	Fixtures.skip_grid(session, 900)
	return session


func _ai_session(track: TrackModel, laps: int = 3) -> RaceSession:
	var cfg: Dictionary = Fixtures.race_config(laps, "pro", "race", "standard", false)
	var session := RaceSession.new(cfg, track, Fixtures.all_ai_grid("pro"), 777)
	Fixtures.skip_grid(session, 900)
	return session


func _events_of_type(session: RaceSession, type_name: String) -> Array:
	var out: Array = []
	for ev in session.steward_events:
		if ev.type == type_name:
			out.append(ev)
	return out


func _force_track_limit_offence(session: RaceSession, car: CarState) -> StewardEvent:
	# Back on track resets the "was off" latch, then go off again after the cooldown.
	car.on_track = true
	session.stewards.check_track_limits(car, session)
	session.tick += 300
	car.on_track = false
	session.stewards.check_track_limits(car, session)
	return session.steward_events[session.steward_events.size() - 1]


func test_track_limit_geometry_helper() -> void:
	var track: TrackModel = Fixtures.oval_track()
	var s: float = track.length * 0.25
	var hw: float = track.half_width_at(s)
	assert_false(track.track_limit_exceeded(s, 0.0), "centre of the track is inside the limits")
	assert_false(track.track_limit_exceeded(s, hw), "on the white line is inside the limits")
	assert_false(track.track_limit_exceeded(s, hw + 1.0), "two wheels over the line is not a track limits offence")
	assert_true(track.track_limit_exceeded(s, hw + 1.4), "all four wheels over the line is a track limits offence")


func test_track_limits_warn_twice_then_penalty_on_third_offence() -> void:
	var track: TrackModel = Fixtures.oval_track()
	var session: RaceSession = _solo_session(track)
	assert_eq(session.phase, "racing", "session is racing")
	var car: CarState = session.player_car()
	assert_not_null(car, "player car exists")
	assert_eq(car.penalty_seconds, 0.0, "no penalty at the start")

	var ev1: StewardEvent = _force_track_limit_offence(session, car)
	assert_eq(ev1.type, "track_limits", "first offence is a track limits event")
	assert_eq(ev1.kind, "warning", "first offence is a warning")
	assert_eq(ev1.message, "TRACK LIMITS: WARNING 1 of 2", "first warning message names the limit")
	assert_eq(ev1.penalty_seconds, 0.0, "warning carries no time penalty")
	assert_eq(car.penalty_seconds, 0.0, "no penalty after the first warning")

	var ev2: StewardEvent = _force_track_limit_offence(session, car)
	assert_eq(ev2.kind, "warning", "second offence is a warning")
	assert_eq(ev2.message, "TRACK LIMITS: WARNING 2 of 2", "second warning message")
	assert_eq(car.penalty_seconds, 0.0, "no penalty after the second warning")

	var ev3: StewardEvent = _force_track_limit_offence(session, car)
	assert_eq(ev3.type, "track_limits", "third offence is a track limits event")
	assert_eq(ev3.kind, "penalty", "third offence is a time penalty")
	assert_almost_eq(ev3.penalty_seconds, 5.0, 0.001, "third offence carries 5 seconds")
	assert_string_contains(ev3.message, "5 SECOND PENALTY: TRACK LIMITS")
	assert_almost_eq(car.penalty_seconds, 5.0, 0.001, "car penalty clock shows 5 seconds")

	var ev4: StewardEvent = _force_track_limit_offence(session, car)
	assert_eq(ev4.kind, "penalty", "further offences are penalties too")
	assert_almost_eq(car.penalty_seconds, 10.0, 0.001, "further offences add 5 seconds each")

	var warnings: int = 0
	var penalties: int = 0
	for ev in _events_of_type(session, "track_limits"):
		if ev.kind == "warning":
			warnings += 1
		elif ev.kind == "penalty":
			penalties += 1
	assert_eq(warnings, 2, "exactly two warnings before penalties start")
	assert_eq(penalties, 2, "two penalties after four offences")


func test_cooldown_prevents_double_counting_one_excursion() -> void:
	var track: TrackModel = Fixtures.oval_track()
	var session: RaceSession = _solo_session(track)
	var car: CarState = session.player_car()
	car.on_track = true
	session.stewards.check_track_limits(car, session)
	car.on_track = false
	session.stewards.check_track_limits(car, session)
	assert_eq(_events_of_type(session, "track_limits").size(), 1, "first excursion is counted")
	# Staying off track for several ticks is still the same excursion.
	session.tick += 5
	session.stewards.check_track_limits(car, session)
	assert_eq(_events_of_type(session, "track_limits").size(), 1, "staying off track does not count twice")
	# Back on track for an instant, then off again inside the 1.5 s cooldown: not a new offence.
	car.on_track = true
	session.stewards.check_track_limits(car, session)
	car.on_track = false
	session.tick += 5
	session.stewards.check_track_limits(car, session)
	assert_eq(_events_of_type(session, "track_limits").size(), 1, "the cooldown stops double counting")
	# After the cooldown the next excursion counts again.
	car.on_track = true
	session.stewards.check_track_limits(car, session)
	car.on_track = false
	session.tick += 120
	session.stewards.check_track_limits(car, session)
	assert_eq(_events_of_type(session, "track_limits").size(), 2, "a new excursion after the cooldown counts")


func test_track_limits_in_qualifying_delete_the_lap_time() -> void:
	var track: TrackModel = Fixtures.oval_track()
	var session: RaceSession = _solo_session(track, "standard", "qualifying")
	var car: CarState = session.player_car()
	_force_track_limit_offence(session, car)
	_force_track_limit_offence(session, car)
	var ev: StewardEvent = _force_track_limit_offence(session, car)
	assert_eq(ev.kind, "penalty", "third offence in qualifying is a penalty event")
	assert_string_contains(ev.message, "LAP TIME DELETED")
	assert_almost_eq(ev.penalty_seconds, 0.0, 0.001, "qualifying deletes the lap instead of adding time")
	assert_true(session.lap_deleted.has(car.id), "session marks the lap as deleted")
	assert_almost_eq(car.penalty_seconds, 0.0, 0.001, "no time penalty in qualifying")


func test_strictness_changes_track_limit_allowance_and_penalty_scale() -> void:
	var track: TrackModel = Fixtures.oval_track()
	# Relaxed: one extra warning (3 warnings allowed) and 0.75x penalty scale.
	var relaxed: RaceSession = _solo_session(track, "relaxed")
	var rc: CarState = relaxed.player_car()
	for i in 3:
		var ev: StewardEvent = _force_track_limit_offence(relaxed, rc)
		assert_eq(ev.kind, "warning", "relaxed allows three warnings")
	assert_almost_eq(rc.penalty_seconds, 0.0, 0.001, "no penalty after three relaxed warnings")
	var ev_r: StewardEvent = _force_track_limit_offence(relaxed, rc)
	assert_eq(ev_r.kind, "penalty", "fourth offence is a penalty under relaxed rules")
	assert_between(ev_r.penalty_seconds, 3.0, 4.5, "relaxed penalty is scaled down from 5 seconds")

	# Strict: one fewer warning (1 warning allowed) and 1.25x penalty scale.
	var strict: RaceSession = _solo_session(track, "strict")
	var sc: CarState = strict.player_car()
	var ev_s1: StewardEvent = _force_track_limit_offence(strict, sc)
	assert_eq(ev_s1.kind, "warning", "strict still gives the first warning")
	var ev_s2: StewardEvent = _force_track_limit_offence(strict, sc)
	assert_eq(ev_s2.kind, "penalty", "second offence is a penalty under strict rules")
	assert_between(ev_s2.penalty_seconds, 5.5, 7.0, "strict penalty is scaled up from 5 seconds")


func test_rear_end_collision_faults_the_rear_car() -> void:
	var session: RaceSession = _ai_session(Fixtures.oval_track())
	var front: CarState = session.cars[0]
	var rear: CarState = session.cars[1]
	var info: Dictionary = {
		"front_id": front.id, "rear_id": rear.id, "front_steer": 0.0, "rear_steer": 0.0,
		"front_lateral": 0.0, "rear_lateral": 0.0, "front_decel": 0.0,
		"impulse": 4000.0, "gap_m": 3.0, "curvature": 0.0,
	}
	session.stewards.on_collision(info, session)
	var events: Array = _events_of_type(session, "collision")
	assert_eq(events.size(), 1, "one collision event is emitted")
	var ev: StewardEvent = events[0]
	assert_eq(ev.car_id, rear.id, "the rear car is at fault")
	assert_eq(ev.kind, "penalty", "rear-end contact is a penalty")
	assert_almost_eq(ev.penalty_seconds, 5.0, 0.001, "minor collision is 5 seconds")
	assert_eq(ev.penalty_points, 1, "minor collision adds one penalty point")
	assert_almost_eq(rear.penalty_seconds, 5.0, 0.001, "penalty is applied to the rear car")
	assert_almost_eq(front.penalty_seconds, 0.0, 0.001, "front car is not penalised")


func test_major_collision_and_cooldown() -> void:
	var session: RaceSession = _ai_session(Fixtures.oval_track())
	var front: CarState = session.cars[0]
	var rear: CarState = session.cars[2]
	var info: Dictionary = {
		"front_id": front.id, "rear_id": rear.id, "front_steer": 0.0, "rear_steer": 0.0,
		"front_lateral": 0.0, "rear_lateral": 0.0, "front_decel": 0.0,
		"impulse": 12000.0, "gap_m": 2.5, "curvature": 0.0,
	}
	session.stewards.on_collision(info, session)
	var ev: StewardEvent = _events_of_type(session, "collision")[0]
	assert_eq(ev.car_id, rear.id, "rear car at fault for the big hit")
	assert_almost_eq(ev.penalty_seconds, 10.0, 0.001, "major collision is 10 seconds")
	assert_eq(ev.penalty_points, 2, "major collision adds two penalty points")
	# A second report inside the cooldown window is ignored.
	session.stewards.on_collision(info, session)
	assert_eq(_events_of_type(session, "collision").size(), 1, "cooldown stops duplicate penalties")
	# After the cooldown a new offence counts again.
	session.tick += 300
	session.stewards.on_collision(info, session)
	assert_eq(_events_of_type(session, "collision").size(), 2, "a later collision is penalised again")


func test_light_contact_is_a_racing_incident_with_no_penalty() -> void:
	var session: RaceSession = _ai_session(Fixtures.oval_track())
	var front: CarState = session.cars[0]
	var rear: CarState = session.cars[1]
	var info: Dictionary = {
		"front_id": front.id, "rear_id": rear.id, "front_steer": 0.0, "rear_steer": 0.0,
		"front_lateral": 0.0, "rear_lateral": 0.0, "front_decel": 0.0,
		"impulse": 120.0, "gap_m": 2.0, "curvature": 0.0,
	}
	session.stewards.on_collision(info, session)
	assert_eq(_events_of_type(session, "collision").size(), 0, "a light touch below the impulse threshold is ignored")
	assert_almost_eq(rear.penalty_seconds, 0.0, 0.001, "no time penalty for light contact")
	assert_almost_eq(front.penalty_seconds, 0.0, 0.001, "no time penalty for light contact")

	# Side-by-side contact with nobody steering into the other is a racing incident.
	var side_info: Dictionary = {
		"front_id": front.id, "rear_id": rear.id, "front_steer": 0.05, "rear_steer": 0.05,
		"front_lateral": -1.2, "rear_lateral": 1.2, "front_decel": 0.0,
		"impulse": 5000.0, "gap_m": 0.6, "curvature": 0.0,
	}
	session.tick += 300
	session.stewards.on_collision(side_info, session)
	var events: Array = _events_of_type(session, "collision")
	assert_eq(events.size(), 1, "side-by-side contact with no steering fault is reported")
	var ev: StewardEvent = events[0]
	assert_eq(ev.kind, "incident", "the report is a racing incident")
	assert_almost_eq(ev.penalty_seconds, 0.0, 0.001, "racing incident carries no time penalty")
	assert_almost_eq(rear.penalty_seconds, 0.0, 0.001, "no penalty for a racing incident")
	assert_almost_eq(front.penalty_seconds, 0.0, 0.001, "no penalty for a racing incident")


func test_steering_into_the_other_car_faults_the_steerer() -> void:
	var session: RaceSession = _ai_session(Fixtures.oval_track())
	var front: CarState = session.cars[0]
	var rear: CarState = session.cars[1]
	# Rear car is on the right (+1.2) and steers left (negative) into the front car.
	var info: Dictionary = {
		"front_id": front.id, "rear_id": rear.id, "front_steer": 0.0, "rear_steer": -0.8,
		"front_lateral": 0.0, "rear_lateral": 1.2, "front_decel": 0.0,
		"impulse": 5000.0, "gap_m": 0.5, "curvature": 0.0,
	}
	session.stewards.on_collision(info, session)
	var events: Array = _events_of_type(session, "collision")
	assert_eq(events.size(), 1, "collision reported")
	var ev: StewardEvent = events[0]
	assert_eq(ev.car_id, rear.id, "the car that steered into the other is at fault")
	assert_eq(ev.kind, "penalty", "side contact with fault is a penalty")
	assert_almost_eq(ev.penalty_seconds, 5.0, 0.001, "minor contact is 5 seconds")


func test_abnormal_braking_shifts_fault_to_the_front_car() -> void:
	var session: RaceSession = _ai_session(Fixtures.oval_track())
	var front: CarState = session.cars[0]
	var rear: CarState = session.cars[1]
	var info: Dictionary = {
		"front_id": front.id, "rear_id": rear.id, "front_steer": 0.0, "rear_steer": 0.0,
		"front_lateral": 0.0, "rear_lateral": 0.0, "front_decel": 30.0,
		"impulse": 5000.0, "gap_m": 4.0, "curvature": 0.0005,
	}
	session.stewards.on_collision(info, session)
	var events: Array = _events_of_type(session, "collision")
	assert_eq(events.size(), 1, "collision reported")
	var ev: StewardEvent = events[0]
	assert_eq(ev.car_id, front.id, "front car is at fault for braking abnormally on a straight")
	assert_almost_eq(front.penalty_seconds, 5.0, 0.001, "penalty lands on the front car")
	assert_almost_eq(rear.penalty_seconds, 0.0, 0.001, "rear car keeps its clean sheet")
	# The same braking in a corner is normal and the rear car is at fault.
	var session2: RaceSession = _ai_session(Fixtures.oval_track())
	var f2: CarState = session2.cars[0]
	var r2: CarState = session2.cars[1]
	var corner_info: Dictionary = info.duplicate()
	corner_info["front_id"] = f2.id
	corner_info["rear_id"] = r2.id
	corner_info["curvature"] = 0.012
	session2.stewards.on_collision(corner_info, session2)
	var ev2: StewardEvent = _events_of_type(session2, "collision")[0]
	assert_eq(ev2.car_id, r2.id, "braking for a corner is normal, so the rear car is at fault")


func test_pit_lane_speeding_penalty_scales_with_overspeed() -> void:
	var track: TrackModel = Fixtures.oval_track()
	var session: RaceSession = _solo_session(track)
	var car: CarState = session.player_car()
	car.in_pit = true
	car.pit_stop_active = false
	# Within tolerance: no penalty.
	car.speed = track.pit.limit_mps + 0.05
	session.stewards.check_pit(car, session, DT)
	session.stewards.on_pit_exit(car, session)
	assert_eq(_events_of_type(session, "pit_speeding").size(), 0, "speed under the tolerance is legal")
	assert_almost_eq(car.penalty_seconds, 0.0, 0.001, "no penalty within tolerance")
	# 19.8 km/h over the limit: base 5 s + 1 step of 2 s = 7 s.
	car.speed = track.pit.limit_mps + 5.5
	session.stewards.check_pit(car, session, DT)
	# The biggest overspeed during the visit is the one that counts.
	car.speed = track.pit.limit_mps + 3.0
	session.stewards.check_pit(car, session, DT)
	session.stewards.on_pit_exit(car, session)
	var events: Array = _events_of_type(session, "pit_speeding")
	assert_eq(events.size(), 1, "one pit speeding penalty at pit exit")
	var ev: StewardEvent = events[0]
	assert_eq(ev.kind, "penalty", "pit speeding is a time penalty")
	assert_almost_eq(ev.penalty_seconds, 7.0, 0.001, "5 s base + 2 s for the first 10 km/h over")
	assert_string_contains(ev.message, "PIT LANE SPEEDING")
	assert_almost_eq(car.penalty_seconds, 7.0, 0.001, "penalty clock updated")
	# A huge overspeed is capped by rules.json.
	car.speed = track.pit.limit_mps + 80.0
	session.stewards.check_pit(car, session, DT)
	session.stewards.on_pit_exit(car, session)
	var ev2: StewardEvent = _events_of_type(session, "pit_speeding")[1]
	assert_almost_eq(ev2.penalty_seconds, 15.0, 0.001, "pit speeding penalty is capped at 15 seconds")


func test_false_start_before_lights_out_gives_time_penalty() -> void:
	var track: TrackModel = Fixtures.oval_track()
	var cfg: Dictionary = Fixtures.race_config(3, "pro", "race", "standard", false)
	var session := RaceSession.new(cfg, track, Fixtures.solo_player_grid("rustbucket", "medium"), 99)
	var car: CarState = session.player_car()
	assert_eq(session.phase, "grid", "session starts on the grid")
	var jump: DriverInput = Fixtures.make_input(0.0, 1.0, 0.0)
	for i in 25:
		session.step({car.id: jump}, DT)
	assert_eq(session.phase, "grid", "lights are still on after 0.4 s")
	assert_true(bool(session.stewards.state(car.id).false_start_done), "jumping the start is detected")
	var events: Array = _events_of_type(session, "false_start")
	assert_eq(events.size(), 1, "one false start event")
	var ev: StewardEvent = events[0]
	assert_eq(ev.car_id, car.id, "event names the player car")
	assert_eq(ev.kind, "penalty", "small jump is a time penalty")
	assert_almost_eq(ev.penalty_seconds, 5.0, 0.001, "false start is 5 seconds")
	assert_almost_eq(car.penalty_seconds, 5.0, 0.001, "penalty clock shows 5 seconds")
	# Finish the start sequence: no duplicate penalty at lights out.
	var steps: int = 0
	while session.phase == "grid" and steps < 900:
		session.step({}, DT)
		steps += 1
	assert_eq(session.phase, "racing", "lights go out")
	assert_eq(_events_of_type(session, "false_start").size(), 1, "false start is only penalised once")


func test_big_jump_is_a_stop_go_penalty() -> void:
	var track: TrackModel = Fixtures.oval_track()
	var session: RaceSession = _solo_session(track)
	var car: CarState = session.player_car()
	session.stewards.on_false_start(car, 3.5, session)
	var events: Array = _events_of_type(session, "false_start")
	assert_eq(events.size(), 1, "one false start event")
	var ev: StewardEvent = events[0]
	assert_eq(ev.kind, "stop_go", "big jump is a stop-go penalty")
	assert_almost_eq(ev.penalty_seconds, 10.0, 0.001, "stop-go false start is 10 seconds")


func test_penalty_points_reach_threshold_triggers_grid_drop_note() -> void:
	var session: RaceSession = _ai_session(Fixtures.oval_track())
	var rear: CarState = session.cars[3]
	for i in 12:
		var ev := StewardEvent.new()
		ev.car_id = rear.id
		ev.car_name = rear.name
		ev.type = "collision"
		ev.kind = "penalty"
		ev.penalty_points = 1
		ev.penalty_seconds = 0.0
		ev.message = "test"
		session.add_steward_event(ev)
	assert_eq(rear.penalty_points, 12, "penalty points accumulate on the car")
	assert_true(session.repeat_flagged.has(rear.id), "repeat offender flag is set at the threshold")
	var repeat_events: Array = _events_of_type(session, "repeat_offender")
	assert_eq(repeat_events.size(), 1, "one repeat offender notice is emitted")
	assert_eq(repeat_events[0].kind, "points", "repeat offender notice is a points event")
	assert_string_contains(repeat_events[0].message, "GRID DROP")
