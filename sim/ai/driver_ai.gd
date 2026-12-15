class_name DriverAI
extends RefCounted
## AI driver. Produces the same DriverInput as the player and obeys the same physics.
## Follows a precomputed racing line and target speed profile, avoids contacts,
## overtakes on straights, obeys flags and the safety car, and pits on strategy.

var track: TrackModel
var ai_cfg: Dictionary = {}
var strategy: Dictionary = {}
var spec: CarSpec
var car_cfg: Dictionary = {}
var rng := RandomNumberGenerator.new()
var car_id: String = ""
var racing_line: PackedFloat32Array = PackedFloat32Array()
var speed_profile: PackedFloat32Array = PackedFloat32Array()

var error_timer: float = 0.0
var error_steer: float = 0.0
var error_lift: float = 0.0
var overtake_bias: float = 0.0
var overtake_timer: float = 0.0
var reaction_timer: float = 0.0
var reaction_started: bool = false
var blue_side: float = 0.0


func setup(p_track: TrackModel, p_ai_cfg: Dictionary, p_strategy: Dictionary, p_car_spec: CarSpec,
		p_car_cfg: Dictionary, p_seed: int, p_car_id: String) -> void:
	track = p_track
	ai_cfg = p_ai_cfg
	strategy = p_strategy
	spec = p_car_spec
	car_cfg = p_car_cfg
	car_id = p_car_id
	rng.seed = p_seed
	_build_racing_line()
	_build_speed_profile()


func _build_racing_line() -> void:
	var n: int = track.count
	racing_line.resize(n)
	var gain: float = float(ai_cfg.get("racing_line_gain", 0.55))
	for i in n:
		var k: float = track.merged_curvature[i]
		var turning: float = clampf(k * 60.0, -1.0, 1.0)
		var room: float = maxf(track.half_width[i] - 2.0, 0.8)
		racing_line[i] = turning * room * gain * 1.25
	# Light smoothing so the line flows from corner to corner.
	var smoothed := PackedFloat32Array()
	smoothed.resize(n)
	var radius: int = 3
	for i in n:
		var acc: float = 0.0
		for o in range(-radius, radius + 1):
			acc += racing_line[(i + o + n * 2) % n]
		smoothed[i] = acc / float(radius * 2 + 1)
	racing_line = smoothed


func _build_speed_profile() -> void:
	var n: int = track.count
	speed_profile.resize(n)
	var safety: float = float(ai_cfg.get("corner_safety", 0.9))
	var top: float = spec.top_speed_mps
	for i in n:
		var k: float = absf(track.merged_curvature[i])
		var radius: float = 1.0 / maxf(k, 0.0002)
		# Fixed-point solve for v = sqrt(mu(v) * g * R), because downforce adds grip with speed.
		var v: float = top
		for _iter in 4:
			var df: float = 1.0 + spec.downforce * pow(minf(v, 115.0) / 80.0, 2.0)
			var a_lat: float = spec.grip * df * 9.81 * safety * 1.02
			v = minf(top, sqrt(a_lat * radius))
		speed_profile[i] = v
	# Backward pass: brake early enough for every corner ahead.
	var margin: float = float(ai_cfg.get("brake_profile_margin", 0.88))
	var aggr: float = float(ai_cfg.get("braking_aggression", 0.9))
	var a_brake: float = spec.brake_decel * margin * (0.72 + 0.28 * aggr)
	var ds: float = track.ds
	for step in range(n * 2 - 1, -1, -1):
		var i: int = step % n
		var j: int = (i + 1) % n
		var v_next: float = speed_profile[j]
		var allowed: float = sqrt(v_next * v_next + 2.0 * a_brake * ds)
		if allowed < speed_profile[i]:
			speed_profile[i] = allowed


func reset_start_reaction() -> void:
	reaction_timer = 0.0
	reaction_started = false


func _line_at(s: float) -> float:
	var n: int = track.count
	var f: float = track.wrap_s(s) / track.ds
	var i0: int = int(floor(f)) % n
	var i1: int = (i0 + 1) % n
	return lerpf(racing_line[i0], racing_line[i1], f - floor(f))


