extends BaseScreen
## Create a career driver: name, number, fictional nationality and helmet colour.

const NATIONS: Array = [
	{"name": "Rustvale", "colors": ["#ffb000", "#7a2e2e"]},
	{"name": "Aurora Isles", "colors": ["#2456ff", "#ffffff"]},
	{"name": "Norvelia", "colors": ["#ffd23f", "#2456ff"]},
	{"name": "Solara", "colors": ["#e63946", "#ffd23f"]},
	{"name": "Kazehara", "colors": ["#ffffff", "#e63946"]},
	{"name": "Brackenland", "colors": ["#16c7b8", "#ff7a1a"]},
	{"name": "Zamunda", "colors": ["#ff7a1a", "#1d1d2b"]},
	{"name": "Frostford", "colors": ["#6ec6ff", "#ffffff"]},
]
const HELMETS: Array = ["#ff4d5a", "#ffd23f", "#3dff8b", "#3da5ff", "#ff7ad9", "#f7f7ff"]

var _name_edit: LineEdit
var _number: int = 27
var _number_label: Label
var _flag_index: int = 0
var _flag_swatch: Control
var _flag_label: Label
var _helmet_index: int = 0
var _helmet_swatch: Control
var _helmet_ring: Control


func _build_content() -> void:
	add_header("CREATE YOUR DRIVER", "Every legend starts on the slowest team.", "main_menu", "Menu")
	_number = clampi(int(App.settings.get("player_number", 27)), 2, 99)
	var nm: String = str(App.settings.get("player_name", "Rookie"))
	_name_edit = LineEdit.new()
	_name_edit.text = nm if nm != "Rookie" else ""
	_name_edit.placeholder_text = "Type your driver name..."
	_name_edit.max_length = 16
	_name_edit.custom_minimum_size = Vector2(420, 56)
	_name_edit.add_theme_font_size_override("font_size", 26)
	_name_edit.add_theme_stylebox_override("normal", UIKit._box(Color(0.08, 0.1, 0.26, 0.95), Color(0.5, 0.58, 0.9, 0.7), 14, 3, 10))
	_name_edit.add_theme_stylebox_override("focus", UIKit._box(Color(0.1, 0.12, 0.32, 0.98), UIKit.COL_YELLOW, 14, 3, 10))
	_name_edit.add_theme_color_override("font_color", UIKit.COL_TEXT)
	_name_edit.add_theme_color_override("font_placeholder_color", Color(0.6, 0.65, 0.8))

	var row := UIKit.hbox(26)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(row)

	# ---- Left: form
	var form_panel := UIKit.panel(UIKit.COL_PANEL, 24, 22)
	form_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form_panel.size_flags_stretch_ratio = 1.15
	row.add_child(form_panel)
	var form := UIKit.vbox(14)
	form_panel.add_child(form)

	form.add_child(UIKit.label("DRIVER NAME", 17, UIKit.COL_DIM))
	form.add_child(_name_edit)

	var num_row := UIKit.hbox(12)
	form.add_child(num_row)
	num_row.add_child(UIKit.label("CAR NUMBER", 17, UIKit.COL_DIM))
	num_row.add_child(UIKit.spacer(true))
	var minus := UIKit.small_button("-", UIKit.COL_PANEL_LIGHT, 26)
	minus.custom_minimum_size = Vector2(52, 48)
	minus.pressed.connect(func() -> void:
		_number = maxi(2, _number - 1)
		_refresh())
	num_row.add_child(minus)
	_number_label = UIKit.title("%d" % _number, 34, UIKit.COL_YELLOW)
	_number_label.custom_minimum_size = Vector2(72, 0)
	_number_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num_row.add_child(_number_label)
	var plus := UIKit.small_button("+", UIKit.COL_PANEL_LIGHT, 26)
	plus.custom_minimum_size = Vector2(52, 48)
	plus.pressed.connect(func() -> void:
		_number = mini(99, _number + 1)
		_refresh())
	num_row.add_child(plus)

	# Nationality
	var flag_row := UIKit.hbox(12)
	form.add_child(flag_row)
	_flag_swatch = Control.new()
	_flag_swatch.custom_minimum_size = Vector2(84, 52)
	_flag_swatch.draw.connect(_draw_flag)
	flag_row.add_child(_flag_swatch)
	_flag_label = UIKit.label("", 24, UIKit.COL_WHITE)
	_flag_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flag_row.add_child(_flag_label)
	var prev_btn := UIKit.small_button("<", UIKit.COL_PANEL_LIGHT, 20)
	prev_btn.pressed.connect(func() -> void:
		_flag_index = (_flag_index - 1 + NATIONS.size()) % NATIONS.size()
		_refresh())
	flag_row.add_child(prev_btn)
	var next_btn := UIKit.small_button(">", UIKit.COL_PANEL_LIGHT, 20)
	next_btn.pressed.connect(func() -> void:
		_flag_index = (_flag_index + 1) % NATIONS.size()
		_refresh())
	flag_row.add_child(next_btn)

	# Helmet colour
	var helm_row := UIKit.hbox(12)
	form.add_child(helm_row)
	helm_row.add_child(UIKit.label("HELMET COLOUR", 17, UIKit.COL_DIM))
	helm_row.add_child(UIKit.spacer(true))
	for i in HELMETS.size():
		var col := UIKit.hex_color(str(HELMETS[i]))
		var b := Button.new()
		b.custom_minimum_size = Vector2(46, 46)
		b.add_theme_stylebox_override("normal", UIKit._box(col, UIKit.COL_DARK, 23, 3, 0))
		b.add_theme_stylebox_override("hover", UIKit._box(col.lightened(0.15), UIKit.COL_DARK, 23, 3, 0))
		b.add_theme_stylebox_override("pressed", UIKit._box(col.lightened(0.05), UIKit.COL_WHITE, 23, 4, 0))
		b.add_theme_stylebox_override("focus", UIKit._box(col, UIKit.COL_WHITE, 23, 4, 0))
		var idx: int = i
		b.pressed.connect(func() -> void:
			_helmet_index = idx
			_refresh())
		helm_row.add_child(b)
	_helmet_ring = Control.new()
	_helmet_ring.custom_minimum_size = Vector2(84, 52)
	_helmet_ring.draw.connect(_draw_helmet_icon)
	form.add_child(_helmet_ring)

	var start := UIKit.button("START CAREER  »", true, UIKit.COL_TEAL, 28)
	start.custom_minimum_size = Vector2(0, 64)
	start.pressed.connect(_on_start)
	form.add_child(UIKit.spacer(false, true))
	form.add_child(start)

	# ---- Right: contract preview
	var side := UIKit.vbox(12)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(side)
	var team: Dictionary = App.team_base("rustbucket")
	side.add_child(_team_card(team))
	var info := UIKit.panel(UIKit.COL_PANEL, 22, 18)
	side.add_child(info)
	var iv := UIKit.vbox(8)
	info.add_child(iv)
	iv.add_child(UIKit.title("HOW CAREER WORKS", 24, UIKit.COL_ORANGE))
	iv.add_child(UIKit.label("• Race an 8-round season against 11 AI drivers.", 19, UIKit.COL_TEXT))
	iv.add_child(UIKit.label("• Qualifying sets the grid. Points go to the top 10.", 19, UIKit.COL_TEXT))
	iv.add_child(UIKit.label("• A performance score at season end decides contract offers.", 19, UIKit.COL_TEXT))
	iv.add_child(UIKit.label("• Clean racing matters: penalty points scare off top teams.", 19, UIKit.COL_TEXT))
	iv.add_child(UIKit.label("• Earn credits for prize money, bonuses and sponsor challenges.", 19, UIKit.COL_TEXT))
	_refresh()


