class_name CarState
extends RefCounted
## Full mutable state of one car in the race simulation.

# Identity
var id: String = ""
var name: String = ""
var number: int = 0
var team_id: String = ""
var team_name: String = ""
var primary_color: Color = Color.WHITE
var secondary_color: Color = Color.BLACK
var accent_color: Color = Color.WHITE
var is_player: bool = false
var is_ai: bool = true
var spec: CarSpec

# Career / settings modifiers
var mods: Dictionary = {"grip_mult": 1.0, "brake_mult": 1.0, "launch_mult": 1.0, "wear_mult": 1.0, "assist_delta": 0.0}

# Tyres
var tyres: TyreSet
var compounds_used: Dictionary = {}

# Grid and timing
var grid_pos: int = 0
var position: int = 1
var laps_done: int = 0
var distance: float = 0.0
var lap_start_time: float = 0.0
var current_lap_time: float = 0.0
var last_lap: float = 0.0
var best_lap: float = 0.0
var lap_times: Array[float] = []
var sector_index: int = 0
var sector_start_time: float = 0.0
var last_sectors: Array[float] = [0.0, 0.0, 0.0]
var best_sectors: Array[float] = [0.0, 0.0, 0.0]
var finished: bool = false
var finish_time: float = 0.0
var classified_time: float = 0.0
var penalty_seconds: float = 0.0
var penalty_points: int = 0
var penalty_points_total: int = 0
var warnings: int = 0
var eliminated: bool = false

# Track frame
var pos: Vector2 = Vector2.ZERO       # world XZ plane
var heading: float = 0.0              # radians, forward = (cos h, sin h) in XZ
var vel: Vector2 = Vector2.ZERO
var yaw_rate: float = 0.0
var s: float = 0.0
var lateral: float = 0.0
var track_index: int = 0
var height: float = 0.0
var slope_pitch: float = 0.0
var track_bank: float = 0.0
var surface: String = "asphalt"
var on_kerb: bool = false
var rumble: float = 0.0
var on_track: bool = true
var track_limit_exceeded: bool = false
var half_width: float = 6.0

# Motion readouts
var speed: float = 0.0
var v_long: float = 0.0
var v_lat: float = 0.0
var throttle: float = 0.0
var brake: float = 0.0
var steer_in: float = 0.0
var rpm: float = 4200.0
var gear: int = 1
var last_gear: int = 1
var shift_flash: float = 0.0
var ers_energy: float = 0.6
var ers_active: bool = false
var drs_eligible: bool = false
var drs_active: bool = false
var draft: float = 0.0
var limiter_active: bool = false
var accel_long: float = 0.0
var accel_lat: float = 0.0
var wheelspin: float = 0.0
var drag_k_accel: float = 0.0008
var last_wall_impact: float = 0.0

# Pit lane
var in_pit: bool = false
var pit_pending: bool = false
var pit_compound: String = "medium"
var pit_stop_active: bool = false
var pit_stop_timer: float = 0.0
var pit_stop_duration: float = 2.2
var pit_stop_count: int = 0
var pit_max_overspeed: float = 0.0
var pit_stopped_this_visit: bool = false

# Flags and AI helpers
var blue_flag: bool = false
var in_yellow_sector: bool = false
var wrong_way: bool = false
var stuck_timer: float = 0.0
var recovery_grace: float = 0.0   # seconds left after a marshal recovery
var last_pos: int = 1
var pace_mod: float = 1.0
var finish_cooldown: bool = false

# Progression helpers
var started_lap: bool = false
var overtakes: int = 0
var gap_ahead: float = 0.0
var gap_behind: float = 0.0
var gap_leader: float = 0.0
var lapped_by_id: String = ""
var ai_pit_lap: int = 99
var ai_planned_pit: bool = false
var grid_start_pos: Vector2 = Vector2.ZERO

# AI controller reference (DriverAI, null for a human-driven car)
var ai: DriverAI = null


func setup_drag(car_cfg: Dictionary) -> void:
	var mass: float = float(car_cfg.get("mass_kg", 820.0))
	var launch_force: float = spec.launch_accel * float(mods.get("launch_mult", 1.0)) * mass
	var power_w: float = spec.engine_power_kw * 1000.0
	var top: float = maxf(spec.top_speed_mps, 10.0)
	var f_top: float = minf(launch_force, power_w * 0.86 / top)
	var a_top: float = f_top / mass
	drag_k_accel = a_top / (top * top)


func current_pace() -> float:
	return float(spec.top_speed_mps)


func total_time() -> float:
	return classified_time


func snapshot_core() -> Dictionary:
	return {
		"id": id, "name": name, "number": number, "team_id": team_id, "team_name": team_name,
		"is_player": is_player, "pos": pos, "heading": heading, "speed": speed,
		"s": s, "lateral": lateral, "height": height, "lap": laps_done, "position": position,
	}
