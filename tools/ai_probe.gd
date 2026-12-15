extends SceneTree

func _load_json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func _init() -> void:
	var track := TrackModel.load_file("res://tracks/sunny_side.json")
	var car_cfg: Dictionary = _load_json("res://config/car.json")
	var ai_cfg: Dictionary = _load_json("res://config/ai.json")
	var teams: Dictionary = _load_json("res://config/teams.json")
	var spec := CarSpec.from_team(teams.teams[0], {})
	var merged: Dictionary = ai_cfg.base.duplicate(true)
	for k in ai_cfg.difficulty.pro.keys():
		merged[k] = ai_cfg.difficulty.pro[k]
	merged["skill"] = 0.95
	print("merged pace=", merged.get("pace"), " react=", merged.get("start_reaction_min_s"), "..", merged.get("start_reaction_max_s"), " look=", merged.get("lookahead_base_s"))
	var ai := DriverAI.new()
	ai.setup(track, merged, ai_cfg.strategy, spec, car_cfg, 777, "test")
	var car := CarState.new()
	car.spec = spec
	car.tyres = TyreSet.new()
	car.tyres.reset("soft", _load_json("res://config/tyres.json"))
	car.s = track.length - 8.0
	car.lateral = -1.8
	car.pos = Vector2(track.pos_at(car.s).x, track.pos_at(car.s).z)
	car.setup_drag(car_cfg)
	var ctx := {"dt": 1.0/60.0, "phase": "racing", "cars": [], "tick": 1}
	for i in 30:
		var inp := ai.compute_input(car, ctx)
		ctx["tick"] = i + 2
		print(i, " reaction=", ai.reaction_timer, " steer=%.3f thr=%.2f brk=%.2f" % [inp.steer, inp.throttle, inp.brake])
	quit(0)