func _team_card(team: Dictionary) -> PanelContainer:
	var col := UIKit.hex_color(str(team.get("primary_color", "#ffb000")))
	var p := UIKit.panel(Color(col.r * 0.25, col.g * 0.25, col.b * 0.25 + 0.12, 0.95), 24, 20)
	var v := UIKit.vbox(8)
	p.add_child(v)
	v.add_child(UIKit.chip("STARTER TEAM  •  RANK 6", col, 16))
	v.add_child(UIKit.title(str(team.get("name", "Rustbucket Racing")), 38, UIKit.COL_WHITE))
	v.add_child(UIKit.label("Car rating %.0f / 100  •  slowest car on the grid" % float(team.get("car_rating", 60.0)), 19, UIKit.COL_TEXT))
	v.add_child(UIKit.divider())
	v.add_child(UIKit.label("Season objective: %s" % str(team.get("objective", "Score points")), 20, UIKit.COL_YELLOW))
	v.add_child(UIKit.label("Base salary: %d credits  •  Contract: %d season" % [int(team.get("base_salary", 1000)), int(team.get("contract_length", 1))], 19, UIKit.COL_TEXT))
	v.add_child(UIKit.label("Win bonus %d  •  Podium bonus %d" % [int(team.get("bonuses", {}).get("win", 0)), int(team.get("bonuses", {}).get("podium", 0))], 18, UIKit.COL_DIM))
	return p


