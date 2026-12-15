extends BaseScreen
## Career race weekend: qualifying result, grid, tyre choice, then start the race.

var _compound: String = "medium"
var _difficulty: String = ""
var _preview: Dictionary = {}
var _comp_buttons: Dictionary = {}
var _diff_buttons: Dictionary = {}
var _tyre_info: Label
var _grid_box: VBoxContainer
var _qual_box: VBoxContainer
var _start_btn: Button
var _ai_compounds_note: Label


func _build_content() -> void:
	if not App.load_career() or App.career == null:
		App.show_screen("main_menu")
		return
	var c: CareerState = App.career
	var nr: Dictionary = CareerEngine.next_race(c)
	_difficulty = str(App.settings.get("difficulty", "pro"))
	add_header("RACE WEEKEND — %s" % str(nr.get("name", "")).to_upper(), "%s  •  Round %d of %d  •  %d laps" % [App.track_name(str(nr.get("track_id", "sunny_side"))), c.round_index + 1, c.races_count, int(App.career_cfg.get("season", {}).get("laps", 3))], "career_hub", "Career")
	header_right.add_child(make_credits_chip("CREDITS: %d" % c.credits))

	var row := UIKit.hbox(14)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(row)

	# ---- Left: qualifying + grid
	var left := UIKit.vbox(8)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.05
	row.add_child(left)
	var qh := UIKit.hbox(8)
	left.add_child(qh)
	qh.add_child(UIKit.label("QUALIFYING RESULT AND GRID", 16, UIKit.COL_DIM))
	qh.add_child(UIKit.spacer(true))
	qh.add_child(UIKit.chip("GRID DROP: -%d" % c.pending_grid_drop, UIKit.COL_RED, 13) if c.pending_grid_drop > 0 else UIKit.chip("NO GRID PENALTY", UIKit.COL_TEAL, 13))
	var qpanel := UIKit.panel(UIKit.COL_PANEL, 20, 10)
	qpanel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(qpanel)
	_qual_box = UIKit.vbox(1)
	qpanel.add_child(_qual_box)

	# ---- Right: tyres + difficulty + start
	var right := UIKit.vbox(10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	var tpanel := UIKit.panel(UIKit.COL_PANEL, 20, 14)
	right.add_child(tpanel)
	var tv := UIKit.vbox(8)
	tpanel.add_child(tv)
	tv.add_child(UIKit.label("STARTING TYRES", 15, UIKit.COL_DIM))
	var crow := UIKit.hbox(8)
	tv.add_child(crow)
	for cid in ["soft", "medium", "hard"]:
		var comp: Dictionary = App.tyres_cfg.get("compounds", {}).get(cid, {})
		var ccol := UIKit.hex_color(str(comp.get("color", "#ffffff")))
		var b := UIKit.small_button("%s  (%s)" % [str(comp.get("name", cid)), str(comp.get("short", ""))], ccol, 18)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 48)
		var cid2: String = cid
		b.pressed.connect(func() -> void:
			_compound = cid2
			if App.audio != null:
				App.audio.call("sfx", "click")
			_refresh())
		_comp_buttons[cid] = b
		crow.add_child(b)
	_tyre_info = UIKit.label("", 15, UIKit.COL_TEXT)
	_tyre_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tv.add_child(_tyre_info)
	tv.add_child(UIKit.label("Races of 3+ laps need two different compounds: plan one pit stop. The pit lane speed limiter is automatic.", 14, UIKit.COL_DIM))

	var dpanel := UIKit.panel(UIKit.COL_PANEL, 20, 12)
	right.add_child(dpanel)
	var dv := UIKit.vbox(6)
	dpanel.add_child(dv)
	var dh := UIKit.hbox(8)
	dv.add_child(dh)
	dh.add_child(UIKit.label("AI DIFFICULTY", 15, UIKit.COL_DIM))
	dh.add_child(UIKit.spacer(true))
	dh.add_child(UIKit.chip("STEWARDS: %s" % str(App.settings.get("rules_strictness", "standard")).to_upper(), UIKit.COL_ORANGE, 13))
	var drow := UIKit.hbox(6)
	dv.add_child(drow)
	for did in [["rookie", "Rookie"], ["pro", "Pro"], ["legend", "Legend"]]:
		var bid: String = str(did[0])
		var db := UIKit.small_button(str(did[1]), UIKit.COL_PANEL_LIGHT, 17)
		db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		db.pressed.connect(func() -> void:
			_difficulty = bid
			App.update_setting("difficulty", bid)
			_refresh())
		_diff_buttons[bid] = db
		drow.add_child(db)

	var hint := UIKit.panel(Color(0.1, 0.14, 0.3, 0.9), 18, 12)
	right.add_child(hint)
	var hh := UIKit.hbox(10)
	hint.add_child(hh)
	var m := TrackMap.new()
	m.custom_minimum_size = Vector2(130, 88)
	m.set_track(App.get_track(str(nr.get("track_id", "sunny_side"))))
	hh.add_child(m)
	var htxt := UIKit.vbox(2)
	htxt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hh.add_child(htxt)
	htxt.add_child(UIKit.label("SPONSOR CHALLENGE", 13, UIKit.COL_DIM))
	var sc: Dictionary = c.sponsor_challenge
	htxt.add_child(UIKit.label("%s  (+%d credits)" % [str(sc.get("description", "None")), int(sc.get("reward", 0))], 17, UIKit.COL_YELLOW))
	if c.pending_grid_drop > 0:
		htxt.add_child(UIKit.label("Repeat offender: you drop %d places on the grid." % c.pending_grid_drop, 14, UIKit.COL_RED))

	right.add_child(UIKit.spacer(false, true))
	_start_btn = UIKit.button("GO TO QUALIFYING & RACE  »", true, UIKit.COL_TEAL, 26)
	_start_btn.custom_minimum_size = Vector2(0, 64)
	_start_btn.pressed.connect(_on_start)
	right.add_child(_start_btn)
	_refresh()


