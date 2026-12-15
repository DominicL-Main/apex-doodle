class_name RaceHud
extends CanvasLayer
## In-race HUD: position/lap/timers, penalty clock, banners, start lights, speedo,
## tyres, minimap, input bars, touch controls, pit compound menu and pause menu.

signal restart_requested
signal quit_requested

var root: Control
var touch: TouchControls
var speedo: SpeedoGauge
var minimap: RaceMinimap
var tyres: TyrePanel
var input_bars: InputBars
var lights: LightsOverlay

var pos_label: Label
var lap_label: Label
var cur_time_label: Label
var last_time_label: Label
var best_time_label: Label
var gap_label: Label
var penalty_label: Label
var banner_panel: PanelContainer
var banner_label: Label
var big_label: Label
var flag_label: Label
var wrong_way_label: Label
var hint_label: Label
var pit_btn: Button
var cam_btn: Button
var pause_btn: Button
var pause_panel: Control
var pit_panel: Control
var pit_buttons: Dictionary = {}
var pit_info_label: Label
var _ctx: Dictionary = {}
var _aids: Dictionary = {}
var _settings: Dictionary = {}
var _track: TrackModel
var _tyres_cfg: Dictionary = {}
var _car_cfg: Dictionary = {}
var _player_id: String = ""
var _mode: String = "race"
var _laps_total: int = 3
var _pit_limit_kph: float = 60.0
var _banner_time: float = 0.0
var _banner_duration: float = 2.8
var _banner_queue: Array = []
var _big_time: float = 0.0
var _big_duration: float = 0.0
var _paused: bool = false
var _pit_menu_open: bool = false
var _t: float = 0.0
var _last_pen_text: String = ""
var _pending_compound: String = "medium"
var _marker_text: String = ""
var _marker_color: Color = Color(0.7, 0.9, 0.7)
var _finish_shown: bool = false


class InputBars extends Control:
	var thr: float = 0.0
	var brk: float = 0.0
	var steer: float = 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var f: Font = UIKit.font()
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.05, 0.06, 0.16, 0.55)
		bg.set_corner_radius_all(12)
		bg.border_color = Color(0.5, 0.58, 0.9, 0.4)
		bg.set_border_width_all(2)
		draw_style_box(bg, Rect2(Vector2.ZERO, size))
		var x0: float = 12.0
		var bw: float = (size.x - 24.0) * 0.34
		draw_string(f, Vector2(x0, 15), "THROTTLE", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.7, 0.75, 0.9))
		draw_rect(Rect2(x0, 20, bw, 9), Color(0.03, 0.04, 0.12, 0.9))
		draw_rect(Rect2(x0 + 1, 21, (bw - 2) * clampf(thr, 0.0, 1.0), 7), Color(0.25, 0.88, 0.48))
		var x1: float = x0 + bw + 10.0
		draw_string(f, Vector2(x1, 15), "BRAKE", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.7, 0.75, 0.9))
		draw_rect(Rect2(x1, 20, bw, 9), Color(0.03, 0.04, 0.12, 0.9))
		draw_rect(Rect2(x1 + 1, 21, (bw - 2) * clampf(brk, 0.0, 1.0), 7), Color(1.0, 0.3, 0.36))
		# Steering bar centred
		draw_string(f, Vector2(x0, 48), "STEER", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.7, 0.75, 0.9))
		var sx: float = x0 + 46.0
		var sw: float = size.x - sx - 12.0
		var mid: float = sx + sw * 0.5
		draw_rect(Rect2(sx, 40, sw, 9), Color(0.03, 0.04, 0.12, 0.9))
		var sv: float = clampf(steer, -1.0, 1.0)
		var fill_x: float = mid if sv >= 0.0 else mid + sv * sw * 0.5
		draw_rect(Rect2(fill_x, 41, absf(sv) * sw * 0.5, 7), Color(0.3, 0.55, 1.0))
		draw_line(Vector2(mid, 38), Vector2(mid, 51), Color(1, 1, 1, 0.5), 2.0)


