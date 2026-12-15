class_name CareerState
extends RefCounted
## Serializable state of a career save. Plain data only (RefCounted).

const CURRENT_SCHEMA: int = 1

# Driver profile
var driver_name: String = "Rookie"
var driver_number: int = 27
var driver_nationality: String = "Rustvale"
var driver_flag_colors: Array = ["#ffb000", "#7a2e2e"]
var helmet_color: String = "#ff4d5a"

# Progress
var schema_version: int = CURRENT_SCHEMA
var seed_value: int = 1
var season_number: int = 1
var credits: int = 500
var team_id: String = "rustbucket"
var contract: Dictionary = {}        # team_id, salary, bonuses, seasons_left, objective, objective_type
var team_ratings: Dictionary = {}    # team_id -> current car rating (float)
var roster: Array = []               # 12 drivers: id, name, number, team_id, skill, nationality, flag_colors, is_player
var license_points: int = 0
var pending_grid_drop: int = 0
var bad_seasons_streak: int = 0
var next_season_active: bool = false # true when waiting for the player to accept an offer

# Current season
var calendar: Array = []             # [{track_id, name}]
var round_index: int = 0
var races_count: int = 8
var standings: Array = []            # per driver
var results: Array = []              # player's race results this season
var season_done: bool = false
var season_review: Dictionary = {}
var pending_offers: Array = []
var sponsor_challenge: Dictionary = {}
var prep_flags: Dictionary = {"test_day": false, "extra_tyres": false}

# Shop / progression
var owned_items: Array = []
var equipped: Dictionary = {}        # slot -> item id
var dev_levels: Dictionary = {}      # stat -> level
var investments: Dictionary = {}     # area -> level
var agent_hired: bool = false
var appeals_used: int = 0
var appeals_extra: int = 0
var free_play_unlocks: Array = []
var own_team: bool = false

# History
var history: Array = []              # season summaries
var trophies: Dictionary = {"wins": 0, "podiums": 0, "championships": 0, "fastest_laps": 0, "seasons": 0}


func to_dict() -> Dictionary:
	return {
		"schema_version": schema_version,
		"driver_name": driver_name, "driver_number": driver_number,
		"driver_nationality": driver_nationality, "driver_flag_colors": driver_flag_colors.duplicate(),
		"helmet_color": helmet_color,
		"seed_value": seed_value, "season_number": season_number, "credits": credits,
		"team_id": team_id, "contract": contract.duplicate(true),
		"team_ratings": team_ratings.duplicate(true), "roster": roster.duplicate(true),
		"license_points": license_points, "pending_grid_drop": pending_grid_drop,
		"bad_seasons_streak": bad_seasons_streak, "next_season_active": next_season_active,
		"calendar": calendar.duplicate(true), "round_index": round_index, "races_count": races_count,
		"standings": standings.duplicate(true), "results": results.duplicate(true),
		"season_done": season_done, "season_review": season_review.duplicate(true),
		"pending_offers": pending_offers.duplicate(true), "sponsor_challenge": sponsor_challenge.duplicate(true),
		"prep_flags": prep_flags.duplicate(true),
		"owned_items": owned_items.duplicate(), "equipped": equipped.duplicate(),
		"dev_levels": dev_levels.duplicate(), "investments": investments.duplicate(),
		"agent_hired": agent_hired, "appeals_used": appeals_used, "appeals_extra": appeals_extra,
		"free_play_unlocks": free_play_unlocks.duplicate(), "own_team": own_team,
		"history": history.duplicate(true), "trophies": trophies.duplicate(true),
	}


static func from_dict(d: Dictionary) -> CareerState:
	var s := CareerState.new()
	s.schema_version = int(d.get("schema_version", CURRENT_SCHEMA))
	s.driver_name = str(d.get("driver_name", "Rookie"))
	s.driver_number = int(d.get("driver_number", 27))
	s.driver_nationality = str(d.get("driver_nationality", "Rustvale"))
	s.driver_flag_colors = d.get("driver_flag_colors", ["#ffb000", "#7a2e2e"]).duplicate()
	s.helmet_color = str(d.get("helmet_color", "#ff4d5a"))
	s.seed_value = int(d.get("seed_value", 1))
	s.season_number = int(d.get("season_number", 1))
	s.credits = int(d.get("credits", 500))
	s.team_id = str(d.get("team_id", "rustbucket"))
	s.contract = d.get("contract", {}).duplicate(true)
	s.team_ratings = d.get("team_ratings", {}).duplicate(true)
	s.roster = d.get("roster", []).duplicate(true)
	s.license_points = int(d.get("license_points", 0))
	s.pending_grid_drop = int(d.get("pending_grid_drop", 0))
	s.bad_seasons_streak = int(d.get("bad_seasons_streak", 0))
	s.next_season_active = bool(d.get("next_season_active", false))
	s.calendar = d.get("calendar", []).duplicate(true)
	s.round_index = int(d.get("round_index", 0))
	s.races_count = int(d.get("races_count", 8))
	s.standings = d.get("standings", []).duplicate(true)
	s.results = d.get("results", []).duplicate(true)
	s.season_done = bool(d.get("season_done", false))
	s.season_review = d.get("season_review", {}).duplicate(true)
	s.pending_offers = d.get("pending_offers", []).duplicate(true)
	s.sponsor_challenge = d.get("sponsor_challenge", {}).duplicate(true)
	s.prep_flags = d.get("prep_flags", {"test_day": false, "extra_tyres": false}).duplicate(true)
	s.owned_items = d.get("owned_items", []).duplicate()
	s.equipped = d.get("equipped", {}).duplicate()
	s.dev_levels = d.get("dev_levels", {}).duplicate()
	s.investments = d.get("investments", {}).duplicate()
	s.agent_hired = bool(d.get("agent_hired", false))
	s.appeals_used = int(d.get("appeals_used", 0))
	s.appeals_extra = int(d.get("appeals_extra", 0))
	s.free_play_unlocks = d.get("free_play_unlocks", []).duplicate()
	s.own_team = bool(d.get("own_team", false))
	s.history = d.get("history", []).duplicate(true)
	s.trophies = d.get("trophies", {"wins": 0, "podiums": 0, "championships": 0, "fastest_laps": 0, "seasons": 0}).duplicate(true)
	return s
