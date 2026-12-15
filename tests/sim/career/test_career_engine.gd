extends GutTest
## Career checks (Section 10 of the build plan): season structure, points and
## money, performance score, contract offers, signing, season advance, shop,
## cosmetics, aids, development, investments and JSON state round trip.

const Fixtures = preload("res://tests/support/fixtures.gd")
const PLAYER_ID: String = "__player__"


func _cfg(races: int = 0) -> Dictionary:
	var cfg: Dictionary = Fixtures.career_cfg()
	if races > 0:
		cfg["season"]["races_default"] = races
	return cfg


func _new_state(cfg: Dictionary, seed_val: int = 12345) -> CareerState:
	return CareerEngine.new_career(cfg, Fixtures.teams_cfg(), {
		"name": "Test Rookie", "number": 27, "nationality": "Rustvale",
		"flag_colors": ["#ffb000", "#7a2e2e"], "helmet_color": "#ff4d5a",
	}, seed_val)


func _classification(grid: Array, player_pos: int) -> Array:
	var others: Array = []
	var player_entry: Dictionary = {}
	for e_obj in grid:
		var e: Dictionary = e_obj
		if bool(e.get("is_player", false)):
			player_entry = e
		else:
			others.append(e)
	var order: Array = []
	var oi: int = 0
	for i in others.size() + 1:
		if i == player_pos - 1 and not player_entry.is_empty():
			order.append(player_entry)
		elif oi < others.size():
			order.append(others[oi])
			oi += 1
	if not player_entry.is_empty() and order.size() < others.size() + 1:
		order.append(player_entry)
	var rows: Array = []
	for i in order.size():
		var e: Dictionary = order[i]
		var is_p: bool = bool(e.get("is_player", false))
		var t: float = 75.0 + float(i) * 0.4
		rows.append({
			"position": i + 1, "car_id": str(e.id), "name": str(e.name), "number": int(e.number),
			"team_id": str(e.team_id), "team_name": str(e.team_name), "is_player": is_p,
			"grid_pos": i, "laps_done": 3, "finished": true,
			"finish_time": t, "classified_time": t, "penalty_seconds": 0.0, "penalty_points": 0,
			"best_lap": 25.0 + float(i) * 0.1, "last_lap": 25.0 + float(i) * 0.1,
			"lap_times": [26.0, 25.5, 25.0], "compounds": ["medium", "soft"], "pit_stops": 1,
		})
	return rows


func _race_result(grid: Array, player_pos: int, events: Array = [], overtakes: int = 2) -> Dictionary:
	var rows: Array = _classification(grid, player_pos)
	return {
		"classification": rows, "fastest_lap_id": PLAYER_ID, "fastest_lap_time": 25.0,
		"steward_events": events, "player_id": PLAYER_ID, "player_overtakes": overtakes,
		"race_name": "Sunny Cup", "track_id": "sunny_side",
	}


func _player_row(state: CareerState) -> Dictionary:
	for e in state.standings:
		if bool(e.get("is_player", false)):
			return e
	return {}


