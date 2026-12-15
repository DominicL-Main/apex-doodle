class_name SpeedoGauge
extends Control
## Speedometer panel: big km/h number, gear, rev bar with shift lights, ERS and DRS.

var speed_kmh: float = 0.0
var rpm: float = 0.0
var max_rpm: float = 12500.0
var idle_rpm: float = 4200.0
var gear: int = 1
var ers_energy: float = 0.0
var ers_active: bool = false
var drs_active: bool = false
var drs_eligible: bool = false
var limiter: bool = false
var in_pit: bool = false
var pit_limit_kph: float = 60.0
var _top_speed: float = 0.0
var _pulse: float = 0.0
var _last_kmh: float = -1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func update_state(snap: Dictionary, dt: float, p_max_rpm: float, p_idle_rpm: float, p_pit_limit: float) -> void:
	max_rpm = p_max_rpm
	idle_rpm = p_idle_rpm
	pit_limit_kph = p_pit_limit
	speed_kmh = float(snap.get("speed", 0.0)) * 3.6
	rpm = float(snap.get("rpm", 0.0))
	gear = int(snap.get("gear", 1))
	ers_energy = float(snap.get("ers_energy", 0.0))
	ers_active = bool(snap.get("ers_active", false))
	drs_active = bool(snap.get("drs_active", false))
	drs_eligible = bool(snap.get("drs_eligible", false))
	limiter = bool(snap.get("limiter_active", false))
	in_pit = bool(snap.get("in_pit", false))
	if speed_kmh > _top_speed + 1.0:
		if _top_speed > 20.0:
			_pulse = 1.0
		_top_speed = speed_kmh
	_pulse = maxf(0.0, _pulse - dt * 2.5)
	if absf(speed_kmh - _last_kmh) > 0.2:
		_last_kmh = speed_kmh
	queue_redraw()


func _draw() -> void:
	var f: Font = UIKit.font()
	var w: float = size.x
	var h: float = size.y
	# Backing panel
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.06, 0.16, 0.66)
	bg.set_corner_radius_all(18)
	bg.border_color = Color(0.5, 0.58, 0.9, 0.45)
	bg.set_border_width_all(2)
	draw_style_box(bg, Rect2(Vector2.ZERO, size))
	# Speed number
	var spd: int = int(round(speed_kmh))
	var spd_text: String = "%d" % spd
	var spd_size: int = 46 + int(_pulse * 10.0)
	var num_w: float = f.get_string_size(spd_text, HORIZONTAL_ALIGNMENT_LEFT, -1, spd_size).x
	var num_col: Color = Color(1.0, 0.82, 0.25) if _pulse > 0.25 else Color(1.0, 1.0, 1.0)
	if in_pit:
		num_col = Color(0.4, 0.9, 1.0)
	draw_string_outline(f, Vector2(16, 56), spd_text, HORIZONTAL_ALIGNMENT_LEFT, -1, spd_size, 8, Color(0.03, 0.04, 0.12))
	draw_string(f, Vector2(16, 56), spd_text, HORIZONTAL_ALIGNMENT_LEFT, -1, spd_size, num_col)
	draw_string(f, Vector2(20 + num_w, 56), "km/h", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.75, 0.8, 0.95))
	var sub_text: String = "PIT LIMITER %d" % int(pit_limit_kph) if in_pit else ("TOP %d" % int(_top_speed) if _top_speed > 20.0 else "LET'S GO")
	draw_string(f, Vector2(20, h - 10.0), sub_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.6, 0.8, 0.9) if in_pit else Color(0.65, 0.7, 0.88))
	# Gear box
	var gx: float = w - 132.0
	draw_style_box(bg, Rect2(gx, 10, 54, 60))
	var g_text: String = "N" if gear <= 0 else "%d" % gear
	draw_string(f, Vector2(gx + 2, 54), g_text, HORIZONTAL_ALIGNMENT_CENTER, 50, 40, Color(1.0, 0.82, 0.25))
	draw_string(f, Vector2(gx, 86), "GEAR", HORIZONTAL_ALIGNMENT_CENTER, 54, 11, Color(0.65, 0.7, 0.88))
	# Rev bar + shift lights
	var rx: float = 80.0
	var rw: float = w - rx - 140.0
	if rw < 60.0:
		rw = 60.0
	var ry: float = 16.0
	draw_rect(Rect2(rx, ry, rw, 13), Color(0.03, 0.04, 0.12, 0.9))
	var rev_t: float = clampf((rpm - idle_rpm) / maxf(max_rpm - idle_rpm, 1.0), 0.0, 1.0)
	var segs: int = 18
	for i in segs:
		var t: float = float(i) / float(segs)
		if t > rev_t:
			break
		var col: Color = Color(0.25, 0.88, 0.45) if t < 0.6 else (Color(1.0, 0.82, 0.25) if t < 0.82 else Color(1.0, 0.23, 0.31))
		draw_rect(Rect2(rx + 2 + t * (rw - 4), ry + 2, (rw - 4) / float(segs) - 2.0, 9), col)
	# Shift lights (5 dots) that flash near max rpm
	var flash: bool = rev_t > 0.94 and int(Time.get_ticks_msec() / 90) % 2 == 0
	for i in 5:
		var lit: bool = rev_t > 0.72 + float(i) * 0.055 or (flash and i >= 3)
		var lc: Color = Color(0.25, 0.88, 0.45) if i < 2 else (Color(1.0, 0.82, 0.25) if i < 4 else Color(0.35, 0.6, 1.0))
		draw_circle(Vector2(rx + 8 + float(i) * 22.0, ry + 30.0), 7.0, lc if lit else Color(0.15, 0.17, 0.3))
	# ERS bar
	var ey: float = 46.0
	draw_string(f, Vector2(rx, ey + 4.0), "ERS", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.65, 0.7, 0.88))
	var ew: float = 84.0
	draw_rect(Rect2(rx + 30, ey - 6.0, ew, 10), Color(0.03, 0.04, 0.12, 0.9))
	var ecol: Color = Color(1.0, 0.82, 0.25) if ers_active else Color(0.3, 0.6, 1.0)
	draw_rect(Rect2(rx + 31, ey - 5.0, (ew - 2) * clampf(ers_energy, 0.0, 1.0), 8), ecol)
	# DRS chip
	var dx: float = rx + 126.0
	var dtext: String = "DRS" if drs_active else ("DRS ARMED" if drs_eligible else "DRS")
	var dcol: Color = Color(0.25, 0.9, 0.45) if drs_active else (Color(1.0, 0.82, 0.25) if drs_eligible else Color(0.35, 0.38, 0.55))
	draw_rect(Rect2(dx, ey - 10.0, 86, 20), Color(dcol.r, dcol.g, dcol.b, 0.25))
	draw_rect(Rect2(dx, ey - 10.0, 86, 20), dcol, false, 2.0)
	draw_string(f, Vector2(dx, ey + 5.0), dtext, HORIZONTAL_ALIGNMENT_CENTER, 86, 12, dcol)
