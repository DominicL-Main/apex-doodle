extends BaseScreen
## Career standings: drivers' championship and constructors' cup.


func _build_content() -> void:
	if not App.load_career() or App.career == null:
		App.show_screen("main_menu")
		return
	var c: CareerState = App.career
	add_header("STANDINGS — SEASON %d" % c.season_number, "After %d of %d rounds" % [c.results.size(), c.races_count], "career_hub", "Career")
	var row := UIKit.hbox(14)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(row)

	# Drivers
	var left := UIKit.vbox(6)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.4
	row.add_child(left)
	left.add_child(UIKit.label("DRIVERS' CHAMPIONSHIP", 16, UIKit.COL_DIM))
	var dpanel := UIKit.panel(UIKit.COL_PANEL, 20, 10)
	dpanel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(dpanel)
	var dscroll := UIKit.scroll()
	dpanel.add_child(dscroll)
	var dv := UIKit.vbox(2)
	dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dscroll.add_child(dv)
	# header
	dv.add_child(_head_row(["#", "DRIVER", "TEAM", "PTS", "WINS", "POD", "FL", "BEST", "PEN"], [34, 0, 0, 56, 48, 48, 40, 48, 48]))
	var standings: Array = CareerEngine.sorted_standings(c)
	for e_obj in standings:
		var e: Dictionary = e_obj
		var is_p: bool = bool(e.get("is_player", false))
		var bg := Color(0.24, 0.3, 0.62, 0.95) if is_p else (Color(0.15, 0.18, 0.38, 0.8) if int(e.position) % 2 == 0 else Color(0.11, 0.14, 0.3, 0.7))
		var p := PanelContainer.new()
		var sb := UIKit._box(bg, UIKit.COL_YELLOW if is_p else Color(0.4, 0.47, 0.8, 0.25), 10, 2 if is_p else 1, 3)
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		p.add_theme_stylebox_override("panel", sb)
		dv.add_child(p)
		var h := UIKit.hbox(6)
		p.add_child(h)
		var sw := ColorRect.new()
		sw.color = UIKit.hex_color(str(e.get("color", "#ffffff")))
		sw.custom_minimum_size = Vector2(5, 22)
		h.add_child(sw)
		h.add_child(_cell("%d" % int(e.position), 34, UIKit.COL_YELLOW, true))
		h.add_child(_cell("%s%s" % [str(e.name), "  (YOU)" if is_p else ""], 0, UIKit.COL_WHITE, true))
		h.add_child(_cell(str(e.get("team_short", "")), 0, UIKit.COL_DIM, false))
		h.add_child(_cell("%d" % int(e.points), 56, UIKit.COL_WHITE, true, true))
		h.add_child(_cell("%d" % int(e.wins), 48, UIKit.COL_TEXT, false, true))
		h.add_child(_cell("%d" % int(e.podiums), 48, UIKit.COL_TEXT, false, true))
		h.add_child(_cell("%d" % int(e.fastest_laps), 40, UIKit.COL_TEXT, false, true))
		h.add_child(_cell("P%d" % int(e.best_finish) if int(e.best_finish) > 0 else "-", 48, UIKit.COL_DIM, false, true))
		h.add_child(_cell("%d" % int(e.penalty_points), 48, UIKit.COL_ORANGE if int(e.penalty_points) > 0 else UIKit.COL_DIM, false, true))

	# Constructors
	var right := UIKit.vbox(6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	right.add_child(UIKit.label("CONSTRUCTORS' CUP", 16, UIKit.COL_DIM))
	var cpanel := UIKit.panel(UIKit.COL_PANEL, 20, 10)
	right.add_child(cpanel)
	var cv := UIKit.vbox(4)
	cpanel.add_child(cv)
	var cons: Array = CareerEngine.constructors_standings(c, App.teams_cfg)
	for con_obj in cons:
		var con: Dictionary = con_obj
		var is_my_team: bool = str(con.team_id) == c.team_id
		var p2 := PanelContainer.new()
		var sb2 := UIKit._box(Color(0.22, 0.27, 0.56, 0.92) if is_my_team else Color(0.13, 0.16, 0.35, 0.78), UIKit.COL_YELLOW if is_my_team else Color(0.4, 0.47, 0.8, 0.25), 10, 2 if is_my_team else 1, 4)
		sb2.content_margin_top = 3
		sb2.content_margin_bottom = 3
		p2.add_theme_stylebox_override("panel", sb2)
		cv.add_child(p2)
		var h2 := UIKit.hbox(8)
		p2.add_child(h2)
		h2.add_child(_cell("P%d" % int(con.position), 40, UIKit.COL_YELLOW, true))
		var sw2 := ColorRect.new()
		sw2.color = UIKit.hex_color(str(con.get("color", "#ffffff")))
		sw2.custom_minimum_size = Vector2(6, 26)
		h2.add_child(sw2)
		var nm := UIKit.label(str(con.team_name), 19, UIKit.COL_WHITE)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h2.add_child(nm)
		h2.add_child(UIKit.label("RATING %.0f" % float(con.get("rating", 0.0)), 14, UIKit.COL_DIM))
		h2.add_child(UIKit.label("%d PTS" % int(con.points), 21, UIKit.COL_YELLOW, HORIZONTAL_ALIGNMENT_RIGHT))
		cv.add_child(UIKit.label("Scoring: 25-18-15-12-10-8-6-4-2-1, +1 for fastest lap in the top 10.", 14, UIKit.COL_DIM))
	right.add_child(UIKit.spacer(false, true))
	var recent_panel := UIKit.panel(UIKit.COL_PANEL, 20, 12)
	right.add_child(recent_panel)
	var rv := UIKit.vbox(4)
	recent_panel.add_child(rv)
	rv.add_child(UIKit.label("YOUR SEASON SO FAR", 15, UIKit.COL_DIM))
	if c.results.is_empty():
		rv.add_child(UIKit.label("No races completed yet.", 17, UIKit.COL_DIM))
	for i in range(maxi(0, c.results.size() - 6), c.results.size()):
		var r: Dictionary = c.results[i]
		rv.add_child(UIKit.label("R%d  %s — P%d, %d pts, %d credits" % [int(r.round), str(r.race_name), int(r.position), int(r.points), int(r.earnings.total)], 16, UIKit.COL_TEXT))


func _head_row(cols: Array, widths: Array) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UIKit._box(Color(0.09, 0.11, 0.27, 0.9), Color(0.4, 0.47, 0.8, 0.25), 10, 0, 3)
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", sb)
	var h := UIKit.hbox(6)
	p.add_child(h)
	h.add_child(UIKit.spacer(false, false, 11, 0))
	for i in cols.size():
		var l := UIKit.label(str(cols[i]), 13, UIKit.COL_DIM, HORIZONTAL_ALIGNMENT_LEFT if i == 1 else HORIZONTAL_ALIGNMENT_RIGHT if i > 1 else HORIZONTAL_ALIGNMENT_CENTER)
		var w: int = int(widths[i])
		if w == 0:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			l.custom_minimum_size = Vector2(w, 0)
		h.add_child(l)
	return p


func _cell(text: String, width: int, color: Color, expand: bool = false, right: bool = false) -> Label:
	var l := UIKit.label(text, 17, color, HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT)
	if expand:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if width > 0:
		l.custom_minimum_size = Vector2(width, 0)
	return l
