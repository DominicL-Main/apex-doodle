class_name CarSpec
extends RefCounted
## Team car performance figures, read from config/teams.json.

var team_id: String = ""
var team_name: String = ""
var car_rating: float = 60.0
var top_speed_kmh: float = 300.0
var engine_power_kw: float = 520.0
var launch_accel: float = 11.5
var brake_decel: float = 27.0
var grip: float = 1.58
var downforce: float = 0.78
var tyre_care: float = 60.0
var reliability: float = 60.0
var top_speed_mps: float = 83.333
var tyre_wear_mult: float = 1.0


static func from_team(team: Dictionary, mods: Dictionary = {}) -> CarSpec:
	var spec := CarSpec.new()
	var car: Dictionary = team.get("car", {})
	spec.team_id = str(team.get("id", ""))
	spec.team_name = str(team.get("name", ""))
	spec.car_rating = float(team.get("car_rating", 60.0)) + float(mods.get("rating_add", 0.0))
	spec.top_speed_kmh = float(car.get("top_speed_kmh", 300.0)) + float(mods.get("top_speed_add_kmh", 0.0))
	spec.engine_power_kw = float(car.get("engine_power_kw", 520.0)) + float(mods.get("power_add_kw", 0.0))
	spec.launch_accel = float(car.get("launch_accel", 11.5)) * float(mods.get("launch_mult", 1.0))
	spec.brake_decel = float(car.get("brake_decel", 27.0)) * float(mods.get("brake_mult", 1.0))
	spec.grip = float(car.get("grip", 1.58)) * float(mods.get("grip_mult", 1.0))
	spec.downforce = float(car.get("downforce", 0.78)) + float(mods.get("downforce_add", 0.0))
	spec.tyre_care = float(car.get("tyre_care", 60.0))
	spec.reliability = float(car.get("reliability", 60.0))
	spec.top_speed_mps = spec.top_speed_kmh / 3.6
	spec.tyre_wear_mult = 1.38 - spec.tyre_care * 0.005
	return spec


func duplicate_spec() -> CarSpec:
	var out := CarSpec.new()
	out.team_id = team_id
	out.team_name = team_name
	out.car_rating = car_rating
	out.top_speed_kmh = top_speed_kmh
	out.engine_power_kw = engine_power_kw
	out.launch_accel = launch_accel
	out.brake_decel = brake_decel
	out.grip = grip
	out.downforce = downforce
	out.tyre_care = tyre_care
	out.reliability = reliability
	out.top_speed_mps = top_speed_mps
	out.tyre_wear_mult = tyre_wear_mult
	return out
