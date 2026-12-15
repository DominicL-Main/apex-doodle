extends GutTest
## Versioned career saves (autosave, backup rotation, damaged-file recovery,
## v0 migration), settings and records persistence.

const Fixtures = preload("res://tests/support/fixtures.gd")

var _dir: String = ""
var _store: SaveStore


func before_each() -> void:
	_dir = Fixtures.temp_dir("save_store")
	_store = SaveStore.new(_dir)


func after_each() -> void:
	_cleanup_dir()


func _cleanup_dir() -> void:
	for f in ["career.json", "career.bak.json", "career.tmp.json", "settings.cfg", "records.json"]:
		var p: String = _dir + f
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_dir))


func _state_with(credits: int = 500) -> CareerState:
	var state: CareerState = CareerEngine.new_career(Fixtures.career_cfg(), Fixtures.teams_cfg(), {
		"name": "Save Tester", "number": 12, "nationality": "Rustvale",
	}, 4242)
	state.credits = credits
	return state


func test_career_save_and_load_round_trip() -> void:
	assert_false(_store.has_save(), "no save before the first autosave")
	var state: CareerState = _state_with(1500)
	state.owned_items.append("helmet_bubblegum")
	state.equipped["helmet_color"] = "#ff3ea5"
	state.dev_levels["braking"] = 2
	state.season_number = 2
	state.round_index = 3
	var res: Dictionary = _store.save_career(state)
	assert_true(bool(res.get("ok", false)), "save reports success")
	assert_eq(str(res.get("error", "")), "", "save has no error")
	assert_true(_store.has_save(), "save file exists")
	assert_true(FileAccess.file_exists(_dir + "career.json"), "career.json is written")

	var loaded: CareerState = _store.load_career()
	assert_not_null(loaded, "save loads")
	assert_false(_store.last_loaded_backup, "primary save is used when it is valid")
	assert_eq(loaded.driver_name, "Save Tester", "driver name survives")
	assert_eq(loaded.driver_number, 12, "driver number survives")
	assert_eq(loaded.credits, 1500, "credits survive")
	assert_eq(loaded.season_number, 2, "season number survives")
	assert_eq(loaded.round_index, 3, "round index survives")
	assert_eq(loaded.team_id, state.team_id, "team survives")
	assert_eq(loaded.roster.size(), 12, "roster survives")
	assert_eq(loaded.calendar.size(), 8, "calendar survives")
	assert_eq(loaded.standings.size(), 12, "standings survive")
	assert_true(loaded.owned_items.has("helmet_bubblegum"), "owned items survive")
	assert_eq(str(loaded.equipped.get("helmet_color", "")), "#ff3ea5", "equipped cosmetics survive")
	assert_eq(int(loaded.dev_levels.get("braking", 0)), 2, "development levels survive")
	assert_eq(loaded.schema_version, CareerState.CURRENT_SCHEMA, "loaded save has the current schema version")
	assert_eq(loaded.contract.get("salary", 0), state.contract.get("salary", 0), "contract survives")


func test_backup_rotates_and_recovers_a_damaged_save() -> void:
	var first: CareerState = _state_with(1111)
	assert_true(bool(_store.save_career(first).get("ok", false)), "first save ok")
	var second: CareerState = _state_with(2222)
	assert_true(bool(_store.save_career(second).get("ok", false)), "second save ok")
	assert_true(FileAccess.file_exists(_dir + "career.bak.json"), "previous save is rotated into the backup slot")
	# The primary file holds the newest save.
	var loaded: CareerState = _store.load_career()
	assert_not_null(loaded, "primary loads")
	assert_eq(loaded.credits, 2222, "primary holds the newest state")
	assert_false(_store.last_loaded_backup, "backup not needed yet")

	# Damage the primary file: the backup must be used.
	var fw: FileAccess = FileAccess.open(_dir + "career.json", FileAccess.WRITE)
	assert_not_null(fw, "can open primary for writing")
	fw.store_string("{ this is not valid json")
	fw.close()
	var recovered: CareerState = _store.load_career()
	assert_not_null(recovered, "backup is loaded when the primary is damaged")
	assert_true(_store.last_loaded_backup, "store reports that the backup was used")
	assert_eq(recovered.credits, 1111, "backup holds the previous good state")
	assert_eq(recovered.driver_name, "Save Tester", "backup data is intact")


func test_missing_or_empty_save_returns_null() -> void:
	assert_null(_store.load_career(), "no save returns null")
	assert_eq(_store.last_error, "No valid save found", "error message explains the miss")
	# An empty/garbage primary with no backup also fails cleanly.
	var fw: FileAccess = FileAccess.open(_dir + "career.json", FileAccess.WRITE)
	fw.store_string("   ")
	fw.close()
	assert_null(_store.load_career(), "empty save returns null")


