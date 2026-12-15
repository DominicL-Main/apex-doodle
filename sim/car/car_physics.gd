class_name CarPhysics
extends RefCounted
## Planar arcade car dynamics with weight. Pure GDScript, no Node dependencies.
##
## Model summary:
##  - World XZ position, heading, world velocity, yaw rate.
##  - Engine force follows a power curve capped by launch traction.
##  - Drag is calibrated so full throttle on a flat straight reaches the car's
##    top_speed_kmh exactly. Drafting and DRS reduce drag.
##  - Lateral grip comes from a friction circle: braking or driving hard leaves
##    less grip for cornering. Yaw rate is capped by available grip, so the car
##    understeers at the limit.
##  - Track elevation, banking and surfaces are sampled from the track model.


static func integrate(car: CarState, input: DriverInput, track: TrackModel, car_cfg: Dictionary,
		tyres_cfg: Dictionary, dt: float, ctx: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {"wall_hit": false, "impact": 0.0, "shift": false}
	var mass: float = float(car_cfg.get("mass_kg", 820.0))
	var g: float = float(car_cfg.get("gravity", 9.81))
	var throttle_in: float = clampf(input.throttle, 0.0, 1.0)
	var brake_in: float = clampf(input.brake, 0.0, 1.0)
	var steer_in: float = clampf(input.steer, -1.0, 1.0)

	var old_fwd := Vector2(cos(car.heading), sin(car.heading))
	var old_right := Vector2(-sin(car.heading), cos(car.heading))
	var v_long: float = car.vel.dot(old_fwd)
	var abs_speed: float = absf(v_long)

	# --- Surface and grip budget
	var surf_name: String = car.surface
	var surfaces: Dictionary = car_cfg.surfaces
	var surf_cfg: Dictionary = surfaces.get(surf_name, surfaces.get("asphalt", {"grip": 1.0, "extra_drag": 0.0, "rumble": 0.0}))
	var tyre_grip: float = car.tyres.grip_multiplier(tyres_cfg)
	var speed_for_downforce: float = minf(abs_speed, 115.0)
	var downforce_mult: float = 1.0 + car.spec.downforce * pow(speed_for_downforce / 80.0, 2.0)
	var bank_bonus: float = 1.0 + 0.06 * absf(track.bank_at(car.s))
	var mu_eff: float = car.spec.grip * float(car.mods.get("grip_mult", 1.0)) * float(surf_cfg.grip) * tyre_grip * downforce_mult * bank_bonus
	var max_tyre_force: float = maxf(mu_eff * g * mass, 1.0)

	# --- Engine
	var top_speed: float = maxf(car.spec.top_speed_mps, 10.0)
	var power_w: float = car.spec.engine_power_kw * 1000.0
	var ers_cfg: Dictionary = car_cfg.ers
	var ers_active: bool = false
	if input.ers and throttle_in >= float(ers_cfg.min_throttle) and car.ers_energy > float(ers_cfg.min_energy_to_use) and v_long > 3.0:
		ers_active = true
		power_w *= float(ers_cfg.power_multiplier)
	car.ers_active = ers_active
	var curve: float = lerpf(1.0, 0.86, clampf(abs_speed / top_speed, 0.0, 1.15))
	var launch_force: float = car.spec.launch_accel * float(car.mods.get("launch_mult", 1.0)) * mass
	var engine_force: float = minf(launch_force, power_w * curve / maxf(abs_speed, 4.0)) * throttle_in
	engine_force = minf(engine_force, max_tyre_force * float(car_cfg.traction_use_limit))

	# Pit limiter: cuts engine power once the car is near the pit speed limit.
	var speed_limit: float = float(ctx.get("speed_limit", 0.0))
	var limiter_active: bool = speed_limit > 0.0
	if limiter_active:
		if abs_speed >= speed_limit - 0.15:
			engine_force = 0.0
		else:
			engine_force *= clampf((speed_limit - abs_speed) / 1.6, 0.0, 1.0)
	car.limiter_active = limiter_active

	# Brakes only oppose forward motion: they never push a stopped car backwards.
	var brake_force: float = 0.0
	if v_long > 0.05:
		brake_force = brake_in * car.spec.brake_decel * float(car.mods.get("brake_mult", 1.0)) * mass
		brake_force = minf(brake_force, max_tyre_force * float(car_cfg.traction_use_limit))

	# Drag: calibrated + draft + DRS + off-track drag + engine braking.
	var drag_mult: float = 1.0
	if bool(ctx.get("drs", false)):
		drag_mult *= float(car_cfg.drs.drag_multiplier)
	var draft_amount: float = clampf(float(ctx.get("draft", 0.0)), 0.0, 1.0)
	if draft_amount > 0.0:
		drag_mult *= lerpf(1.0, float(car_cfg.draft.min_multiplier), draft_amount)
	var drag_accel: float = car.drag_k_accel * abs_speed * abs_speed * drag_mult
	drag_accel += float(surf_cfg.extra_drag) * abs_speed
	drag_accel += float(car_cfg.get("engine_braking_mps2", 1.2)) * (1.0 - throttle_in) * clampf(abs_speed / 20.0, 0.0, 1.0) * (1.0 + abs_speed / 100.0)

	var long_use: float = clampf((engine_force + brake_force) / max_tyre_force, 0.0, 1.0)
	var a_lat_max: float = mu_eff * g * sqrt(maxf(0.06, 1.0 - long_use * long_use))

	# --- Steering and yaw rate
	var steer_falloff: float = clampf(abs_speed / float(car_cfg.steer_full_falloff_mps), 0.0, 1.0)
	var max_steer: float = lerpf(float(car_cfg.max_steer_rad), float(car_cfg.min_steer_rad), steer_falloff)
	var steer_angle: float = steer_in * max_steer
	var yaw_target: float = v_long * tan(steer_angle) / float(car_cfg.wheelbase_m)
	var omega_limit: float = (a_lat_max * 1.15) / maxf(absf(v_long), 5.0)
	yaw_target = clampf(yaw_target, -omega_limit, omega_limit)
	var assist: float = clampf(float(car_cfg.cartoon_assist) - float(car.mods.get("assist_delta", 0.0)), 0.0, 1.0)
	# Throttle oversteer in slow corners (cartoon assist softens it).
	if absf(v_long) > 4.0 and absf(v_long) < 38.0 and throttle_in > 0.6:
		var oversteer: float = float(car_cfg.oversteer_gain) * steer_in * throttle_in * clampf(1.0 - absf(v_long) / 38.0, 0.0, 1.0) * (1.0 - assist) * 4.0
		yaw_target += oversteer
	var yaw_resp: float = float(car_cfg.yaw_response) * (1.0 + 0.2 * assist)
	var yaw_rate: float = move_toward(car.yaw_rate, yaw_target, yaw_resp * dt)
	var heading: float = wrapf(car.heading + yaw_rate * dt, -PI, PI)
	var fwd := Vector2(cos(heading), sin(heading))
	var right := Vector2(-sin(heading), cos(heading))

	# --- Longitudinal impulse
	var net_long_accel: float = (engine_force - brake_force) / mass - drag_accel
	var vel: Vector2 = car.vel + fwd * (net_long_accel * dt)
	var v_long_new: float = vel.dot(fwd)
	if v_long_new < 0.0:
		# No reverse gear: never roll backwards.
		vel -= fwd * v_long_new
		v_long_new = 0.0
	elif v_long <= 0.1 and throttle_in < 0.05:
		vel -= fwd * v_long_new
		v_long_new = 0.0

	# --- Lateral tyre friction, limited by the friction circle
	var v_lat_new: float = vel.dot(right)
	var dv_lat: float = clampf(-v_lat_new, -a_lat_max * dt, a_lat_max * dt)
	vel += right * dv_lat
	if assist > 0.0:
		var v_lat_after: float = vel.dot(right)
		vel -= right * (v_lat_after * assist * 1.6 * dt)
	var lat_g: float = clampf(absf(dv_lat) / maxf(dt, 0.0001) / g, 0.0, 4.5)

	# --- Pit lane guide rail
	if bool(ctx.get("guide_active", false)):
		var tr: Vector3 = track.right_at(car.s)
		var tr2 := Vector2(tr.x, tr.z)
		var target_lat: float = float(ctx.get("guide_lateral", 0.0))
		var lat_vel: float = vel.dot(tr2)
		var a_guide: float = clampf((target_lat - car.lateral) * 2.4 - lat_vel * 2.0, -8.0, 8.0)
		vel += tr2 * (a_guide * dt)

	# --- Tyre usage inputs
	var spin_factor: float = throttle_in * throttle_in * clampf(1.0 - abs_speed / 28.0, 0.0, 1.0) * (float(car_cfg.grip_wheelspin_slip) / 0.15)
	if surf_name == "grass" or surf_name == "gravel":
		spin_factor = minf(1.5, spin_factor + throttle_in * 0.35)
	car.wheelspin = clampf(spin_factor, 0.0, 1.5)

	# --- Integrate position, then project onto the track
	var new_pos: Vector2 = car.pos + vel * dt
	var hit: Dictionary = track.project(Vector3(new_pos.x, 0.0, new_pos.y), car.track_index)
	var new_s: float = hit.s
	var new_lat: float = hit.lateral
	var tr_hit: Vector3 = hit.right
	var right_t := Vector2(tr_hit.x, tr_hit.z)
	var in_pit: bool = car.in_pit
	var clamped: bool = false
	if in_pit:
		var lane_center: float = track.pit_lane_lateral(new_s)
		var half_lane: float = float(track.pit.width) * 0.5 - 0.35
		var clamped_lat: float = clampf(new_lat, lane_center - half_lane, lane_center + half_lane)
		if clamped_lat != new_lat:
			new_lat = clamped_lat
			clamped = true
	var surf_info: Dictionary = track.surface_at(new_s, new_lat, in_pit)
	if bool(surf_info.wall_hit):
		var wall_lat: float = float(surf_info.wall_lateral)
		var v_n: float = vel.dot(right_t)
		var into_wall: bool = signf(new_lat) == signf(v_n) and absf(v_n) > 0.01
		var wall_cfg: Dictionary = car_cfg.wall
		if into_wall:
			out.wall_hit = true
			out.impact = absf(v_n)
			if absf(v_n) > float(wall_cfg.min_impact_mps):
				vel -= right_t * v_n * (1.0 + float(wall_cfg.bounce))
				vel *= (1.0 - float(wall_cfg.speed_loss))
		new_lat = wall_lat
		clamped = true
	var hit2: Dictionary = hit
	if clamped:
		var base_p: Vector3 = track.pos_at(new_s)
		var base_r: Vector3 = track.right_at(new_s)
		new_pos = Vector2(base_p.x + base_r.x * new_lat, base_p.z + base_r.z * new_lat)
		hit2 = track.project(Vector3(new_pos.x, 0.0, new_pos.y), hit.index)

	# --- Commit state
	car.heading = heading
	car.yaw_rate = yaw_rate
	car.pos = new_pos
	car.vel = vel
	car.speed = vel.length()
	car.v_long = vel.dot(fwd)
	car.v_lat = vel.dot(right)
	car.throttle = throttle_in
	car.brake = brake_in
	car.steer_in = steer_in
	car.s = hit2.s
	car.lateral = hit2.lateral
	car.track_index = hit2.index
	car.height = float(hit2.height)
	car.half_width = float(hit2.half_width)
	car.track_bank = float(hit2.bank)
	car.slope_pitch = asin(clampf(hit2.tangent.y, -1.0, 1.0))
	car.accel_long = net_long_accel
	car.accel_lat = dv_lat / maxf(dt, 0.0001)
	car.surface = str(surf_info.surface)
	car.on_kerb = car.surface == "kerb"
	var final_surf_cfg: Dictionary = surfaces.get(car.surface, {})
	car.rumble = float(final_surf_cfg.get("rumble", 0.0))
	var inner_off: float = float(car_cfg.get("inner_wheel_offset_m", 1.17)) + float(car_cfg.get("track_limits_wheel_margin_m", 0.15))
	car.on_track = not track.track_limit_exceeded(car.s, car.lateral, inner_off)
	car.wrong_way = car.speed > 5.0 and _vel_dot_tangent(vel, hit2.flat_tangent) < -0.4

	# --- ERS energy
	if ers_active:
		car.ers_energy = maxf(0.0, car.ers_energy - float(ers_cfg.drain_per_s) * dt)
	elif brake_in > 0.2 and abs_speed > 8.0:
		car.ers_energy = minf(1.0, car.ers_energy + float(ers_cfg.recharge_brake_per_s) * dt)
	else:
		car.ers_energy = minf(1.0, car.ers_energy + float(ers_cfg.recharge_coast_per_s) * dt)

	# --- Gearbox (display and audio only)
	var gb: Dictionary = car_cfg.gearbox
	var gears: int = int(gb.gears)
	var idle_rpm: float = float(gb.idle_rpm)
	var max_rpm: float = float(gb.max_rpm)
	var gear_float: float = clampf(absf(v_long_new) / top_speed, 0.0, 1.0) * float(gears)
	var gear: int = clampi(int(floor(gear_float)) + 1, 1, gears)
	var frac: float = clampf(gear_float - floor(gear_float), 0.0, 1.0)
	var rpm: float = lerpf(max_rpm * 0.62, max_rpm, frac)
	if absf(v_long_new) < 3.0:
		rpm = lerpf(idle_rpm, max_rpm * 0.72, throttle_in)
	if gear > car.last_gear and throttle_in > 0.3 and absf(v_long_new) > 3.0:
		out.shift = true
		car.shift_flash = 0.25
	car.last_gear = gear
	car.gear = gear
	car.rpm = rpm
	car.shift_flash = maxf(0.0, car.shift_flash - dt)

	# --- Tyre wear and temperature
	var wear_mult: float = car.spec.tyre_wear_mult * float(car.mods.get("wear_mult", 1.0))
	car.tyres.update(tyres_cfg, dt, absf(v_long_new), lat_g, brake_in, spin_factor, wear_mult)
	return out


static func _vel_dot_tangent(vel: Vector2, flat_tan: Vector3) -> float:
	if vel.length_squared() < 0.0001:
		return 0.0
	return (vel.x * flat_tan.x + vel.y * flat_tan.z) / vel.length()
