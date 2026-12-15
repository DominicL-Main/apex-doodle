class_name CareerEngine
extends RefCounted
## Deterministic career simulation: seasons, qualifying, points, performance score,
## contracts, money, shop and progression. Pure GDScript (RefCounted), no Nodes.

const PLAYER_ID: String = "__player__"


# ------------------------------------------------------------------ small helpers
static func _hash_rng(state: CareerState, purpose: String, index: int = 0) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%d|%d|%d|%s|%d" % [state.seed_value, state.season_number, state.round_index, purpose, index])
	return r


static func team_base(teams_cfg: Dictionary, team_id: String) -> Dictionary:
	for t in teams_cfg.get("teams", []):
		if str(t.get("id", "")) == team_id:
			return t
	return {}


static func team_rating(state: CareerState, team_id: String) -> float:
	return float(state.team_ratings.get(team_id, 60.0))


static func ranked_teams(state: CareerState, teams_cfg: Dictionary) -> Array:
	var teams: Array = []
	for t in teams_cfg.get("teams", []):
		var d: Dictionary = t.duplicate(true)
		d["rating"] = team_rating(state, str(t.get("id", "")))
		teams.append(d)
	teams.sort_custom(func(a, b):
		if float(a.rating) == float(b.rating):
			return str(a.id) < str(b.id)
		return float(a.rating) > float(b.rating))
	return teams


static func team_rank(state: CareerState, teams_cfg: Dictionary, team_id: String) -> int:
	var rt: Array = ranked_teams(state, teams_cfg)
	for i in rt.size():
		if str(rt[i].id) == team_id:
			return i + 1
	return rt.size()


static func roster_entry(state: CareerState, driver_id: String) -> Dictionary:
	for r in state.roster:
		if str(r.get("id", "")) == driver_id:
			return r
	return {}


static func team_drivers(state: CareerState, team_id: String) -> Array:
	var out: Array = []
	for r in state.roster:
		if str(r.get("team_id", "")) == team_id:
			out.append(r)
	return out


static func teammate(state: CareerState) -> Dictionary:
	for r in state.roster:
		if str(r.get("team_id", "")) == state.team_id and not bool(r.get("is_player", false)):
			return r
	return {}


static func player_entry(state: CareerState) -> Dictionary:
	for r in state.roster:
		if bool(r.get("is_player", false)):
			return r
	return {}


static func sorted_standings(state: CareerState) -> Array:
	var arr: Array = state.standings.duplicate(true)
	arr.sort_custom(func(a, b):
		if int(a.get("points", 0)) != int(b.get("points", 0)):
			return int(a.get("points", 0)) > int(b.get("points", 0))
		if int(a.get("wins", 0)) != int(b.get("wins", 0)):
			return int(a.get("wins", 0)) > int(b.get("wins", 0))
		if int(a.get("podiums", 0)) != int(b.get("podiums", 0)):
			return int(a.get("podiums", 0)) > int(b.get("podiums", 0))
		return str(a.get("name", "")) < str(b.get("name", "")))
	for i in arr.size():
		arr[i]["position"] = i + 1
	return arr


static func player_position(state: CareerState) -> int:
	var arr: Array = sorted_standings(state)
	for i in arr.size():
		if bool(arr[i].get("is_player", false)):
			return i + 1
	return arr.size()


static func constructors_standings(state: CareerState, teams_cfg: Dictionary) -> Array:
	var pts: Dictionary = {}
	for e in state.standings:
		var tid: String = str(e.get("team_id", ""))
		pts[tid] = int(pts.get(tid, 0)) + int(e.get("points", 0))
	var out: Array = []
	var rt: Array = ranked_teams(state, teams_cfg)
	for t in rt:
		out.append({
			"team_id": str(t.id), "team_name": str(t.name), "short": str(t.get("short", "")),
			"color": str(t.get("primary_color", "#ffffff")), "points": int(pts.get(str(t.id), 0)),
			"rating": float(t.rating),
		})
	out.sort_custom(func(a, b):
		if int(a.points) != int(b.points):
			return int(a.points) > int(b.points)
		return str(a.team_name) < str(b.team_name))
	for i in out.size():
		out[i]["position"] = i + 1
	return out


static func next_race(state: CareerState) -> Dictionary:
	if state.round_index >= 0 and state.round_index < state.calendar.size():
		return state.calendar[state.round_index]
	return {}


# ------------------------------------------------------------------ new career
static func make_calendar(cfg: Dictionary, season_number: int, rng: RandomNumberGenerator) -> Array:
	var tracks: Array = cfg.get("tracks", ["sunny_side", "twisty_creek", "thunder_mile"])
	var names: Array = cfg.get("track_names", ["Sunny Cup"])
	var count: int = int(cfg.get("season", {}).get("races_default", 8))
	var out: Array = []
	var start: int = (season_number - 1) % maxi(1, tracks.size())
	for i in count:
		var ti: int = (start + i) % tracks.size()
		out.append({"track_id": str(tracks[ti]), "name": str(names[i % names.size()])})
	return out


static func _pick_challenge(state: CareerState, cfg: Dictionary, round_index: int) -> Dictionary:
	var list: Array = cfg.get("sponsor_challenges", [])
	if list.is_empty():
		return {}
	var rng := _hash_rng(state, "sponsor", round_index)
	var c: Dictionary = list[rng.randi_range(0, list.size() - 1)]
	return c.duplicate(true)


static func _new_standings(state: CareerState, teams_cfg: Dictionary) -> Array:
	var out: Array = []
	for r in state.roster:
		var tid: String = str(r.get("team_id", ""))
		var tb: Dictionary = team_base(teams_cfg, tid)
		out.append({
			"driver_id": str(r.get("id", "")), "name": str(r.get("name", "")),
			"number": int(r.get("number", 0)), "team_id": tid,
			"team_name": str(tb.get("name", tid)), "team_short": str(tb.get("short", "")),
			"color": str(tb.get("primary_color", "#ffffff")),
			"is_player": bool(r.get("is_player", false)),
			"skill": float(r.get("skill", 0.7)),
			"points": 0, "wins": 0, "podiums": 0, "fastest_laps": 0, "races_scored": 0,
			"best_finish": 0, "penalty_points": 0, "penalties": 0,
		})
	return out