class LightsOverlay extends Control:
	var lights_on: int = 0
	var lights_out: bool = false
	var visible_state: bool = true
	var countdown_text: String = ""
	var _flash: float = 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if not visible_state:
			return
		_flash += get_process_delta_time()
		var f: Font = UIKit.font()
		var w: float = size.x
		var cx: float = w * 0.5
		var cy: float = 190.0
		var panel := StyleBoxFlat.new()
		panel.bg_color = Color(0.04, 0.05, 0.14, 0.85)
		panel.set_corner_radius_all(30)
		panel.border_color = Color(0.5, 0.58, 0.9, 0.6)
		panel.set_border_width_all(3)
		draw_style_box(panel, Rect2(cx - 250, cy - 56, 500, 112))
		for i in 5:
			var lx: float = cx - 148.0 + float(i) * 74.0
			var lit: bool = i < lights_on and not lights_out
			draw_circle(Vector2(lx, cy), 28.0, Color(0.12, 0.1, 0.16))
			if lit:
				draw_circle(Vector2(lx, cy), 26.0, Color(1.0, 0.16, 0.22, 0.25))
				draw_circle(Vector2(lx, cy), 20.0, Color(1.0, 0.2, 0.26))
				draw_circle(Vector2(lx - 6, cy - 6), 6.0, Color(1.0, 0.75, 0.75, 0.8))
			elif lights_out:
				draw_circle(Vector2(lx, cy), 20.0, Color(0.2, 0.95, 0.45, 0.55 + 0.4 * sin(_flash * 12.0)))
		var txt: String = countdown_text
		if txt != "":
			var tw: float = f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
			draw_string(f, Vector2(cx - tw * 0.5, cy + 92.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1.0, 0.82, 0.25))


func configure(ctx: Dictionary) -> void:
	_ctx = ctx
	_track = ctx.get("track", null)
	_settings = ctx.get("settings", {})
	_aids = ctx.get("aids", {})
	_tyres_cfg = ctx.get("tyres_cfg", {})
	_car_cfg = ctx.get("car_cfg", {})
	_player_id = str(ctx.get("player_id", "__player__"))
	_mode = str(ctx.get("mode", "race"))
	_laps_total = int(ctx.get("laps_total", 3))
	_pit_limit_kph = float(ctx.get("pit_limit_kph", 60.0))


