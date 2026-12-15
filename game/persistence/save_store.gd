class_name SaveStore
extends RefCounted
## Versioned career saves (JSON, atomic write + backup) and settings (ConfigFile).

const CAREER_FILE: String = "career.json"
const BACKUP_FILE: String = "career.bak.json"
const TMP_FILE: String = "career.tmp.json"
const SETTINGS_FILE: String = "settings.cfg"
const CAREER_SCHEMA: int = 1

var base_dir: String = "user://"
var last_error: String = ""
var last_loaded_backup: bool = false

const DEFAULT_SETTINGS: Dictionary = {
	"quality": "medium",
	"adaptive_quality": true,
	"music_volume": 0.6,
	"sfx_volume": 0.85,
	"haptics": true,
	"steering_mode": "touch",      # touch | tilt | buttons
	"left_handed": false,
	"tilt_sensitivity": 1.0,
	"invert_tilt": false,
	"steer_sensitivity": 1.0,
	"auto_throttle": false,
	"show_input_bars": true,
	"speed_feel": "high",
	"reduce_motion": false,
	"camera_mode": "chase",
	"aid_pit_hints": true,
	"aid_braking_markers": true,
	"aid_telemetry": true,
	"rules_strictness": "standard",
	"difficulty": "pro",
	"player_name": "Rookie",
	"player_number": 27,
	"player_flag": 0,
	"player_helmet": "#ff4d5a",
	"tutorial_seen": false,
}


func _init(p_base_dir: String = "user://") -> void:
	base_dir = p_base_dir if p_base_dir.ends_with("/") else p_base_dir + "/"


func _path(file: String) -> String:
	return base_dir + file


func has_save() -> bool:
	return FileAccess.file_exists(_path(CAREER_FILE)) or FileAccess.file_exists(_path(BACKUP_FILE))


func delete_save() -> void:
	for f in [CAREER_FILE, BACKUP_FILE, TMP_FILE]:
		if FileAccess.file_exists(_path(f)):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(_path(f)))


# ------------------------------------------------------------------ career save
func save_career(state: CareerState) -> Dictionary:
	last_error = ""
	var payload: Dictionary = {
		"schema_version": CareerState.CURRENT_SCHEMA,
		"saved_at": int(Time.get_unix_time_from_system()),
		"career": state.to_dict(),
	}
	var text: String = JSON.stringify(payload)
	# Rotate the previous good file into the backup slot.
	if FileAccess.file_exists(_path(CAREER_FILE)):
		var old_text: String = FileAccess.get_file_as_string(_path(CAREER_FILE))
		if not old_text.is_empty():
			var bw: FileAccess = FileAccess.open(_path(TMP_FILE), FileAccess.WRITE)
			if bw != null:
				bw.store_string(old_text)
				bw.close()
				var abs_tmp: String = ProjectSettings.globalize_path(_path(TMP_FILE))
				var abs_bak: String = ProjectSettings.globalize_path(_path(BACKUP_FILE))
				if FileAccess.file_exists(_path(BACKUP_FILE)):
					DirAccess.remove_absolute(abs_bak)
				DirAccess.rename_absolute(abs_tmp, abs_bak)
	var fw: FileAccess = FileAccess.open(_path(CAREER_FILE), FileAccess.WRITE)
	if fw == null:
		last_error = "Could not open save file for writing (error %d)" % FileAccess.get_open_error()
		return {"ok": false, "error": last_error}
	fw.store_string(text)
	fw.close()
	return {"ok": true, "error": ""}


func _read_career_file(file_name: String) -> Dictionary:
	var path: String = _path(file_name)
	if not FileAccess.file_exists(path):
		return {}
	var text: String = FileAccess.get_file_as_string(path)
	if text.strip_edges().is_empty():
		return {}
	var json := JSON.new()
	if json.parse(text) != OK:
		return {}
	var parsed: Variant = json.data
	if not (parsed is Dictionary):
		return {}
	var data: Dictionary = parsed
	if not data.has("career") and data.has("driver_name"):
		data = {"schema_version": 0, "career": data}
	if not data.has("career") or not (data["career"] is Dictionary):
		return {}
	return migrate(data)


func load_career() -> CareerState:
	last_error = ""
	last_loaded_backup = false
	var data: Dictionary = _read_career_file(CAREER_FILE)
	if data.is_empty():
		data = _read_career_file(BACKUP_FILE)
		if not data.is_empty():
			last_loaded_backup = true
	if data.is_empty():
		last_error = "No valid save found"
		return null
	var state: CareerState = CareerState.from_dict(data.career)
	state.schema_version = CareerState.CURRENT_SCHEMA
	return state


## Upgrades older save data in place. v0 saves (pre-versioning flat dictionaries)
## are wrapped with defaults so missing keys fall back to CareerState.from_dict defaults.
func migrate(data: Dictionary) -> Dictionary:
	var version: int = int(data.get("schema_version", 0))
	var career: Dictionary = data.get("career", {})
	if version <= 0:
		career["schema_version"] = 1
		version = 1
	# Future migrations: if version < N: upgrade(career); version = N
	data["career"] = career
	data["schema_version"] = version
	return data


# ------------------------------------------------------------------ settings
func load_settings() -> Dictionary:
	var out: Dictionary = DEFAULT_SETTINGS.duplicate(true)
	var cfg := ConfigFile.new()
	var err: int = cfg.load(_path(SETTINGS_FILE))
	if err == OK:
		for key in DEFAULT_SETTINGS.keys():
			out[key] = cfg.get_value("settings", key, DEFAULT_SETTINGS[key])
	return out


func save_settings(settings: Dictionary) -> void:
	var cfg := ConfigFile.new()
	for key in settings.keys():
		if DEFAULT_SETTINGS.has(key):
			cfg.set_value("settings", key, settings[key])
	cfg.save(_path(SETTINGS_FILE))


# ------------------------------------------------------------------ records (best laps etc.)
func load_records() -> Dictionary:
	var path: String = _path("records.json")
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	return json.data if json.data is Dictionary else {}


func save_records(records: Dictionary) -> void:
	var fw: FileAccess = FileAccess.open(_path("records.json"), FileAccess.WRITE)
	if fw != null:
		fw.store_string(JSON.stringify(records))
		fw.close()
