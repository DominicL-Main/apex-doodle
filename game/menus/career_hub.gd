extends BaseScreen
## Career hub: season status, next race, sponsor challenge and shortcuts.


func _build_content() -> void:
	if not App.load_career() or App.career == null:
		App.show_screen("main_menu")
		return
	var c: CareerState = App.career
	var team: Dictionary = App.team_base(c.team_id)
	add_header("CAREER — %s" % str(team.get("name", c.team_id)).to_upper(), "Season %d  •  %s" % [c.season_number, str(c.contract.get("objective", ""))], "main_menu", "Menu")
	header_right.add_child(make_credits_chip("CREDITS: %d" % c.credits))
	var gear_btn := UIKit.small_button("Garage & Shop", UIKit.COL_PINK, 17)
	gear_btn.pressed.connect(func() -> void:
		if App.audio != null:
			App.audio.call("sfx", "click")
		App.show_screen("garage"))
	header_right.add_child(gear_btn)
	var stand_btn := UIKit.small_button("Standings", UIKit.COL_TEAL, 17)
	stand_btn.pressed.connect(func() -> void:
		if App.audio != null:
			App.audio.call("sfx", "click")
		App.show_screen("standings"))
	header_right.add_child(stand_btn)
	var set_btn := UIKit.small_button("Settings", UIKit.COL_PANEL_LIGHT, 17)
	set_btn.pressed.connect(func() -> void:
		App.show_screen("settings"))
	header_right.add_child(set_btn)

	var row := UIKit.hbox(16)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(row)

	# ---- Left: driver / team card
	var tcol := UIKit.hex_color(str(team.get("primary_color", "#ffb000")))
	var left := UIKit.panel(Color(tcol.r * 0.22, tcol.g * 0.22, tcol.b * 0.22 + 0.1, 0.95), 24, 18)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 0.85
	row.add_child(left)
	var lv := UIKit.vbox(8)
	left.add_child(lv)
	lv.add_child(UIKit.chip("SEASON %d  •  ROUND %d / %d" % [c.season_number, mini(c.round_index + 1, c.races_count), c.races_count], tcol, 15))
	lv.add_child(UIKit.title("%s  #%d" % [c.driver_name, c.driver_number], 38, UIKit.COL_WHITE))
	lv.add_child(UIKit.label("%s  •  %s" % [c.driver_nationality, str(team.get("name", c.team_id))], 19, UIKit.COL_TEXT))
	lv.add_child(UIKit.divider())
	var mate: Dictionary = CareerEngine.teammate(c)
	var pos: int = CareerEngine.player_position(c)
	var pts: int = _player_points(c)
	var mate_pts: int = _mate_points(c, str(mate.get("id", "")))
	lv.add_child(_stat("Championship position", "P%d of 12" % pos))
	lv.add_child(_stat("Points", "%d" % pts))
	lv.add_child(_stat("Teammate", "%s — %d pts" % [str(mate.get("name", "—")), mate_pts]))
	lv.add_child(_stat("Team car rating", "%.1f  (rank %d)" % [CareerEngine.team_rating(c, c.team_id), CareerEngine.team_rank(c, App.teams_cfg, c.team_id)]))
	lv.add_child(UIKit.divider())
	lv.add_child(UIKit.label("CONTRACT", 15, UIKit.COL_DIM))
	lv.add_child(_stat("Salary", "%d credits / season" % int(c.contract.get("salary", 0))))
	lv.add_child(_stat("Seasons left", "%d" % int(c.contract.get("seasons_left", 0))))
	lv.add_child(_stat("Objective", str(c.contract.get("objective", ""))))
	lv.add_child(_stat("Licence points", "%d  (clean racing keeps top teams interested)" % c.license_points))
	lv.add_child(UIKit.spacer(false, true))
	var recent := UIKit.label(_recent_form(c), 15, UIKit.COL_DIM)
	recent.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lv.add_child(recent)

	# ---- Right: next race or season review
	var right := UIKit.vbox(12)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.15
	row.add_child(right)

	if c.season_done:
		var done := UIKit.panel(UIKit.COL_PANEL, 24, 20)
		done.size_flags_vertical = Control.SIZE_EXPAND_FILL
		right.add_child(done)
		var dv := UIKit.vbox(10)
		done.add_child(dv)
		dv.add_child(UIKit.title("SEASON %d COMPLETE!" % c.season_number, 34, UIKit.COL_YELLOW))
		dv.add_child(UIKit.label("Final position: P%d  •  %d points" % [pos, pts], 23, UIKit.COL_TEXT))
		dv.add_child(UIKit.label("Contract offers are waiting. Review the season and sign your next deal.", 19, UIKit.COL_DIM))
		dv.add_child(UIKit.spacer(false, true))
		var review := UIKit.button("SEASON REVIEW & CONTRACT OFFERS  »", true, UIKit.COL_PINK, 26)
		review.custom_minimum_size = Vector2(0, 62)
		review.pressed.connect(func() -> void:
			if App.audio != null:
				App.audio.call("sfx", "click")
			App.show_screen("season_review"))
		dv.add_child(review)
		return

	var nr: Dictionary = CareerEngine.next_race(c)
	var nr_panel := UIKit.panel(UIKit.COL_PANEL, 24, 18)
	nr_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(nr_panel)
	var nv := UIKit.vbox(8)
	nr_panel.add_child(nv)
	nv.add_child(UIKit.label("NEXT RACE  •  ROUND %d OF %d" % [c.round_index + 1, c.races_count], 15, UIKit.COL_DIM))
	nv.add_child(UIKit.title(str(nr.get("name", "Race")).to_upper(), 36, UIKit.COL_YELLOW))
	var track_row := UIKit.hbox(12)
	nv.add_child(track_row)
	var map := TrackMap.new()
	map.custom_minimum_size = Vector2(170, 120)
	map.set_track(App.get_track(str(nr.get("track_id", "sunny_side"))))
	track_row.add_child(map)
	var tv := UIKit.vbox(4)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track_row.add_child(tv)
	var t: TrackModel = App.get_track(str(nr.get("track_id", "sunny_side")))
	tv.add_child(UIKit.label(str(t.description), 16, UIKit.COL_DIM))
	tv.add_child(UIKit.label("Length %d m  •  %d laps  •  grid 12" % [int(t.length), int(App.career_cfg.get("season", {}).get("laps", 3))], 16, UIKit.COL_TEXT))
	var sc: Dictionary = c.sponsor_challenge
	if not sc.is_empty():
		var srow := UIKit.hbox(8)
		srow.add_child(UIKit.chip("SPONSOR CHALLENGE", UIKit.COL_PINK, 14))
		srow.add_child(UIKit.label("%s  (+%d credits)" % [str(sc.get("description", "")), int(sc.get("reward", 0))], 17, UIKit.COL_YELLOW))
		tv.add_child(srow)
	if c.pending_grid_drop > 0:
		tv.add_child(UIKit.chip("GRID PENALTY: -%d places (repeat offender)" % c.pending_grid_drop, UIKit.COL_RED, 14))
	if bool(c.prep_flags.get("test_day", false)) or bool(c.prep_flags.get("extra_tyres", false)):
		var prep_txt: Array[String] = []
		if bool(c.prep_flags.get("test_day", false)):
			prep_txt.append("Test Day (+qualifying pace)")
		if bool(c.prep_flags.get("extra_tyres", false)):
			prep_txt.append("Extra tyre set")
		tv.add_child(UIKit.chip("PREP: " + "  •  ".join(prep_txt), UIKit.COL_TEAL, 14))
	nv.add_child(UIKit.divider())
	var button_row := UIKit.hbox(12)
	nv.add_child(button_row)
	var go := UIKit.button("RACE WEEKEND  »", true, UIKit.COL_TEAL, 28)
	go.custom_minimum_size = Vector2(0, 64)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.pressed.connect(func() -> void:
		if App.audio != null:
			App.audio.call("sfx", "click")
		App.show_screen("race_weekend"))
	button_row.add_child(go)
	nv.add_child(UIKit.label("Pick your starting tyres, check qualifying and the grid, then go racing.", 15, UIKit.COL_DIM))


func _stat(key: String, value: String) -> HBoxContainer:
	var h := UIKit.hbox(6)
	var k := UIKit.label(key, 16, UIKit.COL_DIM)
	k.custom_minimum_size = Vector2(150, 0)
	h.add_child(k)
	h.add_child(UIKit.label(value, 18, UIKit.COL_WHITE))
	return h


func _player_points(c: CareerState) -> int:
	for e in c.standings:
		if bool(e.get("is_player", false)):
			return int(e.get("points", 0))
	return 0


func _mate_points(c: CareerState, mate_id: String) -> int:
	for e in c.standings:
		if str(e.get("driver_id", "")) == mate_id:
			return int(e.get("points", 0))
	return 0


func _recent_form(c: CareerState) -> String:
	if c.results.is_empty():
		return "No races yet this season. Go get some points!"
	var parts: Array[String] = []
	var start: int = maxi(0, c.results.size() - 4)
	for i in range(start, c.results.size()):
		var r: Dictionary = c.results[i]
		parts.append("R%d P%d" % [int(r.round), int(r.position)])
	return "RECENT FORM:  " + "  •  ".join(parts)
