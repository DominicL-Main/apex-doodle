extends BaseScreen
## Garage and shop: car/driver preview, cosmetics, development, aids, team investments,
## race prep, services, free play unlocks and endgame items.

const CATEGORIES: Array = [
	["driver_cosmetic", "Driver"], ["car_cosmetic", "Car"], ["effects", "Effects"], ["garage", "Garage"],
	["driver_development", "Development"], ["aids", "Aids"], ["team_investment", "Team"], ["race_prep", "Race Prep"],
	["stewards_legal", "Legal"], ["contract_agent", "Agent"], ["free_play", "Free Play"], ["endgame", "Endgame"],
]

var _category: String = "driver_cosmetic"
var _tab_buttons: Dictionary = {}
var _items_box: VBoxContainer
var _preview: Preview
var _side_box: VBoxContainer
var _credits_chip_holder: HBoxContainer
var _credits_label: Label


class Preview extends Control:
	var team_color: Color = Color(1, 0.48, 0.1)
	var team_color2: Color = Color(0.12, 0.12, 0.2)
	var accent: Color = Color(0, 0, 0, 0)
	var rim_color: Color = Color(0.85, 0.86, 0.92)
	var sidewall: Color = Color(0.07, 0.07, 0.12)
	var helmet: Color = Color(1, 0.3, 0.35)
	var number: int = 27
	var driver_name: String = "Rookie"
	var ducktail: bool = false
	var lightning: bool = false
	var trophy_shelf: bool = false
	var poster_wall: bool = false
	var photo_backdrop: bool = false
	var wins: int = 0

	func _pt(x: float, y: float) -> Vector2:
		var s: float = minf(size.x / 560.0, size.y / 300.0)
		return Vector2(size.x * 0.5 + x * s, size.y * 0.58 + y * s)

	func _poly(pts: Array, col: Color) -> void:
		var out := PackedVector2Array()
		for p in pts:
			out.append(_pt(float(p[0]), float(p[1])))
		draw_colored_polygon(out, col)

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var s: float = minf(w / 560.0, h / 300.0)
		# Garage wall / floor
		draw_rect(Rect2(0, 0, w, h), Color(0.09, 0.11, 0.26, 0.9))
		draw_rect(Rect2(0, h * 0.72, w, h * 0.28), Color(0.14, 0.16, 0.34))
		if photo_backdrop:
			draw_rect(Rect2(w * 0.08, h * 0.08, w * 0.84, h * 0.64), Color(0.25, 0.5, 0.85, 0.35))
			draw_circle(Vector2(w * 0.78, h * 0.22), 42.0 * s, Color(1.0, 0.85, 0.4, 0.9))
		if poster_wall:
			for i in 3:
				var px: float = w * 0.06 + float(i) * w * 0.11
				draw_rect(Rect2(px, h * 0.1, 46.0 * s, 60.0 * s), Color(0.95, 0.82, 0.45))
				draw_rect(Rect2(px + 5.0 * s, h * 0.1 + 6.0 * s, 36.0 * s, 34.0 * s), Color(0.85, 0.3, 0.4).lerp(team_color, float(i) * 0.4))
				draw_rect(Rect2(px + 8.0 * s, h * 0.1 + 46.0 * s, 30.0 * s, 5.0 * s), Color(0.2, 0.2, 0.3))
		if trophy_shelf:
			var sx: float = w * 0.72
			draw_rect(Rect2(sx, h * 0.36, w * 0.22, 6.0 * s), Color(0.55, 0.36, 0.2))
			var cups: int = clampi(wins, 1, 5)
			for i in cups:
				var cx: float = sx + 14.0 * s + float(i) * 24.0 * s
				draw_colored_polygon(PackedVector2Array([Vector2(cx - 9 * s, h * 0.36 - 26 * s), Vector2(cx + 9 * s, h * 0.36 - 26 * s), Vector2(cx + 5 * s, h * 0.36 - 8 * s), Vector2(cx - 5 * s, h * 0.36 - 8 * s)]), Color(1.0, 0.82, 0.25))
				draw_rect(Rect2(cx - 2.5 * s, h * 0.36 - 9 * s, 5.0 * s, 9.0 * s), Color(0.85, 0.65, 0.15))
				draw_rect(Rect2(cx - 10 * s, h * 0.36 - 3 * s, 20 * s, 4.0 * s), Color(0.45, 0.28, 0.15))
		# Floor shadow
		draw_circle(_pt(0, 74.0), 170.0 * s, Color(0, 0, 0, 0.32))
		# Car (side view)
		var dark := Color(0.05, 0.05, 0.14)
		var c2 := team_color2
		# Rear wing
		if ducktail:
			_poly([[-190.0, -34.0], [-150.0, -78.0], [-112.0, -74.0], [-130.0, -40.0], [-176.0, -20.0]], c2)
		else:
			_poly([[-196.0, -78.0], [-112.0, -78.0], [-104.0, -44.0], [-186.0, -44.0]], c2)
			_poly([[-200.0, -92.0], [-108.0, -92.0], [-108.0, -76.0], [-200.0, -76.0]], team_color)
		# Body
		_poly([[-160.0, -36.0], [-60.0, -68.0], [30.0, -58.0], [140.0, -30.0], [196.0, -14.0], [200.0, 8.0], [140.0, 16.0], [-160.0, 16.0]], team_color)
		_poly([[-150.0, 2.0], [140.0, -6.0], [180.0, 4.0], [140.0, 16.0], [-160.0, 16.0]], c2)
		if lightning:
			_poly([[-130.0, -24.0], [-60.0, -40.0], [-40.0, -22.0], [-90.0, -10.0], [-10.0, -28.0], [20.0, -14.0], [-100.0, 6.0], [-118.0, -6.0], [-70.0, -15.0]], Color(1.0, 0.9, 0.35))
		if accent.a > 0.0:
			_poly([[-140.0, -8.0], [128.0, -8.0], [168.0, 2.0], [-146.0, 2.0]], accent)
		# Sidepod number
		var f: Font = UIKit.font()
		draw_string_outline(f, _pt(-20.0, 8.0), str(number), HORIZONTAL_ALIGNMENT_CENTER, 60.0 * s, int(30.0 * s), 6, UIKit.COL_DARK)
		draw_string(f, _pt(-20.0, 8.0), str(number), HORIZONTAL_ALIGNMENT_CENTER, 60.0 * s, int(30.0 * s), UIKit.COL_WHITE)
		# Cockpit + helmet
		draw_circle(_pt(0.0, -64.0), 28.0 * s, dark)
		draw_circle(_pt(2.0, -66.0), 20.0 * s, helmet)
		_poly([[12.0, -78.0], [28.0, -74.0], [26.0, -60.0], [10.0, -62.0]], dark)
		# Front wing
		_poly([[190.0, 2.0], [238.0, 8.0], [238.0, 24.0], [184.0, 20.0]], team_color)
		_poly([[228.0, 24.0], [240.0, 24.0], [240.0, 5.0], [231.0, 5.0]], c2)
		# Wheels
		for wp in [[-108.0, 10.0], [134.0, 14.0]]:
			var wc: Vector2 = _pt(float(wp[0]), float(wp[1]))
			draw_circle(wc, 46.0 * s, UIKit.COL_DARK)
			draw_circle(wc, 43.0 * s, sidewall)
			draw_circle(wc, 28.0 * s, rim_color)
			draw_circle(wc, 14.0 * s, c2)
			for k in 5:
				var a: float = float(k) * TAU / 5.0
				draw_line(wc, wc + Vector2(cos(a), sin(a)) * 28.0 * s, UIKit.COL_DARK, 3.0 * s)
		# Name tag
		var nl := "%s  #%d" % [driver_name, number]
		draw_string_outline(f, Vector2(w * 0.04, h * 0.95), nl, HORIZONTAL_ALIGNMENT_LEFT, -1, int(22.0 * s), 5, UIKit.COL_DARK)
		draw_string(f, Vector2(w * 0.04, h * 0.95), nl, HORIZONTAL_ALIGNMENT_LEFT, -1, int(22.0 * s), UIKit.COL_WHITE)