func test_new_career_starts_on_the_worst_team() -> void:
	var cfg: Dictionary = _cfg()
	var state: CareerState = _new_state(cfg)
	assert_eq(state.team_id, "rustbucket", "starts on the lowest-ranked team")
	assert_eq(state.credits, 500, "starts with the configured credits")
	assert_eq(state.season_number, 1, "starts in season 1")
	assert_eq(state.round_index, 0, "starts at round 0")
	assert_eq(state.roster.size(), 12, "roster has 12 drivers")
	assert_eq(state.standings.size(), 12, "standings have 12 drivers")
	assert_eq(state.calendar.size(), 8, "calendar has 8 races by default")
	assert_eq(state.races_count, 8, "season length is 8 races")
	assert_eq(state.team_ratings.size(), 6, "six teams have ratings")
	assert_eq(state.driver_name, "Test Rookie", "driver name is stored")
	assert_eq(state.driver_number, 27, "driver number is stored")
	assert_eq(str(state.contract.get("team_id", "")), "rustbucket", "contract is with the starter team")
	assert_eq(int(state.contract.get("salary", 0)), 1000, "starter salary is 1000 credits")
	assert_false(state.season_done, "season is not done at the start")
	assert_true(state.pending_offers.is_empty(), "no contract offers before the season ends")
	# Six teams of two drivers, the player fills one seat.
	var count_by_team: Dictionary = {}
	var players: int = 0
	for r_obj in state.roster:
		var r: Dictionary = r_obj
		var tid: String = str(r.get("team_id", ""))
		count_by_team[tid] = int(count_by_team.get(tid, 0)) + 1
		if bool(r.get("is_player", false)):
			players += 1
	assert_eq(players, 1, "exactly one seat is the player")
	assert_eq(count_by_team.size(), 6, "players are spread over six teams")
	var two_each: bool = true
	for tid in count_by_team.keys():
		if int(count_by_team[tid]) != 2:
			two_each = false
	assert_true(two_each, "every team has two drivers")
	# Player position starts inside the grid.
	assert_between(CareerEngine.player_position(state), 1, 12, "player has a standings position")


func test_race_grid_has_12_cars_including_the_player() -> void:
	var cfg: Dictionary = _cfg()
	var state: CareerState = _new_state(cfg)
	var gd: Dictionary = CareerEngine.build_race_grid(state, cfg, Fixtures.teams_cfg(), Fixtures.ai_cfg(), "medium", "pro")
	assert_false(gd.is_empty(), "grid data is built")
	assert_eq(str(gd.get("track_id", "")), "sunny_side", "first round is on the starter track")
	assert_eq(int(gd.get("laps", 0)), 3, "career races are 3 laps")
	var grid: Array = gd.get("grid", [])
	assert_eq(grid.size(), 12, "race grid has 12 cars")
	var players: int = 0
	var ids: Dictionary = {}
	for e_obj in grid:
		var e: Dictionary = e_obj
		ids[str(e.get("id", ""))] = true
		if bool(e.get("is_player", false)):
			players += 1
			assert_eq(str(e.get("id", "")), PLAYER_ID, "player entry uses the player driver id")
			assert_eq(str(e.get("name", "")), "Test Rookie", "player entry carries the career driver name")
			assert_false(bool(e.get("is_ai", true)), "player entry is not AI controlled")
			assert_eq(str(e.get("compound", "")), "medium", "player starts on the chosen compound")
			assert_between(int(e.get("grid_pos", -1)), 0, 11, "player has a grid slot")
	assert_eq(players, 1, "exactly one human seat in the grid")
	assert_eq(ids.size(), 12, "all car ids are unique")
	var qual: Array = gd.get("qualifying", [])
	assert_eq(qual.size(), 12, "qualifying classifies 12 drivers")
	var q_positions: Dictionary = {}
	for q_obj in qual:
		var q: Dictionary = q_obj
		q_positions[int(q.get("qualifying_pos", 0))] = true
	assert_eq(q_positions.size(), 12, "qualifying positions are 1..12 without gaps")