static func new_career(career_cfg: Dictionary, teams_cfg: Dictionary, driver_info: Dictionary = {}, seed_value: int = 1) -> CareerState:
	var state := CareerState.new()
	state.seed_value = seed_value
	state.driver_name = str(driver_info.get("name", "Rookie"))
	state.driver_number = clampi(int(driver_info.get("number", 27)), 2, 99)
	state.driver_nationality = str(driver_info.get("nationality", "Rustvale"))
	var fc: Array = driver_info.get("flag_colors", ["#ffb000", "#7a2e2e"])
	state.driver_flag_colors = [str(fc[0]), str(fc[1]) if fc.size() > 1 else "#1d1d2b"]
	state.helmet_color = str(driver_info.get("helmet_color", "#ff4d5a"))
	state.credits = int(career_cfg.get("starting_credits", 500))
	state.team_ratings = {}
	for t in teams_cfg.get("teams", []):
		state.team_ratings[str(t.id)] = float(t.get("car_rating", 60.0))
	var ranked: Array = []
	for t in teams_cfg.get("teams", []):
		ranked.append(t)
	ranked.sort_custom(func(a, b): return float(a.get("car_rating", 60.0)) < float(b.get("car_rating", 60.0)))
	var start_team: Dictionary = ranked[0]
	state.team_id = str(start_team.id)
	# Roster: every AI driver, but the player replaces the lower-skill driver of the start team.
	state.roster = []
	for t in teams_cfg.get("teams", []):
		var drivers: Array = (t.get("drivers", []) as Array).duplicate(true)
		drivers.sort_custom(func(a, b): return float(a.get("skill", 0.7)) > float(b.get("skill", 0.7)))
		for di in drivers.size():
			var drv: Dictionary = drivers[di]
			var replace: bool = str(t.id) == state.team_id and di == drivers.size() - 1
			if replace:
				state.roster.append({
					"id": PLAYER_ID, "name": state.driver_name, "number": state.driver_number,
					"team_id": state.team_id, "skill": 0.72, "is_player": true,
					"nationality": state.driver_nationality, "flag_colors": state.driver_flag_colors,
				})
			else:
				state.roster.append({
					"id": str(drv.get("id", "drv_%d" % state.roster.size())), "name": str(drv.get("name", "Driver")),
					"number": int(drv.get("number", 0)), "team_id": str(t.id),
					"skill": float(drv.get("skill", 0.7)), "is_player": false,
					"nationality": str(drv.get("nationality", "")), "flag_colors": drv.get("flag_colors", ["#ffffff", "#1d1d2b"]),
				})
	state.contract = {
		"team_id": state.team_id, "salary": int(start_team.get("base_salary", 1000)),
		"bonuses": (start_team.get("bonuses", {"win": 300, "podium": 100}) as Dictionary).duplicate(),
		"seasons_left": int(start_team.get("contract_length", 1)),
		"objective": str(start_team.get("objective", "Score points")),
		"objective_type": str(start_team.get("objective_type", "points_once")),
	}
	state.races_count = int(career_cfg.get("season", {}).get("races_default", 8))
	state.season_number = 1
	state.calendar = make_calendar(career_cfg, 1, _hash_rng(state, "calendar"))
	state.standings = _new_standings(state, teams_cfg)
	state.sponsor_challenge = _pick_challenge(state, career_cfg, 0)
	state.season_done = false
	state.round_index = 0
	return state


# ------------------------------------------------------------------ qualifying and grid
static func qualifying_order(state: CareerState, cfg: Dictionary, teams_cfg: Dictionary, round_index: int = -1) -> Array:
	var r_idx: int = state.round_index if round_index < 0 else round_index
	var qcfg: Dictionary = cfg.get("qualifying", {})
	var rating_w: float = float(qcfg.get("rating_weight", 0.85))
	var driver_w: float = float(qcfg.get("driver_weight", 0.15))
	var noise_std: float = float(qcfg.get("noise_std", 0.012)) * 100.0
	var player_bonus: float = float(qcfg.get("player_bonus", 0.004)) * 100.0
	var rng := _hash_rng(state, "qualifying", r_idx)
	var rows: Array = []
	for r in state.roster:
		var did: String = str(r.get("id", ""))
		var tid: String = str(r.get("team_id", ""))
		var tb: Dictionary = team_base(teams_cfg, tid)
		var rating: float = team_rating(state, tid)
		var score: float = rating_w * rating + driver_w * float(r.get("skill", 0.7)) * 100.0 + rng.randfn(0.0, noise_std)
		if bool(r.get("is_player", false)):
			score += player_bonus
			if bool(state.prep_flags.get("test_day", false)):
				score += 1.0
		var lap_time: float = maxf(40.0, 76.0 - (score - 55.0) * 0.36 + rng.randf_range(-0.08, 0.08))
		rows.append({
			"driver_id": did, "name": str(r.get("name", did)), "number": int(r.get("number", 0)),
			"team_id": tid, "team_name": str(tb.get("name", tid)), "team_short": str(tb.get("short", "")),
			"color": str(tb.get("primary_color", "#ffffff")),
			"is_player": bool(r.get("is_player", false)), "skill": float(r.get("skill", 0.7)),
			"score": score, "lap_time": lap_time,
		})
	rows.sort_custom(func(a, b):
		if float(a.score) == float(b.score):
			return str(a.driver_id) < str(b.driver_id)
		return float(a.score) > float(b.score))
	for i in rows.size():
		rows[i]["qualifying_pos"] = i + 1
		rows[i]["grid_pos"] = i
	return rows


## Generates the synthetic teams config for the race session from the saved roster.
static func _teams_cfg_for_race(state: CareerState, teams_cfg: Dictionary) -> Dictionary:
	var out: Dictionary = teams_cfg.duplicate(true)
	for t in out.get("teams", []):
		var tid: String = str(t.id)
		t["car_rating"] = team_rating(state, tid)
		var drivers: Array = []
		for r in team_drivers(state, tid):
			if bool(r.get("is_player", false)):
				# Placeholder: GridBuilder swaps the last driver of the player's team for the player.
				drivers.append({"id": "__seat__", "name": str(r.get("name", "You")), "number": int(r.get("number", 27)), "skill": 0.72})
			else:
				drivers.append({"id": str(r.id), "name": str(r.name), "number": int(r.get("number", 0)), "skill": float(r.get("skill", 0.7))})
		t["drivers"] = drivers
	return out


