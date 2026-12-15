extends GutTest
## Physics checks (Section 11 of the build plan):
##  - full throttle on a straight reaches a plausible top speed
##  - braking distance from top speed falls in an expected range
##  - the simulation never produces NaN values while driving

const Fixtures = preload("res://tests/support/fixtures.gd")
const DT: float = 1.0 / 60.0


func _make_session(track: TrackModel, laps: int = 10, auto_pit: bool = false) -> RaceSession:
	var cfg: Dictionary = Fixtures.race_config(laps, "pro", "race", "standard", auto_pit)
	var grid: Array = Fixtures.solo_player_grid("rustbucket", "medium")
	return RaceSession.new(cfg, track, grid, 4242)


func test_full_throttle_reaches_plausible_top_speed() -> void:
	var track: TrackModel = Fixtures.oval_track(500.0, 26.0, 2.0)
	var session: RaceSession = _make_session(track, 10, false)
	Fixtures.skip_grid(session, 900)
	assert_eq(session.phase, "racing", "lights should go out")
	var car: CarState = session.player_car()
	assert_not_null(car, "player car exists")
	var top_kmh: float = car.spec.top_speed_kmh
	assert_between(top_kmh, 295.0, 345.0, "config top speed is real-world scale")
	var max_kmh: float = 0.0
	var had_nan: bool = false
	var steps: int = 0
	while steps < 60 * 55:
		var a: Array = Fixtures.autopilot_inputs(car, track, 22.0, 12.0)
		var inp: DriverInput = Fixtures.make_input(float(a[0]), float(a[1]), float(a[2]))
		session.step({car.id: inp}, DT)
		steps += 1
		max_kmh = maxf(max_kmh, car.speed * 3.6)
		if is_nan(car.speed) or is_nan(car.pos.x) or is_nan(car.pos.y) or is_nan(car.s):
			had_nan = true
			break
	assert_false(had_nan, "no NaN values while driving")
	var kmh: float = car.speed * 3.6
	gut.p("top speed after 55 s: %.1f km/h (config %.0f km/h, max seen %.1f km/h) surface=%s lat=%.2f/%.1f L=%.0f minR=%.1f" % [kmh, top_kmh, max_kmh, car.surface, car.lateral, car.half_width, track.length, track.min_corner_radius])
	assert_between(kmh, 0.82 * top_kmh, 1.03 * top_kmh, "full throttle on a straight reaches most of the top speed")
	assert_lte(max_kmh, top_kmh * 1.06, "top speed does not blow far past the config value")


func test_braking_distance_from_top_speed_is_in_expected_range() -> void:
	var track: TrackModel = Fixtures.oval_track(1500.0, 30.0, 2.0)
	var session: RaceSession = _make_session(track, 10, false)
	Fixtures.skip_grid(session, 900)
	var car: CarState = session.player_car()
	assert_not_null(car, "player car exists")
	# Put the car at top speed on the racing surface, pointing along the track.
	var dir := Vector2(cos(car.heading), sin(car.heading))
	var top_mps: float = car.spec.top_speed_mps
	car.vel = dir * top_mps
	car.speed = top_mps
	car.v_long = top_mps
	var expected_floor: float = top_mps * top_mps / (2.0 * car.spec.brake_decel * 1.45)
	var expected_ceil: float = top_mps * top_mps / (2.0 * car.spec.brake_decel * 0.65)
	var distance: float = 0.0
	var steps: int = 0
	var stopped: bool = false
	while steps < 60 * 12:
		var inp: DriverInput = Fixtures.make_input(0.0, 0.0, 1.0)
		session.step({car.id: inp}, DT)
		steps += 1
		distance += car.speed * DT
		if car.speed < 0.5:
			stopped = true
			break
	gut.p("braking distance from %.0f km/h: %.1f m (ideal v^2/2a = %.1f m)" % [top_mps * 3.6, distance, top_mps * top_mps / (2.0 * car.spec.brake_decel)])
	assert_true(stopped, "full brake stops the car")
	assert_between(distance, expected_floor, expected_ceil, "braking distance is plausible for the configured brake deceleration")
	assert_between(distance, 80.0, 190.0, "braking distance from top speed in metres")
	assert_lt(car.speed, 1.0, "car is (almost) stationary after braking")
	assert_false(car.wrong_way, "car never rolls backwards")


func test_steering_turns_the_car_and_it_slides_at_the_limit() -> void:
	var track: TrackModel = Fixtures.oval_track(500.0, 26.0, 2.0)
	var session: RaceSession = _make_session(track, 10, false)
	Fixtures.skip_grid(session, 900)
	var car: CarState = session.player_car()
	assert_not_null(car, "player car exists")
	# Gentle steer at half throttle: the nose comes round.
	var heading0: float = car.heading
	for i in 180:
		session.step({car.id: Fixtures.make_input(0.25, 0.5, 0.0)}, DT)
	var turned: float = absf(wrapf(car.heading - heading0, -PI, PI))
	assert_gt(turned, 0.1, "steering right changes the heading")
	assert_gt(car.yaw_rate, 0.0, "yaw rate is positive when steering right")
	assert_between(car.speed * 3.6, 30.0, 140.0, "car accelerates from the grid")
	# Hard steer at 216 km/h: the velocity vector lags the heading (slip).
	var dir := Vector2(cos(car.heading), sin(car.heading))
	car.vel = dir * 60.0
	car.speed = 60.0
	for i in 20:
		session.step({car.id: Fixtures.make_input(1.0, 0.2, 0.0)}, DT)
	assert_gt(absf(car.v_lat), 0.1, "car slides at the grip limit")
	assert_false(is_nan(car.accel_lat), "lateral acceleration is a real number")
	assert_gt(absf(car.accel_lat), 1.0, "cornering produces lateral acceleration")
