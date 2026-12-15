extends GutTest
## RaceSession checks: determinism, pit stop servicing, mandatory tyre rule and
## post-race time penalties (Sections 4, 5.4, 5.5 and 11 of the build plan).

const Fixtures = preload("res://tests/support/fixtures.gd")
const DT: float = 1.0 / 60.0


func _run_ai_race_steps(track_id: String, laps: int, seed_val: int, steps_to_run: int, difficulty: String = "pro") -> RaceSession:
	var cfg: Dictionary = Fixtures.race_config(laps, difficulty, "race", "standard", true)
	var track: TrackModel = Fixtures.real_track(track_id)
	var session := RaceSession.new(cfg, track, Fixtures.all_ai_grid(difficulty), seed_val)
	for i in steps_to_run:
		session.step({}, DT)
	return session


func test_same_seed_and_inputs_produce_identical_races() -> void:
	var seed_val: int = 98765
	var steps: int = 1500
	var a: RaceSession = _run_ai_race_steps("sunny_side", 2, seed_val, steps)
	var b: RaceSession = _run_ai_race_steps("sunny_side", 2, seed_val, steps)
	assert_eq(a.phase, "racing", "race has started")
	assert_eq(a.tick, steps, "every step advanced the tick")
	assert_eq(a.race_time, b.race_time, "race time matches")
	var bytes_a: PackedByteArray = SnapshotCodec.encode_snapshot(a.snapshot)
	var bytes_b: PackedByteArray = SnapshotCodec.encode_snapshot(b.snapshot)
	assert_eq(bytes_a.size(), bytes_b.size(), "snapshots have the same size")
	assert_true(bytes_a == bytes_b, "snapshots are byte-identical for the same seed and inputs")
	assert_eq(a.cars.size(), b.cars.size(), "same number of cars")
	var identical_cars: bool = true
	for i in a.cars.size():
		var ca: CarState = a.cars[i]
		var cb: CarState = b.cars[i]
		if ca.id != cb.id or ca.pos != cb.pos or ca.speed != cb.speed or ca.s != cb.s:
			identical_cars = false
			break
		if ca.laps_done != cb.laps_done or ca.position != cb.position or ca.penalty_seconds != cb.penalty_seconds:
			identical_cars = false
			break
		if ca.tyres.wear != cb.tyres.wear or ca.tyres.temperature_c != cb.tyres.temperature_c:
			identical_cars = false
			break
	assert_true(identical_cars, "every car has identical state in both races")
	assert_eq(a.steward_events.size(), b.steward_events.size(), "same number of steward events")
	var same_messages: bool = true
	for i in a.steward_events.size():
		if a.steward_events[i].message != b.steward_events[i].message or a.steward_events[i].tick != b.steward_events[i].tick:
			same_messages = false
			break
	assert_true(same_messages, "steward events match")
	assert_gt(a.steward_events.size(), 0, "race produced events (lights out, laps, ...)")
	# A different seed should change the light sequence (and so the race state).
	var c: RaceSession = _run_ai_race_steps("sunny_side", 2, seed_val + 1, steps)
	assert_false(SnapshotCodec.encode_snapshot(c.snapshot) == bytes_a, "a different seed changes the simulation")


func test_pit_stop_fits_new_tyres_and_counts_as_a_stop() -> void:
	var track: TrackModel = Fixtures.oval_track()
	var cfg: Dictionary = Fixtures.race_config(3, "pro", "race", "standard", false)
	var session := RaceSession.new(cfg, track, Fixtures.solo_player_grid("rustbucket", "medium"), 31)
	Fixtures.skip_grid(session, 900)
	var car: CarState = session.player_car()
	assert_not_null(car, "player car exists")
	assert_eq(car.tyres.compound, "medium", "starts on medium tyres")
	# Put the car in the pit lane, three metres before its box, at walking pace.
	var s0: float = float(track.pit.box_s) - 3.0
	var p: Vector3 = track.pos_at(s0)
	var r: Vector3 = track.right_at(s0)
	var lat: float = track.pit_lane_lateral(s0)
	car.s = s0
	car.lateral = lat
	car.pos = Vector2(p.x + r.x * lat, p.z + r.z * lat)
	var tan: Vector3 = track.tangent_at(s0)
	car.heading = atan2(tan.z, tan.x)
	car.track_index = track.nearest_index(car.pos.x, car.pos.y)
	car.vel = Vector2.ZERO
	car.speed = 0.0
	car.in_pit = true
	car.pit_pending = false
	car.pit_stopped_this_visit = false
	car.pit_stop_active = false
	car.pit_compound = "soft"
	car.tyres.wear = 0.4
	var stopped_event_seen: bool = false
	var steps: int = 0
	while steps < 240:
		session.step({car.id: Fixtures.make_input(0.0, 0.0, 0.0)}, DT)
		steps += 1
		if car.pit_stop_active:
			stopped_event_seen = true
	assert_true(stopped_event_seen, "pit stop starts when the car stops in its box")
	assert_eq(car.pit_stop_count, 1, "pit stop is counted")
	assert_true(car.pit_stopped_this_visit, "stop is latched for this visit")
	assert_eq(car.tyres.compound, "soft", "new compound is fitted")
	assert_almost_eq(car.tyres.wear, 0.0, 0.001, "fresh tyres have no wear")
	assert_true(car.compounds_used.has("soft"), "soft is recorded as used")
	assert_true(car.compounds_used.has("medium"), "medium is still recorded from the start")
	assert_true(car.in_pit, "car stays in the pit lane after the stop")
	# The stop duration is inside the configured base + variance window.
	assert_between(car.pit_stop_duration, 2.2 - 0.001, 2.2 + 0.7 + 0.001, "stop time is base + variance")
	var pit_events: int = 0
	for ev in session.steward_events:
		if ev.car_id == car.id and ev.type == "pit":
			pit_events += 1
	assert_gte(pit_events, 2, "pit stop start and complete messages are emitted")