static func build_race_grid(state: CareerState, cfg: Dictionary, teams_cfg: Dictionary, ai_cfg: Dictionary,
		player_compound: String, difficulty: String, round_index: int = -1) -> Dictionary:
	var r_idx: int = state.round_index if round_index < 0 else round_index
	if r_idx < 0 or r_idx >= state.calendar.size():
		return {}
	var race: Dictionary = state.calendar[r_idx]
	var qualifying: Array = qualifying_order(state, cfg, teams_cfg, r_idx)
	var order: Array = []
	for q in qualifying:
		order.append(str(q.driver_id))
	# Apply a pending grid drop to the player.
	var drop: int = clampi(state.pending_grid_drop, 0, 11)
	if drop > 0:
		var p_idx: int = order.find(PLAYER_ID)
		if p_idx >= 0:
			order.remove_at(p_idx)
			var new_idx: int = mini(order.size(), p_idx + drop)
			order.insert(new_idx, PLAYER_ID)
			for q in qualifying:
				if str(q.driver_id) == PLAYER_ID:
					q["grid_pos"] = new_idx
				elif int(q.grid_pos) > p_idx and int(q.grid_pos) <= new_idx:
					q["grid_pos"] = int(q.grid_pos) - 1
	# Team and driver modifiers
	var tmods_all: Dictionary = {}
	for t in teams_cfg.get("teams", []):
		var tid: String = str(t.id)
		var tm: Dictionary = team_mods(state, cfg, tid)
		if not tm.is_empty():
			tmods_all[tid] = tm
	var play_mods: Dictionary = dev_mods(state, cfg)
	var wear_mult: float = float(play_mods.get("wear_mult", 1.0))
	if bool(state.prep_flags.get("extra_tyres", false)):
		wear_mult *= 0.97  # fresh extra set: slightly less wear this race
	play_mods["wear_mult"] = wear_mult
	var race_teams: Dictionary = _teams_cfg_for_race(state, teams_cfg)
	var grid: Array = GridBuilder.build(race_teams, {
		"all_ai": false, "player_team_id": state.team_id, "player_name": state.driver_name,
		"player_number": state.driver_number, "player_compound": player_compound,
		"player_is_ai": false, "difficulty": difficulty, "team_mods": tmods_all,
		"driver_mods": {PLAYER_ID: play_mods}, "grid_order": order,
	})
	var seed_val: int = hash("%d|%d|%d|grid" % [state.seed_value, state.season_number, r_idx])
	return {
		"grid": grid, "qualifying": qualifying, "track_id": str(race.track_id),
		"race_name": str(race.name), "round_index": r_idx, "laps": int(cfg.get("season", {}).get("laps", 3)),
		"difficulty": difficulty, "player_compound": player_compound, "seed": seed_val,
		"grid_drop": drop, "team_id": state.team_id,
		"sponsor_challenge": state.sponsor_challenge.duplicate(true),
		"prep_test_day": bool(state.prep_flags.get("test_day", false)),
		"prep_extra_tyres": bool(state.prep_flags.get("extra_tyres", false)),
	}


# ------------------------------------------------------------------ modifiers
static func _level(state: CareerState, table: Dictionary, key: String) -> int:
	return int(table.get(key, 0))


static func dev_mods(state: CareerState, cfg: Dictionary) -> Dictionary:
	var dcfg: Dictionary = cfg.get("dev_training", {})
	var per: float = float(dcfg.get("bonus_percent_per_level", 1.0)) / 100.0
	var cap: float = float(dcfg.get("cap_percent", 3.0)) / 100.0
	var braking: float = minf(cap, per * _level(state, state.dev_levels, "braking"))
	var tyres_: float = minf(cap, per * _level(state, state.dev_levels, "tyres"))
	var starts: float = minf(cap, per * _level(state, state.dev_levels, "starts"))
	var composure: float = minf(cap, per * _level(state, state.dev_levels, "composure"))
	return {
		"grip_mult": 1.0 + composure, "brake_mult": 1.0 + braking,
		"launch_mult": 1.0 + starts, "wear_mult": 1.0 - tyres_,
	}


static func team_mods(state: CareerState, cfg: Dictionary, team_id: String) -> Dictionary:
	if team_id != state.team_id:
		return {}
	var engine: int = _level(state, state.investments, "engine")
	var aero: int = _level(state, state.investments, "aero")
	var tyres_l: int = _level(state, state.investments, "tyres")
	if engine == 0 and aero == 0 and tyres_l == 0:
		return {}
	var gain: float = float(cfg.get("team_investment", {}).get("rating_gain_per_level", 1.5))
	return {
		"rating_add": gain * float(engine + aero + tyres_l),
		"power_add_kw": 8.0 * float(engine), "top_speed_add_kmh": 2.0 * float(engine),
		"downforce_add": 0.03 * float(aero), "launch_mult": 1.0 + 0.015 * float(engine),
		"grip_mult": 1.0 + 0.008 * float(aero), "wear_mult": 1.0 - 0.02 * float(tyres_l),
	}


static func aid_flags(state: CareerState) -> Dictionary:
	return {
		"pit_hints": state.owned_items.has("aid_race_engineer"),
		"braking_markers": state.owned_items.has("aid_coach"),
		"telemetry": state.owned_items.has("aid_analyst"),
	}


static func cosmetic(state: CareerState, slot: String, default_value: String = "") -> String:
	if state.equipped.has(slot):
		return str(state.equipped[slot])
	if slot == "helmet_color":
		return state.helmet_color
	return default_value


static func equip_item(state: CareerState, shop_cfg: Dictionary, item_id: String) -> bool:
	for it in shop_cfg.get("items", []):
		if str(it.get("id", "")) != item_id:
			continue
		if not state.owned_items.has(item_id):
			return false
		var eff: Dictionary = it.get("effect", {})
		if str(eff.get("type", "")) != "cosmetic":
			return false
		var slot: String = str(eff.get("slot", ""))
		if slot == "":
			return false
		state.equipped[slot] = str(eff.get("value", ""))
		return true
	return false