func _profile_at(s: float) -> float:
	var n: int = track.count
	var f: float = track.wrap_s(s) / track.ds
	var i0: int = int(floor(f)) % n
	var i1: int = (i0 + 1) % n
	return lerpf(speed_profile[i0], speed_profile[i1], f - floor(f))


func aim_probe_dist(speed: float) -> float:
	return clampf(10.0 + speed * 0.35, 10.0, 40.0)


func _steer_toward(car: CarState, aim_s: float, aim_lat: float) -> float:
	var p: Vector3 = track.pos_at(aim_s)
	var r: Vector3 = track.right_at(aim_s)
	var aim := Vector2(p.x + r.x * aim_lat, p.z + r.z * aim_lat)
	var to_aim: Vector2 = aim - car.pos
	var dist: float = to_aim.length()
	if dist < 0.05:
		return 0.0
	var fwd := Vector2(cos(car.heading), sin(car.heading))
	var right := Vector2(-sin(car.heading), cos(car.heading))
	var local_fwd: float = to_aim.dot(fwd)
	var local_right: float = to_aim.dot(right)
	var alpha: float = atan2(local_right, local_fwd)
	var speed: float = absf(car.v_long)
	var falloff: float = clampf(speed / float(car_cfg.steer_full_falloff_mps), 0.0, 1.0)
	var max_steer: float = lerpf(float(car_cfg.max_steer_rad), float(car_cfg.min_steer_rad), falloff)
	var wheelbase: float = float(car_cfg.wheelbase_m)
	# Pure pursuit curvature kappa = 2 sin(alpha) / L, steer angle = atan(kappa * wheelbase).
	var kappa: float = 2.0 * sin(alpha) / maxf(dist, 1.0)
	var steer_angle: float = atan(kappa * wheelbase)
	var command: float = steer_angle / maxf(max_steer, 0.01)
	return clampf(command * float(ai_cfg.get("steer_gain", 1.1)), -1.0, 1.0)