func test_mandatory_tyre_rule_penalises_single_compound_race() -> void:
	var track: TrackModel = Fixtures.oval_track()
	var cfg: Dictionary = Fixtures.race_config(3, "pro", "race", "standard", false)
	var session := RaceSession.new(cfg, track, Fixtures.solo_player_grid("rustbucket", "medium"), 55)
	Fixtures.skip_grid(session, 900)
	var car: CarState = session.player_car()
	# Only one compound used in a 3-lap race.
	car.compounds_used = {"medium": true}
	session.finish_race()
	var events: Array = []
	for ev in session.steward_events:
		if ev.type == "mandatory_tyres":
			events.append(ev)
	assert_eq(events.size(), 1, "one mandatory tyre penalty")
	var ev0: StewardEvent = events[0]
	assert_eq(ev0.car_id, car.id, "penalty is for the player car")
	assert_almost_eq(ev0.penalty_seconds, 10.0, 0.001, "mandatory tyre rule is 10 seconds")
	assert_almost_eq(car.penalty_seconds, 10.0, 0.001, "penalty is added to the car")
	assert_eq(session.classification.size(), 1, "classification is built")
	var row: Dictionary = session.classification[0]
	assert_almost_eq(float(row.get("classified_time", 0.0)), float(row.get("finish_time", 0.0)) + 10.0, 0.001, "classified time includes the penalty")


func test_two_compounds_avoid_the_mandatory_tyre_penalty() -> void:
	var track: TrackModel = Fixtures.oval_track()
	var cfg: Dictionary = Fixtures.race_config(3, "pro", "race", "standard", false)
	var session := RaceSession.new(cfg, track, Fixtures.solo_player_grid("rustbucket", "medium"), 55)
	Fixtures.skip_grid(session, 900)
	var car: CarState = session.player_car()
	car.compounds_used = {"medium": true, "hard": true}
	session.finish_race()
	for ev in session.steward_events:
		assert_ne(ev.type, "mandatory_tyres", "no mandatory tyre penalty with two compounds")
	assert_almost_eq(car.penalty_seconds, 0.0, 0.001, "no penalty with two compounds")


func test_short_race_has_no_mandatory_tyre_rule() -> void:
	var track: TrackModel = Fixtures.oval_track()
	var cfg: Dictionary = Fixtures.race_config(2, "pro", "race", "standard", false)
	var session := RaceSession.new(cfg, track, Fixtures.solo_player_grid("rustbucket", "medium"), 56)
	Fixtures.skip_grid(session, 900)
	var car: CarState = session.player_car()
	car.compounds_used = {"medium": true}
	session.finish_race()
	for ev in session.steward_events:
		assert_ne(ev.type, "mandatory_tyres", "2-lap races are below the mandatory stop distance")
	assert_almost_eq(car.penalty_seconds, 0.0, 0.001, "no penalty in a short race")


func test_pit_request_latches_and_enters_pit_lane() -> void:
	var track: TrackModel = Fixtures.oval_track()
	var cfg: Dictionary = Fixtures.race_config(3, "pro", "race", "standard", false)
	var session := RaceSession.new(cfg, track, Fixtures.solo_player_grid("rustbucket", "medium"), 57)
	Fixtures.skip_grid(session, 900)
	var car: CarState = session.player_car()
	# Ask for a stop just before the pit entry (entry is at 0.90 of the lap).
	var start_s: float = float(track.pit.entry_s) - 4.0
	var p: Vector3 = track.pos_at(start_s)
	var tan: Vector3 = track.tangent_at(start_s)
	car.s = start_s
	car.lateral = 0.0
	car.pos = Vector2(p.x, p.z)
	car.heading = atan2(tan.z, tan.x)
	car.track_index = track.nearest_index(car.pos.x, car.pos.y)
	car.vel = Vector2(cos(car.heading), sin(car.heading)) * 10.0
	car.speed = 10.0
	session.step({car.id: Fixtures.make_input(0.0, 0.2, 0.0, true, "soft")}, DT)
	assert_true(car.pit_pending, "pit request is latched on the car")
	assert_eq(car.pit_compound, "soft", "requested compound is stored")
	var entered: bool = false
	for i in 240:
		session.step({car.id: Fixtures.make_input(0.0, 0.2, 0.0)}, DT)
		if car.in_pit:
			entered = true
			break
	assert_true(entered, "car enters the pit lane at the next entry")
	assert_false(car.pit_pending, "pending flag clears on entry")
	# Full throttle inside the pit lane: the limiter must cap the speed.
	var max_speed: float = 0.0
	for i in 300:
		session.step({car.id: Fixtures.make_input(0.0, 0.8, 0.0)}, DT)
		max_speed = maxf(max_speed, car.speed)
	assert_true(car.limiter_active, "limiter is active in the pit lane")
	assert_true(car.in_pit, "car is still in the pit lane during the check")
	assert_lte(max_speed, 16.67 + 0.35, "pit limiter holds the car at the pit speed limit")
	assert_gte(car.speed, 12.0, "car still moves through the pit lane")