# ------------------------------------------------------------------ sponsor and results
static func sponsor_met(challenge: Dictionary, info: Dictionary) -> bool:
	var t: String = str(challenge.get("type", ""))
	var target: int = int(challenge.get("target", 0))
	match t:
		"overtakes":
			return int(info.get("overtakes", 0)) >= target
		"clean":
			return int(info.get("penalty_count", 1)) == 0
		"position":
			return int(info.get("position", 99)) <= target
		"fastest_lap":
			return bool(info.get("fastest_lap", false))
	return false


static func apply_race_result(state: CareerState, cfg: Dictionary, teams_cfg: Dictionary, race_result: Dictionary) -> Dictionary:
	var cls: Array = race_result.get("classification", [])
	var player_id: String = str(race_result.get("player_id", PLAYER_ID))
	var points_table: Array = cfg.get("points", [25, 18, 15, 12, 10, 8, 6, 4, 2, 1])
	var fl_point: int = int(cfg.get("fastest_lap_point", 1))
	var fl_id: String = str(race_result.get("fastest_lap_id", ""))
	var events: Array = race_result.get("steward_events", [])
	var round_idx: int = state.round_index

	# --- Standings
	var by_id: Dictionary = {}
	for e in state.standings:
		by_id[str(e.driver_id)] = e
	var player_cls: Dictionary = {}
	var player_grid_pos: int = 0
	for c_obj in cls:
		var c: Dictionary = c_obj
		var cid: String = str(c.get("car_id", ""))
		var pos: int = int(c.get("position", 99))
		var pts: int = int(points_table[pos - 1]) if pos >= 1 and pos <= points_table.size() else 0
		var fastest: bool = cid == fl_id and pos >= 1 and pos <= 10
		if not by_id.has(cid):
			by_id[cid] = {
				"driver_id": cid, "name": str(c.get("name", cid)), "number": int(c.get("number", 0)),
				"team_id": str(c.get("team_id", "")), "team_name": str(c.get("team_name", "")),
				"team_short": "", "color": "#ffffff", "is_player": bool(c.get("is_player", false)),
				"skill": 0.7, "points": 0, "wins": 0, "podiums": 0, "fastest_laps": 0,
				"races_scored": 0, "best_finish": 0, "penalty_points": 0, "penalties": 0,
			}
			state.standings.append(by_id[cid])
		var row: Dictionary = by_id[cid]
		row["points"] = int(row.points) + pts + (fl_point if fastest else 0)
		if pos == 1:
			row["wins"] = int(row.wins) + 1
		if pos <= 3:
			row["podiums"] = int(row.podiums) + 1
		if fastest:
			row["fastest_laps"] = int(row.fastest_laps) + 1
		if pts > 0:
			row["races_scored"] = int(row.races_scored) + 1
		if int(row.best_finish) == 0 or pos < int(row.best_finish):
			row["best_finish"] = pos
		if cid == player_id:
			player_cls = c
			player_grid_pos = int(c.get("grid_pos", 0)) + 1
			player_cls["race_points"] = pts + (fl_point if fastest else 0)

	# --- Player race events
	var pen_seconds: float = 0.0
	var pen_points: int = 0
	var pen_count: int = 0
	var pit_speed_count: int = 0
	var collision_count: int = 0
	var repeat_offender: bool = false
	for ev_obj in events:
		var ev: StewardEvent = ev_obj
		if ev.car_id != player_id:
			continue
		if ev.type == "repeat_offender":
			repeat_offender = true
			continue
		if ev.penalty_seconds > 0.0 or ev.kind == "stop_go":
			pen_count += 1
			pen_seconds += ev.penalty_seconds
			pen_points += ev.penalty_points
			if ev.type == "pit_speeding":
				pit_speed_count += 1
			elif ev.type == "collision":
				collision_count += 1
			var prow: Dictionary = by_id.get(player_id, {})
			if not prow.is_empty():
				prow["penalties"] = int(prow.get("penalties", 0)) + 1

	var pos: int = int(player_cls.get("position", 12))
	var finished: bool = bool(player_cls.get("finished", false))
	var fastest_lap: bool = player_id == fl_id and pos <= 10
	var overtakes: int = int(race_result.get("player_overtakes", 0))

	# --- Money
	var bonus_cfg: Dictionary = cfg.get("bonuses", {})
	var prize_table: Array = cfg.get("prize_money", [1500])
	var prize: int = int(prize_table[clampi(pos - 1, 0, prize_table.size() - 1)])
	var contract: Dictionary = state.contract
	var cb: Dictionary = contract.get("bonuses", {})
	var win_bonus: int = int(cb.get("win", bonus_cfg.get("win", 0))) if pos == 1 else 0
	var podium_bonus: int = int(cb.get("podium", bonus_cfg.get("podium", 0))) if pos <= 3 else 0
	var fastest_bonus: int = int(bonus_cfg.get("fastest_lap", 0)) if fastest_lap else 0
	var clean_bonus: int = 0
	if pen_count == 0 and pen_seconds <= 0.0 and pen_points <= int(cfg.get("clean_race_max_penalty_points", 0)):
		clean_bonus = int(bonus_cfg.get("clean_race", 0))
	var points_bonus: int = int(bonus_cfg.get("points_finish", 0)) if pos <= 10 else 0
	var sponsor_reward: int = 0
	var challenge: Dictionary = state.sponsor_challenge
	if not challenge.is_empty():
		var info := {"overtakes": overtakes, "penalty_count": pen_count, "position": pos, "fastest_lap": fastest_lap}
		if sponsor_met(challenge, info):
			sponsor_reward = int(challenge.get("reward", 0))
	var fines_cfg: Dictionary = cfg.get("fines", {})
	var fine_pit: int = pit_speed_count * int(fines_cfg.get("pit_speeding", 0))
	var fine_col: int = collision_count * int(fines_cfg.get("collision", 0))
	var earned: int = prize + win_bonus + podium_bonus + fastest_bonus + clean_bonus + points_bonus + sponsor_reward
	var fines: int = fine_pit + fine_col
	state.credits = maxi(0, state.credits + earned - fines)

	# --- Career licence points and grid drop
	state.license_points += pen_points
	var prow2: Dictionary = by_id.get(player_id, {})
	if not prow2.is_empty():
		prow2["penalty_points"] = int(prow2.get("penalty_points", 0)) + pen_points
	if repeat_offender:
		state.pending_grid_drop = int(cfg.get("repeat_offender_grid_drop", 5))
	else:
		state.pending_grid_drop = 0

	var race_entry: Dictionary = {
		"round": round_idx + 1, "race_name": str(race_result.get("race_name", "")),
		"track_id": str(race_result.get("track_id", "")), "position": pos, "grid_pos": player_grid_pos,
		"points": int(player_cls.get("race_points", 0)), "finished": finished,
		"fastest_lap": fastest_lap, "fastest_lap_time": float(race_result.get("fastest_lap_time", 0.0)),
		"penalty_count": pen_count, "penalty_seconds": pen_seconds, "penalty_points": pen_points,
		"overtakes": overtakes, "sponsor_met": sponsor_reward > 0,
		"earnings": {
			"prize": prize, "win_bonus": win_bonus, "podium_bonus": podium_bonus,
			"fastest_lap": fastest_bonus, "clean_race": clean_bonus, "points_finish": points_bonus,
			"sponsor": sponsor_reward, "fines": fines, "pit_fines": fine_pit, "collision_fines": fine_col,
			"total": earned - fines,
		},
	}
	state.results.append(race_entry)

	# Consume weekend prep and advance
	state.prep_flags["test_day"] = false
	state.prep_flags["extra_tyres"] = false
	state.round_index = round_idx + 1
	var season_finished: bool = false
	if state.round_index >= state.races_count:
		finalize_season(state, cfg, teams_cfg)
		season_finished = true
	else:
		state.sponsor_challenge = _pick_challenge(state, cfg, state.round_index)
	var out: Dictionary = race_entry.duplicate(true)
	out["season_finished"] = season_finished
	out["credits"] = state.credits
	out["license_points"] = state.license_points
	out["next_sponsor"] = state.sponsor_challenge.duplicate(true)
	return out