func _refresh() -> void:
	if _number_label != null:
		_number_label.text = "%d" % _number
	if _flag_label != null:
		_flag_label.text = str(NATIONS[_flag_index].name)
	if _flag_swatch != null:
		_flag_swatch.queue_redraw()
	if _helmet_ring != null:
		_helmet_ring.queue_redraw()


func _draw_flag() -> void:
	var c: Array = NATIONS[_flag_index].colors
	var a := UIKit.hex_color(str(c[0]))
	var b := UIKit.hex_color(str(c[1]))
	var r := Rect2(Vector2.ZERO, _flag_swatch.size)
	_flag_swatch.draw_rect(r, UIKit.COL_DARK)
	_flag_swatch.draw_rect(Rect2(4, 4, r.size.x - 8, (r.size.y - 8) * 0.5), a)
	_flag_swatch.draw_rect(Rect2(4, 4 + (r.size.y - 8) * 0.5, r.size.x - 8, (r.size.y - 8) * 0.5), b)
	_flag_swatch.draw_rect(r, UIKit.COL_DARK, false, 3.0)
	# Cartoon star badge in the middle for a national flag feel.
	_flag_swatch.draw_circle(r.size * 0.5, 9.0, UIKit.COL_WHITE)
	_flag_swatch.draw_circle(r.size * 0.5, 5.0, a)


func _draw_helmet_icon() -> void:
	var col := UIKit.hex_color(str(HELMETS[_helmet_index]))
	var c := _helmet_ring.size * 0.5
	_helmet_ring.draw_circle(c, 23.0, UIKit.COL_DARK)
	_helmet_ring.draw_circle(c + Vector2(0, -2), 19.0, col)
	_helmet_ring.draw_rect(Rect2(c.x - 2.0, c.y - 10.0, 20.0, 11.0), UIKit.COL_DARK)
	_helmet_ring.draw_rect(Rect2(c.x - 12.0, c.y - 1.0, 18.0, 4.0), UIKit.COL_WHITE)


func _on_start() -> void:
	var nm: String = _name_edit.text.strip_edges()
	if nm == "":
		nm = "Rookie"
	nm = nm.substr(0, 16)
	_number = clampi(_number, 2, 99)
	App.update_setting("player_name", nm)
	App.update_setting("player_number", _number)
	App.update_setting("player_flag", _flag_index)
	App.update_setting("player_helmet", str(HELMETS[_helmet_index]))
	var nation: Dictionary = NATIONS[_flag_index]
	App.new_career({
		"name": nm, "number": _number, "nationality": str(nation.name),
		"flag_colors": (nation.colors as Array).duplicate(), "helmet_color": str(HELMETS[_helmet_index]),
	})
	if App.audio != null:
		App.audio.call("sfx", "chime")
	App.show_screen("career_hub")