func _refresh() -> void:
	_preview = App.preview_career_weekend(_compound, _difficulty)
	if _preview.is_empty():
		return
	for cid_obj in _comp_buttons.keys():
		var cid: String = str(cid_obj)
		var b: Button = _comp_buttons[cid]
		var comp: Dictionary = App.tyres_cfg.get("compounds", {}).get(cid, {})
		var ccol := UIKit.hex_color(str(comp.get("color", "#ffffff")))
		_style_toggle(b, cid == _compound, ccol)
	for did_obj in _diff_buttons.keys():
		var did: String = str(did_obj)
		_style_toggle(_diff_buttons[did], did == _difficulty, UIKit.COL_YELLOW)
	var comp_now: Dictionary = App.tyres_cfg.get("compounds", {}).get(_compound, {})
	_tyre_info.text = "%s: grip x%.2f, wear x%.2f, pit life ~%d m, ideal temp %.0f C. %s" % [
		str(comp_now.get("name", "")), float(comp_now.get("grip_mult", 1.0)), float(comp_now.get("wear_rate", 1.0)),
		int(comp_now.get("pit_life_m", 0.0)), float(comp_now.get("optimal_temp_c", 90.0)),
		"Quick for one lap, but wear and heat are high." if _compound == "soft" else ("Balanced grip and life." if _compound == "medium" else "Slow to warm up, lasts longest.")]
	# Qualifying and grid table
	UIKit.clear_children(_qual_box)
	var qualifying: Array = _preview.get("qualifying", [])
	# Sort by grid_pos for the grid view, with qualifying position shown as Q.
	var ordered: Array = qualifying.duplicate(true)
	ordered.sort_custom(func(a, b): return int(a.get("grid_pos", 0)) < int(b.get("grid_pos", 0)))
	for q_obj in ordered:
		var q: Dictionary = q_obj
		var is_p: bool = bool(q.get("is_player", false))
		var gp: int = int(q.get("grid_pos", 0)) + 1
		var qp: int = int(q.get("qualifying_pos", 0))
		var h := UIKit.hbox(8)
		var row_bg := Color(0.24, 0.3, 0.62, 0.95) if is_p else (Color(0.16, 0.19, 0.4, 0.85) if gp % 2 == 0 else Color(0.12, 0.15, 0.33, 0.75))
		var sb := UIKit._box(row_bg, Color(0.45, 0.52, 0.85, 0.35) if not is_p else UIKit.COL_YELLOW, 10, 2 if is_p else 1, 3)
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", sb)
		h.add_child(p)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var inner := UIKit.hbox(8)
		p.add_child(inner)
		var pl := UIKit.label("%d" % gp, 19, UIKit.COL_YELLOW if is_p else UIKit.COL_WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		pl.custom_minimum_size = Vector2(28, 0)
		inner.add_child(pl)
		var sw := ColorRect.new()
		sw.color = UIKit.hex_color(str(q.get("color", "#ffffff")))
		sw.custom_minimum_size = Vector2(6, 22)
		inner.add_child(sw)
		var nl := UIKit.label("%s%s" % [str(q.get("name", "")), "  (YOU)" if is_p else ""], 17, UIKit.COL_WHITE if is_p else UIKit.COL_TEXT)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inner.add_child(nl)
		inner.add_child(UIKit.label("%s" % str(q.get("team_short", "")), 14, UIKit.COL_DIM))
		inner.add_child(UIKit.label("Q%d" % qp if qp != gp else "Q%d" % qp, 15, UIKit.COL_TEAL if qp == gp else UIKit.COL_RED))
		inner.add_child(UIKit.label("Q %.2f" % float(q.get("lap_time", 0.0)), 15, UIKit.COL_DIM))
		_qual_box.add_child(h)


func _style_toggle(b: Button, active: bool, accent: Color) -> void:
	var base: Color = accent if active else UIKit.COL_PANEL_LIGHT
	b.add_theme_stylebox_override("normal", UIKit._box(base, UIKit.COL_DARK if active else Color(0.5, 0.58, 0.9, 0.5), 12, 3, 5))
	b.add_theme_stylebox_override("hover", UIKit._box(base.lightened(0.1), UIKit.COL_DARK, 12, 3, 5))
	b.add_theme_stylebox_override("pressed", UIKit._box(base.darkened(0.12), UIKit.COL_DARK, 12, 3, 5))
	b.add_theme_stylebox_override("focus", UIKit._box(base.lightened(0.05), UIKit.COL_WHITE, 12, 3, 5))
	var txt: Color = UIKit.COL_DARK if active else UIKit.COL_TEXT
	b.add_theme_color_override("font_color", txt)
	b.add_theme_color_override("font_hover_color", txt)
	b.add_theme_color_override("font_pressed_color", txt)
	b.add_theme_color_override("font_focus_color", txt)


func _on_start() -> void:
	if App.audio != null:
		App.audio.call("sfx", "click")
	App.start_career_race(_compound)