func _ready() -> void:
	layer = 10
	root = Control.new()
	root.name = "HudRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	# Touch controls first (behind HUD buttons so buttons get their touches first).
	touch = TouchControls.new()
	root.add_child(touch)
	touch.configure(_settings)

	# ---- Top-left: position, lap, times, penalty clock
	var tl := UIKit.vbox(2)
	tl.position = Vector2(16, 10)
	tl.size = Vector2(310, 130)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tl)
	var chips := UIKit.hbox(6)
	chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl.add_child(chips)
	pos_label = UIKit.title("P1/12", 30, UIKit.COL_YELLOW)
	chips.add_child(pos_label)
	lap_label = UIKit.title("LAP 1/3", 26, UIKit.COL_WHITE)
	chips.add_child(lap_label)
	penalty_label = UIKit.title("", 22, UIKit.COL_RED)
	chips.add_child(penalty_label)
	var times := UIKit.vbox(0)
	times.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl.add_child(times)
	cur_time_label = UIKit.label("0:00.000", 24, UIKit.COL_WHITE)
	times.add_child(cur_time_label)
	last_time_label = UIKit.label("LAST  --:--.---", 15, UIKit.COL_DIM)
	times.add_child(last_time_label)
	best_time_label = UIKit.label("BEST  --:--.---", 15, UIKit.COL_TEAL)
	times.add_child(best_time_label)
	gap_label = UIKit.label("", 15, UIKit.COL_DIM)
	times.add_child(gap_label)

	# ---- Speedometer (top centre)
	speedo = SpeedoGauge.new()
	speedo.anchor_left = 0.5
	speedo.anchor_right = 0.5
	speedo.anchor_top = 0.0
	speedo.anchor_bottom = 0.0
	speedo.offset_left = -236
	speedo.offset_right = 236
	speedo.offset_top = 8
	speedo.offset_bottom = 96
	root.add_child(speedo)

	# ---- Top-right buttons + minimap
	var btns := UIKit.hbox(6)
	btns.anchor_left = 1.0
	btns.anchor_right = 1.0
	btns.offset_left = -240
	btns.offset_right = -12
	btns.offset_top = 8
	btns.offset_bottom = 48
	btns.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(btns)
	pause_btn = UIKit.small_button("II", UIKit.COL_PANEL_LIGHT, 20)
	pause_btn.custom_minimum_size = Vector2(52, 40)
	pause_btn.pressed.connect(func() -> void:
		if App.audio != null:
			App.audio.call("sfx", "click")
		if has_meta("race"):
			var race_obj: Object = get_meta("race")
			if race_obj != null and race_obj.has_method("toggle_pause"):
				race_obj.call("toggle_pause")
				return
		toggle_pause(true))
	btns.add_child(pause_btn)
	cam_btn = UIKit.small_button("CAM", UIKit.COL_PANEL_LIGHT, 16)
	cam_btn.custom_minimum_size = Vector2(66, 40)
	cam_btn.pressed.connect(func() -> void:
		_emit_cam())
	btns.add_child(cam_btn)
	pit_btn = UIKit.small_button("PIT", UIKit.COL_TEAL, 17)
	pit_btn.custom_minimum_size = Vector2(90, 40)
	pit_btn.pressed.connect(func() -> void:
		if _pit_menu_open:
			close_pit_menu()
		else:
			open_pit_menu())
	btns.add_child(pit_btn)
	minimap = RaceMinimap.new()
	minimap.anchor_left = 1.0
	minimap.anchor_right = 1.0
	minimap.offset_left = -236
	minimap.offset_right = -12
	minimap.offset_top = 56
	minimap.offset_bottom = 198
	root.add_child(minimap)
	minimap.set_track(_track)

	# ---- Tyre panel (left, under timers)
	tyres = TyrePanel.new()
	tyres.position = Vector2(16, 146)
	tyres.size = Vector2(288, 192)
	root.add_child(tyres)
	tyres.configure(_tyres_cfg, bool(_aids.get("pit_hints", false)) and bool(_settings.get("aid_pit_hints", true)))

	# ---- Input bars
	input_bars = InputBars.new()
	input_bars.position = Vector2(16, 344)
	input_bars.size = Vector2(288, 56)
	root.add_child(input_bars)
	var debug_bars: bool = bool(_settings.get("show_input_bars", true))
	input_bars.visible = debug_bars and _mode != "time_trial"

	# ---- Braking marker hint (Driver Coach aid)
	hint_label = UIKit.label("", 18, UIKit.COL_YELLOW, HORIZONTAL_ALIGNMENT_CENTER)
	hint_label.anchor_left = 0.5
	hint_label.anchor_right = 0.5
	hint_label.offset_left = -236
	hint_label.offset_right = 236
	hint_label.offset_top = 98
	hint_label.offset_bottom = 126
	root.add_child(hint_label)

	# ---- Banner + big message + flags
	banner_panel = UIKit.panel(Color(0.06, 0.08, 0.2, 0.92), 14, 8)
	banner_panel.anchor_left = 0.5
	banner_panel.anchor_right = 0.5
	banner_panel.offset_left = -290
	banner_panel.offset_right = 290
	banner_panel.offset_top = 132
	banner_panel.offset_bottom = 178
	banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_panel.visible = false
	root.add_child(banner_panel)
	banner_label = UIKit.label("", 20, UIKit.COL_WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	banner_panel.add_child(banner_label)
	big_label = UIKit.title("", 58, UIKit.COL_YELLOW)
	big_label.anchor_left = 0.5
	big_label.anchor_right = 0.5
	big_label.offset_left = -420
	big_label.offset_right = 420
	big_label.offset_top = 190
	big_label.offset_bottom = 270
	big_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big_label.visible = false
	root.add_child(big_label)
	flag_label = UIKit.title("", 28, UIKit.COL_YELLOW)
	flag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	flag_label.anchor_left = 0.5
	flag_label.anchor_right = 0.5
	flag_label.offset_left = -360
	flag_label.offset_right = 360
	flag_label.offset_top = 236
	flag_label.offset_bottom = 270
	root.add_child(flag_label)
	wrong_way_label = UIKit.title("WRONG WAY!", 44, UIKit.COL_RED)
	wrong_way_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wrong_way_label.anchor_left = 0.5
	wrong_way_label.anchor_right = 0.5
	wrong_way_label.offset_left = -360
	wrong_way_label.offset_right = 360
	wrong_way_label.offset_top = 286
	wrong_way_label.offset_bottom = 344
	wrong_way_label.visible = false
	root.add_child(wrong_way_label)

	lights = LightsOverlay.new()
	lights.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(lights)

	# ---- Pit compound menu
	_build_pit_menu()
	_build_pause_menu()


func _emit_cam() -> void:
	# Race scene listens through the "meta" callback on root's parent; use a signal-like call.
	if has_meta("race"):
		var race: Object = get_meta("race")
		if race != null and race.has_method("cycle_camera"):
			race.call("cycle_camera")


func _build_pit_menu() -> void:
	pit_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.09, 0.24, 0.97)
	sb.border_color = UIKit.COL_TEAL
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(22)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	pit_panel.add_theme_stylebox_override("panel", sb)
	pit_panel.anchor_left = 0.5
	pit_panel.anchor_right = 0.5
	pit_panel.anchor_top = 0.5
	pit_panel.anchor_bottom = 0.5
	pit_panel.offset_left = -230
	pit_panel.offset_right = 230
	pit_panel.offset_top = -150
	pit_panel.offset_bottom = 150
	pit_panel.visible = false
	root.add_child(pit_panel)
	var v := UIKit.vbox(8)
	pit_panel.add_child(v)
	v.add_child(UIKit.title("PIT STOP", 30, UIKit.COL_TEAL))
	pit_info_label = UIKit.label("Choose the tyres for your stop. The car enters the pit lane at the next entry.", 16, UIKit.COL_DIM)
	pit_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(pit_info_label)
	for cid in ["soft", "medium", "hard"]:
		var comp: Dictionary = _tyres_cfg.get("compounds", {}).get(cid, {})
		var ccol: Color = Color.from_string(str(comp.get("color", "#ffffff")), Color.WHITE)
		var b := UIKit.button("", false, UIKit.COL_YELLOW, 22)
		b.custom_minimum_size = Vector2(0, 52)
		var cid2: String = cid
		b.pressed.connect(func() -> void:
			_pending_compound = cid2
			close_pit_menu()
			if App.audio != null:
				App.audio.call("sfx", "click")
			if has_meta("race"):
				var race: Object = get_meta("race")
				if race != null and race.has_method("request_pit"):
					race.call("request_pit", cid2))
		pit_buttons[cid] = b
		v.add_child(b)
		var _col: Color = ccol
	var cancel := UIKit.button("CANCEL", false, UIKit.COL_YELLOW, 19)
	cancel.custom_minimum_size = Vector2(0, 44)
	cancel.pressed.connect(close_pit_menu)
	v.add_child(cancel)


