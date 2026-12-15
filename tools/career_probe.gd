extends SceneTree
## Headless career test: plays 3 seasons of races using real RaceSession results.

func _load_json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func _init() -> void:
	var cfg := _load_json("res://config/career.json")
	var teams := _load_json("res://config/teams.json")
	var shop := _load_json("res://config/shop.json")
	var ai_cfg := _load_json("res://config/ai.json")
	var base := {
		"car": _load_json("res://config/car.json"), "tyres": _load_json("res://config/tyres.json"),
		"rules": _load_json("res://config/rules.json"), "ai": ai_cfg,
	}
	var seasons_to_play: int = int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 1
	var races_override: int = int(OS.get_cmdline_user_args()[1]) if OS.get_cmdline_user_args().size() > 1 else 0
	if races_override > 0:
		cfg["season"]["races_default"] = races_override
	var state := CareerEngine.new_career(cfg, teams, {"name": "Test Rookie", "number": 27, "nationality": "Rustvale"}, 12345)
	print("start team=", state.team_id, " credits=", state.credits, " races=", state.calendar.size(), " contract=", state.contract)
	var store := SaveStore.new("user://career_probe/")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://career_probe/"))
	for season in seasons_to_play:
		var r_idx := 0
		while not state.season_done:
			var grid_data: Dictionary = CareerEngine.build_race_grid(state, cfg, teams, ai_cfg, "medium", "legend")
			var config: Dictionary = base.duplicate(true)
			config["race"] = {"laps": 3, "difficulty": "legend", "mode": "race", "strictness": "standard", "auto_pit": true}
			var track := TrackModel.load_file("res://tracks/%s.json" % grid_data.track_id)
			var session := RaceSession.new(config, track, grid_data.grid, int(grid_data.seed))
			# Probe only: drive the human car with a fast AI so a race can finish headless.
			var pc0 := session.player_car()
			if pc0 != null and pc0.ai == null:
				var merged: Dictionary = ai_cfg.base.duplicate(true)
				merged["pace"] = 0.975
				merged["skill"] = 0.92
				var driver_ai := DriverAI.new()
				driver_ai.setup(track, merged, ai_cfg.strategy, pc0.spec, base.car, 777, pc0.id)
				driver_ai.reaction_timer = 0.2
				pc0.ai = driver_ai
			var steps := 0
			while session.phase != "finished" and steps < 60 * 400:
				session.step({}, 1.0 / 60.0)
				steps += 1
			var pc := session.player_car()
			if pc != null and not pc.finished:
				print("  PROBLEM: player car did not finish")
			var result: Dictionary = CareerEngine.apply_race_result(state, cfg, teams, {
				"classification": session.classification, "fastest_lap_id": session.fastest_lap_id,
				"steward_events": session.steward_events, "player_id": "__player__",
				"player_overtakes": pc.overtakes if pc != null else 0,
				"race_name": grid_data.race_name, "track_id": grid_data.track_id,
				"fastest_lap_time": session.fastest_lap_time,
			})
			if r_idx == 0:
				var px := {}
				for q in grid_data.qualifying:
					if q.is_player:
						px = q
				print("  R1 ", grid_data.race_name, " qualified P", int(px.get("qualifying_pos", 0)), " -> race P", int(result.position), " pts=", int(result.points), " credits=", int(result.credits), " mistakes=", int(result.penalty_count))
			r_idx += 1
			if steps >= 60 * 400:
				print("  PROBLEM: race loop hit max steps, phase=", session.phase)
		print("season ", state.season_number, " done: pos=", state.season_review.score.position, " score=", state.season_review.score.score, " obj=", state.season_review.score.objective_met, " credits=", state.credits, " streak=", state.bad_seasons_streak)
		print("  offers: ", state.pending_offers.map(func(o): return "%s(rank %d, sal %d, len %d, renewal=%s, loyalty=%d, rating=%.1f)" % [o.team_id, o.team_rank, o.salary, o.contract_length, str(o.renewal), int(o.get("loyalty_bonus", 0)), o.team_rating]))
		# Buy some things
		if state.credits >= 1500:
			print("  buy train_braking: ", CareerEngine.purchase_item(state, cfg, shop, "train_braking").get("ok", false), " dev=", state.dev_levels)
		if state.credits >= 6000 and season >= 1:
			print("  buy invest_engine: ", CareerEngine.purchase_item(state, cfg, shop, "invest_engine").get("ok", false), " inv=", state.investments)
		print("  save: ", store.save_career(state).ok)
		var loaded := store.load_career()
		print("  load ok: ", loaded != null, " round=", loaded.round_index if loaded != null else -1)
		# Choose first offer
		var offer: Dictionary = state.pending_offers[0]
		CareerEngine.sign_contract(state, offer, cfg, teams)
		CareerEngine.advance_to_next_season(state, cfg, teams)
		print("  next season: team=", state.team_id, " year=", state.season_number, " rating=", state.team_ratings, " contract=", state.contract)
		var check: Dictionary = JSON.parse_string(JSON.stringify(state.to_dict()))
		print("  roundtrip standings=", (check["standings"] as Array).size(), " roster=", (check["roster"] as Array).size(), " calendar=", (check["calendar"] as Array).size())
	store.delete_save()
	quit(0)
