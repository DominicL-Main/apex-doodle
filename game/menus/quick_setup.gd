extends BaseScreen
## Quick Race setup: track, laps, difficulty, tyre start, team, free-play options.

var _setup: Dictionary = {}
var _track_cards: Dictionary = {}
var _team_buttons: Dictionary = {}
var _laps_label: Label
var _tyre_desc: Label
var _team_info: VBoxContainer
var _mode_buttons: Dictionary = {}
var _start_btn: Button
var _opts_box: VBoxContainer


func _build_content() -> void:
	add_header("QUICK RACE", "Pick a track, a car and a set of tyres. No career needed.", "main_menu", "Menu")
	_setup = App.quick_defaults()
	header_right.add_child(make_credits_chip("CAREER CREDITS: %d" % (App.career.credits if App.career != null else 0)))

	var row := UIKit.hbox(18)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(row)

	# ---- Left: track cards
	var left := UIKit.vbox(10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.12
	row.add_child(left)
	left.add_child(UIKit.label("CHOOSE A TRACK", 17, UIKit.COL_DIM))
	for i in App.TRACK_IDS.size():
		left.add_child(_track_card(str(App.TRACK_IDS[i]), i))

	# ---- Right: options panel
	var right := UIKit.vbox(10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	_opts_box = UIKit.vbox(10)
	right.add_child(_opts_box)

	# Team selection
	var team_panel := UIKit.panel(UIKit.COL_PANEL, 20, 14)
	_opts_box.add_child(team_panel)
	var tv := UIKit.vbox(8)
	team_panel.add_child(tv)
	tv.add_child(UIKit.label("YOUR CAR (QUICK RACE)", 15, UIKit.COL_DIM))
	var team_row := UIKit.hbox(6)
	tv.add_child(team_row)
	for t_obj in App.teams_cfg.get("teams", []):
		var t: Dictionary = t_obj
		var tid: String = str(t.id)
		var col := UIKit.hex_color(str(t.primary_color))
		var b := UIKit.small_button(str(t.get("short", tid)), col, 17)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = "%s (rating %.0f)" % [str(t.name), float(t.car_rating)]
		b.pressed.connect(func() -> void:
			_setup["team_id"] = tid
			_refresh())
		_team_buttons[tid] = b
		team_row.add_child(b)
	_team_info = UIKit.vbox(2)
	tv.add_child(_team_info)

	# Laps + difficulty + compound in two mini columns
	var cols := UIKit.hbox(12)
	_opts_box.add_child(cols)

	var c1 := UIKit.vbox(8)
	c1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(c1)
	c1.add_child(UIKit.label("RACE LAPS", 15, UIKit.COL_DIM))
	var lap_row := UIKit.hbox(8)
	c1.add_child(lap_row)
	var l_minus := UIKit.small_button("-", UIKit.COL_PANEL_LIGHT, 24)
	l_minus.custom_minimum_size = Vector2(48, 44)
	l_minus.pressed.connect(func() -> void:
		_setup["laps"] = maxi(1, int(_setup.laps) - 1)
		_refresh())
	lap_row.add_child(l_minus)
	_laps_label = UIKit.title("3", 30, UIKit.COL_YELLOW)
	_laps_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_laps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lap_row.add_child(_laps_label)
	var l_plus := UIKit.small_button("+", UIKit.COL_PANEL_LIGHT, 24)
	l_plus.custom_minimum_size = Vector2(48, 44)
	l_plus.pressed.connect(func() -> void:
		var max_laps: int = 10 if App.free_play_unlocked("long_races") else 5
		_setup["laps"] = mini(max_laps, int(_setup.laps) + 1)
		_refresh())
	lap_row.add_child(l_plus)
	c1.add_child(UIKit.label("3 laps: one pit stop. Up to 5 laps (10 with Long Race unlock).", 13, UIKit.COL_DIM))

	c1.add_child(UIKit.label("DIFFICULTY", 15, UIKit.COL_DIM))
	c1.add_child(_seg(["rookie", "pro", "legend"], ["Rookie", "Pro", "Legend"], "difficulty"))

	var c2 := UIKit.vbox(8)
	c2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(c2)
	c2.add_child(UIKit.label("MODE", 15, UIKit.COL_DIM))
	c2.add_child(_seg(["race", "time_trial"], ["Race", "Time Trial"], "mode"))
	_tyre_desc = UIKit.label("", 13, UIKit.COL_DIM)
	_tyre_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c2.add_child(UIKit.label("STARTING TYRES", 15, UIKit.COL_DIM))
	c2.add_child(_seg(["soft", "medium", "hard"], ["Soft", "Medium", "Hard"], "compound"))
	c2.add_child(_tyre_desc)

	# Strictness
	var strict_panel := UIKit.panel(UIKit.COL_PANEL, 20, 12)
	_opts_box.add_child(strict_panel)
	var sv := UIKit.vbox(6)
	strict_panel.add_child(sv)
	var sr := UIKit.hbox(8)
	sv.add_child(sr)
	sr.add_child(UIKit.label("STEWARD STRICTNESS", 15, UIKit.COL_DIM))
	sr.add_child(UIKit.spacer(true))
	var strict_holder := UIKit.hbox(6)
	sv.add_child(strict_holder)
	var names := ["Relaxed", "Standard", "Strict"]
	var ids := ["relaxed", "standard", "strict"]
	for i in 3:
		var sid: String = ids[i]
		var b := UIKit.small_button(names[i], UIKit.COL_PANEL_LIGHT, 17)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			_setup["strictness"] = sid
			_refresh())
		_team_buttons["strict_" + sid] = b
		strict_holder.add_child(b)

	# Free play options
	var fp_panel := UIKit.panel(UIKit.COL_PANEL, 20, 12)
	_opts_box.add_child(fp_panel)
	var fv := UIKit.vbox(6)
	fp_panel.add_child(fv)
	fv.add_child(UIKit.label("FREE PLAY OPTIONS (unlock in the Garage)", 15, UIKit.COL_DIM))
	var frow := UIKit.hbox(8)
	fv.add_child(frow)
	frow.add_child(_toggle_button("night", "Night Race"))
	frow.add_child(_toggle_button("classic_car", "Classic Car"))

	# ---- Bottom: start button
	var bottom := UIKit.hbox(14)
	content.add_child(bottom)
	bottom.add_child(UIKit.label("Tip: start on Soft tyres for a quick launch, then pit for Mediums or Hards.", 16, UIKit.COL_DIM))
	bottom.add_child(UIKit.spacer(true))
	_start_btn = UIKit.button("START RACE  »", true, UIKit.COL_TEAL, 28)
	_start_btn.custom_minimum_size = Vector2(300, 62)
	_start_btn.pressed.connect(_on_start)
	bottom.add_child(_start_btn)
	_refresh()


func _track_card(track_id: String, index: int) -> PanelContainer:
	var t: TrackModel = App.get_track(track_id)
	var card := UIKit.panel(UIKit.COL_PANEL, 20, 10)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var h := UIKit.hbox(12)
	card.add_child(h)
	var map := TrackMap.new()
	map.custom_minimum_size = Vector2(150, 108)
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map.set_track(t)
	h.add_child(map)
	var v := UIKit.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(UIKit.title(str(t.name), 24, UIKit.COL_WHITE))
	v.add_child(UIKit.label(str(t.description), 15, UIKit.COL_DIM))
	var meta := UIKit.hbox(8)
	v.add_child(meta)
	meta.add_child(UIKit.chip("LEN %d m" % int(t.length), UIKit.COL_TEAL, 13))
	meta.add_child(UIKit.chip("MIN RADIUS %d m" % int(t.min_corner_radius), UIKit.COL_ORANGE, 13))
	meta.add_child(UIKit.chip("%s" % str(t.difficulty).to_upper(), UIKit.COL_PINK, 13))
	var btn := UIKit.small_button("SELECT", UIKit.COL_PANEL_LIGHT, 16)
	btn.custom_minimum_size = Vector2(92, 40)
	btn.pressed.connect(func() -> void:
		_setup["track_id"] = track_id
		_refresh())
	v.add_child(btn)
	var pick := func(_event: InputEvent) -> void:
		if _event is InputEventMouseButton and _event.pressed and _event.button_index == MOUSE_BUTTON_LEFT:
			_setup["track_id"] = track_id
			_refresh()
	card.gui_input.connect(pick)
	_track_cards[track_id] = {"card": card, "map": map, "index": index, "btn": btn}
	return card


func _toggle_button(key: String, label_text: String) -> Button:
	var b := UIKit.small_button(label_text, UIKit.COL_PANEL_LIGHT, 16)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func() -> void:
		var unlock: String = "night_race" if key == "night" else "classic_car"
		if not App.free_play_unlocked(unlock):
			App.toast("Unlock %s in the Garage > Free Play" % label_text)
			return
		_setup[key] = not bool(_setup.get(key, false))
		_refresh())
	b.set_meta("key", key)
	_team_buttons["opt_" + key] = b
	return b


