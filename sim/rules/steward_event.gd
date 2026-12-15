class_name StewardEvent
extends RefCounted
## One message from the virtual stewards or race control.

var tick: int = 0
var time: float = 0.0
var car_id: String = ""
var car_name: String = ""
var type: String = ""       # track_limits, corner_cut, collision, pit_speeding, false_start, yellow_flag, blue_flag, mandatory_tyres, repeat_offender, flag, safety_car, info, finish, lap
var kind: String = "info"   # warning, penalty, stop_go, incident, info, flag, safety_car, points
var message: String = ""
var penalty_seconds: float = 0.0
var penalty_points: int = 0
var lap: int = 0
var sector: int = -1


func to_dict() -> Dictionary:
	return {
		"tick": tick, "time": time, "car_id": car_id, "car_name": car_name,
		"type": type, "kind": kind, "message": message,
		"penalty_seconds": penalty_seconds, "penalty_points": penalty_points,
		"lap": lap, "sector": sector,
	}


static func from_dict(d: Dictionary) -> StewardEvent:
	var ev := StewardEvent.new()
	ev.tick = int(d.get("tick", 0))
	ev.time = float(d.get("time", 0.0))
	ev.car_id = str(d.get("car_id", ""))
	ev.car_name = str(d.get("car_name", ""))
	ev.type = str(d.get("type", ""))
	ev.kind = str(d.get("kind", "info"))
	ev.message = str(d.get("message", ""))
	ev.penalty_seconds = float(d.get("penalty_seconds", 0.0))
	ev.penalty_points = int(d.get("penalty_points", 0))
	ev.lap = int(d.get("lap", 0))
	ev.sector = int(d.get("sector", -1))
	return ev