func _build_pause_menu() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.13, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)
	pause_panel = dim
	pause_panel.visible = false
	var p := PanelContainer.new()
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.offset_left = -250
	p.offset_right = 250
	p.offset_top = -190
	p.offset_bottom = 190
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.1, 0.27, 0.98)
	sb.border_color = UIKit.COL_YELLOW
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(24)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	p.add_theme_stylebox_override("panel", sb)
	dim.add_child(p)
	# Centre the panel inside the dim rect.
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.position = Vector2(-250, -190)
	p.size = Vector2(500, 380)
	var v := UIKit.vbox(10)
	p.add_child(v)
	v.add_child(UIKit.title("PAUSED", 40, UIKit.COL_YELLOW))
	var sub := UIKit.label("Take a breath. The race is waiting.", 17, UIKit.COL_DIM)
	v.add_child(sub)
	v.add_child(UIKit.spacer(false, false, 0, 6))
	var resume := UIKit.button("RESUME", true, UIKit.COL_TEAL, 24)
	resume.pressed.connect(func() -> void:
		if App.audio != null:
			App.audio.call("sfx", "click")
		if has_meta("race"):
			var race_obj: Object = get_meta("race")
			if race_obj != null and race_obj.has_method("resume"):
				race_obj.call("resume")
				return
		toggle_pause(false))
	v.add_child(resume)
	var restart := UIKit.button("RESTART RACE", false, UIKit.COL_YELLOW, 20)
	restart.pressed.connect(func() -> void:
		restart_requested.emit())
	v.add_child(restart)
	var quit := UIKit.button("QUIT TO MENU", false, UIKit.COL_YELLOW, 20)
	quit.pressed.connect(func() -> void:
		quit_requested.emit())
	v.add_child(quit)