# ------------------------------------------------------------------ performance score
static func _objective_met(state: CareerState, cfg: Dictionary) -> bool:
	var c: Dictionary = state.contract
	var otype: String = str(c.get("objective_type", state.contract.get("objective_type", "")))
	var pos: int = player_position(state)
	var races: int = maxi(1, state.results.size())
	var scored: int = 0
	var podiums: int = 0
	for r in state.results:
		if int(r.get("points", 0)) > 0:
			scored += 1
		if int(r.get("position", 99)) <= 3:
			podiums += 1
	match otype:
		"championship":
			return pos == 1
		"top3":
			return pos <= 3
		"podium":
			return podiums >= 1
		"top8":
			return pos <= 8
		"points_half":
			return scored * 2 >= races
		"points_once":
			return scored >= 1
	return false


static func _objective_score(state: CareerState, cfg: Dictionary) -> float:
	var c: Dictionary = state.contract
	var otype: String = str(c.get("objective_type", ""))
	var pos: int = player_position(state)
	var races: int = maxi(1, state.results.size())
	var scored: int = 0
	var podiums: int = 0
	for r in state.results:
		if int(r.get("points", 0)) > 0:
			scored += 1
		if int(r.get("position", 99)) <= 3:
			podiums += 1
	match otype:
		"championship":
			if pos == 1:
				return 100.0
			return 70.0 if pos == 2 else (50.0 if pos == 3 else 0.0)
		"top3":
			return 100.0 if pos <= 3 else (55.0 if pos <= 5 else 0.0)
		"podium":
			return 100.0 if podiums >= 1 else (50.0 if pos <= 6 else 20.0)
		"top8":
			return 100.0 if pos <= 8 else (45.0 if pos <= 10 else 0.0)
		"points_half":
			return clampf(100.0 * float(scored) / maxf(1.0, float(races) * 0.5), 0.0, 100.0)
		"points_once":
			return 100.0 if scored >= 1 else 0.0
	return 0.0


static func player_season_score(state: CareerState, cfg: Dictionary, _teams_cfg: Dictionary) -> Dictionary:
	var w: Dictionary = cfg.get("performance_weights", {"standings": 0.4, "teammate": 0.2, "results": 0.15, "clean_racing": 0.15, "objective": 0.1})
	var pos: int = player_position(state)
	var standings_score: float = clampf(float(12 - pos) / 11.0 * 100.0, 0.0, 100.0)
	# Teammate comparison
	var mate: Dictionary = teammate(state)
	var mate_id: String = str(mate.get("id", ""))
	var my_pts: int = 0
	var mate_pts: int = 0
	for e in state.standings:
		if bool(e.get("is_player", false)):
			my_pts = int(e.points)
		elif str(e.driver_id) == mate_id:
			mate_pts = int(e.points)
	var teammate_score: float = 50.0 if (my_pts + mate_pts) == 0 else 100.0 * float(my_pts) / float(my_pts + mate_pts)
	# Results
	var races: int = maxi(1, state.results.size())
	var wins: int = 0
	var podiums: int = 0
	var points_finishes: int = 0
	var penalties: int = 0
	for r in state.results:
		var p: int = int(r.get("position", 99))
		if p == 1:
			wins += 1
		if p <= 3:
			podiums += 1
		if int(r.get("points", 0)) > 0:
			points_finishes += 1
		penalties += int(r.get("penalty_count", 0))
	var results_score: float = clampf((float(wins) * 30.0 + float(podiums) * 14.0 + float(points_finishes) * 4.0) / (30.0 * float(races)) * 100.0, 0.0, 100.0)
	var clean_score: float = clampf(100.0 - float(penalties) * 12.0, 0.0, 100.0)
	var obj_score: float = _objective_score(state, cfg)
	var total: float = float(w.standings) * standings_score + float(w.teammate) * teammate_score + float(w.results) * results_score + float(w.clean_racing) * clean_score + float(w.objective) * obj_score
	return {
		"score": snappedf(clampf(total, 0.0, 100.0), 0.1),
		"standings_score": snappedf(standings_score, 0.1),
		"teammate_score": snappedf(teammate_score, 0.1),
		"results_score": snappedf(results_score, 0.1),
		"clean_score": snappedf(clean_score, 0.1),
		"objective_score": snappedf(obj_score, 0.1),
		"objective_met": _objective_met(state, cfg),
		"objective_text": str(state.contract.get("objective", "")),
		"position": pos, "points": my_pts, "teammate_name": str(mate.get("name", "")), "teammate_points": mate_pts,
		"wins": wins, "podiums": podiums, "penalties": penalties,
	}


