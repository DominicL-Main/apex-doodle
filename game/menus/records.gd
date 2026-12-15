extends BaseScreen
## Records and stats: best laps, time trials, quick race stats, career history and trophies.


func _build_content() -> void:
	add_header("RECORDS & STATS", "Best laps are saved in user://records.json", "main_menu", "Menu")
	var have_career: bool = App.load_career() and App.career != null
	var row := UIKit.hbox(14)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(row)

	# ---- Left: track records + quick stats
	var left_scroll := UIKit.scroll()
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left_scroll)
	var left := UIKit.vbox(10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.add_child(left)

	var tr_panel := UIKit.panel(UIKit.COL_PANEL, 20, 14)
	left.add_child(tr_panel)
	var tv := UIKit.vbox(8)
	tr_panel.add_child(tv)
	tv.add_child(UIKit.title("TRACK RECORDS", 22, UIKit.COL_YELLOW))
	for tid in App.TRACK_IDS:
		var t: TrackModel = App.get_track(tid)
		var rec: Dictionary = App.records.get("best_laps", {}).get(tid, {})
		var tt: float = float(App.records.get("time_trials", {}).get(tid, 0.0))
		var h := UIKit.hbox(10)
		tv.add_child(h)
		var m := TrackMap.new()
		m.custom_minimum_size = Vector2(96, 64)
		m.set_track(t)
		h.add_child(m)
		var v := UIKit.vbox(2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		v.add_child(UIKit.label(str(t.name), 21, UIKit.COL_WHITE))
		v.add_child(UIKit.label("Race lap: %s   %s" % [UIKit.format_time(float(rec.get("lap", 0.0))), ("by " + str(rec.get("name", "You"))) if rec.has("lap") else "no lap yet"], 16, UIKit.COL_TEAL if rec.has("lap") else UIKit.COL_DIM))
		v.add_child(UIKit.label("Time trial: %s" % (UIKit.format_time(tt) if tt > 0.0 else "not set (unlock Time Trial in the Garage)"), 16, UIKit.COL_PINK if tt > 0.0 else UIKit.COL_DIM))
		tv.add_child(UIKit.divider(Color(0.5, 0.58, 0.9, 0.25), 1))

	var qs_panel := UIKit.panel(UIKit.COL_PANEL, 20, 14)
	left.add_child(qs_panel)
	var qv := UIKit.vbox(6)
	qs_panel.add_child(qv)
	qv.add_child(UIKit.title("QUICK RACE & FREE PLAY", 22, UIKit.COL_ORANGE))
	qv.add_child(_stat("Quick races finished", "%d" % int(App.records.get("quick_races", 0))))
	qv.add_child(_stat("Quick race wins", "%d" % int(App.records.get("wins", 0))))
	qv.add_child(_stat("Quick race podiums", "%d" % int(App.records.get("podiums", 0))))
	qv.add_child(_stat("Top speed reached", "%.0f km/h" % float(App.records.get("top_speed_kmh", 0.0))))
	if have_career:
		var c: CareerState = App.career
		var unlocks: Array[String] = []
		for u in c.free_play_unlocks:
			unlocks.append(str(u))
		qv.add_child(_stat("Free play unlocks", ", ".join(unlocks) if not unlocks.is_empty() else "none yet"))

	# ---- Right: career history & trophies
	var right_scroll := UIKit.scroll()
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right_scroll)
	var right := UIKit.vbox(10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.add_child(right)
	if have_career:
		var c2: CareerState = App.career
		var tr := UIKit.panel(Color(0.2, 0.16, 0.36, 0.94), 20, 14)
		right.add_child(tr)
		var tv2 := UIKit.vbox(6)
		tr.add_child(tv2)
		tv2.add_child(UIKit.title("TROPHY ROOM — %s" % c2.driver_name.to_upper(), 22, UIKit.COL_YELLOW))
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 8)
		tv2.add_child(grid)
		grid.add_child(_trophy("CHAMPIONSHIPS", int(c2.trophies.get("championships", 0)), UIKit.COL_YELLOW))
		grid.add_child(_trophy("RACE WINS", int(c2.trophies.get("wins", 0)), UIKit.COL_TEAL))
		grid.add_child(_trophy("PODIUMS", int(c2.trophies.get("podiums", 0)), UIKit.COL_PINK))
		grid.add_child(_trophy("FASTEST LAPS", int(c2.trophies.get("fastest_laps", 0)), UIKit.COL_ORANGE))
		grid.add_child(_trophy("SEASONS RACED", int(c2.trophies.get("seasons", 0)), UIKit.COL_BLUE))
		grid.add_child(_trophy("CAREER RACES", int(App.records.get("career_races", 0)), UIKit.COL_GREEN))
		var shelf: Array[String] = []
		for it in ["trophy_shelf", "poster_wall", "photo_backdrop", "victory_donuts", "celebration_confetti"]:
			if c2.owned_items.has(it):
				shelf.append(str(CareerEngine.find_item(App.shop_cfg, it).get("name", it)))
		tv2.add_child(UIKit.label("Garage & celebrations: %s" % (", ".join(shelf) if not shelf.is_empty() else "none yet — visit the Garage shop"), 15, UIKit.COL_DIM))
		tv2.add_child(UIKit.label("Driver: %s #%d  •  %s  •  %s" % [c2.driver_name, c2.driver_number, c2.driver_nationality, App.team_base(c2.team_id).get("name", c2.team_id)], 16, UIKit.COL_TEXT))

		var hist := UIKit.panel(UIKit.COL_PANEL, 20, 14)
		right.add_child(hist)
		var hv := UIKit.vbox(6)
		hist.add_child(hv)
		hv.add_child(UIKit.title("CAREER HISTORY", 22, UIKit.COL_TEAL))
		if c2.history.is_empty():
			hv.add_child(UIKit.label("No completed seasons yet. Season %d is in progress." % c2.season_number, 17, UIKit.COL_DIM))
		for h_obj in c2.history:
			var h: Dictionary = h_obj
			var line := UIKit.hbox(10)
			hv.add_child(line)
			line.add_child(UIKit.chip("S%d" % int(h.season), UIKit.COL_TEAL, 14))
			line.add_child(UIKit.label("%s — P%d, %d pts, %d wins  •  score %.1f  •  champion: %s" % [str(h.team_name), int(h.position), int(h.points), int(h.wins), float(h.score), str(h.champion)], 16, UIKit.COL_TEXT))
	else:
		var none := UIKit.panel(UIKit.COL_PANEL, 20, 16)
		right.add_child(none)
		var nv := UIKit.vbox(8)
		none.add_child(nv)
		nv.add_child(UIKit.title("NO CAREER YET", 24, UIKit.COL_YELLOW))
		nv.add_child(UIKit.label("Start a career from the main menu to build history, win trophies and unlock garage items.", 18, UIKit.COL_TEXT))


func _stat(key: String, value: String) -> HBoxContainer:
	var h := UIKit.hbox(8)
	var k := UIKit.label(key, 17, UIKit.COL_DIM)
	k.custom_minimum_size = Vector2(210, 0)
	h.add_child(k)
	h.add_child(UIKit.label(value, 19, UIKit.COL_WHITE))
	return h


func _trophy(title_text: String, value: int, color: Color) -> PanelContainer:
	var p := UIKit.panel(Color(color.r * 0.2, color.g * 0.2, color.b * 0.2 + 0.12, 0.9), 16, 10)
	p.custom_minimum_size = Vector2(0, 86)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := UIKit.vbox(0)
	p.add_child(v)
	v.add_child(UIKit.label(title_text, 13, color, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UIKit.label("%d" % value, 34, UIKit.COL_WHITE, HORIZONTAL_ALIGNMENT_CENTER))
	return p