func open_pit_menu() -> void:
	if _paused or _mode == "time_trial":
		return
	_pit_menu_open = true
	pit_panel.visible = true
	for cid_obj in pit_buttons.keys():
		var cid: String = str(cid_obj)
		var comp: Dictionary = _tyres_cfg.get("compounds", {}).get(cid, {})
		var ccol: Color = Color.from_string(str(comp.get("color", "#ffffff")), Color.WHITE)
		var b: Button = pit_buttons[cid]
		b.text = "FIT %s TYRES" % str(comp.get("name", cid)).to_upper()
		UIKit.style_button(b, true, ccol, 22)


func close_pit_menu() -> void:
	_pit_menu_open = false
	if pit_panel != null:
		pit_panel.visible = false


func toggle_pause(paused: bool) -> void:
	_paused = paused
	pause_panel.visible = paused
	close_pit_menu()
	touch.set_enabled(not paused)
	if App.audio != null:
		App.audio.call("set_race_active", not paused)


func is_paused() -> bool:
	return _paused


func is_pit_menu_open() -> bool:
	return _pit_menu_open


func show_big(text: String, color: Color, seconds: float) -> void:
	big_label.text = text
	big_label.add_theme_color_override("font_color", color)
	big_label.visible = true
	_big_time = seconds
	_big_duration = seconds


func push_event(ev: StewardEvent) -> void:
	if ev.type == "repeat_offender":
		return
	if ev.type == "pit" and ev.kind == "info":
		return
	var relevant: bool = ev.car_id == _player_id or ev.car_id == "" or ev.kind in ["flag", "safety_car", "stop_go"]
	if ev.type in ["lap", "finish"] and ev.car_id == _player_id:
		relevant = true
	if not relevant:
		return
	var col: Color = UIKit.COL_WHITE
	if ev.kind in ["penalty"]:
		col = Color(1.0, 0.55, 0.35)
	elif ev.kind == "stop_go":
		col = Color(1.0, 0.35, 0.35)
	elif ev.kind == "warning":
		col = UIKit.COL_YELLOW
	elif ev.kind == "incident":
		col = UIKit.COL_DIM
	elif ev.kind in ["flag", "safety_car"]:
		col = UIKit.COL_YELLOW
	else:
		col = UIKit.COL_TEAL
	var dur: float = 3.2 if ev.penalty_seconds > 0.0 or ev.kind == "stop_go" else 2.4
	if ev.type == "flag" and ev.message.begins_with("LIGHTS"):
		return
	_banner_queue.append({"msg": ev.message, "col": col, "dur": dur})
	if _banner_queue.size() > 3:
		_banner_queue = _banner_queue.slice(_banner_queue.size() - 3)
	if _banner_time <= 0.0:
		_next_banner()