func _build_content() -> void:
	if not App.load_career() or App.career == null:
		App.show_screen("main_menu")
		return
	var c: CareerState = App.career
	add_header("GARAGE & SHOP", "Cosmetics, upgrades and services. Money never buys raw car speed beyond capped team investment.", "career_hub", "Career")
	_credits_label = UIKit.label("", 22, UIKit.COL_YELLOW)
	header_right.add_child(make_credits_chip(""))
	_credits_chip_holder = header_right
	_credits_label = _credits_label
	# replace the chip text holder: find the label inside last chip
	var chip: PanelContainer = header_right.get_child(header_right.get_child_count() - 1)
	if chip.get_child_count() > 0 and chip.get_child(0) is Label:
		_credits_label = chip.get_child(0)

	var row := UIKit.hbox(14)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(row)

	# ---- Left: preview + summary
	var left_scroll := UIKit.scroll()
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_stretch_ratio = 0.85
	row.add_child(left_scroll)
	var left := UIKit.vbox(8)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.add_child(left)
	var prev_panel := UIKit.panel(UIKit.COL_PANEL, 20, 10)
	left.add_child(prev_panel)
	_preview = Preview.new()
	_preview.custom_minimum_size = Vector2(360, 230)
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prev_panel.add_child(_preview)
	_side_box = UIKit.vbox(6)
	left.add_child(_side_box)

	# ---- Right: tabs + items
	var right := UIKit.vbox(8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.25
	row.add_child(right)
	var tabs := GridContainer.new()
	tabs.columns = 6
	tabs.add_theme_constant_override("h_separation", 5)
	tabs.add_theme_constant_override("v_separation", 5)
	right.add_child(tabs)
	for cat in CATEGORIES:
		var cid: String = str(cat[0])
		var b := UIKit.small_button(str(cat[1]), UIKit.COL_PANEL_LIGHT, 14)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 34)
		b.pressed.connect(func() -> void:
			_category = cid
			if App.audio != null:
				App.audio.call("sfx", "click")
			_refresh())
		_tab_buttons[cid] = b
		tabs.add_child(b)
	var items_panel := UIKit.panel(UIKit.COL_PANEL, 20, 10)
	items_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(items_panel)
	var items_scroll := UIKit.scroll()
	items_panel.add_child(items_scroll)
	_items_box = UIKit.vbox(6)
	_items_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	items_scroll.add_child(_items_box)
	_refresh()


