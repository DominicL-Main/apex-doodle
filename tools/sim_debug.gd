extends SceneTree
## Prints a short trace of one AI car to debug physics/AI. Usage: -s tools/sim_debug.gd -- [track] [seconds]

func _load_json(path: String) -> Dictionary:
	var txt := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(txt)
	return parsed if parsed is Dictionary else {}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var track_id := str(args[0]) if args.size() > 0 else "sunny_side"
	var seconds := float(args[1]) if args.size() > 1 else 15.0
	var config := {
		"car": _load_json("res://config/car.json"),
		"tyres": _load_json("res://config/tyres.json"),
		"rules": _load_json("res://config/rules.json"),
		"ai": _load_json("res://config/ai.json"),
		"race": {"laps": 3, "difficulty": "pro", "mode": "race", "strictness": "standard", "auto_pit": true},
	}
	var track := TrackModel.load_file("res://tracks/%s.json" % track_id)
	print("track length=%.1f count=%d" % [track.length, track.count])
	var teams := _load_json("res://config/teams.json")
	var grid := GridBuilder.build(teams, {"all_ai": true, "difficulty": "pro"})
	var session := RaceSession.new(config, track, grid, 12345)
	var steps := int(seconds * 60.0)
	for i in steps:
		session.step({}, 1.0 / 60.0)
		if i % 60 == 0 or (session.phase == "racing" and session.tick % 120 == 0):
			var c: CarState = session.cars[0]
			print("t=%.2f phase=%s lights=%d | %s s=%.1f lat=%.2f spd=%.1f head=%.2f yaw=%.2f gear=%d thr=%.2f brk=%.2f steer=%.2f surf=%s laps=%d pos=%d err=%s" % [
				session.race_time, session.phase, session.lights_on, c.name, c.s, c.lateral, c.speed, c.heading, c.yaw_rate, c.gear, c.throttle, c.brake, c.steer_in, c.surface, c.laps_done, c.position, ""])
	quit(0)
