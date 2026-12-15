extends SceneTree
## Runs full AI races across tracks and prints compact stats for tuning.

func _load_json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var track_ids: Array = ["sunny_side", "twisty_creek", "thunder_mile"]
	if args.size() > 0:
		track_ids = args
	var lessons := 0
	for track_id in track_ids:
		for diff in ["pro", "legend", "rookie"]:
			if args.size() > 0 and args[0] == "pro_only" and diff != "pro":
				continue
			var config := {
				"car": _load_json("res://config/car.json"), "tyres": _load_json("res://config/tyres.json"),
				"rules": _load_json("res://config/rules.json"), "ai": _load_json("res://config/ai.json"),
				"race": {"laps": 3, "difficulty": diff, "mode": "race", "strictness": "standard", "auto_pit": true},
			}
			var track := TrackModel.load_file("res://tracks/%s.json" % track_id)
			var teams := _load_json("res://config/teams.json")
			var grid := GridBuilder.build(teams, {"all_ai": true, "difficulty": diff})
			var session := RaceSession.new(config, track, grid, 424242)
			var t0 := Time.get_ticks_msec()
			var steps := 0
			while session.phase != "finished" and steps < 60 * 400:
				session.step({}, 1.0 / 60.0)
				steps += 1
			var ms := Time.get_ticks_msec() - t0
			var counts := {}
			var pen_by_car := {}
			for ev in session.steward_events:
				if ev.penalty_seconds > 0.0:
					counts[ev.type] = int(counts.get(ev.type, 0)) + 1
					pen_by_car[ev.car_name] = float(pen_by_car.get(ev.car_name, 0.0)) + ev.penalty_seconds
			var finished := 0
			var bests: Array = []
			var pits := 0
			var nan := false
			for c in session.cars:
				if c.finished: finished += 1
				pits += c.pit_stop_count
				if c.best_lap > 0.0: bests.append(c.best_lap)
				if is_nan(c.pos.x) or is_nan(c.pos.y) or is_nan(c.speed) or is_nan(c.s): nan = true
			bests.sort()
			print("%-12s %-6s phase=%s finished=%d/%d race_t=%.1f wall_ms=%d nan=%s pits=%d best_lap=%.2f..%.2f pen_events=%s pen_by_car=%s" % [track_id, diff, session.phase, finished, session.cars.size(), session.race_time, ms, str(nan), pits, bests[0] if bests.size() > 0 else 0.0, bests[bests.size() - 1] if bests.size() > 0 else 0.0, str(counts), str(pen_by_car)])
			var top3 := []
			for i in 3:
				if i < session.classification.size():
					var c2: Dictionary = session.classification[i]
					top3.append("%s(%.1f+%.0f)" % [c2.name, c2.finish_time, c2.penalty_seconds])
			print("    podium: ", " | ".join(top3))
			lessons += 1
	quit(0)