func _refresh() -> void:
	var c: CareerState = App.career
	if c == null:
		return
	_refresh_preview()
	for cat in CATEGORIES:
		var cid: String = str(cat[0])
		var b: Button = _tab_buttons[cid]
		var active: bool = cid == _category
		var col: Color = UIKit.COL_YELLOW if active else UIKit.COL_PANEL_LIGHT
		b.add_theme_stylebox_override("normal", UIKit._box(col, UIKit.COL_DARK if active else Color(0.5, 0.58, 0.9, 0.5), 12, 3, 5))
		var txt: Color = UIKit.COL_DARK if active else UIKit.COL_TEXT
		b.add_theme_color_override("font_color", txt)
		b.add_theme_color_override("font_hover_color", txt)
		b.add_theme_color_override("font_pressed_color", txt)
		b.add_theme_color_override("font_focus_color", txt)
	if _credits_label != null:
		_credits_label.text = "CREDITS: %d" % c.credits
	# Items
	UIKit.clear_children(_items_box)
	for it_obj in App.shop_cfg.get("items", []):
		var it: Dictionary = it_obj
		if str(it.get("category", "")) != _category:
			continue
		_items_box.add_child(_item_row(it))
	_refresh_side()


func _refresh_preview() -> void:
	var c: CareerState = App.career
	var team: Dictionary = App.team_base(c.team_id)
	_preview.team_color = UIKit.hex_color(str(team.get("primary_color", "#ffb000")))
	_preview.team_color2 = UIKit.hex_color(str(team.get("secondary_color", "#7a2e2e")))
	var acc_hex: String = CareerEngine.cosmetic(c, "livery_accent", "")
	_preview.accent = UIKit.hex_color(acc_hex, Color(0, 0, 0, 0)) if acc_hex != "" else Color(0, 0, 0, 0)
	_preview.rim_color = UIKit.hex_color(CareerEngine.cosmetic(c, "rim_color", "#d8d8e0"))
	_preview.sidewall = UIKit.hex_color(CareerEngine.cosmetic(c, "tyre_sidewall", "#1b1d2e"))
	_preview.helmet = UIKit.hex_color(CareerEngine.cosmetic(c, "helmet_color", c.helmet_color))
	_preview.number = c.driver_number
	_preview.driver_name = c.driver_name
	_preview.ducktail = c.equipped.get("wing_style", "") == "ducktail"
	_preview.lightning = c.equipped.get("suit", "") == "lightning"
	_preview.trophy_shelf = c.owned_items.has("trophy_shelf")
	_preview.poster_wall = c.owned_items.has("poster_wall")
	_preview.photo_backdrop = c.owned_items.has("photo_backdrop")
	_preview.wins = int(c.trophies.get("wins", 0))
	_preview.queue_redraw()


