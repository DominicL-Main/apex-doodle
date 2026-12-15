extends GutTest
## Headless full-race test (Section 11 of the build plan): 12 AI cars run a
## complete 3-lap race on the starter track. Every car must finish, with no
## NaN values, no stuck cars, sensible lap times and at least two compounds.

const Fixtures = preload("res://tests/support/fixtures.gd")
const DT: float = 1.0 / 60.0
const MAX_STEPS: int = 60 * 420


func test_full_ai_race_12_cars_finish_without_nan() -> void:
	var cfg: Dictionary = Fixtures.race_config(3, "pro", "race", "standard", true)
	var track: TrackModel = Fixtures.real_track("sunny_side")
	var grid: Array = Fixtures.all_ai_grid("pro")
	assert_eq(grid.size(), 12, "grid has 12 cars")
	var session := RaceSession.new(cfg, track, grid, 2024)
	var t0: int = Time.get_ticks_msec()
	var steps: int = 0
	var all_ai: bool = true
	for c_obj in session.cars:
		var c: CarState = c_obj
		if not c.is_ai or c.is_player or c.ai == null:
			all_ai = false
	assert_true(all_ai, "every car on the grid is AI controlled")
	while session.phase != "finished" and steps < MAX_STEPS:
		session.step({}, DT)
		steps += 1
	var wall_ms: int = Time.get_ticks_msec() - t0
	gut.p("full race: %d steps, %.1f s simulated, %d ms wall clock" % [steps, session.race_time, wall_ms])
	assert_eq(session.phase, "finished", "race reaches the finished phase")
	assert_lt(steps, MAX_STEPS, "race ends before the step cap")
	assert_eq(session.classification.size(), 12, "all 12 cars are classified")
	assert_eq(session.finish_order.size(), 12, "all 12 cars took the chequered flag")

	var had_nan: bool = false
	var stuck: Array = []
	var bad_laps: Array = []
	var without_two_compounds: Array = []
	var total_pit_stops: int = 0
	var min_best: float = 1.0e9
	var max_best: float = 0.0
	for c_obj in session.cars:
		var c: CarState = c_obj
		if is_nan(c.pos.x) or is_nan(c.pos.y) or is_nan(c.speed) or is_nan(c.s) or is_nan(c.heading) or is_nan(c.tyres.wear) or is_nan(c.best_lap):
			had_nan = true
		if not c.finished:
			stuck.append(c.name)
		if c.laps_done != 3:
			stuck.append(c.name + " (laps %d)" % c.laps_done)
		if c.lap_times.size() < 3:
			bad_laps.append(c.name)
		for lt in c.lap_times:
			# Sunny Side laps are roughly 25-40 s for these cars.
			if lt < 15.0 or lt > 70.0 or is_nan(lt):
				bad_laps.append("%s (%.1f s)" % [c.name, lt])
		if c.best_lap > 0.0:
			min_best = minf(min_best, c.best_lap)
			max_best = maxf(max_best, c.best_lap)
		if c.compounds_used.size() < 2:
			without_two_compounds.append(c.name)
		total_pit_stops += c.pit_stop_count
	assert_false(had_nan, "no NaN values in car state")
	assert_eq(stuck.size(), 0, "every car finished all laps: %s" % str(stuck))
	assert_eq(bad_laps.size(), 0, "lap times are in a plausible band: %s" % str(bad_laps))
	assert_eq(without_two_compounds.size(), 0, "every car used at least two compounds: %s" % str(without_two_compounds))
	assert_gte(total_pit_stops, 12, "every car made at least one pit stop")
	gut.p("lap band: %.2f s .. %.2f s, pit stops: %d" % [min_best, max_best, total_pit_stops])

	# Classification is complete and consistent.
	var positions_ok: bool = true
	var times_ok: bool = true
	for i in session.classification.size():
		var row: Dictionary = session.classification[i]
		if int(row.get("position", 0)) != i + 1:
			positions_ok = false
		if not bool(row.get("finished", false)):
			positions_ok = false
		var finish_t: float = float(row.get("finish_time", 0.0))
		var classified_t: float = float(row.get("classified_time", 0.0))
		var pen: float = float(row.get("penalty_seconds", 0.0))
		if finish_t <= 0.0 or classified_t < finish_t - 0.001:
			times_ok = false
		if absf(classified_t - (finish_t + pen)) > 0.01:
			times_ok = false
	assert_true(positions_ok, "classification positions run 1..12 and all cars finished")
	assert_true(times_ok, "classified time equals finish time plus penalties")
	var sorted_ok: bool = true
	for i in range(1, session.classification.size()):
		var prev: Dictionary = session.classification[i - 1]
		var cur: Dictionary = session.classification[i]
		if float(cur.get("classified_time", 0.0)) < float(prev.get("classified_time", 0.0)) - 0.0001:
			sorted_ok = false
	assert_true(sorted_ok, "classification is sorted by classified time (penalties applied)")
	assert_gt(session.fastest_lap_time, 0.0, "fastest lap of the race is recorded")
	assert_ne(session.fastest_lap_id, "", "fastest lap has a holder")
