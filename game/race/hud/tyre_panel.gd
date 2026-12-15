class_name TyrePanel
extends Control
## Tyre widget: four wear bars (FL, FR, RL, RR), temperature, compound, and pit window hint.

var _snap: Dictionary = {}
var _tyres_cfg: Dictionary = {}
var _show_hint: bool = true
var _glow: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func configure(tyres_cfg: Dictionary, show_hint: bool) -> void:
	_tyres_cfg = tyres_cfg
	_show_hint = show_hint


func update_state(snap: Dictionary, dt: float) -> void:
	_snap = snap
	_glow += dt
	queue_redraw()


func _draw() -> void:
	if _snap.is_empty():
		return
	var f: Font = UIKit.font()
	var w: float = size.x
	var h: float = size.y
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.06, 0.16, 0.62)
	bg.set_corner_radius_all(16)
	bg.border_color = Color(0.5, 0.58, 0.9, 0.45)
	bg.set_border_width_all(2)
	draw_style_box(bg, Rect2(Vector2.ZERO, size))
	var compound: String = str(_snap.get("compound", "medium"))
	var comp: Dictionary = _tyres_cfg.get("compounds", {}).get(compound, {})
	var ccol: Color = Color.from_string(str(comp.get("color", "#ffffff")), Color.WHITE)
	var wear: float = clampf(float(_snap.get("wear", 0.0)), 0.0, 1.0)
	var temp: float = float(_snap.get("tyre_temp", 0.0))
	var opt_t: float = float(comp.get("optimal_temp_c", 90.0))
	var win: float = float(comp.get("temp_window_c", 25.0))
	# Compound header
	draw_circle(Vector2(22, 22), 11.0, ccol)
	draw_arc(Vector2(22, 22), 11.0, 0.0, TAU, 20, Color(0.05, 0.06, 0.16), 3.0, true)
	draw_string(f, Vector2(40, 28), str(comp.get("name", compound)).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1))
	# Compounds used chips (shapes + colours for accessibility)
	var used: Array = _snap.get("compounds_used", [])
	var cx: float = w - 16.0
	for c_obj in ["soft", "medium", "hard"]:
		var cid: String = str(c_obj)
		if not used.has(cid):
			continue
		var cc: Dictionary = _tyres_cfg.get("compounds", {}).get(cid, {})
		var col: Color = Color.from_string(str(cc.get("color", "#ffffff")), Color.WHITE)
		var ch: String = str(cc.get("short", cid.substr(0, 1)).to_upper())
		draw_circle(Vector2(cx, 22), 9.0, Color(col.r, col.g, col.b, 0.3))
		draw_arc(Vector2(cx, 22), 9.0, 0.0, TAU, 16, col, 2.0, true)
		draw_string(f, Vector2(cx - 6, 27), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
		cx -= 26.0
	# Four tyre wear bars in a 2x2 layout representing the car
	var bars: Array = [["FL", 0.12, 0.3], ["FR", 0.56, 0.3], ["RL", 0.12, 0.62], ["RR", 0.56, 0.62]]
	for b_obj in bars:
		var label: String = str(b_obj[0])
		var bx: float = float(b_obj[1]) * w
		var by: float = float(b_obj[2]) * h + 6.0
		var bw: float = w * 0.36
		var bh: float = 14.0
		draw_string(f, Vector2(bx, by - 4.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.65, 0.7, 0.88))
		draw_rect(Rect2(bx, by, bw, bh), Color(0.03, 0.04, 0.12, 0.9))
		var life: float = 1.0 - wear
		var bar_col: Color = Color(0.3, 0.88, 0.48) if wear < 0.55 else (Color(1.0, 0.82, 0.25) if wear < 0.78 else Color(1.0, 0.23, 0.31))
		draw_rect(Rect2(bx + 2, by + 2, (bw - 4) * life, bh - 4), bar_col)
		# Grip state shown as tick marks (shape cue too)
		draw_string(f, Vector2(bx + bw + 6, by + 12.0), "%d%%" % int(round(life * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.85, 0.88, 1.0))
	# Temperature indicator
	var ty: float = h - 34.0
	draw_string(f, Vector2(16, ty - 4.0), "TYRE TEMP", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.65, 0.7, 0.88))
	var tw: float = w - 32.0
	draw_rect(Rect2(16, ty, tw, 10), Color(0.03, 0.04, 0.12, 0.9))
	var t_lo: float = opt_t - win
	var t_hi: float = opt_t + win
	var t_min: float = opt_t - 70.0
	var t_max: float = opt_t + 60.0
	var opt_x0: float = clampf((t_lo - t_min) / (t_max - t_min), 0.0, 1.0) * tw
	var opt_x1: float = clampf((t_hi - t_min) / (t_max - t_min), 0.0, 1.0) * tw
	draw_rect(Rect2(16 + opt_x0, ty, opt_x1 - opt_x0, 10), Color(0.25, 0.8, 0.45, 0.55))
	var t_x: float = clampf((temp - t_min) / (t_max - t_min), 0.0, 1.0) * tw
	var in_win: bool = temp >= t_lo and temp <= t_hi
	draw_rect(Rect2(16 + t_x - 3.0, ty - 3.0, 6.0, 16.0), Color(1.0, 1.0, 1.0) if in_win else Color(1.0, 0.75, 0.3))
	draw_string(f, Vector2(16, ty + 26.0), "%.0f C  %s" % [temp, "OPTIMAL" if in_win else ("COLD" if temp < t_lo else "OVERHEAT")], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.6, 0.9, 0.7) if in_win else Color(1.0, 0.75, 0.3))
	# Pit window hint
	if _show_hint:
		var hint: String = ""
		var hcol: Color = Color(0.6, 0.9, 0.7)
		if bool(_snap.get("pit_stop_active", false)):
			hint = "PIT STOP IN PROGRESS"
			hcol = Color(1.0, 0.82, 0.25)
		elif bool(_snap.get("in_pit", false)):
			hint = "PIT LANE • LIMITER ON"
			hcol = Color(0.4, 0.9, 1.0)
		elif bool(_snap.get("pit_pending", false)):
			hint = "BOX THIS LAP"
			hcol = Color(1.0, 0.82, 0.25)
		elif wear > float(_tyres_cfg.get("pit_window_wear", 0.72)):
			hint = "PIT WINDOW OPEN"
			hcol = Color(1.0, 0.55, 0.3)
		var remaining_m: float = float(_snap.get("tyre_remaining_m", 0.0))
		if hint == "" and remaining_m > 0.0:
			hint = "TYRE LIFE ~%d m" % int(remaining_m)
			hcol = Color(0.65, 0.7, 0.88)
		if hint != "":
			var blink: float = 0.75 + 0.25 * sin(_glow * 6.0) if hint in ["BOX THIS LAP", "PIT WINDOW OPEN"] else 1.0
			draw_string(f, Vector2(16, h - 6.0), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(hcol.r, hcol.g, hcol.b, blink))
