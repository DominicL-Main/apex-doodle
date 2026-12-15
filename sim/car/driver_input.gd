class_name DriverInput
extends RefCounted
## One tick of driver controls. The player and every AI produce this same type.

var steer: float = 0.0      # -1 full left .. +1 full right
var throttle: float = 0.0   # 0..1 analog
var brake: float = 0.0      # 0..1 analog
var ers: bool = false
var pit_request: bool = false
var pit_compound: String = ""
var tick: int = 0


func clamped() -> DriverInput:
	var out := DriverInput.new()
	out.steer = clampf(steer, -1.0, 1.0)
	out.throttle = clampf(throttle, 0.0, 1.0)
	out.brake = clampf(brake, 0.0, 1.0)
	out.ers = ers
	out.pit_request = pit_request
	out.pit_compound = pit_compound
	out.tick = tick
	return out


func to_dict() -> Dictionary:
	return {
		"steer": steer, "throttle": throttle, "brake": brake, "ers": ers,
		"pit_request": pit_request, "pit_compound": pit_compound, "tick": tick,
	}


static func from_dict(d: Dictionary) -> DriverInput:
	var out := DriverInput.new()
	out.steer = float(d.get("steer", 0.0))
	out.throttle = float(d.get("throttle", 0.0))
	out.brake = float(d.get("brake", 0.0))
	out.ers = bool(d.get("ers", false))
	out.pit_request = bool(d.get("pit_request", false))
	out.pit_compound = str(d.get("pit_compound", ""))
	out.tick = int(d.get("tick", 0))
	return out


func is_idle() -> bool:
	return absf(steer) < 0.001 and throttle < 0.001 and brake < 0.001 and not ers and not pit_request