func _refresh_side() -> void:
	var c: CareerState = App.career
	UIKit.clear_children(_side_box)
	var team: Dictionary = App.team_base(c.team_id)
	# Team car summary
	var tp := UIKit.panel(UIKit.COL_PANEL, 18, 10)
	_side_box.add_child(tp)
	var tv := UIKit.vbox(3)
	tp.add_child(tv)
	tv.add_child(UIKit.title(str(team.get("name", c.team_id)), 20, UIKit.COL_YELLOW))
	tv.add_child(UIKit.label("Car rating %.1f  •  team rank %d  •  salary %d" % [CareerEngine.team_rating(c, c.team_id), CareerEngine.team_rank(c, App.teams_cfg, c.team_id), int(c.contract.get("salary", 0))], 15, UIKit.COL_TEXT))
	var tm: Dictionary = CareerEngine.team_mods(c, App.career_cfg, c.team_id)
	if not tm.is_empty():
		tv.add_child(UIKit.label("Your investments boost this car: +%.1f rating  (+%.0f kW, +%.0f km/h)" % [float(tm.get("rating_add", 0.0)), float(tm.get("power_add_kw", 0.0)), float(tm.get("top_speed_add_kmh", 0.0))], 14, UIKit.COL_TEAL))
	var dm: Dictionary = CareerEngine.dev_mods(c, App.career_cfg)
	tv.add_child(UIKit.label("Driver training: grip x%.3f  •  brakes x%.3f  •  launch x%.3f  •  tyre life x%.3f" % [float(dm.grip_mult), float(dm.brake_mult), float(dm.launch_mult), 1.0 / maxf(0.01, float(dm.wear_mult))], 13, UIKit.COL_DIM))
	# Aids toggles
	var aid_panel := UIKit.panel(UIKit.COL_PANEL, 18, 10)
	_side_box.add_child(aid_panel)
	var av := UIKit.vbox(4)
	aid_panel.add_child(av)
	av.add_child(UIKit.title("STAFF AIDS & OPTIONS", 18, UIKit.COL_TEAL))
	var flags: Dictionary = CareerEngine.aid_flags(c)
	var aid_defs: Array = [["aid_race_engineer", "pit_hints", "Race Engineer — pit window hints on the HUD"], ["aid_coach", "braking_markers", "Driver Coach — braking markers on the HUD"], ["aid_analyst", "telemetry", "Data Analyst — extra telemetry on the results screen"]]
	for ad in aid_defs:
		var owned: bool = bool(flags.get(str(ad[1]), false))
		var h := UIKit.hbox(6)
		av.add_child(h)
		var l := UIKit.label(str(ad[2]) if owned else "%s (buy in Aids)" % str(ad[2]), 14, UIKit.COL_TEXT if owned else UIKit.COL_DIM)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.add_child(l)
		if owned:
			var key: String = str(ad[1])
			var b := UIKit.small_button("ON" if bool(App.settings.get("aid_" + key, true)) else "OFF", UIKit.COL_TEAL, 13)
			b.custom_minimum_size = Vector2(58, 32)
			b.pressed.connect(func() -> void:
				App.update_setting("aid_" + key, not bool(App.settings.get("aid_" + key, true)))
				_refresh_side())
			h.add_child(b)
	# Services
	var svc := UIKit.panel(UIKit.COL_PANEL, 18, 10)
	_side_box.add_child(svc)
	var sv := UIKit.vbox(4)
	svc.add_child(sv)
	sv.add_child(UIKit.title("SERVICES", 18, UIKit.COL_ORANGE))
	var max_appeals: int = int(App.career_cfg.get("appeal", {}).get("per_season", 2)) + c.appeals_extra
	sv.add_child(UIKit.label("Penalty appeals: %d of %d used this season. Fee %d credits; success depends on the evidence." % [c.appeals_used, max_appeals, int(App.career_cfg.get("appeal", {}).get("fee", 1200))], 14, UIKit.COL_DIM))
	var appeal_row := UIKit.hbox(6)
	sv.add_child(appeal_row)
	var appeal_btn := UIKit.small_button("Appeal last penalty (%d credits)" % int(App.career_cfg.get("appeal", {}).get("fee", 1200)), UIKit.COL_PANEL_LIGHT, 14)
	appeal_btn.pressed.connect(func() -> void:
		var res: Dictionary = CareerEngine.appeal(App.career, App.career_cfg)
		if not bool(res.get("ok", false)):
			App.toast(str(res.get("reason", "Appeal unavailable")))
			return
		if App.audio != null:
			App.audio.call("sfx", "chime" if bool(res.upheld) else "penalty")
		App.toast(str(res.get("message", "")))
		App.save_career()
		_refresh())
	appeal_row.add_child(appeal_btn)
	if c.agent_hired:
		appeal_row.add_child(UIKit.chip("AGENT HIRED", UIKit.COL_GREEN, 13))
	# Trophy room / garage items
	var trophy := UIKit.panel(UIKit.COL_PANEL, 18, 10)
	_side_box.add_child(trophy)
	var thv := UIKit.vbox(3)
	trophy.add_child(thv)
	thv.add_child(UIKit.title("TROPHY ROOM", 18, UIKit.COL_PINK))
	thv.add_child(UIKit.label("Championships %d  •  Wins %d  •  Podiums %d  •  Fastest laps %d  •  Seasons %d" % [int(c.trophies.get("championships", 0)), int(c.trophies.get("wins", 0)), int(c.trophies.get("podiums", 0)), int(c.trophies.get("fastest_laps", 0)), int(c.trophies.get("seasons", 0))], 14, UIKit.COL_TEXT))
	var garage_items: Array[String] = []
	for it2 in ["trophy_shelf", "poster_wall", "photo_backdrop", "celebration_confetti", "victory_donuts", "smoke_rainbow", "smoke_blue", "flame_green"]:
		if c.owned_items.has(it2):
			garage_items.append(str(CareerEngine.find_item(App.shop_cfg, it2).get("name", it2)))
	thv.add_child(UIKit.label("Owned extras: %s" % (", ".join(garage_items) if not garage_items.is_empty() else "none yet"), 13, UIKit.COL_DIM))