func compute_input(car: CarState, ctx: Dictionary) -> DriverInput:
	var out := DriverInput.new()
	out.tick = int(ctx.get("tick", 0))
	var dt: float = float(ctx.get("dt", 1.0 / 60.0))
	var phase: String = str(ctx.get("phase", "racing"))
	if phase == "grid":
		out.brake = 1.0
		return out
	if not reaction_started:
		reaction_started = true
		var skill: float = clampf(float(ai_cfg.get("skill", 0.7)), 0.0, 1.2)
		reaction_timer = rng.randf_range(float(ai_cfg.get("start_reaction_min_s", 0.08)), float(ai_cfg.get("start_reaction_max_s", 0.35))) * (1.45 - 0.45 * skill)
	if reaction_timer > 0.0:
		reaction_timer -= dt
		out.brake = 0.5
		return out

	var speed: float = absf(car.v_long)
	var s: float = car.s
	var length: float = track.length
	var hw: float = car.half_width
	var limit: float = maxf(hw - 1.9, 1.0)
	var cruise: bool = car.finished or bool(ctx.get("cruise", false))
	var sc_active: bool = bool(ctx.get("sc_active", false))
	var yellow: bool = bool(car.in_yellow_sector) and not sc_active
	var blue: bool = bool(ctx.get("blue_flag", false))
	var race_time: float = float(ctx.get("race_time", 0.0))
	var opening_laps: bool = not car.started_lap and car.laps_done == 0

	var pace: float = float(ai_cfg.get("pace", 0.92))
	pace *= float(ai_cfg.get("skill_pace_floor", 0.96)) + float(ai_cfg.get("skill_pace_span", 0.04)) * float(ai_cfg.get("skill", 0.7))
	pace *= car.pace_mod
	if cruise:
		pace *= 0.55
	if blue:
		pace *= float(ai_cfg.get("blue_flag_lift", 0.75))
	if yellow:
		pace *= float(ai_cfg.get("yellow_flag_lift", 0.8))

	# --- Traffic scan
	var cars: Array = ctx.get("cars", [])
	var ahead: CarState = null
	var ahead_gap: float = 1e9
	var behind: CarState = null
	var behind_gap: float = 1e9
	for other_obj in cars:
		var other: CarState = other_obj
		if other == car:
			continue
		if other.in_pit and not car.in_pit:
			continue
		var rel: float = fposmod(other.s - car.s, length)
		if rel > length * 0.5:
			rel -= length
		if rel > 0.0 and rel < ahead_gap:
			ahead = other
			ahead_gap = rel
		elif rel <= 0.0 and -rel < behind_gap:
			behind = other
			behind_gap = -rel

	# --- Tyre management: ease off a little when the tyres are worn
	if car.tyres.wear > 0.6:
		var tm: float = clampf(float(ai_cfg.get("tyre_management", 0.9)), 0.0, 1.0)
		pace *= 1.0 - (1.0 - tm) * 0.3 * clampf((car.tyres.wear - 0.6) / 0.4, 0.0, 1.0)

	# --- Target speed
	var look_speed: float = s + 3.0 + speed * 0.06
	var target_speed: float = _profile_at(look_speed) * pace
	if sc_active:
		target_speed = minf(target_speed, float(ctx.get("sc_speed_limit", 46.0)))
		# Hold station behind the car ahead under the safety car
		var hold_gap: float = float(ctx.get("sc_gap_m", 10.0))
		if ahead != null and ahead_gap < hold_gap:
			target_speed = minf(target_speed, maxf(0.0, ahead.speed - (hold_gap - ahead_gap) * 0.9))

	var overtaking: bool = false
	var line_aim: float = 0.0
	var aim_dist: float = 0.0
	var in_pit: bool = car.in_pit

	# --- Steering target
	if in_pit:
		var pit_margin: float = float(ai_cfg.get("pit_speed_margin", 0.88))
		var pit_cap: float = float(track.pit.limit_mps) * pit_margin
		aim_dist = clampf(4.0 + speed * 0.3, 4.0, 12.0)
		var aim_s_pit: float = s + aim_dist
		line_aim = track.pit_lane_lateral(aim_s_pit) if track.pit_dist_from_entry(aim_s_pit) <= track.pit.span_len else track.pit_lane_lateral(track.pit.entry_s + track.pit.span_len - 1.0)
		var box_d: float = float(track.pit.box_dist)
		var d_now: float = track.pit_dist_from_entry(s)
		var dist_to_box: float = box_d - d_now
		if not car.pit_stopped_this_visit:
			if dist_to_box > 1.0:
				var stop_v: float = sqrt(maxf(0.0, 2.0 * float(ai_cfg.get("pit_decel_mps2", 7.0)) * maxf(0.0, dist_to_box - 1.2)))
				target_speed = minf(pit_cap, stop_v)
			else:
				target_speed = 0.0
		else:
			target_speed = pit_cap
		# While crawling to the box, do not use the racing lookahead
		aim_dist = clampf(3.0 + speed * 0.35, 3.0, 9.0)
		aim_s_pit = s + aim_dist
		line_aim = track.pit_lane_lateral(aim_s_pit)
		out.steer = clampf(_steer_toward(car, aim_s_pit, line_aim) * 1.15, -1.0, 1.0)
		out.throttle = 0.0
		out.brake = 0.0
		var err_p: float = target_speed - speed
		if err_p > 0.3:
			out.throttle = clampf(0.3 + err_p * 0.4, 0.0, 1.0)
		elif err_p < -0.3:
			out.brake = clampf(-err_p * 0.2, 0.0, 1.0)
		else:
			out.throttle = 0.25
		# Traction control at low speed
		if speed < 12.0:
			out.throttle = minf(out.throttle, 0.45 + 0.55 * (speed / 12.0))
		return out

	# --- Pit entry approach: brake to the pit limit before the entry line and
	# move to the pit side edge, then follow the pit lane path.
	if car.pit_pending and not car.finished and not cruise:
		var v_cap_pit: float = float(track.pit.limit_mps) * float(ai_cfg.get("pit_speed_margin", 0.88))
		var a_app: float = spec.brake_decel * 0.62
		var brake_need: float = maxf(0.0, (speed * speed - v_cap_pit * v_cap_pit) / (2.0 * a_app))
		var dist_e: float = fposmod(float(track.pit.entry_s) - s, length)
		if dist_e < brake_need + 40.0:
			target_speed = minf(target_speed, v_cap_pit)
		if dist_e < brake_need + 14.0:
			var side_p: float = float(track.pit.side_sign)
			var look_p: float = clampf(5.0 + speed * 0.35, 5.0, 14.0)
			var aim_s_p: float = s + look_p
			var aim_lat_p: float = 0.0
			if track.pit_dist_from_entry(aim_s_p) <= float(track.pit.span_len):
				aim_lat_p = track.pit_lane_lateral(aim_s_p)
			else:
				aim_lat_p = side_p * (track.half_width_at(aim_s_p) - 1.3)
			if ahead != null and ahead_gap < 10.0 and absf(ahead.lateral - aim_lat_p) < 2.0:
				target_speed = minf(target_speed, maxf(4.0, ahead.speed * 0.95))
			out.steer = clampf(_steer_toward(car, aim_s_p, aim_lat_p) * 1.15, -1.0, 1.0)
			out.ers = false
			var err_pa: float = target_speed - speed
			if err_pa > 0.3:
				out.throttle = clampf(0.3 + err_pa * 0.45, 0.0, 1.0)
			elif err_pa < -0.3:
				out.brake = clampf(-err_pa * 0.22, 0.0, 1.0)
			else:
				out.throttle = 0.2
			return out

	# --- Overtake / defend logic outside the pit lane
	var bias: float = 0.0
	if opening_laps:
		# Hold the grid lane until the start line, then merge onto the racing line.
		bias = (car.lateral - _line_at(s + 10.0)) * 0.9
	if overtake_timer > 0.0:
		overtake_timer -= dt
		if ahead == null or ahead_gap > float(ai_cfg.get("overtake_gap_m", 16.0)) * 1.8 or sc_active or yellow or cruise:
			overtake_timer = 0.0
			overtake_bias = 0.0
		else:
			bias = overtake_bias
			overtaking = true
	elif ahead != null and ahead_gap < float(ai_cfg.get("overtake_gap_m", 16.0)) and not sc_active and not yellow and not cruise and not blue and race_time > 6.0 and not opening_laps:
		var closing_speed: float = car.speed - ahead.speed
		var willing: float = clampf(float(ai_cfg.get("overtake_willingness", 0.6)) * (1.25 - 0.5 * car.tyres.wear), 0.0, 1.0)
		var pass_dir: float = 1.0 if ahead.lateral <= 0.0 else -1.0
		var pass_lat: float = clampf(ahead.lateral + pass_dir * float(ai_cfg.get("overtake_side_clearance_m", 2.8)), -limit, limit)
		var side_clear: bool = true
		if (closing_speed > -0.5 or ahead_gap < 8.0) and rng.randf() < willing:
			for o_obj in cars:
				var o: CarState = o_obj
				if o == car or o == ahead or o.in_pit:
					continue
				var rel_o: float = fposmod(o.s - car.s, length)
				if rel_o > length * 0.5:
					rel_o -= length
				if absf(rel_o) < 10.0 and absf(o.lateral - pass_lat) < 3.0:
					side_clear = false
					break
			if side_clear:
				var line_at_car: float = _line_at(s + 8.0)
				overtake_bias = pass_lat - line_at_car
				overtake_timer = float(ai_cfg.get("overtake_commit_seconds", 1.5))
				bias = overtake_bias
				overtaking = true
			else:
				overtake_timer = 0.4
				overtake_bias = 0.0
		else:
			overtake_timer = 0.35
			overtake_bias = 0.0
	if behind != null and behind_gap < float(ai_cfg.get("defend_gap_m", 12.0)) and not sc_active and not overtaking and not blue:
		var k_sign: float = signf(track.smooth_curvature_at(s + 26.0))
		if k_sign != 0.0:
			bias += k_sign * float(ai_cfg.get("defend_offset_m", 1.4)) * clampf(float(ai_cfg.get("overtake_willingness", 0.6)) + 0.3, 0.0, 1.0)
	if blue:
		# Move to the side the car is already on and leave room
		bias = clampf(car.lateral, -limit, limit) - _line_at(s + 10.0)
		bias = clampf(bias, -limit, limit)

	# --- Side safety: keep clear of cars alongside and do not drift into them
	for other_obj in cars:
		var other_s: CarState = other_obj
		if other_s == car or other_s.in_pit:
			continue
		var rel_s: float = fposmod(other_s.s - car.s, length)
		if rel_s > length * 0.5:
			rel_s -= length
		if absf(rel_s) < 7.5:
			var dl: float = car.lateral - other_s.lateral
			if absf(dl) < 3.1:
				var dir_away: float = 1.0 if (dl > 0.01 or (absf(dl) <= 0.01 and car.id > other_s.id)) else -1.0
				bias = clampf(bias + dir_away * (3.1 - absf(dl)) * 0.9, -limit, limit)
				if rel_s > 0.0 and rel_s < 5.0 and car.speed > other_s.speed - 0.2:
					target_speed = minf(target_speed, other_s.speed + 0.3)

	# --- Avoid running into the car ahead (continuous car-following model)
	if ahead != null:
		var my_aim_lat: float = clampf(_line_at(s + aim_probe_dist(speed)) + bias, -limit, limit)
		var check_gap: float = maxf(float(ai_cfg.get("avoid_lookahead_m", 18.0)) + speed * 0.45, 12.0)
		if ahead_gap < check_gap and absf(ahead.lateral - my_aim_lat) < float(ai_cfg.get("avoid_lateral_m", 2.8)):
			var desired_gap: float = 4.5 + speed * 0.24 + ahead.brake * 4.0
			if opening_laps:
				desired_gap += 3.0
			if overtaking:
				desired_gap = maxf(4.0, desired_gap * 0.55)
			if ahead_gap < desired_gap:
				var follow: float = ahead.speed + (ahead_gap - desired_gap) * 0.95 - ahead.brake * 2.0
				target_speed = minf(target_speed, maxf(0.0, follow))

	# --- Steering
	aim_dist = clampf(float(ai_cfg.get("lookahead_base_s", 0.32)) + speed * float(ai_cfg.get("lookahead_speed_gain_s", 0.4)), 10.0, 42.0)
	var aim_s: float = s + aim_dist
	line_aim = clampf(_line_at(aim_s) + bias, -limit, limit)
	out.steer = _steer_toward(car, aim_s, line_aim)

	# --- Random driver errors
	if error_timer > 0.0:
		error_timer -= dt
	elif float(ai_cfg.get("error_probability", 0.006)) > 0.0 and rng.randf() < float(ai_cfg.get("error_probability", 0.006)) * dt and speed > 10.0 and not sc_active:
		error_timer = rng.randf_range(float(ai_cfg.get("error_duration_min_s", 0.3)), float(ai_cfg.get("error_duration_max_s", 0.8)))
		error_steer = (rng.randf() * 2.0 - 1.0) * float(ai_cfg.get("error_steer_amplitude", 0.35))
		error_lift = float(ai_cfg.get("error_lift", 0.55))
	if error_timer > 0.0:
		out.steer = clampf(out.steer + error_steer, -1.0, 1.0)
	else:
		error_lift = 0.0

	# --- Throttle and brake
	var err: float = target_speed - speed
	var thr: float = 0.0
	var brk: float = 0.0
	if err > 0.35:
		thr = clampf(0.35 + err * float(ai_cfg.get("throttle_gain", 0.45)), 0.15, 1.0)
	elif err < -0.35:
		brk = clampf(-err * float(ai_cfg.get("brake_gain", 0.24)), 0.0, 1.0)
	else:
		thr = clampf(0.12 + 0.4 * (err + 0.35), 0.0, 0.35)
	# Traction control at launch
	if speed < 18.0:
		thr = minf(thr, 0.62 + 0.38 * (speed / 18.0))
	if error_lift > 0.0:
		thr *= (1.0 - error_lift)
	out.throttle = thr
	out.brake = brk

	# --- ERS on long straights
	if bool(ai_cfg.get("ers_use_on_straights", true)) and car.ers_energy > 0.18 and speed > 25.0 and thr > 0.5 and not cruise:
		if track.in_drs(s) and absf(track.smooth_curvature_at(s + 80.0)) < 0.0035:
			out.ers = true
	return out
