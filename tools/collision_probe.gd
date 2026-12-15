extends SceneTree

func _load_json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var track_id := str(args[0]) if args.size() > 0 else "thunder_mile"
	var diff := str(args[1]) if args.size() > 1 else "pro"
	var config := {
		"car": _load_json("res://config/car.json"), "tyres": _load_json("res://config/tyres.json"),
		"rules": _load_json("res://config/rules.json"), "ai": _load_json("res://config/ai.json"),
		"race": {"laps": 3, "difficulty": diff, "mode": "race", "strictness": "standard", "auto_pit": true},
	}
	var track := TrackModel.load_file("res://tracks/%s.json" % track_id)
	var teams := _load_json("res://config/teams.json")
	var grid := GridBuilder.build(teams, {"all_ai": true, "difficulty": diff})
	var session := RaceSession.new(config, track, grid, 424242)
	var steps := 0
	var collisions := 0
	while session.phase != "finished" and steps < 60 * 400:
		session.step({}, 1.0 / 60.0)
		steps += 1
		for ev in session.events_this_tick:
			if ev.type == "collision" and ev.kind != "info":
				collisions += 1
				var c: CarState = session.get_car(ev.car_id)
				print("t=%.2f lap=%d s=%.0f t_frac=%.2f %s fault: %s (lat=%.1f spd=%.1f)" % [session.race_time, c.laps_done, c.s, c.s / track.length, c.name, ev.message, c.lateral, c.speed])
	print("total collision penalty events: ", collisions)
	quit(0)
