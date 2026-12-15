extends GutTest
## Snapshot and input serialization checks for the future local multiplayer (M11).

const Fixtures = preload("res://tests/support/fixtures.gd")
const DT: float = 1.0 / 60.0


func _small_session() -> RaceSession:
	var cfg: Dictionary = Fixtures.race_config(3, "pro", "race", "standard", false)
	var track: TrackModel = Fixtures.oval_track()
	var session := RaceSession.new(cfg, track, Fixtures.solo_player_grid("rustbucket", "medium"), 123)
	Fixtures.skip_grid(session, 900)
	for i in 30:
		session.step({}, DT)
	return session


func test_snapshot_round_trip() -> void:
	var session: RaceSession = _small_session()
	var snap: Dictionary = session.snapshot
	assert_true(snap.has("cars"), "snapshot has cars")
	assert_true(snap.has("tick"), "snapshot has a tick counter")
	var bytes: PackedByteArray = SnapshotCodec.encode_snapshot(snap)
	assert_gt(bytes.size(), 0, "encoded snapshot is not empty")
	var decoded: Dictionary = SnapshotCodec.decode_snapshot(bytes)
	assert_eq(decoded.size(), snap.size(), "decoded snapshot has the same top-level keys")
	assert_eq(int(decoded.get("tick", -1)), int(snap.get("tick", -2)), "tick survives the round trip")
	assert_eq(str(decoded.get("phase", "")), str(snap.get("phase", "x")), "phase survives the round trip")
	assert_almost_eq(float(decoded.get("race_time", 0.0)), float(snap.get("race_time", 1.0)), 0.0001, "race time survives the round trip")
	var cars_in: Array = snap.get("cars", [])
	var cars_out: Array = decoded.get("cars", [])
	assert_eq(cars_out.size(), cars_in.size(), "same number of car snapshots")
	assert_gt(cars_out.size(), 0, "at least one car in the snapshot")
	var cin: Dictionary = cars_in[0]
	var cout: Dictionary = cars_out[0]
	assert_eq(str(cout.get("id", "")), str(cin.get("id", "x")), "car id matches")
	assert_almost_eq(float(cout.get("speed", -1.0)), float(cin.get("speed", -2.0)), 0.0001, "speed matches")
	assert_almost_eq(float(cout.get("s", -1.0)), float(cin.get("s", -2.0)), 0.0001, "track distance matches")
	var pos_in: Vector2 = cin.get("pos", Vector2.ZERO)
	var pos_out: Vector2 = cout.get("pos", Vector2.ZERO)
	assert_almost_eq(pos_in.x, pos_out.x, 0.0001, "pos.x matches")
	assert_almost_eq(pos_in.y, pos_out.y, 0.0001, "pos.y matches")
	assert_eq(str(cout.get("compound", "")), str(cin.get("compound", "x")), "tyre compound matches")
	assert_eq(int(cout.get("position", -1)), int(cin.get("position", -2)), "position matches")
	assert_eq(int(cout.get("car_count", -1)), int(cin.get("car_count", -2)), "car count matches")


func test_decoded_snapshot_can_be_encoded_again() -> void:
	var session: RaceSession = _small_session()
	var bytes: PackedByteArray = SnapshotCodec.encode_snapshot(session.snapshot)
	var decoded: Dictionary = SnapshotCodec.decode_snapshot(bytes)
	var again: PackedByteArray = SnapshotCodec.encode_snapshot(decoded)
	assert_eq(again.size(), bytes.size(), "re-encoded snapshot has the same size")
	assert_true(again == bytes, "re-encoded snapshot is byte-identical")


func test_driver_input_round_trip() -> void:
	var inp := DriverInput.new()
	inp.steer = -0.42
	inp.throttle = 0.77
	inp.brake = 0.15
	inp.ers = true
	inp.pit_request = true
	inp.pit_compound = "soft"
	inp.tick = 4242
	var bytes: PackedByteArray = SnapshotCodec.encode_input(inp.tick, "ace_calder", inp)
	var decoded: Dictionary = SnapshotCodec.decode_input(bytes)
	assert_eq(int(decoded.get("tick", 0)), 4242, "tick number survives")
	assert_eq(str(decoded.get("driver_id", "")), "ace_calder", "driver id survives")
	var out: Variant = decoded.get("input", null)
	assert_true(out is DriverInput, "decoded input is a DriverInput")
	if out is DriverInput:
		var d: DriverInput = out
		assert_almost_eq(d.steer, -0.42, 0.0001, "steer survives")
		assert_almost_eq(d.throttle, 0.77, 0.0001, "throttle survives")
		assert_almost_eq(d.brake, 0.15, 0.0001, "brake survives")
		assert_true(d.ers, "ers flag survives")
		assert_true(d.pit_request, "pit request survives")
		assert_eq(d.pit_compound, "soft", "pit compound survives")
		assert_eq(d.tick, 4242, "input tick survives")


func test_steward_event_round_trip() -> void:
	var ev := StewardEvent.new()
	ev.tick = 1234
	ev.time = 56.75
	ev.car_id = "luna_voss"
	ev.car_name = "Luna Voss"
	ev.type = "track_limits"
	ev.kind = "penalty"
	ev.message = "5 SECOND PENALTY: TRACK LIMITS"
	ev.penalty_seconds = 5.0
	ev.penalty_points = 1
	ev.lap = 2
	ev.sector = 1
	var bytes: PackedByteArray = SnapshotCodec.encode_event(ev)
	var out: StewardEvent = SnapshotCodec.decode_event(bytes)
	assert_eq(out.tick, 1234, "tick survives")
	assert_almost_eq(out.time, 56.75, 0.0001, "time survives")
	assert_eq(out.car_id, "luna_voss", "car id survives")
	assert_eq(out.car_name, "Luna Voss", "car name survives")
	assert_eq(out.type, "track_limits", "type survives")
	assert_eq(out.kind, "penalty", "kind survives")
	assert_eq(out.message, "5 SECOND PENALTY: TRACK LIMITS", "message survives")
	assert_almost_eq(out.penalty_seconds, 5.0, 0.0001, "penalty seconds survive")
	assert_eq(out.penalty_points, 1, "penalty points survive")
	assert_eq(out.lap, 2, "lap survives")
	assert_eq(out.sector, 1, "sector survives")


func test_decode_rejects_non_dictionary_payloads() -> void:
	var not_a_dict: PackedByteArray = var_to_bytes(123)
	assert_eq(SnapshotCodec.decode_snapshot(not_a_dict), {}, "non-dictionary snapshot decodes to an empty dictionary")
	assert_eq(SnapshotCodec.decode_input(not_a_dict), {}, "non-dictionary input decodes to an empty dictionary")
	var ev: StewardEvent = SnapshotCodec.decode_event(not_a_dict)
	assert_not_null(ev, "event decode always returns an event object")
	assert_eq(ev.type, "", "default event has no type")