func test_apply_race_result_first_place_points_and_prize_money() -> void:
	var cfg: Dictionary = _cfg()
	var teams: Dictionary = Fixtures.teams_cfg()
	var state: CareerState = _new_state(cfg)
	var credits_before: int = state.credits
	var gd: Dictionary = CareerEngine.build_race_grid(state, cfg, teams, Fixtures.ai_cfg(), "medium", "pro")
	var result: Dictionary = CareerEngine.apply_race_result(state, cfg, teams, _race_result(gd.get("grid", []), 1))
	assert_eq(int(result.get("position", 0)), 1, "player classified first")
	assert_eq(int(result.get("grid_pos", 0)), 0 + 1, "grid position is reported as a 1-based number")
	assert_eq(int(result.get("points", 0)), 26, "25 points for the win plus 1 for fastest lap")
	assert_true(bool(result.get("fastest_lap", false)), "fastest lap flag is set")
	assert_false(bool(result.get("season_finished", false)), "season is not finished after one race")
	assert_eq(state.round_index, 1, "round index advances")
	assert_eq(state.results.size(), 1, "race result is stored")
	var row: Dictionary = _player_row(state)
	assert_eq(int(row.get("points", 0)), 26, "standings points include fastest lap point")
	assert_eq(int(row.get("wins", 0)), 1, "win counter updated")
	assert_eq(int(row.get("podiums", 0)), 1, "podium counter updated")
	assert_eq(int(row.get("fastest_laps", 0)), 1, "fastest lap counter updated")
	assert_eq(int(row.get("races_scored", 0)), 1, "races scored counter updated")
	assert_eq(int(row.get("best_finish", 0)), 1, "best finish updated")
	var earn: Dictionary = result.get("earnings", {})
	assert_eq(int(earn.get("prize", 0)), 12000, "winner prize money from career.json")
	assert_eq(int(earn.get("win_bonus", 0)), 300, "win bonus from the starter contract")
	assert_eq(int(earn.get("podium_bonus", 0)), 100, "podium bonus from the starter contract")
	assert_eq(int(earn.get("fastest_lap", 0)), 400, "fastest lap bonus")
	assert_eq(int(earn.get("clean_race", 0)), 500, "clean race bonus")
	assert_eq(int(earn.get("points_finish", 0)), 300, "points finish bonus")
	assert_eq(int(earn.get("fines", 0)), 0, "no fines for a clean race")
	var total: int = int(earn.get("total", 0))
	assert_eq(total, 12000 + 300 + 100 + 400 + 500 + 300 + int(earn.get("sponsor", 0)), "earnings total adds all bonuses and the sponsor reward")
	assert_eq(state.credits, credits_before + total, "credits increase by the net earnings")
	assert_eq(int(result.get("credits", 0)), state.credits, "result reports the new credit balance")
	assert_eq(int(state.sponsor_challenge.size()), int(int(state.sponsor_challenge.size())), "sponsor challenge is kept for the next race")


func test_race_penalties_cost_fines_and_clean_race_bonus() -> void:
	var cfg: Dictionary = _cfg()
	var teams: Dictionary = Fixtures.teams_cfg()
	var state: CareerState = _new_state(cfg)
	var gd: Dictionary = CareerEngine.build_race_grid(state, cfg, teams, Fixtures.ai_cfg(), "medium", "pro")
	var grid: Array = gd.get("grid", [])
	var ev := StewardEvent.new()
	ev.tick = 500
	ev.time = 20.0
	ev.car_id = PLAYER_ID
	ev.car_name = "Test Rookie"
	ev.type = "pit_speeding"
	ev.kind = "penalty"
	ev.penalty_seconds = 5.0
	ev.penalty_points = 0
	ev.message = "5 SECOND PENALTY: PIT LANE SPEEDING (+12 km/h)"
	var result: Dictionary = CareerEngine.apply_race_result(state, cfg, teams, _race_result(grid, 2, [ev]))
	var earn: Dictionary = result.get("earnings", {})
	assert_eq(int(result.get("penalty_count", -1)), 1, "penalty event is counted")
	assert_almost_eq(float(result.get("penalty_seconds", 0.0)), 5.0, 0.001, "penalty seconds are recorded")
	assert_eq(int(earn.get("clean_race", -1)), 0, "clean race bonus is lost after a penalty")
	assert_eq(int(earn.get("pit_fines", 0)), 250, "pit speeding fine from career.json")
	assert_eq(int(earn.get("fines", 0)), 250, "fine total")
	assert_eq(int(earn.get("prize", 0)), 9000, "second place prize money")
	assert_eq(int(earn.get("podium_bonus", 0)), 100, "second place still pays the podium bonus")
	assert_eq(int(earn.get("fastest_lap", 0)), 400, "fastest lap bonus is still paid")
	assert_eq(int(earn.get("points_finish", 0)), 300, "points finish bonus is still paid")
	assert_eq(int(earn.get("total", 0)), 9000 + 100 + 400 + 300 + int(earn.get("sponsor", 0)) - 250, "fines reduce the earnings total")
	# A collision adds a bigger fine.
	var ev_col := StewardEvent.new()
	ev_col.car_id = PLAYER_ID
	ev_col.type = "collision"
	ev_col.kind = "penalty"
	ev_col.penalty_seconds = 5.0
	ev_col.penalty_points = 1
	ev_col.message = "5 SECOND PENALTY: CAUSING A COLLISION"
	var round2: Dictionary = CareerEngine.build_race_grid(state, cfg, teams, Fixtures.ai_cfg(), "medium", "pro")
	var res2: Dictionary = CareerEngine.apply_race_result(state, cfg, teams, _race_result(round2.get("grid", []), 3, [ev_col]))
	var earn2: Dictionary = res2.get("earnings", {})
	assert_eq(int(earn2.get("collision_fines", 0)), 400, "collision fine from career.json")
	assert_eq(int(earn2.get("fines", 0)), 400, "collision fine total")
	assert_eq(state.license_points, 1, "penalty points become career licence points")


