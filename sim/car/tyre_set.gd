class_name TyreSet
extends RefCounted
## One set of tyres: compound, wear (0 new .. 1 dead) and temperature.

var compound: String = "medium"
var wear: float = 0.0
var temperature_c: float = 82.0
var distance_m: float = 0.0


func reset(new_compound: String, tyres_cfg: Dictionary) -> void:
	compound = new_compound
	wear = 0.0
	distance_m = 0.0
	temperature_c = float(tyres_cfg.get("start_temp_c", 82.0))


func compound_cfg(tyres_cfg: Dictionary) -> Dictionary:
	var compounds: Dictionary = tyres_cfg.get("compounds", {})
	if compounds.has(compound):
		return compounds[compound]
	return compounds.get("medium", {})


func temp_factor(tyres_cfg: Dictionary) -> float:
	var cfg: Dictionary = compound_cfg(tyres_cfg)
	var optimal: float = float(cfg.get("optimal_temp_c", 92.0))
	var window: float = float(cfg.get("temp_window_c", 25.0))
	var drop: float = float(cfg.get("temp_grip_drop", 0.2))
	var delta: float = absf(temperature_c - optimal)
	if delta <= window:
		return 1.0
	return clampf(1.0 - ((delta - window) / 60.0) * drop, 0.72, 1.0)


func wear_factor(tyres_cfg: Dictionary) -> float:
	var linear_drop: float = float(tyres_cfg.get("wear_linear_drop", 0.22))
	var cliff_start: float = float(tyres_cfg.get("wear_cliff_start", 0.75))
	var cliff_drop: float = float(tyres_cfg.get("wear_cliff_drop", 0.38))
	var cliff: float = smoothstep(cliff_start, 1.0, wear)
	return clampf(1.0 - wear * linear_drop - cliff * cliff_drop, 0.3, 1.0)


## Combined grip multiplier from compound, temperature and wear.
func grip_multiplier(tyres_cfg: Dictionary) -> float:
	var cfg: Dictionary = compound_cfg(tyres_cfg)
	return float(cfg.get("grip_mult", 1.0)) * temp_factor(tyres_cfg) * wear_factor(tyres_cfg)


func is_in_window(tyres_cfg: Dictionary) -> bool:
	var cfg: Dictionary = compound_cfg(tyres_cfg)
	var optimal: float = float(cfg.get("optimal_temp_c", 92.0))
	var window: float = float(cfg.get("temp_window_c", 25.0))
	return absf(temperature_c - optimal) <= window


func needs_change(tyres_cfg: Dictionary) -> bool:
	return wear >= float(tyres_cfg.get("pit_window_wear", 0.78))


## Estimated remaining life of this set in metres (for the HUD pit hint).
func remaining_life_m(tyres_cfg: Dictionary) -> float:
	var cfg: Dictionary = compound_cfg(tyres_cfg)
	return maxf(0.0, float(cfg.get("pit_life_m", 4000.0)) * (1.0 - wear))


func update(tyres_cfg: Dictionary, dt: float, speed: float, lat_g: float, brake_use: float,
		spin: float, wear_mult: float) -> void:
	var cfg: Dictionary = compound_cfg(tyres_cfg)
	var distance: float = speed * dt
	distance_m += distance
	var wear_rate: float = float(cfg.get("wear_rate", 1.0))
	var base_wear: float = float(tyres_cfg.get("base_wear_per_m", 0.00006))
	var lat_wear: float = float(tyres_cfg.get("wear_per_lat_g", 0.00004)) * clampf(lat_g, 0.0, 4.0)
	var brake_wear: float = float(tyres_cfg.get("wear_per_brake", 0.00004)) * clampf(brake_use, 0.0, 1.0)
	var spin_wear: float = float(tyres_cfg.get("wear_per_spin", 0.00006)) * clampf(spin, 0.0, 1.0)
	wear = clampf(wear + (base_wear + lat_wear + brake_wear + spin_wear) * wear_rate * wear_mult * distance, 0.0, 1.0)

	var ambient: float = float(tyres_cfg.get("ambient_temp_c", 32.0))
	var heat_rate: float = float(cfg.get("heat_rate", 1.0))
	var cool_rate: float = float(cfg.get("cool_rate", 0.15))
	var heat: float = float(tyres_cfg.get("temp_gain_per_load", 7.5)) * (lat_g * 1.0 + brake_use * 0.8 + spin * 1.0) * heat_rate
	var cool_base: float = float(tyres_cfg.get("temp_cooling_base", 0.1)) * (cool_rate / 0.15)
	var cool_air: float = float(tyres_cfg.get("temp_cooling_air", 0.0016)) * speed
	var cool: float = maxf(0.0, temperature_c - ambient) * (cool_base + cool_air)
	temperature_c = clampf(temperature_c + (heat - cool) * dt, ambient, 220.0)


func clone() -> TyreSet:
	var out := TyreSet.new()
	out.compound = compound
	out.wear = wear
	out.temperature_c = temperature_c
	out.distance_m = distance_m
	return out


func to_dict() -> Dictionary:
	return {
		"compound": compound, "wear": wear,
		"temperature_c": temperature_c, "distance_m": distance_m,
	}


static func from_dict(d: Dictionary) -> TyreSet:
	var out := TyreSet.new()
	out.compound = str(d.get("compound", "medium"))
	out.wear = float(d.get("wear", 0.0))
	out.temperature_c = float(d.get("temperature_c", 82.0))
	out.distance_m = float(d.get("distance_m", 0.0))
	return out
