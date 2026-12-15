extends Node
## Headless smoke test: boots main.tscn, runs a quick race (with a pit stop), a
## time trial and a career race with an autopilot that drives through the real
## TouchControls fields and HUD, then checks the results and the saved records.
## Run with:
##   godot --headless --path . res://tools/race_smoke.tscn
## Exit code 0 means every check passed; 1 means a failed check or a timeout.

const MAX_TOTAL_S: float = 240.0
const MAX_STAGE_STEPS: int = 30000

var main_node: Node
var race: Node
var _started: bool = false
var _done: bool = false
var _stage: String = "boot"
var _frames: int = 0
var _sim_steps: int = 0
var _total_t: float = 0.0
var _pit_requested: bool = false
var _paused_once: bool = false
var _cam_cycled: bool = false
var _errors: int = 0
var _checks: int = 0
var _failed: Array[String] = []
var _tt_done: bool = false
var _race_done: bool = false
var _career_done: bool = false
var _log_t: float = 0.0
var _career_laps: int = 0
var _career_credits_before: int = 0


func _ready() -> void:
	var m: PackedScene = load("res://game/main.tscn")
	main_node = m.instantiate()
	add_child(main_node)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_started = true
	print("[smoke] booted main, screen=", App.main.current_name)
	_check(App.main.current_name == "main_menu", "boot lands on the main menu")
	# Start from clean records so results do not depend on earlier local saves.
	for key in App.DEFAULT_RECORDS.keys():
		var dv: Variant = App.DEFAULT_RECORDS[key]
		App.records[key] = dv.duplicate(true) if (dv is Dictionary or dv is Array) else dv
	App.save_records()


func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("[smoke] ok   ", label)
	else:
		_errors += 1
		_failed.append(label)
		print("[smoke] FAIL ", label)


func _finish_smoke() -> void:
	if _done:
		return
	_done = true
	if _errors == 0:
		print("[smoke] ALL OK errors=0 checks=%d" % _checks)
		get_tree().quit(0)
	else:
		print("[smoke] FAILED errors=%d checks=%d failed=%s" % [_errors, _checks, str(_failed)])
		get_tree().quit(1)


