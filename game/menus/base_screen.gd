class_name BaseScreen
extends Control
## Shared layout for all menu screens: dimmed backdrop, header bar and content area.

var params: Dictionary = {}
var top_bar: HBoxContainer
var content: VBoxContainer
var content_scroll: ScrollContainer
var header_right: HBoxContainer
var _toast_label: Label
var _built: bool = false


func set_params(p: Dictionary) -> void:
	params = p


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_frame()
	_build_content()
	App.settings_changed.connect(_on_settings_changed)


func _on_settings_changed() -> void:
	pass


func _process(_delta: float) -> void:
	var tpanel: Node = get_node_or_null("Toast")
	if tpanel is Control:
		var ctl: Control = tpanel
		ctl.visible = App.toast_time > 0.0
		if ctl.visible:
			_toast_label.text = App.toast_message


func _build_frame() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.045, 0.06, 0.17, 0.42)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var m := UIKit.margin(30, 16, 30, 18)
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(m)
	var col := UIKit.vbox(8)
	m.add_child(col)
	top_bar = UIKit.hbox(14)
	col.add_child(top_bar)
	var area := Control.new()
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(area)
	content = UIKit.vbox(10)
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	area.add_child(content)
	_toast_label = UIKit.label("", 22, UIKit.COL_WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	var tpanel := UIKit.panel(Color(0.06, 0.07, 0.2, 0.92), 16, 10)
	tpanel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	tpanel.position = Vector2(-220, -76)
	tpanel.custom_minimum_size = Vector2(440, 0)
	tpanel.add_child(_toast_label)
	tpanel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tpanel)
	tpanel.name = "Toast"
	set_process(true)


func add_header(title_text: String, subtitle: String = "", back_screen: String = "", back_text: String = "Back") -> void:
	if back_screen != "":
		var back := UIKit.button("< " + back_text, false, UIKit.COL_YELLOW, 19)
		back.custom_minimum_size = Vector2(120, 46)
		back.pressed.connect(func() -> void:
			if App.audio != null:
				App.audio.call("sfx", "click")
			App.show_screen(back_screen))
		top_bar.add_child(back)
	var titles := UIKit.vbox(0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(titles)
	titles.add_child(UIKit.title(title_text, 34, UIKit.COL_YELLOW))
	if subtitle != "":
		titles.add_child(UIKit.label(subtitle, 17, UIKit.COL_DIM))
	header_right = UIKit.hbox(10)
	header_right.alignment = BoxContainer.ALIGNMENT_END
	top_bar.add_child(header_right)


func _build_content() -> void:
	pass


func toast(text: String) -> void:
	App.toast(text)


func make_credits_chip(text: String) -> PanelContainer:
	return UIKit.chip(text, UIKit.COL_YELLOW, 18)


func dim_overlay(alpha: float = 0.65) -> ColorRect:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.14, alpha)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	move_child(dim, 0)
	return dim