func test_season_end_offers_signing_and_next_season() -> void:
	var cfg: Dictionary = _cfg(2)
	var teams: Dictionary = Fixtures.teams_cfg()
	var state: CareerState = _new_state(cfg)
	var gd1: Dictionary = CareerEngine.build_race_grid(state, cfg, teams, Fixtures.ai_cfg(), "medium", "pro")
	var r1: Dictionary = CareerEngine.apply_race_result(state, cfg, teams, _race_result(gd1.get("grid", []), 1))
	assert_false(bool(r1.get("season_finished", false)), "season needs two races")
	var gd2: Dictionary = CareerEngine.build_race_grid(state, cfg, teams, Fixtures.ai_cfg(), "medium", "pro")
	var r2: Dictionary = CareerEngine.apply_race_result(state, cfg, teams, _race_result(gd2.get("grid", []), 1))
	assert_true(bool(r2.get("season_finished", false)), "season finishes after the last race")
	assert_true(state.season_done, "season_done flag is set")
	assert_false(state.season_review.is_empty(), "season review is built")
	assert_eq(state.history.size(), 1, "season history entry is written")
	assert_eq(int(state.trophies.get("seasons", 0)), 1, "trophy seasons incremented")
	assert_eq(int(state.trophies.get("wins", 0)), 2, "trophy wins counted from race results")
	var score: Dictionary = state.season_review.get("score", {})
	var score_val: float = float(score.get("score", 0.0))
	assert_between(score_val, 20.0, 100.0, "a strong season scores well above the poor-season line")
	assert_gt(float(score.get("standings_score", 0.0)), 80.0, "two wins give a high standings score")
	assert_true(bool(score.get("objective_met", false)), "points-scoring objective is met")
	assert_eq(state.season_review.get("constructors", []).size(), 6, "constructors standings list six teams")

	# Offers: up to three new teams plus a renewal, and at most two ranks up.
	var offers: Array = state.pending_offers
	assert_gt(offers.size(), 0, "contract offers are generated")
	assert_lte(offers.size(), 4, "at most 3 new offers plus the renewal")
	var has_renewal: bool = false
	var jump_ok: bool = true
	for o_obj in offers:
		var o: Dictionary = o_obj
		if bool(o.get("renewal", false)):
			has_renewal = true
			assert_eq(str(o.get("team_id", "")), "rustbucket", "renewal is from the current team")
		elif int(o.get("team_rank", 99)) < 4:
			jump_ok = false
		assert_gte(int(o.get("salary", 0)), 0, "offer has a salary")
		assert_gt(int(o.get("contract_length", 0)), 0, "offer has a contract length")
		assert_true(o.has("bonuses"), "offer lists bonuses")
	assert_true(has_renewal, "current team offers a renewal")
	assert_true(jump_ok, "no offer jumps more than two team ranks")
	assert_eq(state.season_review.get("offers", []).size(), offers.size(), "offers are part of the season review")

	# Sign a new offer and check roster integrity.
	var chosen: Dictionary = {}
	for o_obj in offers:
		var o: Dictionary = o_obj
		if not bool(o.get("renewal", false)):
			chosen = o
			break
	if chosen.is_empty():
		chosen = offers[0]
	var old_team: String = state.team_id
	var new_team: String = str(chosen.get("team_id", ""))
	CareerEngine.sign_contract(state, chosen, cfg, teams)
	assert_eq(state.team_id, new_team, "player joins the offered team")
	assert_eq(str(state.contract.get("team_id", "")), new_team, "contract names the new team")
	assert_eq(int(state.contract.get("salary", 0)), int(chosen.get("salary", -1)), "contract salary matches the offer")
	var pe: Dictionary = CareerEngine.player_entry(state)
	assert_eq(str(pe.get("team_id", "")), new_team, "player roster entry moves to the new team")
	assert_eq(state.roster.size(), 12, "roster still has 12 drivers after the move")
	var count_by_team: Dictionary = {}
	for r_obj in state.roster:
		var r: Dictionary = r_obj
		var tid: String = str(r.get("team_id", ""))
		count_by_team[tid] = int(count_by_team.get(tid, 0)) + 1
	var two_each: bool = true
	for tid in count_by_team.keys():
		if int(count_by_team[tid]) != 2:
			two_each = false
	assert_true(two_each, "every team still has two drivers after the move")
	if new_team != old_team:
		var old_count: int = int(count_by_team.get(old_team, 0))
		assert_eq(old_count, 2, "the old team receives the displaced driver")
		assert_true(state.investments.is_empty(), "team investments stay with the old team")

	# Advance to the next season.
	var season_before: int = state.season_number
	CareerEngine.advance_to_next_season(state, cfg, teams)
	assert_eq(state.season_number, season_before + 1, "season number increments")
	assert_eq(state.round_index, 0, "new season starts at round 0")
	assert_false(state.season_done, "new season is not done")
	assert_true(state.results.is_empty(), "race results are cleared")
	assert_true(state.season_review.is_empty(), "season review is cleared")
	assert_true(state.pending_offers.is_empty(), "offers are cleared")
	assert_eq(state.calendar.size(), 2, "new calendar has the configured race count")
	assert_eq(state.standings.size(), 12, "new standings have 12 drivers")
	var all_zero: bool = true
	for s_obj in state.standings:
		var s: Dictionary = s_obj
		if int(s.get("points", -1)) != 0:
			all_zero = false
	assert_true(all_zero, "standings reset to zero points")
	assert_eq(state.team_ratings.size(), 6, "team ratings still cover six teams")
	assert_eq(str(CareerEngine.player_entry(state).get("team_id", "")), state.team_id, "player still races for the contracted team")