func _process(delta: float) -> void:
	if not _started or _done or App.main == null:
		return
	_frames += 1
	_total_t += delta
	if _total_t > MAX_TOTAL_S:
		_check(false, "finished within %.0f s (stuck in stage %s)" % [MAX_TOTAL_S, _stage])
		_finish_smoke()
		return
	if _stage == "boot":
		if _frames == 3:
			print("[smoke] starting quick race")
			_stage = "race"
			App.start_quick_race({"track_id": "sunny_side", "laps": 2, "difficulty": "pro", "strictness": "standard", "compound": "medium", "mode": "race", "team_id": "comet"})
			race = App.main.race_node
			if race != null and race.has_method("set_physics_process"):
				race.set_physics_process(false)
		return
	if _stage == "race":
		if not is_instance_valid(race):
			race = App.main.race_node
		if App.main.current_name == "results" and not _race_done:
			_race_done = true
			var p: Dictionary = App.last_results
			var row: Dictionary = p.get("player_row", {})
			var tel: Dictionary = p.get("player_telemetry", {})
			print("[smoke] RACE DONE steps=%d pos=%s laps=%s time=%s overtakes=%s top=%s events=%d tel=%s" % [_sim_steps, str(row.get("position", "?")), str(row.get("laps_done", "?")), UIKit.format_time(float(row.get("classified_time", 0.0))), str(p.get("player_overtakes", "?")), str(p.get("player_top_speed_kmh", "?")), (p.get("steward_events", []) as Array).size(), str(tel)])
			var pos: int = int(row.get("position", 0))
			_check(pos >= 1 and pos <= 12, "quick race classified in 1..12 (P%d)" % pos)
			_check(int(row.get("laps_done", 0)) == 2, "quick race completed 2 laps")
			_check(int(tel.get("pit_stops", 0)) >= 1, "quick race made a pit stop (pit_stops=%d)" % int(tel.get("pit_stops", 0)))
			_check(float(tel.get("top_speed_kmh", 0.0)) > 100.0, "quick race top speed recorded (%.1f km/h)" % float(tel.get("top_speed_kmh", 0.0)))
			_check(p.get("steward_events", []) is Array and str(p.get("team_name", "")) != "", "quick race payload has team name and steward events")
			_stage = "tt_wait"
			_frames = 0
			_sim_steps = 0
			_pit_requested = false
			_paused_once = false
			_cam_cycled = false
		elif is_instance_valid(race) and race.session != null:
			if race._result_sent:
				return
			_drive_race(delta)
		return
	if _stage == "tt_wait":
		if _frames >= 10:
			print("[smoke] results screen=", App.main.current_name, " starting time trial")
			_check(App.main.current_name == "results", "results screen is shown after the quick race")
			_stage = "tt"
			App.start_quick_race({"track_id": "twisty_creek", "laps": 1, "difficulty": "pro", "strictness": "standard", "compound": "soft", "mode": "time_trial", "team_id": "zephyr"})
			race = App.main.race_node
			if race != null and race.has_method("set_physics_process"):
				race.set_physics_process(false)
		return
	if _stage == "tt":
		if App.main.current_name == "results" and not _tt_done:
			_tt_done = true
			var p2: Dictionary = App.last_results
			var row2: Dictionary = p2.get("player_row", {})
			var best: float = float(row2.get("best_lap", 0.0))
			var is_record: bool = bool(p2.get("new_time_trial_record", false))
			print("[smoke] TIME TRIAL DONE steps=%d pos=%s best=%s new_record=%s" % [_sim_steps, str(row2.get("position", "?")), UIKit.format_time(best), str(is_record)])
			_check(best > 10.0, "time trial set a lap time (%.3f s)" % best)
			_check(is_record, "time trial set a new record")
			var tt_stored: Dictionary = App.records.get("time_trials", {})
			var stored: float = float(tt_stored.get("twisty_creek", 0.0))
			_check(absf(stored - best) < 0.001, "time trial record saved to records (%.3f s)" % stored)
			var bl: Dictionary = App.records.get("best_laps", {})
			var quick_stored: float = 0.0
			if bl.has("sunny_side"):
				var rec: Dictionary = bl["sunny_side"]
				quick_stored = float(rec.get("lap", 0.0))
			_check(quick_stored > 0.0, "quick race best lap saved to records (%.3f s)" % quick_stored)
			_stage = "career_wait"
			_frames = 0
			_sim_steps = 0
			_pit_requested = false
			_paused_once = false
			_cam_cycled = false
		elif is_instance_valid(race) and race.session != null:
			if race._result_sent:
				return
			_drive_race(delta)
		return
	if _stage == "career_wait":
		if _frames >= 10:
			print("[smoke] starting career race")
			App.new_career({"name": "Smoke Rookie", "number": 27, "nationality": "Rustvale", "flag_colors": ["#ffb000", "#7a2e2e"], "helmet_color": "#ff4d5a"})
			_career_credits_before = int(App.career.credits)
			var gd: Dictionary = App.preview_career_weekend("medium", "pro")
			_career_laps = int(gd.get("laps", 3))
			print("[smoke] career grid race=", str(gd.get("race_name", "")), " laps=", str(_career_laps), " grid=", (gd.get("grid", []) as Array).size())
			_check((gd.get("grid", []) as Array).size() == 12, "career grid has 12 cars")
			App.start_career_race("medium", "standard")
			race = App.main.race_node
			if race != null and race.has_method("set_physics_process"):
				race.set_physics_process(false)
			_stage = "career"
		return
	if _stage == "career":
		if App.main.current_name == "results" and not _career_done:
			_career_done = true
			var p3: Dictionary = App.last_results
			var row3: Dictionary = p3.get("player_row", {})
			var cr: Dictionary = p3.get("career_result", {})
			var earnings: Dictionary = cr.get("earnings", {})
			var earn: int = int(earnings.get("total", 0))
			var credits_after: int = int(cr.get("credits", -1))
			print("[smoke] CAREER RACE DONE steps=%d pos=%s credits=%s earn=%s season_finished=%s after=P%s" % [_sim_steps, str(row3.get("position", "?")), str(cr.get("credits", "?")), str(earnings.get("total", "?")), str(p3.get("season_finished", false)), str(p3.get("player_position_after", "?"))])
			var pos3: int = int(row3.get("position", 0))
			_check(pos3 >= 1 and pos3 <= 12, "career race classified in 1..12 (P%d)" % pos3)
			_check(earn > 0, "career race earned credits (earn=%d)" % earn)
			_check(credits_after == _career_credits_before + earn, "career credits = before + earnings (%d + %d = %d)" % [_career_credits_before, earn, credits_after])
			_check(FileAccess.file_exists("user://career.json"), "career save written to user://career.json")
			_check(int(p3.get("player_position_after", 0)) >= 1, "career standings updated")
			App.delete_career()
			_finish_smoke()
			return
		if is_instance_valid(race) and race.session != null:
			if race._result_sent:
				return
			_drive_race(delta)
		return