# ------------------------------------------------------------------ season end, offers, contracts
static func finalize_season(state: CareerState, cfg: Dictionary, teams_cfg: Dictionary) -> Dictionary:
	var sc: Dictionary = player_season_score(state, cfg, teams_cfg)
	var standings: Array = sorted_standings(state)
	var pos: int = int(sc.position)
	var tb: Dictionary = team_base(teams_cfg, state.team_id)
	# Season-end bonuses
	var champ_bonus_table: Array = cfg.get("championship_bonus", [6000, 4000, 3000, 2200, 1800, 1500, 1200, 1000, 800, 700, 600, 500])
	var champ_bonus: int = int(champ_bonus_table[clampi(pos - 1, 0, champ_bonus_table.size() - 1)])
	var obj_bonus: int = 0
	if bool(sc.objective_met):
		obj_bonus = int(round(float(state.contract.get("salary", 0)) * float(cfg.get("objective_bonus_fraction", 0.5))))
	state.credits += champ_bonus + obj_bonus
	# Trophies and history
	state.trophies["seasons"] = int(state.trophies.get("seasons", 0)) + 1
	if pos == 1:
		state.trophies["championships"] = int(state.trophies.get("championships", 0)) + 1
	state.trophies["wins"] = int(state.trophies.get("wins", 0)) + int(sc.wins)
	state.trophies["podiums"] = int(state.trophies.get("podiums", 0)) + int(sc.podiums)
	for r in state.results:
		if bool(r.get("fastest_lap", false)):
			state.trophies["fastest_laps"] = int(state.trophies.get("fastest_laps", 0)) + 1
	var champ_name: String = str(standings[0].name) if standings.size() > 0 else ""
	var entry: Dictionary = {
		"season": state.season_number, "team_id": state.team_id, "team_name": str(tb.get("name", state.team_id)),
		"position": pos, "points": int(sc.points), "wins": int(sc.wins), "podiums": int(sc.podiums),
		"champion": champ_name, "score": float(sc.score), "objective_met": bool(sc.objective_met),
		"champ_bonus": champ_bonus, "objective_bonus": obj_bonus,
	}
	state.history.append(entry)
	# Poor season tracking
	if float(sc.score) < float(cfg.get("poor_season_score", 20)):
		state.bad_seasons_streak += 1
	else:
		state.bad_seasons_streak = 0
	state.season_done = true
	state.season_review = {
		"season": state.season_number, "standings": standings, "score": sc,
		"champ_bonus": champ_bonus, "objective_bonus": obj_bonus,
		"constructors": constructors_standings(state, teams_cfg),
	}
	state.pending_offers = compute_contract_offers(state, cfg, teams_cfg)
	state.season_review["offers"] = state.pending_offers.duplicate(true)
	return state.season_review


static func _offer_for(state: CareerState, team: Dictionary, salary: int, length: int, renewal: bool, cfg: Dictionary) -> Dictionary:
	var bonuses: Dictionary = (team.get("bonuses", {"win": 0, "podium": 0}) as Dictionary).duplicate()
	if state.agent_hired:
		var acfg: Dictionary = cfg.get("agent", {})
		salary = int(round(float(salary) * (1.0 + float(acfg.get("salary_bonus", 0.12)))))
		var bm: float = float(acfg.get("bonus_multiplier", 1.15))
		bonuses["win"] = int(round(float(bonuses.get("win", 0)) * bm))
		bonuses["podium"] = int(round(float(bonuses.get("podium", 0)) * bm))
	var tid: String = str(team.id)
	var rating: float = team_rating(state, tid)
	if tid == state.team_id:
		rating += float(team_mods(state, cfg, tid).get("rating_add", 0.0))
	return {
		"team_id": tid, "team_name": str(team.get("name", tid)), "short": str(team.get("short", "")),
		"color": str(team.get("primary_color", "#ffffff")), "secondary_color": str(team.get("secondary_color", "#1d1d2b")),
		"team_rank": 0,
		"team_rating": snappedf(rating, 0.1), "salary": salary, "bonuses": bonuses, "contract_length": length,
		"objective": str(team.get("objective", "")), "objective_type": str(team.get("objective_type", "")),
		"renewal": renewal,
	}