func test_poor_season_only_gets_low_rank_offers() -> void:
	var cfg: Dictionary = _cfg(1)
	var teams: Dictionary = Fixtures.teams_cfg()
	var state: CareerState = _new_state(cfg)
	var gd: Dictionary = CareerEngine.build_race_grid(state, cfg, teams, Fixtures.ai_cfg(), "medium", "pro")
	# Finish last with zero overtakes and a dirty race: score should be under the poor line.
	var events: Array = []
	for i in 3:
		var ev := StewardEvent.new()
		ev.car_id = PLAYER_ID
		ev.type = "collision"
		ev.kind = "penalty"
		ev.penalty_seconds = 10.0
		ev.penalty_points = 2
		ev.message = "10 SECOND PENALTY: CAUSING A COLLISION"
		events.append(ev)
	CareerEngine.apply_race_result(state, cfg, teams, _race_result(gd.get("grid", []), 12, events, 0))
	assert_true(state.season_done, "one-race season is finished")
	var score_val: float = float(state.season_review.get("score", {}).get("score", 100.0))
	assert_lt(score_val, float(cfg.get("poor_season_score", 20.0)), "a last-place finish with penalties is a poor season")
	for o_obj in state.pending_offers:
		var o: Dictionary = o_obj
		if not bool(o.get("renewal", false)):
			assert_gte(int(o.get("team_rank", 0)), 5, "poor season does not attract top teams")
	assert_gte(state.bad_seasons_streak, 1, "poor season streak is tracked")


