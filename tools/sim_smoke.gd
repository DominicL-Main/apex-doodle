extends SceneTree
## Headless development harness: runs a full 12-AI race and prints a summary.
## Usage: godot --headless --path . -s tools/sim_smoke.gd -- [track_id] [laps] [difficulty]

func _load_json(path: String) -> Dictionary:
	var txt := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(txt)
	return parsed if parsed is Dictionary else {}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var track_id := str(args[0]) if args.size() > 0 else "sunny_side"
	var laps := int(args[1]) if args.size() > 1 else 3
	var diff := str(args[2]) if args.size() > 2 else "pro"
	var config := {
		"car": _load_json("res://config/car.json"),
		"tyres": _load_json("res://config/tyres.json"),
		"rules": _load_json("res://config/rules.json"),
		"ai": _load_json("res://config/ai.json"),
		"race": {"laps": laps, "difficulty": diff, "mode": "race", "strictness": "standard", "auto_pit": true},
	}
	var track := TrackModel.load_file("res://tracks/%s.json" % track_id)
	var teams := _load_json("res://config/teams.json")
	var grid := GridBuilder.build(teams, {"all_ai": true, "difficulty": diff})
	var session := RaceSession.new(config, track, grid, 12345)
	var steps := 0
	var max_steps := 60 * 60 * 12
	var t0 := Time.get_ticks_msec()
	while session.phase != "finished" and steps < max_steps:
		session.step({}, 1.0 / 60.0)
		steps += 1
	var elapsed := Time.get_ticks_msec() - t0
	print("=== %s laps=%d diff=%s ===" % [track_id, laps, diff])
	print("phase=%s race_time=%.2f steps=%d wall_ms=%d" % [session.phase, session.race_time, steps, elapsed])
	for c in session.classification:
		print("P%-2d %-14s laps=%d finished=%s time=%.2f pen=%.0fs pts=%d best=%s comps=%s pits=%d" % [c.position, c.name, c.laps_done, c.finished, c.classified_time, c.penalty_seconds, c.penalty_points, ("%.2f" % c.best_lap) if c.best_lap > 0 else "-", str(c.compounds), c.pit_stops])
	print("events:")
	for ev in session.steward_events:
		print("  [%s|%s] %s: %s (%.1fs)" % [ev.type, ev.kind, ev.car_name, ev.message, ev.time])
	var warnings := 0
	for car in session.cars:
		warnings += car.warnings
		print("  %-14s pos=%d laps=%d lap_times=%s" % [car.name, car.position, car.laps_done, str(car.lap_times)])
	quit(0)
