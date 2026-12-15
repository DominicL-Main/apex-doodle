extends BaseScreen
## Settings: controls, comfort/camera, audio, graphics and gameplay defaults.

var _updaters: Array[Callable] = []
var _left_scroll: ScrollContainer
var _right_scroll: ScrollContainer
var _delete_armed: bool = false
var _delete_btn: Button
var _quality_label: Label


func _on_settings_changed() -> void:
	for u in _updaters:
		u.call()


func _build_content() -> void:
	add_header("SETTINGS", "Changes save automatically to user://settings.cfg", "main_menu", "Menu")
	var row := UIKit.hbox(16)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(row)
	_left_scroll = UIKit.scroll()
	_left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_left_scroll)
	var left := UIKit.vbox(10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_scroll.add_child(left)
	_right_scroll = UIKit.scroll()
	_right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_right_scroll)
	var right := UIKit.vbox(10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_scroll.add_child(right)

	# ---------------- CONTROLS
	var ctrl := _section(left, "CONTROLS", UIKit.COL_TEAL)
	_seg_row(ctrl, "Steering", ["touch", "tilt", "buttons"], ["Touch slider", "Tilt", "Buttons"], "steering_mode")
	_toggle_row(ctrl, "Left-handed layout", "left_handed")
	_slider_row(ctrl, "Touch steering sensitivity", "steer_sensitivity", 0.6, 1.6, 0.05, "x")
	_slider_row(ctrl, "Tilt sensitivity", "tilt_sensitivity", 0.5, 1.6, 0.05, "x")
	_toggle_row(ctrl, "Invert tilt steering", "invert_tilt")
	_toggle_row(ctrl, "Simple button throttle (auto gas, brake cuts it)", "auto_throttle")
	_toggle_row(ctrl, "Show input bars (throttle / brake / steer)", "show_input_bars")
	ctrl.add_child(UIKit.label("Throttle is analog: slide your right thumb up the pedal. Brake is the big red pedal. ERS is a hold button.", 14, UIKit.COL_DIM))

	# ---------------- COMFORT & CAMERA
	var comfort := _section(left, "SPEED FEEL, CAMERA & COMFORT", UIKit.COL_PINK)
	_seg_row(comfort, "Speed effects", ["off", "low", "medium", "high"], ["Off", "Low", "Medium", "High"], "speed_feel")
	_seg_row(comfort, "Camera", ["chase", "cockpit", "top"], ["Chase", "Cockpit", "Top"], "camera_mode")
	_toggle_row(comfort, "Reduce motion (no shake, blur or chromatic aberration)", "reduce_motion")

	# ---------------- AUDIO
	var audio_sec := _section(left, "AUDIO & HAPTICS", UIKit.COL_YELLOW)
	_slider_row(audio_sec, "Music volume", "music_volume", 0.0, 1.0, 0.05, "%")
	_slider_row(audio_sec, "Engine & effects volume", "sfx_volume", 0.0, 1.0, 0.05, "%")
	_toggle_row(audio_sec, "Haptics (kerbs, gear shifts, impacts, throttle detents)", "haptics")

	# ---------------- GRAPHICS
	var gfx := _section(right, "GRAPHICS & PERFORMANCE", UIKit.COL_ORANGE)
	_seg_row(gfx, "Quality preset", ["low", "medium", "high"], ["Low", "Medium", "High"], "quality")
	_toggle_row(gfx, "Adaptive quality (drop a preset if frames get slow)", "adaptive_quality")
	_quality_label = UIKit.label("", 15, UIKit.COL_DIM)
	gfx.add_child(_quality_label)
	_updaters.append(_refresh_quality_label)

	# ---------------- GAMEPLAY DEFAULTS
	var play := _section(right, "GAMEPLAY DEFAULTS", UIKit.COL_TEAL)
	_seg_row(play, "AI difficulty", ["rookie", "pro", "legend"], ["Rookie", "Pro", "Legend"], "difficulty")
	_seg_row(play, "Steward strictness", ["relaxed", "standard", "strict"], ["Relaxed", "Standard", "Strict"], "rules_strictness")
	play.add_child(UIKit.label("Rookie: slower AI and more mistakes. Legend: fastest AI, almost no errors. Strict stewards give fewer warnings and bigger penalties.", 14, UIKit.COL_DIM))

	# ---------------- DATA
	var data := _section(right, "DRIVER NAME & SAVE DATA", UIKit.COL_YELLOW)
	var name_row := UIKit.hbox(8)
	data.add_child(name_row)
	var nl := UIKit.label("Quick Race name", 19, UIKit.COL_TEXT)
	nl.custom_minimum_size = Vector2(230, 0)
	name_row.add_child(nl)
	var name_edit := LineEdit.new()
	name_edit.text = str(App.settings.get("player_name", "Rookie"))
	name_edit.max_length = 16
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.add_theme_font_size_override("font_size", 19)
	name_edit.add_theme_stylebox_override("normal", UIKit._box(Color(0.08, 0.1, 0.26, 0.95), Color(0.5, 0.58, 0.9, 0.7), 10, 2, 6))
	name_edit.add_theme_stylebox_override("focus", UIKit._box(Color(0.1, 0.12, 0.32, 0.98), UIKit.COL_YELLOW, 10, 2, 6))
	name_edit.add_theme_color_override("font_color", UIKit.COL_TEXT)
	name_edit.text_submitted.connect(func(t: String) -> void:
		var nm: String = t.strip_edges().substr(0, 16)
		App.update_setting("player_name", nm if nm != "" else "Rookie"))
	name_edit.focus_exited.connect(func() -> void:
		var nm: String = name_edit.text.strip_edges().substr(0, 16)
		App.update_setting("player_name", nm if nm != "" else "Rookie"))
	name_row.add_child(name_edit)
	var btn_row := UIKit.hbox(8)
	data.add_child(btn_row)
	_delete_btn = UIKit.small_button("Delete Career Save", Color(0.5, 0.22, 0.28), 16)
	_delete_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_delete_btn.pressed.connect(_on_delete_pressed)
	btn_row.add_child(_delete_btn)
	var reset_btn := UIKit.small_button("Reset Settings", UIKit.COL_PANEL_LIGHT, 16)
	reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_btn.pressed.connect(func() -> void:
		for k in App.store.DEFAULT_SETTINGS.keys():
			App.settings[k] = App.store.DEFAULT_SETTINGS[k]
		App.store.save_settings(App.settings)
		App.apply_graphics()
		if App.audio != null:
			App.audio.call("apply_settings", App.settings)
		App.settings_changed.emit()
		App.toast("Settings reset to defaults"))
	btn_row.add_child(reset_btn)


func _section(parent: VBoxContainer, title_text: String, color: Color) -> VBoxContainer:
	var p := UIKit.panel(UIKit.COL_PANEL, 20, 14)
	parent.add_child(p)
	var v := UIKit.vbox(6)
	p.add_child(v)
	var h := UIKit.hbox(8)
	v.add_child(h)
	h.add_child(UIKit.title(title_text, 20, color))
	v.add_child(UIKit.divider(Color(0.5, 0.58, 0.9, 0.25), 1))
	return v


func _style_toggle(b: Button, active: bool, accent: Color = UIKit.COL_YELLOW) -> void:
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


func _seg_row(parent: VBoxContainer, title_text: String, ids: Array, labels: Array, key: String) -> void:
	var h := UIKit.hbox(8)
	parent.add_child(h)
	var l := UIKit.label(title_text, 18, UIKit.COL_TEXT)
	l.custom_minimum_size = Vector2(215, 0)
	h.add_child(l)
	var btns: Dictionary = {}
	for i in ids.size():
		var val: String = str(ids[i])
		var b := UIKit.small_button(str(labels[i]), UIKit.COL_PANEL_LIGHT, 16)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(40, 40)
		b.pressed.connect(func() -> void:
			if App.audio != null:
				App.audio.call("sfx", "click")
			App.update_setting(key, val))
		btns[val] = b
		h.add_child(b)
	var refresh := func() -> void:
		for k_obj in btns.keys():
			var kb: Button = btns[k_obj]
			_style_toggle(kb, str(App.settings.get(key, "")) == str(k_obj))
	_updaters.append(refresh)
	refresh.call()


func _toggle_row(parent: VBoxContainer, title_text: String, key: String) -> void:
	var h := UIKit.hbox(8)
	parent.add_child(h)
	var l := UIKit.label(title_text, 18, UIKit.COL_TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_child(l)
	var b := UIKit.small_button("OFF", UIKit.COL_PANEL_LIGHT, 16)
	b.custom_minimum_size = Vector2(92, 40)
	b.pressed.connect(func() -> void:
		if App.audio != null:
			App.audio.call("sfx", "click")
		App.update_setting(key, not bool(App.settings.get(key, false))))
	h.add_child(b)
	var refresh := func() -> void:
		var on: bool = bool(App.settings.get(key, false))
		b.text = "ON" if on else "OFF"
		_style_toggle(b, on, UIKit.COL_TEAL)
	_updaters.append(refresh)
	refresh.call()


func _slider_row(parent: VBoxContainer, title_text: String, key: String, min_v: float, max_v: float, step: float, unit: String) -> void:
	var h := UIKit.hbox(8)
	parent.add_child(h)
	var l := UIKit.label(title_text, 18, UIKit.COL_TEXT)
	l.custom_minimum_size = Vector2(215, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_child(l)
	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step
	slider.value = float(App.settings.get(key, min_v))
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(120, 34)
	slider.focus_mode = Control.FOCUS_ALL
	h.add_child(slider)
	var val_label := UIKit.label("", 17, UIKit.COL_YELLOW, HORIZONTAL_ALIGNMENT_RIGHT)
	val_label.custom_minimum_size = Vector2(62, 0)
	h.add_child(val_label)
	var fmt := func(v: float) -> String:
		if unit == "%":
			return "%d%%" % int(round(v * 100.0))
		return "%.2fx" % v
	val_label.text = fmt.call(slider.value)
	slider.value_changed.connect(func(v: float) -> void:
		val_label.text = fmt.call(v)
		App.update_setting(key, v))
	var refresh := func() -> void:
		var want: float = float(App.settings.get(key, min_v))
		if absf(slider.value - want) > 0.0001:
			slider.set_value_no_signal(want)
		val_label.text = fmt.call(want)
	_updaters.append(refresh)


func _refresh_quality_label() -> void:
	if _quality_label == null:
		return
	var p: Dictionary = App.preset()
	_quality_label.text = "Render scale %.0f%%  •  frame cap %d fps  •  shadows: %s  •  speed effects: %s" % [float(p.get("render_scale", 1.0)) * 100.0, int(p.get("fps_cap", 60)), str(p.get("shadows", "")), str(App.settings.get("speed_feel", "high"))]


func _on_delete_pressed() -> void:
	if not _delete_armed:
		_delete_armed = true
		if App.has_career():
			_delete_btn.text = "Tap again to DELETE career save"
		else:
			_delete_btn.text = "No career save found"
			_delete_armed = false
		return
	_delete_armed = false
	App.delete_career()
	_delete_btn.text = "Career save deleted"
	App.toast("Career save deleted")