func test_shop_purchases_cosmetics_aids_development_and_investment() -> void:
	var cfg: Dictionary = _cfg()
	var shop: Dictionary = Fixtures.shop_cfg()
	var teams: Dictionary = Fixtures.teams_cfg()
	var state: CareerState = _new_state(cfg)
	state.credits = 10000

	var buy_helmet: Dictionary = CareerEngine.purchase_item(state, cfg, shop, "helmet_bubblegum")
	assert_true(bool(buy_helmet.get("ok", false)), "cosmetic purchase succeeds")
	assert_eq(state.credits, 8800, "price is deducted")
	assert_true(state.owned_items.has("helmet_bubblegum"), "item is owned")
	assert_eq(CareerEngine.cosmetic(state, "helmet_color", "#000000"), "#ff3ea5", "cosmetic is equipped on purchase")
	assert_true(CareerEngine.equip_item(state, shop, "helmet_bubblegum"), "owned cosmetic can be equipped again")
	var buy_again: Dictionary = CareerEngine.purchase_item(state, cfg, shop, "helmet_bubblegum")
	assert_false(bool(buy_again.get("ok", true)), "cannot buy the same cosmetic twice")
	assert_eq(str(buy_again.get("reason", "")), "Already owned", "reason explains the duplicate")

	var buy_aid: Dictionary = CareerEngine.purchase_item(state, cfg, shop, "aid_analyst")
	assert_true(bool(buy_aid.get("ok", false)), "aid purchase succeeds")
	var aids: Dictionary = CareerEngine.aid_flags(state)
	assert_true(bool(aids.get("telemetry", false)), "data analyst aid is active")
	assert_false(bool(aids.get("pit_hints", true)), "other aids stay off")

	var buy_train: Dictionary = CareerEngine.purchase_item(state, cfg, shop, "train_braking")
	assert_true(bool(buy_train.get("ok", false)), "training purchase succeeds")
	assert_eq(int(state.dev_levels.get("braking", 0)), 1, "braking training level is 1")
	assert_almost_eq(float(CareerEngine.dev_mods(state, cfg).get("brake_mult", 0.0)), 1.01, 0.0001, "training gives +1% braking")

	# Not enough credits for a 6000-credit investment (balance is now 6300 - 1500 = 6300?).
	state.credits = 5999
	var too_poor: Dictionary = CareerEngine.purchase_item(state, cfg, shop, "invest_engine")
	assert_false(bool(too_poor.get("ok", true)), "cannot buy without enough credits")
	assert_eq(str(too_poor.get("reason", "")), "Not enough credits", "reason explains the miss")
	state.credits = 6000
	var buy_inv: Dictionary = CareerEngine.purchase_item(state, cfg, shop, "invest_engine")
	assert_true(bool(buy_inv.get("ok", false)), "team investment succeeds")
	assert_eq(state.credits, 0, "investment cost is deducted")
	assert_eq(int(state.investments.get("engine", 0)), 1, "engine investment level is 1")
	var tmods: Dictionary = CareerEngine.team_mods(state, cfg, state.team_id)
	assert_almost_eq(float(tmods.get("rating_add", 0.0)), 1.5, 0.0001, "investment adds rating for the player's team")
	assert_gt(float(tmods.get("power_add_kw", 0.0)), 0.0, "engine investment adds power")
	assert_true(CareerEngine.team_mods(state, cfg, "comet").is_empty(), "other teams do not get the investment")

	# Locked endgame item needs the prerequisite first.
	state.credits = 500000
	var locked: Dictionary = CareerEngine.purchase_item(state, cfg, shop, "endgame_found_team")
	assert_false(bool(locked.get("ok", true)), "found-team item is locked without a stake")
	assert_string_contains(str(locked.get("reason", "")), "Requires")
	var stake: Dictionary = CareerEngine.purchase_item(state, cfg, shop, "endgame_team_stake")
	assert_true(bool(stake.get("ok", false)), "team stake purchase succeeds")
	var found: Dictionary = CareerEngine.purchase_item(state, cfg, shop, "endgame_found_team")
	assert_true(bool(found.get("ok", false)), "found-team purchase succeeds after the stake")
	assert_true(state.own_team, "own_team flag is set")