func _item_row(it: Dictionary) -> PanelContainer:
	var c: CareerState = App.career
	var id: String = str(it.get("id", ""))
	var eff: Dictionary = it.get("effect", {})
	var etype: String = str(eff.get("type", ""))
	var st: Dictionary = CareerEngine.item_state(c, App.career_cfg, App.shop_cfg, it)
	var p := UIKit.panel(Color(0.14, 0.17, 0.37, 0.86), 14, 8)
	var h := UIKit.hbox(10)
	p.add_child(h)
	var v := UIKit.vbox(1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var top := UIKit.hbox(6)
	v.add_child(top)
	top.add_child(UIKit.label(str(it.get("name", id)), 19, UIKit.COL_WHITE))
	if int(st.max_level) > 0:
		var pips := ""
		for i in int(st.max_level):
			pips += "#" if i < int(st.level) else "-"
		top.add_child(UIKit.chip("LVL %d/%d  %s" % [int(st.level), int(st.max_level), pips], UIKit.COL_TEAL, 12))
	elif bool(st.owned) and etype not in ["race_prep", "appeal_extra"]:
		top.add_child(UIKit.chip("OWNED", UIKit.COL_GREEN, 12))
	if bool(st.locked):
		top.add_child(UIKit.chip(str(st.lock_reason).to_upper(), UIKit.COL_RED, 12))
	var d := UIKit.label(str(it.get("description", "")), 14, UIKit.COL_DIM)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(d)
	# Action button
	var btn: Button
	var equipped_now: bool = false
	if etype == "cosmetic" and bool(st.owned):
		equipped_now = c.equipped.get(str(eff.get("slot", "")), "") == str(eff.get("value", "")) or (str(eff.get("slot", "")) == "helmet_color" and c.equipped.get("helmet_color", c.helmet_color) == str(eff.get("value", "")))
	if etype == "cosmetic" and bool(st.owned) and not equipped_now:
		btn = UIKit.small_button("EQUIP", UIKit.COL_TEAL, 15)
		btn.pressed.connect(func() -> void:
			CareerEngine.equip_item(c, App.shop_cfg, id)
			App.save_career()
			_refresh())
	elif etype == "cosmetic" and equipped_now:
		btn = UIKit.small_button("EQUIPPED", UIKit.COL_GREEN, 15)
		btn.disabled = true
	elif not bool(st.can_buy):
		if bool(st.owned):
			var owned_txt: String = "READY" if etype == "race_prep" else ("HIRED" if etype == "agent" else "OWNED")
			btn = UIKit.small_button(owned_txt, Color(0.3, 0.5, 0.38), 15)
		else:
			btn = UIKit.small_button("%d cr" % int(st.price), Color(0.32, 0.28, 0.4), 15)
		btn.disabled = true
	else:
		var verb: String = "BUY"
		if etype == "development":
			verb = "TRAIN"
		elif etype == "team_investment":
			verb = "INVEST"
		elif etype == "race_prep":
			verb = "BOOK"
		elif etype == "appeal_extra":
			verb = "RETAIN"
		btn = UIKit.small_button("%s  %d" % [verb, int(st.price)], UIKit.COL_YELLOW, 15)
		btn.custom_minimum_size = Vector2(120, 42)
		btn.pressed.connect(func() -> void:
			var res: Dictionary = CareerEngine.purchase_item(c, App.career_cfg, App.shop_cfg, id)
			if not bool(res.get("ok", false)):
				App.toast(str(res.get("reason", "Purchase failed")))
				return
			if App.audio != null:
				App.audio.call("sfx", "chime")
			App.toast("Bought %s for %d credits" % [str(it.get("name", id)), int(res.get("cost", 0))])
			App.save_career()
			_refresh())
	h.add_child(btn)
	return p