func _next_banner() -> void:
	if _banner_queue.is_empty():
		_banner_time = 0.0
		banner_panel.visible = false
		return
	var b: Dictionary = _banner_queue.pop_front()
	banner_label.text = str(b.msg)
	banner_label.add_theme_color_override("font_color", b.col)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.2, 0.94)
	sb.border_color = b.col
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	banner_panel.add_theme_stylebox_override("panel", sb)
	banner_panel.visible = true
	banner_panel.reset_size()
	_banner_time = float(b.dur)
	_banner_duration = _banner_time


func update_hud(snap: Dictionary, dt: float) -> void:
	_t += dt
	# ---- Player car snapshot
	var player: Dictionary = {}
	var cars: Array = snap.get("cars", [])
	for c_obj in cars:
		var c: Dictionary = c_obj
		if str(c.get("id", "")) == _player_id:
			player = c
			break
	# ---- Timers / position / lap
	if not player.is_empty():
		var lap_now: int = int(player.get("laps_done", 0))
		if _mode == "time_trial":
			pos_label.text = "TT"
			lap_label.text = "LAP %d/%d" % [clampi(lap_now + 1, 1, _laps_total), _laps_total]
		else:
			pos_label.text = "P%d/%d" % [int(player.get("position", 1)), int(player.get("car_count", 12))]
			lap_label.text = "LAP %d/%d" % [clampi(lap_now + 1 if not bool(player.get("finished", false)) else lap_now, 1, _laps_total), _laps_total]
		cur_time_label.text = UIKit.format_time(float(player.get("current_lap_time", 0.0)))
		last_time_label.text = "LAST  " + UIKit.format_time(float(player.get("last_lap", 0.0)))
		best_time_label.text = "BEST  " + UIKit.format_time(float(player.get("best_lap", 0.0)))
		if _mode == "time_trial":
			var fl: float = float(snap.get("fastest_lap_time", 0.0))
			gap_label.text = "TRACK RECORD  " + UIKit.format_time(fl) if fl > 0.0 else ""
		else:
			var gb: float = float(player.get("gap_behind", 0.0))
			var ga: float = float(player.get("gap_ahead", 0.0))
			if int(player.get("position", 1)) == 1:
				gap_label.text = "LEADER  +%.1fs to P2" % gb
			else:
				gap_label.text = "AHEAD +%.1fs  •  BEHIND +%.1fs" % [ga, gb]
		# Penalty clock
		var pen: float = float(player.get("penalty_seconds", 0.0))
		var pts: int = int(player.get("penalty_points", 0))
		var pen_text: String = ""
		if pen > 0.0:
			pen_text = "+%.0fs" % pen
		if pts > 0:
			pen_text += (" " if pen_text != "" else "") + "%dp" % pts
		if pen_text != _last_pen_text:
			_last_pen_text = pen_text
			penalty_label.text = pen_text
			penalty_label.add_theme_color_override("font_color", UIKit.COL_RED if pts > 0 else UIKit.COL_YELLOW)
		# Warnings / flags
		wrong_way_label.visible = bool(player.get("wrong_way", false))
		var flag_text: String = ""
		var flag_col: Color = UIKit.COL_YELLOW
		if bool(player.get("blue_flag", false)):
			flag_text = "BLUE FLAG — LET THE LEADER PASS"
			flag_col = UIKit.COL_TEAL
		elif bool(snap.get("sc_active", false)):
			flag_text = "SAFETY CAR  •  NO OVERTAKING"
			flag_col = UIKit.COL_YELLOW
		elif bool(player.get("in_yellow_sector", false)):
			flag_text = "YELLOW FLAG — NO OVERTAKING IN THIS SECTOR"
			flag_col = UIKit.COL_YELLOW
		flag_label.text = flag_text
		flag_label.add_theme_color_override("font_color", flag_col)
		# Speedo / tyres / minimap / touch
		speedo.update_state(player, dt, float(_car_cfg.get("gearbox", {}).get("max_rpm", 12500.0)), float(_car_cfg.get("gearbox", {}).get("idle_rpm", 4200.0)), _pit_limit_kph)
		tyres.update_state(player, dt)
		minimap.update_state(cars, _player_id, snap.get("yellow_sectors", []))
		input_bars.thr = touch.throttle
		input_bars.brk = touch.brake
		input_bars.steer = touch.steer
		if input_bars.visible:
			input_bars.queue_redraw()
		# Pit button state
		if _mode != "time_trial":
			var pending: bool = bool(player.get("pit_pending", false))
			var in_pit: bool = bool(player.get("in_pit", false))
			pit_btn.text = "BOX OK" if pending or in_pit else "PIT"
			UIKit.style_button(pit_btn, pending or in_pit, UIKit.COL_TEAL if not (pending or in_pit) else UIKit.COL_YELLOW, 17)
			pit_btn.custom_minimum_size = Vector2(90, 40)
		else:
			pit_btn.visible = false
		# Driver coach braking markers
		hint_label.text = ""
		if bool(_aids.get("braking_markers", false)) and bool(_settings.get("aid_braking_markers", true)) and not bool(player.get("in_pit", false)) and _track != null:
			var s: float = float(player.get("s", 0.0))
			var speed: float = float(player.get("speed", 0.0))
			var look_s: float = _track.wrap_s(s + 30.0 + speed * 1.0)
			var k: float = absf(_track.curvature_at(look_s))
			if k > 0.0025:
				var grip: float = float(player.get("tyre_grip", 1.0)) * 1.55 * 9.81 * 0.95
				var safe_speed: float = sqrt(grip / k)
				var dist_m: float = 30.0 + speed * 1.0
				if speed > safe_speed * 1.06:
					hint_label.text = "BRAKE  •  marker %d m  •  target %d km/h" % [int(dist_m), int(safe_speed * 3.6)]
					hint_label.add_theme_color_override("font_color", UIKit.COL_ORANGE)
				else:
					hint_label.text = "MARKER CLEAR  •  %d m" % int(dist_m)
					hint_label.add_theme_color_override("font_color", Color(0.55, 0.9, 0.65))
	# ---- Lights overlay
	var phase: String = str(snap.get("phase", "grid"))
	if phase == "grid":
		lights.visible_state = true
		lights.lights_on = int(snap.get("lights_on", 0))
		lights.lights_out = false
		lights.countdown_text = "GET READY" if lights.lights_on < 1 else "LIGHTS ON"
	elif bool(snap.get("lights_out", false)) and float(snap.get("race_time", 0.0)) < 0.9:
		lights.visible_state = true
		lights.lights_on = 0
		lights.lights_out = true
		lights.countdown_text = "GO!"
	else:
		lights.visible_state = false
	if lights.visible_state:
		lights.queue_redraw()
	# ---- Banner timer
	if _banner_time > 0.0:
		_banner_time -= dt
		if _banner_time <= 0.0:
			_next_banner()
	# ---- Big message timer
	if _big_time > 0.0:
		_big_time -= dt
		if _big_time <= 0.0:
			big_label.visible = false
		elif _big_duration > 0.0:
			big_label.modulate.a = clampf(_big_time / 0.3, 0.25, 1.0) if _big_time < 0.4 else 1.0