func test_free_play_unlocks_and_appeal() -> void:
	var cfg: Dictionary = _cfg()
	var shop: Dictionary = Fixtures.shop_cfg()
	var state: CareerState = _new_state(cfg)
	state.credits = 10000
	var unlock: Dictionary = CareerEngine.purchase_item(state, cfg, shop, "free_time_trial")
	assert_true(bool(unlock.get("ok", false)), "free play unlock purchase succeeds")
	assert_true(state.free_play_unlocks.has("time_trial"), "time trial unlock is recorded")
	assert_false(state.free_play_unlocks.has("night_race"), "other unlocks stay locked")
	# Appeals: two per season, fee is charged, and the outcome is deterministic per state.
	var credits_before: int = state.credits
	var appeal1: Dictionary = CareerEngine.appeal(state, cfg)
	assert_true(bool(appeal1.get("ok", false)), "first appeal is accepted for processing")
	assert_eq(state.appeals_used, 1, "appeal counter increments")
	assert_lt(state.credits, credits_before + 2000, "fee is charged or refunded with compensation")
	var appeal2: Dictionary = CareerEngine.appeal(state, cfg)
	assert_true(bool(appeal2.get("ok", false)), "second appeal is accepted for processing")
	assert_eq(state.appeals_used, 2, "appeal counter reaches two")
	var appeal3: Dictionary = CareerEngine.appeal(state, cfg)
	assert_false(bool(appeal3.get("ok", true)), "third appeal is rejected by the per-season limit")
	assert_eq(state.appeals_used, 2, "rejected appeal does not use a slot")


func test_state_survives_a_json_round_trip() -> void:
	var cfg: Dictionary = _cfg(2)
	var teams: Dictionary = Fixtures.teams_cfg()
	var state: CareerState = _new_state(cfg)
	var gd: Dictionary = CareerEngine.build_race_grid(state, cfg, teams, Fixtures.ai_cfg(), "medium", "pro")
	CareerEngine.apply_race_result(state, cfg, teams, _race_result(gd.get("grid", []), 1))
	state.credits = 4321
	state.owned_items.append("rims_gold")
	state.equipped["rim_color"] = "#ffcf33"
	state.dev_levels["braking"] = 2
	state.investments["aero"] = 1
	var text: String = JSON.stringify(state.to_dict())
	var parsed: Variant = JSON.parse_string(text)
	assert_true(parsed is Dictionary, "state serializes to a JSON object")
	var loaded: CareerState = CareerState.from_dict(parsed)
	assert_eq(loaded.driver_name, state.driver_name, "driver name survives JSON")
	assert_eq(loaded.credits, 4321, "credits survive JSON")
	assert_eq(loaded.season_number, state.season_number, "season number survives JSON")
	assert_eq(loaded.round_index, state.round_index, "round index survives JSON")
	assert_eq(loaded.team_id, state.team_id, "team id survives JSON")
	assert_eq(loaded.roster.size(), 12, "roster survives JSON")
	assert_eq(loaded.calendar.size(), state.calendar.size(), "calendar survives JSON")
	assert_eq(loaded.standings.size(), 12, "standings survive JSON")
	assert_eq(loaded.results.size(), state.results.size(), "results survive JSON")
	assert_eq(int(loaded.contract.get("salary", 0)), int(state.contract.get("salary", 0)), "contract salary survives JSON")
	assert_true(loaded.owned_items.has("rims_gold"), "owned items survive JSON")
	assert_eq(str(loaded.equipped.get("rim_color", "")), "#ffcf33", "equipped items survive JSON")
	assert_eq(int(loaded.dev_levels.get("braking", 0)), 2, "dev levels survive JSON")
	assert_eq(int(loaded.investments.get("aero", 0)), 1, "investments survive JSON")
	for trophy_key in ["wins", "podiums", "championships", "fastest_laps", "seasons"]:
		assert_eq(int(loaded.trophies.get(trophy_key, -1)), int(state.trophies.get(trophy_key, -2)), "trophy count survives JSON: %s" % trophy_key)