static func compute_contract_offers(state: CareerState, cfg: Dictionary, teams_cfg: Dictionary) -> Array:
	var sc: Dictionary = state.season_review.get("score", {}) if not state.season_review.is_empty() else player_season_score(state, cfg, teams_cfg)
	var score: float = float(sc.get("score", 0.0))
	var ranked: Array = ranked_teams(state, teams_cfg)
	var current_rank: int = 1
	for i in ranked.size():
		if str(ranked[i].id) == state.team_id:
			current_rank = i + 1
	var poor: bool = score < float(cfg.get("poor_season_score", 20))
	var thresholds: Dictionary = cfg.get("hiring_thresholds", {})
	var max_jump: int = int(cfg.get("max_rank_jump", 2))
	var caps: Dictionary = cfg.get("top_team_penalty_points_cap", {})
	var streak_penalty: bool = state.bad_seasons_streak >= 2
	var max_new: int = int(cfg.get("max_offers", 3))
	if state.agent_hired and bool(cfg.get("agent", {}).get("extra_offer", true)):
		max_new += 1
	var new_offers: Array = []
	if not poor:
		for i in ranked.size():
			var team: Dictionary = ranked[i]
			var tid: String = str(team.id)
			if tid == state.team_id:
				continue
			var r: int = i + 1
			if r < current_rank - max_jump:
				continue
			if streak_penalty and r < current_rank:
				continue
			if score < float(thresholds.get(str(r), 0.0)):
				continue
			if caps.has(str(r)) and state.license_points > int(caps[str(r)]):
				continue
			var base_salary: int = int(team.get("base_salary", 1000))
			var mult: float = 1.0
			if score >= 85.0:
				mult = 1.15
			elif score >= 70.0:
				mult = 1.05
			var offer: Dictionary = _offer_for(state, team, int(round(float(base_salary) * mult)), int(team.get("contract_length", 1)), false, cfg)
			offer["team_rank"] = r
			offer["next_season_salary"] = offer.salary
			new_offers.append(offer)
			if new_offers.size() >= max_new:
				break
	# Renewal from the current team
	var cur_team: Dictionary = team_base(teams_cfg, state.team_id)
	if not cur_team.is_empty():
		var base_sal: int = int(state.contract.get("salary", cur_team.get("base_salary", 1000)))
		var renew_mult: float = 1.0
		if poor:
			renew_mult = float(cfg.get("poor_renewal_multiplier", 0.8))
		elif score >= 75.0:
			renew_mult = 1.1
		var renewal: Dictionary = _offer_for(state, cur_team, int(round(float(base_sal) * renew_mult)), int(cur_team.get("contract_length", 1)), true, cfg)
		renewal["team_rank"] = current_rank
		# Loyalty bonus from team investments on renewal (paid when the offer is accepted)
		var inv_total: int = _level(state, state.investments, "engine") + _level(state, state.investments, "aero") + _level(state, state.investments, "tyres")
		renewal["loyalty_bonus"] = int(cfg.get("team_investment", {}).get("renewal_bonus", 0)) * inv_total if not poor else 0
		# Poor season: renewal is not guaranteed every time (deterministic roll).
		var keep_renewal: bool = true
		if poor:
			var rng := _hash_rng(state, "renewal", state.season_number)
			keep_renewal = rng.randf() < float(cfg.get("poor_renewal_chance", 0.6))
		if keep_renewal:
			new_offers.append(renewal)
	return new_offers


static func sign_contract(state: CareerState, offer: Dictionary, cfg: Dictionary, teams_cfg: Dictionary) -> void:
	var old_team: String = state.team_id
	var new_team: String = str(offer.get("team_id", old_team))
	var total_levels: int = _level(state, state.investments, "engine") + _level(state, state.investments, "aero") + _level(state, state.investments, "tyres")
	if new_team != old_team:
		# Swap the player with the lower-skill driver of the new team.
		var player_row: Dictionary = player_entry(state)
		var arriving: Array = team_drivers(state, new_team)
		arriving.sort_custom(func(a, b): return float(a.get("skill", 0.7)) < float(b.get("skill", 0.7)))
		if not arriving.is_empty() and not player_row.is_empty():
			var displaced: Dictionary = arriving[0]
			displaced["team_id"] = old_team
			player_row["team_id"] = new_team
		state.investments = {}  # team investments stay with the old team
		total_levels = 0
	state.team_id = new_team
	state.contract = {
		"team_id": new_team, "salary": int(offer.get("salary", 1000)),
		"bonuses": (offer.get("bonuses", {"win": 0, "podium": 0}) as Dictionary).duplicate(),
		"seasons_left": int(offer.get("contract_length", 1)),
		"objective": str(offer.get("objective", "")), "objective_type": str(offer.get("objective_type", "")),
	}
	if bool(offer.get("renewal", false)):
		state.credits += int(cfg.get("team_investment", {}).get("renewal_bonus", 0)) * total_levels


static func advance_to_next_season(state: CareerState, cfg: Dictionary, teams_cfg: Dictionary) -> void:
	# Constructors order for momentum (from the season that just ended)
	var cons: Array = constructors_standings(state, teams_cfg)
	state.round_index = 0
	state.season_number += 1
	state.contract["seasons_left"] = maxi(0, int(state.contract.get("seasons_left", 0)) - 1)
	var rng := _hash_rng(state, "team_drift")
	var drift: float = float(cfg.get("team_rating_drift", 2.0))
	var momentum: float = float(cfg.get("season_drift_momentum", 0.5))
	var shakeup_every: int = int(cfg.get("regulation_shakeup_every", 3))
	for i in cons.size():
		var tid: String = str(cons[i].team_id)
		var delta: float = rng.randfn(0.0, drift) + momentum * (3.5 - float(i + 1))
		if state.season_number % maxi(1, shakeup_every) == 0:
			delta += rng.randfn(0.0, drift * 1.5)
		state.team_ratings[tid] = clampf(team_rating(state, tid) + delta, 48.0, 98.0)
	# Silly season: in-form drivers from lower teams move up.
	var points_by_driver: Dictionary = {}
	for e in state.standings:
		points_by_driver[str(e.driver_id)] = int(e.points)
	var ranked: Array = ranked_teams(state, teams_cfg)
	for i in ranked.size():
		for j in range(i + 1, ranked.size()):
			var top_team: String = str(ranked[i].id)
			var low_team: String = str(ranked[j].id)
			if j - i < 2:
				continue
			var top_drivers: Array = team_drivers(state, top_team)
			var low_drivers: Array = team_drivers(state, low_team)
			if top_drivers.is_empty() or low_drivers.is_empty():
				continue
			var best_low: Dictionary = low_drivers[0]
			for ld in low_drivers:
				if int(points_by_driver.get(str(ld.id), 0)) > int(points_by_driver.get(str(best_low.id), 0)):
					best_low = ld
			var worst_top: Dictionary = top_drivers[0]
			for td in top_drivers:
				if int(points_by_driver.get(str(td.id), 0)) < int(points_by_driver.get(str(worst_top.id), 0)):
					worst_top = td
			if bool(best_low.get("is_player", false)):
				continue
			if int(points_by_driver.get(str(best_low.id), 0)) > int(points_by_driver.get(str(worst_top.id), 0)) + 8 and rng.randf() < 0.35:
				best_low["team_id"] = top_team
				worst_top["team_id"] = low_team
				break
	# Reset the season
	state.season_done = false
	state.season_review = {}
	state.pending_offers = []
	state.results = []
	state.license_points = 0
	state.pending_grid_drop = 0
	state.appeals_used = 0
	state.round_index = 0
	state.calendar = make_calendar(cfg, state.season_number, _hash_rng(state, "calendar"))
	state.standings = _new_standings(state, teams_cfg)
	state.sponsor_challenge = _pick_challenge(state, cfg, 0)