func test_v0_legacy_save_is_migrated() -> void:
	# Old saves were flat dictionaries with driver_name at the top level.
	var legacy: Dictionary = {"driver_name": "Old Timer", "credits": 4321, "team_id": "comet", "season_number": 3}
	var fw: FileAccess = FileAccess.open(_dir + "career.json", FileAccess.WRITE)
	assert_not_null(fw, "can write legacy save")
	fw.store_string(JSON.stringify(legacy))
	fw.close()
	var loaded: CareerState = _store.load_career()
	assert_not_null(loaded, "legacy save loads")
	assert_eq(loaded.driver_name, "Old Timer", "legacy driver name kept")
	assert_eq(loaded.credits, 4321, "legacy credits kept")
	assert_eq(loaded.team_id, "comet", "legacy team kept")
	assert_eq(loaded.season_number, 3, "legacy season number kept")
	assert_eq(loaded.schema_version, CareerState.CURRENT_SCHEMA, "legacy save is upgraded to the current schema")
	# Missing keys fall back to defaults instead of crashing.
	assert_eq(loaded.roster.size(), 0, "missing roster defaults to empty")
	assert_eq(loaded.driver_number, 27, "missing driver number uses the default")

	# The migrate() helper bumps the version and wraps the data.
	var migrated: Dictionary = SaveStore.new(_dir).migrate({"driver_name": "X"})
	assert_eq(int(migrated.get("schema_version", 0)), CareerState.CURRENT_SCHEMA, "migrate() sets the current schema version")


func test_delete_save_removes_all_career_files() -> void:
	assert_true(bool(_store.save_career(_state_with(900)).get("ok", false)), "save ok")
	assert_true(bool(_store.save_career(_state_with(901)).get("ok", false)), "second save ok")
	assert_true(FileAccess.file_exists(_dir + "career.bak.json"), "backup exists before delete")
	_store.delete_save()
	assert_false(_store.has_save(), "no career save after delete")
	assert_false(FileAccess.file_exists(_dir + "career.json"), "primary removed")
	assert_false(FileAccess.file_exists(_dir + "career.bak.json"), "backup removed")


func test_settings_defaults_and_round_trip() -> void:
	var defaults: Dictionary = _store.load_settings()
	assert_eq(str(defaults.get("quality", "")), "medium", "default quality preset")
	assert_almost_eq(float(defaults.get("music_volume", 0.0)), 0.6, 0.0001, "default music volume")
	assert_eq(str(defaults.get("camera_mode", "")), "chase", "default camera mode")
	assert_eq(str(defaults.get("steering_mode", "")), "touch", "default steering mode")
	var changed: Dictionary = defaults.duplicate(true)
	changed["music_volume"] = 0.25
	changed["camera_mode"] = "top"
	changed["reduce_motion"] = true
	changed["steering_mode"] = "tilt"
	changed["unknown_key"] = "ignored"
	_store.save_settings(changed)
	var loaded: Dictionary = _store.load_settings()
	assert_almost_eq(float(loaded.get("music_volume", 0.0)), 0.25, 0.0001, "music volume saved")
	assert_eq(str(loaded.get("camera_mode", "")), "top", "camera mode saved")
	assert_true(bool(loaded.get("reduce_motion", false)), "reduce motion saved")
	assert_eq(str(loaded.get("steering_mode", "")), "tilt", "steering mode saved")
	assert_false(loaded.has("unknown_key"), "unknown settings keys are not written")
	assert_almost_eq(float(loaded.get("sfx_volume", 0.0)), 0.85, 0.0001, "untouched defaults stay")


func test_records_round_trip() -> void:
	assert_eq(_store.load_records(), {}, "no records file returns an empty dictionary")
	var recs: Dictionary = {
		"best_laps": {"sunny_side": {"lap": 25.432, "car": "Rustbucket Racing", "name": "Save Tester"}},
		"time_trials": {"twisty_creek": 41.2},
		"quick_races": 3, "wins": 1, "top_speed_kmh": 301.5,
	}
	_store.save_records(recs)
	var loaded: Dictionary = _store.load_records()
	assert_true(loaded.has("best_laps"), "best laps survive")
	var best: Dictionary = loaded.get("best_laps", {})
	assert_almost_eq(float((best.get("sunny_side", {}) as Dictionary).get("lap", 0.0)), 25.432, 0.001, "best lap time survives")
	assert_almost_eq(float((loaded.get("time_trials", {}) as Dictionary).get("twisty_creek", 0.0)), 41.2, 0.001, "time trial record survives")
	assert_eq(int(loaded.get("wins", 0)), 1, "win count survives")
