extends SceneTree

func _load_json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var track_id := str(args[0]) if args.size() > 0 else "twisty_creek"
	var config := {
		"car": _load_json("res://config/car.json"), "tyres": _load_json("res://config/tyres.json"),
		"rules": _load_json("res://config/rules.json"), "ai": _load_json("res://config/ai.json"),
		"race": {"laps": 3, "difficulty": "pro", "mode": "race", "strictness": "standard", "auto_pit": true},
	}
	var track := TrackModel.load_file("res://tracks/%s.json" % track_id)
	var teams := _load_json("res://config/teams.json")
	var grid := GridBuilder.build(teams, {"all_ai": true, "difficulty": "pro"})
	var session := RaceSession.new(config, track, grid, 12345)
	for i in 6:
		session.step({}, 1.0 / 60.0)
		var line := "tick %d: " % (i + 1)
		for c in session.cars:
			line += "%s d=%.3f s=%.1f lat=%.2f thr=%.2f brk=%.2f | " % [c.name.substr(0, 4), c.pos.distance_to(c.grid_start_pos), c.s, c.lateral, c.throttle, c.brake]
		print(line)
	for c in session.cars:
		print(c.name, " grid s=%.1f heading=%.3f track_index=%d pos=%s start=%s" % [c.s, c.heading, c.track_index, str(c.pos), str(c.grid_start_pos)])
	quit(0)
