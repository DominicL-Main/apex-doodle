extends SceneTree

func _load_json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var track_id := str(args[0]) if args.size() > 0 else "sunny_side"
	var config := {
		"car": _load_json("res://config/car.json"), "tyres": _load_json("res://config/tyres.json"),
		"rules": _load_json("res://config/rules.json"), "ai": _load_json("res://config/ai.json"),
		"race": {"laps": 3, "difficulty": "pro", "mode": "race", "strictness": "standard", "auto_pit": true},
	}
	var track := TrackModel.load_file("res://tracks/%s.json" % track_id)
	var teams := _load_json("res://config/teams.json")
	var grid := GridBuilder.build(teams, {"all_ai": true, "difficulty": "pro"})
	var session := RaceSession.new(config, track, grid, 12345)
	var c: CarState = session.cars[0]
	var last_in_pit := false
	var steps := 0
	while session.phase != "finished" and steps < 60 * 240:
		session.step({}, 1.0 / 60.0)
		steps += 1
		if session.phase == "racing" and (c.in_pit != last_in_pit or (c.in_pit and steps % 30 == 0)):
			last_in_pit = c.in_pit
			print("t=%.2f s=%.1f dist_entry=%.1f lat=%.2f spd=%.1f thr=%.2f brk=%.2f in_pit=%s stop=%s stop_done=%s comp=%s wear=%.2f laps=%d" % [
				session.race_time, c.s, track.pit_dist_from_entry(c.s), c.lateral, c.speed, c.throttle, c.brake, str(c.in_pit), str(c.pit_stop_active), str(c.pit_stopped_this_visit), c.tyres.compound, c.tyres.wear, c.laps_done])
	print("RESULT ", c.name, " pos=", c.position, " laps=", c.laps_done, " finished=", c.finished, " time=", c.classified_time, " pen=", c.penalty_seconds, " pits=", c.pit_stop_count, " comps=", c.compounds_used.keys(), " lap_times=", c.lap_times)
	for ev in session.steward_events:
		if ev.car_id == c.id:
			print("  EV [%s|%s] %s" % [ev.type, ev.kind, ev.message])
	quit(0)
