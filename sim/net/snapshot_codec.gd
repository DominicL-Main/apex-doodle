class_name SnapshotCodec
extends RefCounted
## Serialization helpers for the future local multiplayer mode (M11).
## Snapshots, inputs and steward events round-trip through PackedByteArray.


static func encode_snapshot(snapshot: Dictionary) -> PackedByteArray:
	return var_to_bytes(snapshot)


static func decode_snapshot(bytes: PackedByteArray) -> Dictionary:
	var v: Variant = bytes_to_var(bytes)
	if v is Dictionary:
		return v
	return {}


static func encode_input(tick: int, driver_id: String, input: DriverInput) -> PackedByteArray:
	return var_to_bytes({"tick": tick, "driver_id": driver_id, "input": input.to_dict()})


static func decode_input(bytes: PackedByteArray) -> Dictionary:
	var v: Variant = bytes_to_var(bytes)
	if v is Dictionary:
		var d: Dictionary = v
		return {
			"tick": int(d.get("tick", 0)),
			"driver_id": str(d.get("driver_id", "")),
			"input": DriverInput.from_dict(d.get("input", {})),
		}
	return {}


static func encode_event(ev: StewardEvent) -> PackedByteArray:
	return var_to_bytes(ev.to_dict())


static func decode_event(bytes: PackedByteArray) -> StewardEvent:
	var v: Variant = bytes_to_var(bytes)
	if v is Dictionary:
		return StewardEvent.from_dict(v)
	return StewardEvent.new()