func _seg(ids: Array, names: Array, key: String) -> HBoxContainer:
	var h := UIKit.hbox(6)
	for i in ids.size():
		var val: String = str(ids[i])
		var b := UIKit.small_button(str(names[i]), UIKit.COL_PANEL_LIGHT, 17)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			if key == "mode" and val == "time_trial" and not App.free_play_unlocked("time_trial"):
				App.toast("Unlock Time Trial in the Garage > Free Play")
				return
			_setup[key] = val
			_refresh())
		_team_buttons[key + "_" + val] = b
		h.add_child(b)
	return h


func _style_toggle(b: Button, active: bool, locked: bool = false, accent: Color = UIKit.COL_YELLOW) -> void:
	var base: Color = accent if active else UIKit.COL_PANEL_LIGHT
	if locked:
		base = Color(0.24, 0.27, 0.42, 0.75)
	b.add_theme_stylebox_override("normal", UIKit._box(base, UIKit.COL_DARK if active else Color(0.5, 0.58, 0.9, 0.5), 12, 3, 6))
	var txt: Color = UIKit.COL_DARK if active else UIKit.COL_TEXT
	if locked:
		txt = Color(0.62, 0.66, 0.8)
	b.add_theme_color_override("font_color", txt)
	b.add_theme_color_override("font_hover_color", txt)
	b.add_theme_color_override("font_pressed_color", txt)
	b.add_theme_color_override("font_focus_color", txt)


