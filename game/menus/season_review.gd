extends BaseScreen
## Season review: final standings, performance score breakdown and contract offers.

var _selected_offer: int = -1
var _offers: Array = []
var _offer_cards: Array = []
var _sign_btn: Button
var _hint_label: Label


func _build_content() -> void:
	if not App.load_career() or App.career == null:
		App.show_screen("main_menu")
		return
	var c: CareerState = App.career
	if not c.season_done:
		App.show_screen("career_hub")
		return
	add_header("SEASON %d REVIEW & CONTRACT OFFERS" % c.season_number, "Your season score decides who wants to sign you.", "career_hub", "Career")
	header_right.add_child(make_credits_chip("CREDITS: %d" % c.credits))
	var review: Dictionary = c.season_review
	var sc: Dictionary = review.get("score", {})
	_offers = review.get("offers", c.pending_offers)
	_selected_offer = 0 if _offers.size() > 0 else -1

	var row := UIKit.hbox(14)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(row)

	# ---- Left: score + standings
	var left_scroll := UIKit.scroll()
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_stretch_ratio = 0.82
	row.add_child(left_scroll)
	var left := UIKit.vbox(10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.add_child(left)

	var score_panel := UIKit.panel(UIKit.COL_PANEL, 20, 14)
	left.add_child(score_panel)
	var sv := UIKit.vbox(5)
	score_panel.add_child(sv)
	var sh := UIKit.hbox(8)
	sv.add_child(sh)
	sh.add_child(UIKit.title("PERFORMANCE SCORE", 20, UIKit.COL_YELLOW))
	sh.add_child(UIKit.spacer(true))
	var big_score := UIKit.label("%.1f" % float(sc.score), 40, UIKit.COL_WHITE)
	sh.add_child(big_score)
	sh.add_child(UIKit.label("/ 100", 16, UIKit.COL_DIM))
	_score_bar(sv, "Standings (40%)", float(sc.get("standings_score", 0.0)), "P%d" % int(sc.get("position", 12)), UIKit.COL_TEAL)
	_score_bar(sv, "Teammate (20%)", float(sc.get("teammate_score", 0.0)), "%d vs %s %d pts" % [int(sc.get("points", 0)), str(sc.get("teammate_name", "")), int(sc.get("teammate_points", 0))], UIKit.COL_BLUE)
	_score_bar(sv, "Results (15%)", float(sc.get("results_score", 0.0)), "%d wins, %d podiums" % [int(sc.get("wins", 0)), int(sc.get("podiums", 0))], UIKit.COL_ORANGE)
	_score_bar(sv, "Clean racing (15%)", float(sc.get("clean_score", 0.0)), "%d penalties" % int(sc.get("penalties", 0)), UIKit.COL_GREEN)
	_score_bar(sv, "Objective (10%)", float(sc.get("objective_score", 0.0)), ("MET: " if bool(sc.get("objective_met", false)) else "MISSED: ") + str(sc.get("objective_text", "")), UIKit.COL_PINK)
	sv.add_child(UIKit.divider())
	sv.add_child(UIKit.label("Championship bonus +%d   •   Objective bonus +%d" % [int(review.get("champ_bonus", 0)), int(review.get("objective_bonus", 0))], 16, UIKit.COL_TEXT))

	var stand_panel := UIKit.panel(UIKit.COL_PANEL, 20, 12)
	left.add_child(stand_panel)
	var stv := UIKit.vbox(2)
	stand_panel.add_child(stv)
	stv.add_child(UIKit.label("FINAL STANDINGS — SEASON %d" % c.season_number, 15, UIKit.COL_DIM))
	var standings: Array = review.get("standings", CareerEngine.sorted_standings(c))
	for e_obj in standings:
		var e: Dictionary = e_obj
		var is_p: bool = bool(e.get("is_player", false))
		var line := UIKit.label("%2d.  %-20s %-5s  %3d pts   %d wins" % [int(e.position), str(e.name), str(e.get("team_short", "")), int(e.points), int(e.wins)], 16, UIKit.COL_YELLOW if is_p else UIKit.COL_TEXT)
		stv.add_child(line)

	# ---- Right: contract offers
	var right := UIKit.vbox(8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	var oh := UIKit.hbox(8)
	right.add_child(oh)
	oh.add_child(UIKit.title("CONTRACT OFFERS", 24, UIKit.COL_TEAL))
	oh.add_child(UIKit.spacer(true))
	oh.add_child(UIKit.label("Pick one, then sign. You can move up at most 2 team ranks per season.", 14, UIKit.COL_DIM))
	var cards_row := UIKit.hbox(10)
	cards_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(cards_row)
	if _offers.is_empty():
		var none := UIKit.label("No offers arrived this year. The paddock can be brutal — go again next season.", 20, UIKit.COL_TEXT)
		cards_row.add_child(none)
	for i in _offers.size():
		cards_row.add_child(_offer_card(i, _offers[i], c))
	_hint_label = UIKit.label("", 16, UIKit.COL_TEXT)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_hint_label)
	_sign_btn = UIKit.button("SIGN CONTRACT  »", true, UIKit.COL_TEAL, 26)
	_sign_btn.custom_minimum_size = Vector2(0, 62)
	_sign_btn.pressed.connect(_on_sign)
	right.add_child(_sign_btn)
	_refresh_selection()


func _score_bar(parent: VBoxContainer, title_text: String, value: float, detail: String, color: Color) -> void:
	var h := UIKit.hbox(8)
	parent.add_child(h)
	var l := UIKit.label(title_text, 16, UIKit.COL_TEXT)
	l.custom_minimum_size = Vector2(150, 0)
	h.add_child(l)
	var b := UIKit.bar(value / 100.0, color, 14)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(b)
	h.add_child(UIKit.label("%.0f" % value, 16, UIKit.COL_YELLOW, HORIZONTAL_ALIGNMENT_RIGHT))
	var dl := UIKit.label(detail, 13, UIKit.COL_DIM)
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(dl)


func _offer_card(index: int, offer: Dictionary, c: CareerState) -> PanelContainer:
	var col := UIKit.hex_color(str(offer.get("color", "#ffffff")))
	var card := UIKit.panel(Color(col.r * 0.22, col.g * 0.22, col.b * 0.22 + 0.1, 0.95), 20, 12)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var v := UIKit.vbox(4)
	card.add_child(v)
	var top := UIKit.hbox(6)
	v.add_child(top)
	top.add_child(UIKit.chip("RENEWAL" if bool(offer.get("renewal", false)) else "NEW OFFER", UIKit.COL_YELLOW if bool(offer.get("renewal", false)) else UIKit.COL_TEAL, 12))
	top.add_child(UIKit.spacer(true))
	top.add_child(UIKit.label("RANK %d" % int(offer.get("team_rank", 0)), 13, UIKit.COL_DIM))
	var nm := UIKit.label(str(offer.get("team_name", "")), 24, UIKit.COL_WHITE)
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(nm)
	v.add_child(UIKit.label("Car rating %.1f" % float(offer.get("team_rating", 0.0)), 17, UIKit.COL_TEXT))
	v.add_child(UIKit.divider())
	v.add_child(UIKit.label("Salary", 13, UIKit.COL_DIM))
	v.add_child(UIKit.label("%d credits / season" % int(offer.get("salary", 0)), 22, UIKit.COL_YELLOW))
	var bonuses: Dictionary = offer.get("bonuses", {})
	v.add_child(UIKit.label("Bonuses: win %d  •  podium %d" % [int(bonuses.get("win", 0)), int(bonuses.get("podium", 0))], 15, UIKit.COL_TEXT))
	v.add_child(UIKit.label("Contract: %d season%s" % [int(offer.get("contract_length", 1)), "" if int(offer.get("contract_length", 1)) == 1 else "s"], 16, UIKit.COL_TEXT))
	v.add_child(UIKit.label("Objective: %s" % str(offer.get("objective", "")), 15, UIKit.COL_TEXT))
	var mate_name: String = "—"
	for r in c.roster:
		if str(r.get("team_id", "")) == str(offer.get("team_id", "")) and not bool(r.get("is_player", false)):
			mate_name = str(r.get("name", "—"))
	v.add_child(UIKit.label("Teammate: %s" % mate_name, 15, UIKit.COL_DIM))
	if int(offer.get("loyalty_bonus", 0)) > 0:
		v.add_child(UIKit.chip("LOYALTY BONUS +%d" % int(offer.loyalty_bonus), UIKit.COL_GREEN, 13))
	v.add_child(UIKit.spacer(false, true))
	var btn := UIKit.small_button("SELECT", UIKit.COL_PANEL_LIGHT, 17)
	btn.custom_minimum_size = Vector2(0, 42)
	var idx: int = index
	btn.pressed.connect(func() -> void:
		_selected_offer = idx
		if App.audio != null:
			App.audio.call("sfx", "click")
		_refresh_selection())
	v.add_child(btn)
	_offer_cards.append({"card": card, "btn": btn, "offer": offer})
	return card


func _refresh_selection() -> void:
	for i in _offer_cards.size():
		var oc: Dictionary = _offer_cards[i]
		var card: PanelContainer = oc.card
		var btn: Button = oc.btn
		var col := UIKit.hex_color(str((oc.offer as Dictionary).get("color", "#ffffff")))
		var sel: bool = i == _selected_offer
		card.add_theme_stylebox_override("panel", UIKit._box(Color(col.r * 0.26, col.g * 0.26, col.b * 0.26 + 0.1, 0.97) if sel else Color(col.r * 0.16, col.g * 0.16, col.b * 0.16 + 0.1, 0.9), UIKit.COL_YELLOW if sel else Color(col.r, col.g, col.b, 0.5), 20, 4 if sel else 2, 12))
		btn.text = "SELECTED" if sel else "SELECT"
		btn.disabled = sel
	if _selected_offer >= 0 and _selected_offer < _offers.size():
		var o: Dictionary = _offers[_selected_offer]
		var renewal: bool = bool(o.get("renewal", false))
		_hint_label.text = ("Stay with %s for another %d season%s. " % [str(o.team_name), int(o.contract_length), "" if int(o.contract_length) == 1 else "s"] if renewal else "Join %s and chase the %s objective. " % [str(o.team_name), str(o.objective).to_lower()]) + "Signing starts season %d with a fresh calendar and shifted car ratings." % (App.career.season_number + 1)
		_sign_btn.disabled = false
		_sign_btn.text = "SIGN FOR %s  »" % str(o.team_name).to_upper()
	else:
		_hint_label.text = ""
		_sign_btn.disabled = true
		_sign_btn.text = "NO OFFERS AVAILABLE"


func _on_sign() -> void:
	if _selected_offer < 0 or _selected_offer >= _offers.size():
		return
	var c: CareerState = App.career
	var offer: Dictionary = _offers[_selected_offer]
	CareerEngine.sign_contract(c, offer, App.career_cfg, App.teams_cfg)
	CareerEngine.advance_to_next_season(c, App.career_cfg, App.teams_cfg)
	App.save_career()
	if App.audio != null:
		App.audio.call("sfx", "fanfare")
	App.toast("Season %d begins with %s!" % [c.season_number, str(offer.get("team_name", ""))])
	App.show_screen("career_hub")
