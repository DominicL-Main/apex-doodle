class_name UIKit
extends RefCounted
## Shared cartoon UI helpers: colours, labels, buttons, panels and layout.

const COL_BG: Color = Color(0.075, 0.095, 0.22)
const COL_BG2: Color = Color(0.13, 0.16, 0.36)
const COL_PANEL: Color = Color(0.11, 0.14, 0.31, 0.94)
const COL_PANEL_LIGHT: Color = Color(0.2, 0.24, 0.48, 0.95)
const COL_TEXT: Color = Color(1.0, 0.97, 0.92)
const COL_DIM: Color = Color(0.72, 0.77, 0.92)
const COL_YELLOW: Color = Color(1.0, 0.82, 0.25)
const COL_ORANGE: Color = Color(1.0, 0.48, 0.1)
const COL_PINK: Color = Color(1.0, 0.31, 0.64)
const COL_TEAL: Color = Color(0.09, 0.78, 0.72)
const COL_BLUE: Color = Color(0.14, 0.34, 1.0)
const COL_RED: Color = Color(1.0, 0.23, 0.31)
const COL_GREEN: Color = Color(0.33, 0.88, 0.48)
const COL_DARK: Color = Color(0.04, 0.05, 0.13)
const COL_WHITE: Color = Color(0.98, 0.97, 0.94)

static var _font: Font = null


static func font() -> Font:
	if _font == null:
		_font = ThemeDB.fallback_font
	return _font


static func label(text: String, size: int = 20, color: Color = COL_TEXT, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align as HorizontalAlignment
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.12, 0.85))
	l.add_theme_constant_override("outline_size", maxi(2, int(size / 6)))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if size <= 22 else TextServer.AUTOWRAP_OFF
	return l


static func title(text: String, size: int = 46, color: Color = COL_YELLOW) -> Label:
	var l := label(text, size, color)
	l.add_theme_constant_override("outline_size", maxi(4, int(size / 7)))
	return l


static func _box(bg: Color, border: Color, radius: int = 16, border_w: int = 3, pad: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad + 6
	sb.content_margin_right = pad + 6
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 3)
	return sb


static func style_button(b: Button, primary: bool = false, accent: Color = COL_YELLOW, font_size: int = 22) -> void:
	var base: Color = accent if primary else COL_PANEL_LIGHT
	var border: Color = COL_DARK if primary else Color(0.5, 0.58, 0.9, 0.7)
	var txt: Color = COL_DARK if primary else COL_TEXT
	b.add_theme_stylebox_override("normal", _box(base, border, 16, 3, 10))
	b.add_theme_stylebox_override("hover", _box(base.lightened(0.12), border, 16, 3, 10))
	b.add_theme_stylebox_override("pressed", _box(base.darkened(0.15), border, 16, 3, 10))
	b.add_theme_stylebox_override("focus", _box(base.lightened(0.06), COL_WHITE, 16, 3, 10))
	b.add_theme_stylebox_override("disabled", _box(Color(0.22, 0.25, 0.4, 0.7), Color(0.3, 0.33, 0.5, 0.7), 16, 3, 10))
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", txt)
	b.add_theme_color_override("font_hover_color", txt)
	b.add_theme_color_override("font_pressed_color", txt)
	b.add_theme_color_override("font_focus_color", txt)
	b.add_theme_color_override("font_disabled_color", Color(0.6, 0.64, 0.78))
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 50)


static func button(text: String, primary: bool = false, accent: Color = COL_YELLOW, font_size: int = 22) -> Button:
	var b := Button.new()
	b.text = text
	style_button(b, primary, accent, font_size)
	return b


static func small_button(text: String, accent: Color = COL_PANEL_LIGHT, font_size: int = 17) -> Button:
	var b := Button.new()
	b.text = text
	var base: Color = accent
	b.add_theme_stylebox_override("normal", _box(base, COL_DARK, 12, 2, 6))
	b.add_theme_stylebox_override("hover", _box(base.lightened(0.12), COL_DARK, 12, 2, 6))
	b.add_theme_stylebox_override("pressed", _box(base.darkened(0.15), COL_DARK, 12, 2, 6))
	b.add_theme_stylebox_override("focus", _box(base.lightened(0.06), COL_WHITE, 12, 2, 6))
	b.add_theme_stylebox_override("disabled", _box(Color(0.22, 0.25, 0.4, 0.7), Color(0.3, 0.33, 0.5, 0.7), 12, 2, 6))
	b.add_theme_font_size_override("font_size", font_size)
	var txt_col: Color = COL_DARK if accent.get_luminance() > 0.6 else COL_TEXT
	b.add_theme_color_override("font_color", txt_col)
	b.add_theme_color_override("font_hover_color", txt_col)
	b.add_theme_color_override("font_pressed_color", txt_col)
	b.add_theme_color_override("font_focus_color", txt_col)
	b.custom_minimum_size = Vector2(56, 40)
	return b


static func panel(bg: Color = COL_PANEL, radius: int = 22, pad: int = 16) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(bg, Color(0.5, 0.58, 0.9, 0.45), radius, 2, pad))
	return p


static func chip(text: String, color: Color = COL_TEAL, font_size: int = 16) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := _box(Color(color.r, color.g, color.b, 0.25), color, 12, 2, 3)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", sb)
	var l := label(text, font_size, color, HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_constant_override("outline_size", 0)
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func vbox(sep: int = 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep: int = 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func margin(left: int, top: int, right: int, bottom: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", left)
	m.add_theme_constant_override("margin_top", top)
	m.add_theme_constant_override("margin_right", right)
	m.add_theme_constant_override("margin_bottom", bottom)
	return m


static func expand(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


static func spacer(expand_h: bool = false, expand_v: bool = false, min_w: int = 0, min_h: int = 0) -> Control:
	var s := Control.new()
	s.custom_minimum_size = Vector2(min_w, min_h)
	if expand_h:
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if expand_v:
		s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return s


static func divider(color: Color = Color(0.5, 0.58, 0.9, 0.3), height: int = 2) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(0, height)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func scroll() -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return s


static func bar(value: float, color: Color, height: int = 14) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.min_value = 0.0
	pb.max_value = 1.0
	pb.value = clampf(value, 0.0, 1.0)
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(80, height)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.04, 0.05, 0.14, 0.8)
	bg.set_corner_radius_all(height / 2)
	var fl := StyleBoxFlat.new()
	fl.bg_color = color
	fl.set_corner_radius_all(height / 2)
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fl)
	return pb


static func format_time(seconds: float) -> String:
	if seconds <= 0.0 or is_nan(seconds):
		return "--:--.---"
	var m: int = int(seconds / 60.0)
	var s: float = seconds - float(m) * 60.0
	if m > 0:
		return "%d:%06.3f" % [m, s]
	return "%.3f" % s


static func format_gap(seconds: float) -> String:
	if seconds <= 0.0:
		return "WINNER"
	return "+%.3f" % seconds


static func hex_color(hex: String, fallback: Color = COL_YELLOW) -> Color:
	if hex == "":
		return fallback
	return Color.from_string(hex, fallback)


static func clear_children(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()