# ------------------------------------------------------------------ shop and services
static func find_item(shop_cfg: Dictionary, item_id: String) -> Dictionary:
	for it in shop_cfg.get("items", []):
		if str(it.get("id", "")) == item_id:
			return it
	return {}


static func item_cost(state: CareerState, cfg: Dictionary, shop_cfg: Dictionary, item: Dictionary) -> int:
	var eff: Dictionary = item.get("effect", {})
	match str(eff.get("type", "")):
		"development":
			return int(cfg.get("dev_training", {}).get("cost_per_level", item.get("price", 1500)))
		"team_investment":
			return int(cfg.get("team_investment", {}).get("cost", item.get("price", 6000)))
		"agent":
			return int(cfg.get("agent", {}).get("cost", item.get("price", 5000)))
		"appeal_extra":
			return int(item.get("price", 1800))
	return int(item.get("price", 0))


static func item_state(state: CareerState, cfg: Dictionary, shop_cfg: Dictionary, item: Dictionary) -> Dictionary:
	var eff: Dictionary = item.get("effect", {})
	var etype: String = str(eff.get("type", ""))
	var id: String = str(item.get("id", ""))
	var info: Dictionary = {"owned": false, "level": 0, "max_level": 0, "locked": false, "lock_reason": "", "price": item_cost(state, cfg, shop_cfg, item), "can_buy": true}
	match etype:
		"development":
			info.level = _level(state, state.dev_levels, str(eff.get("stat", "")))
			info.max_level = int(cfg.get("dev_training", {}).get("max_level", 3))
			info.owned = int(info.level) >= int(info.max_level)
		"team_investment":
			info.level = _level(state, state.investments, str(eff.get("area", "")))
			info.max_level = int(cfg.get("team_investment", {}).get("max_levels", 3))
			info.owned = int(info.level) >= int(info.max_level)
		"cosmetic":
			info.owned = state.owned_items.has(id)
		"aid", "free_play", "endgame", "celebration", "garage":
			info.owned = state.owned_items.has(id)
		"appeal_extra":
			info.owned = false
		"race_prep":
			info.owned = bool(state.prep_flags.get(str(eff.get("value", "")), false))
		"agent":
			info.owned = state.agent_hired
		"appeal":
			info.owned = false
	var req: String = str(item.get("requires", ""))
	if req != "" and not state.owned_items.has(req):
		info.locked = true
		info.lock_reason = "Requires %s" % str(find_item(shop_cfg, req).get("name", req))
		info.can_buy = false
	if bool(info.owned) and etype not in ["appeal_extra"]:
		info.can_buy = false
	if state.credits < int(info.price):
		info.can_buy = false
	return info


static func purchase_item(state: CareerState, cfg: Dictionary, shop_cfg: Dictionary, item_id: String) -> Dictionary:
	var item: Dictionary = find_item(shop_cfg, item_id)
	if item.is_empty():
		return {"ok": false, "reason": "Unknown item"}
	var st: Dictionary = item_state(state, cfg, shop_cfg, item)
	if bool(st.locked):
		return {"ok": false, "reason": str(st.lock_reason)}
	var eff: Dictionary = item.get("effect", {})
	var etype: String = str(eff.get("type", ""))
	if bool(st.owned) and etype != "appeal_extra":
		return {"ok": false, "reason": "Already owned"}
	if state.credits < int(st.price):
		return {"ok": false, "reason": "Not enough credits"}
	var cost: int = int(st.price)
	state.credits -= cost
	match etype:
		"cosmetic":
			state.owned_items.append(item_id)
			var slot: String = str(eff.get("slot", ""))
			if slot != "":
				state.equipped[slot] = str(eff.get("value", ""))
		"celebration", "garage", "aid", "free_play":
			state.owned_items.append(item_id)
			if etype == "free_play":
				var unlock: String = str(eff.get("unlock", ""))
				if unlock != "" and not state.free_play_unlocks.has(unlock):
					state.free_play_unlocks.append(unlock)
		"development":
			var stat: String = str(eff.get("stat", ""))
			state.dev_levels[stat] = _level(state, state.dev_levels, stat) + 1
		"team_investment":
			var area: String = str(eff.get("area", ""))
			state.investments[area] = _level(state, state.investments, area) + 1
		"race_prep":
			state.prep_flags[str(eff.get("value", ""))] = true
		"appeal_extra":
			state.appeals_extra += int(eff.get("value", 1))
		"agent":
			state.agent_hired = true
			state.owned_items.append(item_id)
		"endgame":
			var val: String = str(eff.get("value", ""))
			if val == "found_team":
				state.own_team = true
			if not state.owned_items.has(item_id):
				state.owned_items.append(item_id)
	return {"ok": true, "item": item, "cost": cost, "credits": state.credits}


static func appeal(state: CareerState, cfg: Dictionary) -> Dictionary:
	var acfg: Dictionary = cfg.get("appeal", {})
	var max_appeals: int = int(acfg.get("per_season", 2)) + state.appeals_extra
	if state.appeals_used >= max_appeals:
		return {"ok": false, "reason": "No appeals left this season", "upheld": false}
	var fee: int = int(acfg.get("fee", 1200))
	if state.credits < fee:
		return {"ok": false, "reason": "Not enough credits for the appeal fee", "upheld": false}
	state.credits -= fee
	state.appeals_used += 1
	var rng := _hash_rng(state, "appeal", state.appeals_used)
	var upheld: bool = rng.randf() < float(acfg.get("success_chance", 0.5))
	if upheld:
		var refund: int = fee + int(acfg.get("compensation", 500))
		state.credits += refund
		return {"ok": true, "upheld": true, "fee": fee, "refund": refund, "credits": state.credits,
			"message": "APPEAL UPHELD: fee refunded + %d credits" % int(acfg.get("compensation", 500))}
	return {"ok": true, "upheld": false, "fee": fee, "refund": 0, "credits": state.credits, "message": "APPEAL REJECTED"}


static func next_contract_team_name(teams_cfg: Dictionary, team_id: String) -> String:
	return str(team_base(teams_cfg, team_id).get("name", team_id))
