extends BaseScreen
## Post-race results: final classification, steward report, career earnings and next steps.

var _show_all_events: bool = false
var _events_box: VBoxContainer
var _event_filter_btn: Button


func _build_content() -> void:
	var p: Dictionary = params if not params.is_empty() else App.last_results
	if p.is_empty():
		App.show_screen("main_menu")
		return
	var mode: String = str(p.get("mode", "quick"))
	var pid: String = str(p.get("player_id", "__player__"))
	var cls: Array = p.get("classification", [])
	var player_row: Dictionary = p.get("player_row", {})
	if player_row.is_empty():
		for c_obj in cls:
			var c0: Dictionary = c_obj
			if str(c0.get("car_id", "")) == pid:
				player_row = c0
	var mode_label: String = "CAREER RACE" if mode == "career" else ("TIME TRIAL" if mode == "time_trial" else "QUICK RACE")
	add_header(str(p.get("race_name", "Race")).to_upper() + " — RESULTS", "%s  •  %d laps  •  %s AI" % [mode_label, int(p.get("laps", 3)), str(p.get("difficulty", "pro")).to_upper()], "", "")
	var back_btn := UIKit.small_button("Main Menu", UIKit.COL_PANEL_LIGHT, 17)
	back_btn.pressed.connect(func() -> void:
		if App.audio != null:
			App.audio.call("sfx", "click")
		App.show_screen("main_menu"))
	header_right.add_child(back_btn)

	# ---- Headline row: player result
	var pos: int = int(player_row.get("position", 0))
	var headline := UIKit.panel(UIKit.COL_PANEL, 22, 12)
	content.add_child(headline)
	var hh := UIKit.hbox(16)
	headline.add_child(hh)
	var team_col := UIKit.hex_color(str(p.get("player_color", "#ffd23f")))
	if mode == "time_trial":
		hh.add_child(UIKit.title("BEST LAP  %s" % UIKit.format_time(float(player_row.get("best_lap", 0.0))), 34, UIKit.COL_YELLOW))
		if bool(p.get("new_time_trial_record", false)):
			hh.add_child(UIKit.chip("NEW TRACK RECORD!", UIKit.COL_PINK, 18))
	else:
		var pos_text: String = "P%d" % pos if pos > 0 else "DNF"
		var pl := UIKit.title(pos_text, 48, UIKit.COL_YELLOW if pos == 1 else UIKit.COL_WHITE)
		hh.add_child(pl)
		var pv := UIKit.vbox(0)
		pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hh.add_child(pv)
		var verdict: String = "WINNER!" if pos == 1 else ("PODIUM!" if pos <= 3 else ("POINTS FINISH" if pos <= 10 else "KEEP PUSHING"))
		pv.add_child(UIKit.label("%s — %s" % [str(player_row.get("name", "You")), verdict], 26, UIKit.COL_WHITE))
		var sub: String = "Started P%d  •  Best lap %s  •  Penalties: %.0fs (%d pts)" % [int(player_row.get("grid_pos", 0)) + 1, UIKit.format_time(float(player_row.get("best_lap", 0.0))), float(player_row.get("penalty_seconds", 0.0)), int(player_row.get("penalty_points", 0))]
		pv.add_child(UIKit.label(sub, 17, UIKit.COL_DIM))
		if mode == "career" and p.has("career_result"):
			var cr: Dictionary = p.career_result
			hh.add_child(UIKit.chip("%d POINTS" % int(cr.get("points", 0)), UIKit.COL_TEAL, 20))
			hh.add_child(UIKit.chip("%+d CREDITS" % int((cr.get("earnings", {}) as Dictionary).get("total", 0)), UIKit.COL_YELLOW, 20))

	var row := UIKit.hbox(14)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(row)

	# ---- Left: classification
	var left := UIKit.vbox(6)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.32
	row.add_child(left)
	left.add_child(UIKit.label("FINAL CLASSIFICATION  (time penalties added after the flag)", 15, UIKit.COL_DIM))
	var cls_panel := UIKit.panel(UIKit.COL_PANEL, 18, 8)
	cls_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(cls_panel)
	var cls_scroll := UIKit.scroll()
	cls_panel.add_child(cls_scroll)
	var cls_v := UIKit.vbox(1)
	cls_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cls_scroll.add_child(cls_v)
	var winner_time: float = 0.0
	for c_obj in cls:
		var cw: Dictionary = c_obj
		if int(cw.get("position", 0)) == 1:
			winner_time = float(cw.get("classified_time", 0.0))
	for c_obj in cls:
		var c: Dictionary = c_obj
		var is_p: bool = str(c.get("car_id", "")) == pid
		var bg := Color(0.24, 0.3, 0.62, 0.95) if is_p else (Color(0.15, 0.18, 0.38, 0.8) if int(c.position) % 2 == 0 else Color(0.11, 0.14, 0.3, 0.7))
		var cp := PanelContainer.new()
		var sb := UIKit._box(bg, UIKit.COL_YELLOW if is_p else Color(0.4, 0.47, 0.8, 0.22), 9, 2 if is_p else 1, 3)
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		cp.add_theme_stylebox_override("panel", sb)
		cls_v.add_child(cp)
		var h := UIKit.hbox(6)
		cp.add_child(h)
		var sw := ColorRect.new()
		sw.color = UIKit.hex_color(str(p.get("team_colors", {}).get(str(c.get("team_id", "")), "#ffffff")))
		sw.custom_minimum_size = Vector2(5, 20)
		h.add_child(sw)
		var pl2 := UIKit.label("%d" % int(c.position), 17, UIKit.COL_YELLOW, HORIZONTAL_ALIGNMENT_CENTER)
		pl2.custom_minimum_size = Vector2(30, 0)
		h.add_child(pl2)
		var nl := UIKit.label("%s%s" % [str(c.get("name", "")), "  (YOU)" if is_p else ""], 17, UIKit.COL_WHITE if is_p else UIKit.COL_TEXT)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nl)
		var tl := UIKit.label(str(c.get("team_name", "")), 13, UIKit.COL_DIM)
		tl.custom_minimum_size = Vector2(132, 0)
		h.add_child(tl)
		var time_text: String = ""
		if bool(c.get("finished", false)):
			var ct: float = float(c.get("classified_time", 0.0))
			if int(c.position) == 1:
				time_text = UIKit.format_time(ct)
			else:
				time_text = "+%.3f" % maxf(0.0, ct - winner_time)
		else:
			time_text = "DNF (%d laps)" % int(c.get("laps_done", 0))
		var time_col: Color = UIKit.COL_RED if bool(c.get("finished", false)) and int(c.position) > 1 and float(c.get("penalty_seconds", 0.0)) > 0.0 else UIKit.COL_TEXT
		var timel := UIKit.label(time_text, 16, time_col, HORIZONTAL_ALIGNMENT_RIGHT)
		timel.custom_minimum_size = Vector2(112, 0)
		h.add_child(timel)
		var pen_text: String = "+%.0fs" % float(c.get("penalty_seconds", 0.0)) if float(c.get("penalty_seconds", 0.0)) > 0.0 else "-"
		var penl := UIKit.label(pen_text, 15, UIKit.COL_ORANGE if pen_text != "-" else UIKit.COL_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
		penl.custom_minimum_size = Vector2(48, 0)
		h.add_child(penl)
		var bl := UIKit.label(UIKit.format_time(float(c.get("best_lap", 0.0))), 14, UIKit.COL_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
		bl.custom_minimum_size = Vector2(78, 0)
		h.add_child(bl)

	# ---- Right: steward report + career summary
	var right := UIKit.vbox(8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	var sh := UIKit.hbox(8)
	right.add_child(sh)
	sh.add_child(UIKit.title("STEWARD REPORT", 22, UIKit.COL_ORANGE))
	sh.add_child(UIKit.spacer(true))
	_event_filter_btn = UIKit.small_button("SHOW: MY CAR", UIKit.COL_PANEL_LIGHT, 14)
	_event_filter_btn.pressed.connect(func() -> void:
		_show_all_events = not _show_all_events
		_event_filter_btn.text = "SHOW: ALL CARS" if _show_all_events else "SHOW: MY CAR"
		_fill_events(p, pid))
	sh.add_child(_event_filter_btn)
	var ev_panel := UIKit.panel(UIKit.COL_PANEL, 18, 8)
	ev_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(ev_panel)
	var ev_scroll := UIKit.scroll()
	ev_panel.add_child(ev_scroll)
	_events_box = UIKit.vbox(2)
	_events_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ev_scroll.add_child(_events_box)
	_fill_events(p, pid)

	# Career earnings or time trial panel
	if mode == "career" and p.has("career_result"):
		var cr: Dictionary = p.career_result
		var e: Dictionary = cr.get("earnings", {})
		var earn_panel := UIKit.panel(UIKit.COL_PANEL, 18, 8)
		right.add_child(earn_panel)
		var ev := UIKit.vbox(2)
		earn_panel.add_child(ev)
		var lines: Array[String] = []
		lines.append("Prize money %d" % int(e.get("prize", 0)))
		if int(e.get("win_bonus", 0)) > 0:
			lines.append("Win bonus %d" % int(e.win_bonus))
		if int(e.get("podium_bonus", 0)) > 0:
			lines.append("Podium bonus %d" % int(e.podium_bonus))
		if int(e.get("fastest_lap", 0)) > 0:
			lines.append("Fastest lap bonus %d" % int(e.fastest_lap))
		if int(e.get("clean_race", 0)) > 0:
			lines.append("Clean race bonus %d" % int(e.clean_race))
		if int(e.get("points_finish", 0)) > 0:
			lines.append("Points finish bonus %d" % int(e.points_finish))
		if int(e.get("sponsor", 0)) > 0:
			lines.append("Sponsor challenge %d" % int(e.sponsor))
		if int(e.get("fines", 0)) > 0:
			lines.append("Fines -%d (pit %d, collisions %d)" % [int(e.fines), int(e.get("pit_fines", 0)), int(e.get("collision_fines", 0))])
		var top_line := UIKit.label("RACE INCOME: %+d credits   (balance %d)" % [int(e.get("total", 0)), int(cr.get("credits", 0))], 19, UIKit.COL_YELLOW)
		ev.add_child(top_line)
		ev.add_child(UIKit.label("   •   ".join(lines), 14, UIKit.COL_DIM))
		var after := UIKit.label("Championship: P%d  •  Licence points: %d%s" % [int(p.get("player_position_after", 0)), int(cr.get("license_points", 0)), "  •  SEASON COMPLETE — review & offers await!" if bool(p.get("season_finished", false)) else ""], 15, UIKit.COL_TEXT)
		ev.add_child(after)

	# Driver Analyst telemetry card (career aid)
	var show_tel: bool = App.career != null and bool(App.settings.get("aid_telemetry", true)) and bool(CareerEngine.aid_flags(App.career).get("telemetry", false))
	var tel: Dictionary = p.get("player_telemetry", {})
	if show_tel and not tel.is_empty() and float(tel.get("top_speed_kmh", 0.0)) > 0.0:
		var tp := UIKit.panel(Color(0.09, 0.12, 0.29, 0.92), 16, 8)
		right.add_child(tp)
		var tv := UIKit.vbox(2)
		tp.add_child(tv)
		tv.add_child(UIKit.label("DRIVER ANALYST  —  RACE TELEMETRY", 15, UIKit.COL_TEAL))
		tv.add_child(UIKit.label("Top speed %.0f km/h   •   Average %.0f km/h   •   Full throttle %.0f%%   •   Brake time %.1f s   •   Pit stops %d" % [float(tel.get("top_speed_kmh", 0.0)), float(tel.get("avg_speed_kmh", 0.0)), float(tel.get("full_throttle_pct", 0.0)), float(tel.get("brake_time_s", 0.0)), int(tel.get("pit_stops", 0))], 15, UIKit.COL_TEXT))

	# ---- Bottom buttons
	var bottom := UIKit.hbox(10)
	content.add_child(bottom)
	bottom.add_child(UIKit.spacer(true))
	if mode == "career":
		if bool(p.get("season_finished", false)):
			var rev_btn := UIKit.button("SEASON REVIEW & OFFERS  »", true, UIKit.COL_PINK, 24)
			rev_btn.pressed.connect(func() -> void:
				if App.audio != null:
					App.audio.call("sfx", "click")
				App.show_screen("season_review"))
			bottom.add_child(rev_btn)
		var cont := UIKit.button("CONTINUE TO CAREER HUB  »", true, UIKit.COL_TEAL, 24)
		cont.pressed.connect(func() -> void:
			if App.audio != null:
				App.audio.call("sfx", "click")
			App.show_screen("season_review" if bool(p.get("season_finished", false)) else "career_hub"))
		bottom.add_child(cont)
	else:
		var setup: Dictionary = p.get("setup", {})
		if not setup.is_empty():
			var again := UIKit.button("RACE AGAIN", true, UIKit.COL_TEAL, 22)
			again.pressed.connect(func() -> void:
				if App.audio != null:
					App.audio.call("sfx", "click")
				App.start_quick_race(setup))
			bottom.add_child(again)
			var change := UIKit.button("CHANGE SETUP", false, UIKit.COL_YELLOW, 22)
			change.pressed.connect(func() -> void:
				if App.audio != null:
					App.audio.call("sfx", "click")
				App.show_screen("quick_setup"))
			bottom.add_child(change)
		var menu := UIKit.button("MAIN MENU", false, UIKit.COL_YELLOW, 22)
		menu.pressed.connect(func() -> void:
			App.show_screen("main_menu"))
		bottom.add_child(menu)


func _fill_events(p: Dictionary, pid: String) -> void:
	if _events_box == null:
		return
	UIKit.clear_children(_events_box)
	var events: Array = p.get("steward_events", [])
	var shown: int = 0
	var player_summary := UIKit.hbox(6)
	_events_box.add_child(player_summary)
	player_summary.add_child(UIKit.chip("YOUR RACE", UIKit.COL_TEAL, 13))
	var my_pen: float = 0.0
	var my_pts: int = 0
	var my_count: int = 0
	for ev_obj in events:
		var ev: Dictionary = ev_obj
		if str(ev.get("car_id", "")) == pid and float(ev.get("penalty_seconds", 0.0)) > 0.0:
			my_pen += float(ev.penalty_seconds)
			my_pts += int(ev.get("penalty_points", 0))
			my_count += 1
	player_summary.add_child(UIKit.label("Penalties: %.0f s  •  %d points  •  %d infringements" % [my_pen, my_pts, my_count], 16, UIKit.COL_TEXT))
	for ev_obj in events:
		var ev: Dictionary = ev_obj
		var kind: String = str(ev.get("kind", "info"))
		var etype: String = str(ev.get("type", ""))
		if kind == "info" or kind == "flag" or kind == "safety_car" or kind == "points":
			continue
		var car_id: String = str(ev.get("car_id", ""))
		if not _show_all_events and car_id != pid:
			continue
		if kind == "warning" and etype == "track_limits" and not _show_all_events and float(ev.get("penalty_seconds", 0.0)) <= 0.0 and my_count == 0:
			continue
		shown += 1
		if shown > 60:
			break
		var col: Color = UIKit.COL_ORANGE
		var tag: String = "PENALTY"
		if kind == "warning":
			col = UIKit.COL_YELLOW
			tag = "WARNING"
		elif kind == "incident":
			col = UIKit.COL_DIM
			tag = "INCIDENT"
		elif kind == "stop_go":
			col = UIKit.COL_RED
			tag = "STOP-GO"
		var h := UIKit.hbox(6)
		_events_box.add_child(h)
		var chip := UIKit.chip(tag, col, 12)
		chip.custom_minimum_size = Vector2(86, 0)
		h.add_child(chip)
		var tl := UIKit.label("L%d %s" % [int(ev.get("lap", 0)) + 1, UIKit.format_time(float(ev.get("time", 0.0)))], 13, UIKit.COL_DIM)
		tl.custom_minimum_size = Vector2(96, 0)
		h.add_child(tl)
		var msg := UIKit.label("%s — %s" % [str(ev.get("car_name", "")), str(ev.get("message", ""))], 14, UIKit.COL_WHITE if car_id == pid else UIKit.COL_TEXT)
		msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		msg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if car_id != pid and not _show_all_events:
			msg.modulate.a = 0.6
		h.add_child(msg)
	if shown == 0:
		_events_box.add_child(UIKit.label("Clean race! No incidents or penalties for your car." if not _show_all_events else "No incidents at all. Very tidy driving from the whole grid!", 17, UIKit.COL_GREEN))
