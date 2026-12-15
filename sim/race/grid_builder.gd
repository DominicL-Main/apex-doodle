class_name GridBuilder
extends RefCounted
## Builds a 12-car grid from config/teams.json, with optional player entry and
## per-driver / per-team modifiers (career development and investments).


static func build(teams_cfg: Dictionary, options: Dictionary = {}) -> Array:
	var all_ai: bool = bool(options.get("all_ai", false))
	var player_team_id: String = str(options.get("player_team_id", "rustbucket"))
	var player_name: String = str(options.get("player_name", "You"))
	var player_number: int = int(options.get("player_number", 27))
	var player_compound: String = str(options.get("player_compound", "medium"))
	var player_is_ai: bool = bool(options.get("player_is_ai", false))
	var difficulty: String = str(options.get("difficulty", "pro"))
	var team_mods: Dictionary = options.get("team_mods", {})
	var driver_mods: Dictionary = options.get("driver_mods", {})
	var ai_compounds: Dictionary = options.get("ai_compounds", {})
	var grid_order: Array = options.get("grid_order", [])
	var ai_pace_overrides: Dictionary = options.get("ai_pace_overrides", {})

	var teams: Array = teams_cfg.get("teams", [])
	var entrants: Array = []
	var teams_sorted: Array = teams.duplicate()
	teams_sorted.sort_custom(func(a, b): return int(a.get("rank", 99)) < int(b.get("rank", 99)))
	var player_placed: bool = all_ai
	var comp_cycle: Array = ["soft", "medium"]
	var slot_i: int = 0
	for team_obj in teams_sorted:
		var team: Dictionary = team_obj
		var tid: String = str(team.get("id", ""))
		var tmods: Dictionary = team_mods.get(tid, {})
		var drivers: Array = team.get("drivers", [])
		for di in drivers.size():
			var drv: Dictionary = drivers[di]
			var did: String = str(drv.get("id", "driver_%s_%d" % [tid, di]))
			var is_player_slot: bool = false
			if not all_ai and not player_placed and tid == player_team_id and di == drivers.size() - 1:
				is_player_slot = true
				player_placed = true
			elif not all_ai and not player_placed and tid == player_team_id and drivers.size() == 1:
				is_player_slot = true
				player_placed = true
			var mods: Dictionary = {"grip_mult": 1.0, "brake_mult": 1.0, "launch_mult": 1.0, "wear_mult": 1.0, "assist_delta": 0.0}
			for k in tmods.keys():
				mods[k] = tmods[k]
			if driver_mods.has(did):
				var dm: Dictionary = driver_mods[did]
				for k in dm.keys():
					if k in ["grip_mult", "brake_mult", "launch_mult", "wear_mult", "assist_delta"]:
						mods[k] = float(mods.get(k, 1.0 if k != "assist_delta" else 0.0)) * float(dm[k]) if k != "assist_delta" else float(mods.get(k, 0.0)) + float(dm[k])
			if is_player_slot and driver_mods.has("__player__"):
				var pdm: Dictionary = driver_mods["__player__"]
				for k in pdm.keys():
					if k in ["grip_mult", "brake_mult", "launch_mult", "wear_mult"]:
						mods[k] = float(mods.get(k, 1.0)) * float(pdm[k])
			var spec: CarSpec = CarSpec.from_team(team, tmods)
			var compound: String = ""
			if is_player_slot:
				compound = player_compound
			elif ai_compounds.has(did):
				compound = str(ai_compounds[did])
			else:
				compound = str(comp_cycle[slot_i % comp_cycle.size()])
			slot_i += 1
			var driver_id: String = "__player__" if is_player_slot else did
			var driver_name: String = player_name if is_player_slot else str(drv.get("name", did))
			var driver_number: int = player_number if is_player_slot else int(drv.get("number", slot_i))
			var skill: float = float(drv.get("skill", 0.7))
			var ai_prof: Dictionary = {"skill": skill}
			if ai_pace_overrides.has(driver_id):
				ai_prof["pace"] = float(ai_pace_overrides[driver_id])
			entrants.append({
				"id": driver_id,
				"name": driver_name,
				"number": driver_number,
				"team_id": tid,
				"team_name": str(team.get("name", tid)),
				"primary_color": str(team.get("primary_color", "#ff7a1a")),
				"secondary_color": str(team.get("secondary_color", "#1d1d2b")),
				"accent_color": str(team.get("accent_color", "#ffffff")),
				"is_player": is_player_slot,
				"is_ai": (not is_player_slot) or player_is_ai,
				"spec": spec,
				"mods": mods,
				"ai": ai_prof,
				"compound": compound,
				"driver_index": di,
			})
	# Fallback: if the requested team was not found, put the player in the slowest team.
	if not player_placed:
		return build(teams_cfg, _with_default_team(options, teams_sorted))

	# Grid order
	if grid_order.size() > 0:
		var by_id: Dictionary = {}
		for e in entrants:
			by_id[e.id] = e
		var ordered: Array = []
		for id_obj in grid_order:
			var key: String = str(id_obj)
			if by_id.has(key):
				ordered.append(by_id[key])
				by_id.erase(key)
		for e in entrants:
			if by_id.has(e.id):
				ordered.append(e)
				by_id.erase(e.id)
		entrants = ordered
	else:
		entrants.sort_custom(func(a, b):
			var ra: float = a.spec.car_rating + float(a.ai.get("skill", 0.7)) * 8.0
			var rb: float = b.spec.car_rating + float(b.ai.get("skill", 0.7)) * 8.0
			if ra == rb:
				return str(a.id) < str(b.id)
			return ra > rb)
	for i in entrants.size():
		entrants[i]["grid_pos"] = i
		entrants[i]["difficulty"] = difficulty
	return entrants


static func _with_default_team(options: Dictionary, teams_sorted: Array) -> Dictionary:
	var out: Dictionary = options.duplicate()
	if teams_sorted.size() > 0:
		out["player_team_id"] = str(teams_sorted[teams_sorted.size() - 1].get("id", "rustbucket"))
	return out
