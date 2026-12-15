extends BaseScreen
## Main menu: title, mode buttons, career summary and footer hints.


func _build_content() -> void:
	var row := UIKit.hbox(28)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(row)

	# ---- Left: logo + buttons
	var left := UIKit.vbox(14)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.05
	row.add_child(left)
	var logo := UIKit.vbox(0)
	left.add_child(logo)
	var t1 := UIKit.title("APEX DOODLE", 78, UIKit.COL_YELLOW)
	t1.add_theme_constant_override("outline_size", 16)
	logo.add_child(t1)
	var tag := UIKit.label("CARTOON F1 RACING  •  TWO THUMBS  •  VIRTUAL STEWARDS", 18, UIKit.COL_WHITE)
	logo.add_child(tag)
	left.add_child(UIKit.spacer(false, false, 0, 6))

	var has_save: bool = App.has_career()
	var b_quick := UIKit.button("QUICK RACE  »", true, UIKit.COL_YELLOW, 27)
	b_quick.pressed.connect(func() -> void:
		if App.audio != null:
			App.audio.call("sfx", "click")
		App.show_screen("quick_setup"))
	left.add_child(b_quick)

	var career_text: String = "CAREER  »" if not has_save else "CAREER  —  CONTINUE  »"
	var b_career := UIKit.button(career_text, true, UIKit.COL_TEAL, 27)
	b_career.pressed.connect(func() -> void:
		if App.audio != null:
			App.audio.call("sfx", "click")
		if App.load_career():
			App.show_screen("career_hub")
		else:
			App.show_screen("driver_create"))
	left.add_child(b_career)

	var row2 := UIKit.hbox(14)
	left.add_child(row2)
	var b_garage := UIKit.button("GARAGE & SHOP", false, UIKit.COL_YELLOW, 21)
	b_garage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_garage.pressed.connect(func() -> void:
		if App.audio != null:
			App.audio.call("sfx", "click")
		if App.load_career():
			App.show_screen("garage")
		else:
			App.toast("Start a career first to open the garage"))
	row2.add_child(b_garage)
	var b_records := UIKit.button("RECORDS", false, UIKit.COL_YELLOW, 21)
	b_records.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_records.pressed.connect(func() -> void:
		if App.audio != null:
			App.audio.call("sfx", "click")
		App.show_screen("records"))
	row2.add_child(b_records)
	var b_settings := UIKit.button("SETTINGS", false, UIKit.COL_YELLOW, 21)
	b_settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_settings.pressed.connect(func() -> void:
		if App.audio != null:
			App.audio.call("sfx", "click")
		App.show_screen("settings"))
	row2.add_child(b_settings)
	left.add_child(UIKit.spacer(false, true))

	# ---- Right: info card
	var right := UIKit.vbox(12)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	right.add_child(UIKit.spacer(false, false, 0, 54))

	var card := UIKit.panel(Color(0.08, 0.1, 0.26, 0.88), 26, 20)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(card)
	var cv := UIKit.vbox(10)
	card.add_child(cv)
	cv.add_child(UIKit.title("PADDOCK NEWS", 26, UIKit.COL_ORANGE))
	cv.add_child(UIKit.divider())
	if has_save:
		App.load_career()
		if App.career != null:
			var c: CareerState = App.career
			var team: Dictionary = App.team_base(c.team_id)
			cv.add_child(_info_line("Driver", "%s  #%d" % [c.driver_name, c.driver_number]))
			cv.add_child(_info_line("Team", "%s  (P%d in the standings)" % [str(team.get("name", c.team_id)), CareerEngine.team_rank(c, App.teams_cfg, c.team_id)]))
			cv.add_child(_info_line("Season", "%d  •  Round %d of %d" % [c.season_number, mini(c.round_index + 1, c.races_count) if not c.season_done else c.races_count, c.races_count]))
			cv.add_child(_info_line("Championship", "P%d  •  %d pts" % [CareerEngine.player_position(c), _player_points(c)]))
			cv.add_child(_info_line("Credits", "%d" % c.credits))
			if c.season_done:
				cv.add_child(UIKit.chip("SEASON REVIEW & CONTRACT OFFERS READY", UIKit.COL_PINK, 16))
			else:
				var nr: Dictionary = CareerEngine.next_race(c)
				if not nr.is_empty():
					cv.add_child(UIKit.chip("NEXT: %s  •  %s" % [str(nr.name).to_upper(), App.track_name(str(nr.track_id)).to_upper()], UIKit.COL_TEAL, 16))
	else:
		cv.add_child(UIKit.label("No career yet. Create your driver, join the slowest team on the grid and race your way to the top!", 20, UIKit.COL_TEXT))
		cv.add_child(UIKit.spacer(false, false, 0, 4))
		cv.add_child(_bullet("3 hand-built tracks with elevation and pit lanes"))
		cv.add_child(UIKit.spacer(false, false, 0, 2))
		cv.add_child(_bullet("12-car grids, tyre wear, pit stops and safety cars"))
		cv.add_child(_bullet("Virtual stewards: track limits, collisions, false starts"))
		cv.add_child(_bullet("Seasons, contracts, shop, upgrades and trophies"))
	cv.add_child(UIKit.spacer(false, true))
	cv.add_child(UIKit.label("v%s  •  Godot %s  •  All names, teams and art are original." % [str(ProjectSettings.get_setting("application/config/version", "1.0.0")), "4.7"], 14, UIKit.COL_DIM))

	# Footer hint
	var hint := UIKit.label("Touch: left thumb steers  •  right thumb throttle + brake  •  Desktop: WASD / arrows + Space (ERS)  •  C camera  •  Esc pause", 15, UIKit.COL_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	content.add_child(hint)


func _info_line(key: String, value: String) -> HBoxContainer:
	var h := UIKit.hbox(8)
	var k := UIKit.label(key.to_upper(), 15, UIKit.COL_DIM)
	k.custom_minimum_size = Vector2(150, 0)
	h.add_child(k)
	h.add_child(UIKit.label(value, 21, UIKit.COL_WHITE))
	return h


func _bullet(text: String) -> Label:
			return UIKit.label("  -  " + text, 18, UIKit.COL_TEXT)


func _player_points(c: CareerState) -> int:
	for e in c.standings:
		if bool(e.get("is_player", false)):
			return int(e.get("points", 0))
	return 0