func _refresh() -> void:
	if _setup.is_empty():
		return
	var tid: String = str(_setup.track_id)
	for id_obj in _track_cards.keys():
		var id: String = str(id_obj)
		var info: Dictionary = _track_cards[id]
		var card: PanelContainer = info.card
		var sel: bool = id == tid
		card.add_theme_stylebox_override("panel", UIKit._box(Color(0.14, 0.18, 0.4, 0.96) if sel else UIKit.COL_PANEL, UIKit.COL_YELLOW if sel else Color(0.5, 0.58, 0.9, 0.45), 20, 4 if sel else 2, 10))
		var btn: Button = info.btn
		btn.text = "SELECTED" if sel else "SELECT"
		btn.disabled = sel
		var map: TrackMap = info.map
		map.line_color = UIKit.COL_YELLOW if sel else UIKit.COL_WHITE
		map.queue_redraw()
	# Teams
	for t_obj in App.teams_cfg.get("teams", []):
		var t: Dictionary = t_obj
		var team_id: String = str(t.id)
		var b: Button = _team_buttons[team_id]
		_style_toggle(b, team_id == str(_setup.team_id), false, UIKit.hex_color(str(t.primary_color)))
	var team: Dictionary = App.team_base(str(_setup.team_id))
	UIKit.clear_children(_team_info)
	_team_info.add_child(UIKit.label("%s  •  rating %.0f  •  %s" % [str(team.get("name", "")), float(team.get("car_rating", 0)), str(team.get("objective", ""))], 16, UIKit.COL_TEXT))
	_team_info.add_child(UIKit.label("Top speed %.0f km/h  •  grip %.2f  •  launch %.1f m/s2" % [float(team.get("car", {}).get("top_speed_kmh", 0)), float(team.get("car", {}).get("grip", 0)), float(team.get("car", {}).get("launch_accel", 0))], 14, UIKit.COL_DIM))
	# Laps
	_laps_label.text = "%d" % int(_setup.laps)
	# Segments
	for key in ["difficulty", "compound", "mode"]:
		for val_obj in ["rookie", "pro", "legend", "soft", "medium", "hard", "race", "time_trial"]:
			var k: String = key + "_" + str(val_obj)
			if _team_buttons.has(k):
				var b2: Button = _team_buttons[k]
				var accent: Color = UIKit.COL_YELLOW
				if key == "compound":
					var comp: Dictionary = App.tyres_cfg.get("compounds", {}).get(str(val_obj), {})
					accent = UIKit.hex_color(str(comp.get("color", "#ffffff")))
				var locked: bool = key == "mode" and str(val_obj) == "time_trial" and not App.free_play_unlocked("time_trial")
				_style_toggle(b2, str(_setup[key]) == str(val_obj), locked, accent)
	var comp_now: Dictionary = App.tyres_cfg.get("compounds", {}).get(str(_setup.compound), {})
	_tyre_desc.text = "%s: grip x%.2f, wear x%.2f. Pit stops fit a different compound." % [str(comp_now.get("name", "")), float(comp_now.get("grip_mult", 1.0)), float(comp_now.get("wear_rate", 1.0))]
	# Strictness
	for sid in ["relaxed", "standard", "strict"]:
		var sb: Button = _team_buttons["strict_" + sid]
		_style_toggle(sb, str(_setup.strictness) == sid, false, UIKit.COL_TEAL)
	# Free play toggles
	for key2 in ["night", "classic_car"]:
		var ob: Button = _team_buttons["opt_" + key2]
		var unlock: String = "night_race" if key2 == "night" else "classic_car"
		var unlocked: bool = App.free_play_unlocked(unlock)
		var active: bool = bool(_setup.get(key2, false)) and unlocked
		_style_toggle(ob, active, not unlocked, UIKit.COL_PINK)
		var base_name: String = "Night Race" if key2 == "night" else "Classic Car"
		ob.text = ("%s: ON" % base_name) if active else (base_name if unlocked else "%s (locked)" % base_name)
	# Start button text
	var track: TrackModel = App.get_track(tid)
	if str(_setup.mode) == "time_trial":
		_start_btn.text = "START TIME TRIAL  »"
	else:
		_start_btn.text = "START RACE  »"


func _on_start() -> void:
	if App.audio != null:
		App.audio.call("sfx", "click")
	App.start_quick_race(_setup)