func _drive_race(delta: float) -> void:
	_log_t += delta
	if race.session == null:
		return
	if _sim_steps > MAX_STAGE_STEPS:
		_check(false, "stage %s finished within %d sim steps" % [_stage, MAX_STAGE_STEPS])
		_finish_smoke()
		return
	if race._is_paused:
		if _frames % 8 == 0:
			race.resume()
		return
	# One-off interactions
	if not _cam_cycled and _sim_steps > 30:
		_cam_cycled = true
		race.cycle_camera()
		var m1: String = str(race.rig.mode)
		race.cycle_camera()
		var m2: String = str(race.rig.mode)
		race.cycle_camera()
		var m3: String = str(race.rig.mode)
		print("[smoke] camera cycle -> ", m1, " ", m2, " ", m3, " saved=", str(App.settings.get("camera_mode", "")))
		_check(m1 == "cockpit" and m2 == "top" and m3 == "chase", "camera cycles chase -> cockpit -> top -> chase")
		_check(str(App.settings.get("camera_mode", "")) == m3, "camera choice saved to settings")
	if not _paused_once and _sim_steps > 120:
		_paused_once = true
		race.toggle_pause()
		print("[smoke] paused=", str(race._is_paused), " hud_paused=", str(race.hud.is_paused()), " touch_disabled=", str(not race.hud.touch._enabled))
		_check(race._is_paused and race.hud.is_paused() and not race.hud.touch._enabled, "pause shows the pause menu and blocks touch input")
	if race.race_mode != "time_trial" and not _pit_requested and _sim_steps > 420 and race.session.phase == "racing":
		_pit_requested = true
		race.hud.open_pit_menu()
		var menu_open: bool = race.hud.is_pit_menu_open()
		print("[smoke] pit menu open=", str(menu_open))
		race.request_pit("soft")
		race.hud.close_pit_menu()
		_check(menu_open and bool(race._pit_request_queued), "pit menu opens and queues the pit request")
	if race._is_paused:
		return
	var car: CarState = race.player_car
	if car == null:
		return
	var tr: TrackModel = race.track
	var touch: TouchControls = race.hud.touch
	var steer_t: float = 0.0
	var thr_t: float = 0.0
	var brk_t: float = 0.0
	if race.session.phase == "grid":
		thr_t = 0.0
	else:
		var look: float = 10.0 + car.speed * 0.42
		var lat_target: float = 0.0
		var s_look: float = tr.wrap_s(car.s + look)
		var d_to_entry: float = fposmod(float(tr.pit.entry_s) - car.s, tr.length)
		var pit_approach: bool = car.pit_pending and not car.in_pit and not car.finished and d_to_entry < 330.0
		if car.in_pit:
			lat_target = tr.pit_lane_lateral(s_look)
		elif pit_approach:
			# Move to the pit side edge before braking so cars behind can pass.
			var side_p: float = float(tr.pit.side_sign)
			var aim_s_p: float = tr.wrap_s(car.s + clampf(5.0 + car.speed * 0.35, 5.0, 14.0))
			if tr.pit_dist_from_entry(aim_s_p) <= float(tr.pit.span_len):
				lat_target = tr.pit_lane_lateral(aim_s_p)
			else:
				lat_target = side_p * (tr.half_width_at(aim_s_p) - 1.3)
		else:
			lat_target = -car.lateral * 0.35
		var p_ahead: Vector3 = tr.pos_at(s_look)
		var r_vec: Vector3 = tr.right_at(s_look)
		var target := Vector2(p_ahead.x + r_vec.x * lat_target, p_ahead.z + r_vec.z * lat_target)
		var to_t: Vector2 = target - car.pos
		var err: float = wrapf(atan2(to_t.y, to_t.x) - car.heading, -PI, PI)
		steer_t = clampf(err * 1.9, -1.0, 1.0)
		# Corner speed horizon: slow now so every corner ahead can be taken on the limit.
		var vmax: float = 1.0e9
		var horizon: float = 24.0 + car.speed * 1.45
		var d: float = 0.0
		while d <= horizon:
			var kk: float = absf(tr.curvature_at(tr.wrap_s(car.s + 4.0 + d)))
			if kk > 0.0004:
				var vc: float = sqrt(19.0 / kk)
				var v_allow: float = sqrt(vc * vc + 2.0 * 12.0 * maxf(d, 0.0))
				vmax = minf(vmax, v_allow)
			d += 8.0
		if pit_approach:
			# Slow to the pit lane speed limit before the entry line.
			vmax = minf(vmax, 15.0)
		if car.in_pit:
			if bool(car.pit_stop_active):
				thr_t = 0.0
				brk_t = 1.0
			elif not car.pit_stopped_this_visit:
				var d_box: float = wrapf(car.s - float(tr.pit.box_s), -tr.length * 0.5, tr.length * 0.5)
				if car.speed > 16.5:
					thr_t = 0.0
					brk_t = clampf((car.speed - 16.0) / 5.0, 0.35, 1.0)
				elif d_box < -6.0:
					thr_t = clampf((16.0 - car.speed) / 6.0, 0.0, 1.0)
				elif d_box < 9.0:
					brk_t = 1.0
					thr_t = 0.0
				else:
					thr_t = 1.0
			else:
				thr_t = 1.0
		else:
			if car.speed > vmax * 1.03:
				thr_t = 0.0
				brk_t = clampf((car.speed - vmax) / 6.0, 0.25, 1.0)
			elif car.speed > vmax * 0.95:
				thr_t = 0.25
			else:
				thr_t = 1.0
	touch._steer_t = steer_t
	touch._throttle_t = thr_t
	touch._brake_finger = 3 if brk_t > 0.2 else -1
	var steps_per_frame: int = 12
	for i in steps_per_frame:
		if race._result_sent or race._is_finishing and race._finish_delay > 1.0:
			break
		race._sim_step()
		_sim_steps += 1
	if _sim_steps % 1200 == 0:
		print("[smoke] t=%d steps=%d phase=%s laps=%d/%d pos=%d speed=%.0f pit=%s pen=%.0f" % [_sim_steps, _sim_steps, race.session.phase, car.laps_done, race.session.total_laps, car.position, car.speed * 3.6, str(car.in_pit), car.penalty_seconds])
