# Apex Doodle - Tuning Guide

Every gameplay tunable lives in `config/*.json` (and per-track numbers in
`tracks/*.json`): physics, AI, rules, tyres, career, shop, speed feel, quality
presets and session pacing. Code in `sim/` and `game/` reads these values.
Presentation constants that are not tunables (mesh sizes, HUD layout, UI timings)
stay in code. Change a value, re-run the checks below and record what you
learned in the "Change log" at the end of this file.

## Quick workflow

1. Edit the JSON file (keep valid JSON and the existing key names).
2. Run the fast checks:
   ```bash
   godot --headless --path . --import
   godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests -ginclude_subdirs -gexit -glog=1
   ```
3. For feel changes, run the headless race smoke test and compare the telemetry
   line (`[smoke] RACE DONE ... top=... tel={...}`):
   ```bash
   godot --headless --path . res://tools/race_smoke.tscn
   ```
4. For physics or AI numbers, run one of the probe tools in `tools/` (see the
   end of this file) and compare the numbers before and after.

Headless runs cannot judge how the game feels. Treat config values as starting
points until they are checked on an iPhone.

## config/car.json - chassis, aero and surfaces

| Key | Default | What it does | Watch out for |
| --- | --- | --- | --- |
| `mass_kg` | 820 | Mass used for forces and collision impulse (not weight transfer; the model is planar). | Changing it scales accelerations unless forces are scaled too. |
| `wheelbase_m`, `track_width_m` | 3.4, 1.62 | Turning geometry, inner-wheel offset. | Keep near real F1 proportions; visuals use the same numbers. |
| `car_half_width_m` | 0.95 | Collision half width and wall contact. | Must stay below half the road width (7 m). |
| `max_steer_rad`, `min_steer_rad`, `steer_full_falloff_mps` | 0.52, 0.085, 80 | Steering lock at rest, at speed, and how fast lock falls off. | More lock at speed = twitchy on touch. |
| `yaw_response` | 10.0 | How fast the car reaches the target yaw rate. | Lower = floaty, higher = snappy. |
| `cartoon_assist` | 0.6 | Arcade grip help that hides small slides. | The main "easy to drive" dial; lower for more slide at the limit. |
| `oversteer_gain` | 0.3 | Extra rotation when the throttle is high on corner exit. | Raise with care; high values spin the car on touch. |
| `traction_use_limit` | 0.96 | Share of tyre grip the engine may use. | Lower = earlier wheelspin. |
| `grip_wheelspin_slip` | 0.15 | Slip level where wheelspin starts. | - |
| `engine_braking_mps2` | 1.2 | Slowdown when off the throttle. | Affects lift-off feel and pit lane coasting. |
| `draft.{max_gap_m, min_multiplier, lateral_window_m}` | 30, 0.78, 2.6 | Slipstream: distance, drag cut, lateral range. | 0.78 gives a clear but fair tow. |
| `drs.{drag_multiplier, max_gap_seconds}` | 0.86, 1.0 | DRS-style drag cut when within 1.0 s of the car ahead in a DRS zone. | - |
| `ers.{power_multiplier, drain_per_s, recharge_brake_per_s, recharge_coast_per_s, min_throttle, min_energy_to_use, start_energy}` | 1.1, 0.22, 0.2, 0.015, 0.5, 0.02, 0.6 | ERS boost strength, drain and recharge. | AI uses ERS on straights when energy lasts. |
| `surfaces.<name>.{grip, extra_drag, rumble}` | asphalt 1.0/0/0, kerb 0.9/0.05/1, grass 0.5/0.55/0.2, gravel 0.3/1.5/0.6, wall 0.5/0/0 | Grip and drag per surface, rumble strength for HUD/haptics. | Gravel at 0.3 is a strong penalty by design. |
| `wall.{bounce, speed_loss, min_impact_mps}` | 0.22, 0.2, 2.0 | Barrier bounce and speed loss. | `min_impact_mps` filters scrapes. |
| `gearbox.{gears, idle_rpm, max_rpm, shift_band}` | 8, 4200, 12500, 0.08 | Sound and HUD only. | No effect on physics. |
| `collision.{radius_m, restitution, min_relative_speed, lateral_push}` | 1.45, 0.25, 0.6, 1.5 | Car-to-car contact. | Fault logic reads `rules.json` impulses. |
| `slipstream_check_every_ticks` | 3 | Aero is refreshed every 3 ticks (20 Hz) to save CPU. | - |

## config/teams.json - cars on the grid

Each team has rank (1 best to 6 worst), colours, salary, objective, bonus, and a
`car` block: `top_speed_kmh`, `engine_power_kw`, `launch_accel`, `brake_decel`,
`grip`, `downforce`, `tyre_care`, `reliability`. The starter team (rank 6,
"Rustbucket Racing") has 300 km/h, launch 11.5 m/s2, brake 27 m/s2, grip 1.58;
rank 1 ("Zephyr Motorsport") has 340 km/h, launch 14.5, brake 32, grip 1.86.
These blocks are the main performance dial for each seat.

## config/tyres.json - compounds, wear and pit stops

| Key | Default | What it does |
| --- | --- | --- |
| `compounds.soft` | grip 1.08, wear 1.55, life 2600 m, best at 95 C | Fast, short life. |
| `compounds.medium` | grip 1.00, wear 1.00, life 4200 m, best at 92 C | All-round. |
| `compounds.hard` | grip 0.93, wear 0.64, life 6500 m, best at 88 C | Slow, long life. |
| `base_wear_per_m` | 0.00006 | Wear per metre driven. |
| `wear_per_lat_g`, `wear_per_brake`, `wear_per_spin` | 0.00004, 0.00004, 0.00006 | Extra wear from cornering, braking and wheelspin. |
| `wear_cliff_start`, `wear_linear_drop`, `wear_cliff_drop` | 0.75, 0.22, 0.38 | Grip loss: small drop up to the cliff point, then a sharp drop. |
| `ambient_temp_c`, `start_temp_c` | 32, 82 | Track and starting tyre temperature. |
| `temp_gain_per_load`, `temp_cooling_base`, `temp_cooling_air` | 7.5, 0.1, 0.0016 | How fast tyres heat and cool. |
| `pit_window_wear` | 0.78 | AI pit trigger (times `strategy.pit_window_wear`). |
| `pit_stop_base_s`, `pit_stop_variance_s` | 2.2, 0.7 | Stationary time range 2.2 to 2.9 s. |

Each compound also has `heat_rate`, `cool_rate`, `temp_window_c` and
`temp_grip_drop` for grip outside the temperature window, and `pit_life_m` for
the AI strategy.

## config/rules.json - stewards, flags, safety car

| Key | Default | What it does |
| --- | --- | --- |
| `strictness.relaxed/standard/strict` | extra_warnings +1/0/-1, penalty_scale 0.75/1.0/1.25 | The Settings "steward strictness" option. |
| `track_limits.{warnings_before_penalty, penalty_seconds, cooldown_seconds, qualifying_lap_deleted}` | 2, 5, 1.5, true | Warnings before a 5 s penalty; standard shows "WARNING 1 of 2". |
| `corner_cut.{enabled, give_back_seconds, penalty_seconds}` | true, 4, 5 | Giving the place back within 4 s avoids the penalty. |
| `collisions.{racing_incident_impulse, minor_impulse, major_impulse}` | 800, 2500, 9000 | Impact impulse bands: incident, minor (5 s, 1 pt), major (10 s, 2 pts). |
| `collisions.{abnormal_brake_decel, abnormal_brake_curvature, side_by_side_steer_delta, cooldown_seconds}` | 26, 0.0045, 0.35, 2.5 | Fault tests: braking far harder than the corner needs, or steering into a car alongside. |
| `pit_speeding.{default_limit_kph, base_seconds, extra_per_10kph, cap_seconds, tolerance_kph}` | 60, 5, 2, 15, 0.5 | 5 s + 2 s per 10 km/h over the limit, max 15 s. |
| `false_start.{throttle_threshold, movement_threshold_m, penalty_seconds, big_jump_m, stop_go_seconds}` | 0.15, 0.4, 5, 2.5, 10 | Jumping the start: 5 s, or a 10 s stop-go for a big jump. |
| `yellow_flag.{overtake_penalty_seconds, lift_speed_factor, sector_clear_seconds}` | 5, 0.72, 2.0 | Overtaking under yellow; AI lifts to 72 percent. |
| `blue_flag.{yield_seconds, warning_first, penalty_seconds, trigger_gap_m}` | 4, true, 5, 30 | Lapped cars must yield within 4 s. |
| `mandatory_tyres.{min_race_laps, compounds_required, penalty_seconds}` | 3, 2, 10 | Races of 3+ laps must use two compounds. |
| `repeat_offender.{points_threshold, grid_drop}` | 12, 5 | Grid drop at season level (also `career.json`). |
| `safety_car.{enabled, stopped_speed_mps, stopped_seconds_yellow, stopped_seconds_sc, big_crash_impulse, max_speed_mps, bunch_gap_m, clear_seconds, min_sc_seconds}` | true, 4, 1, 4, 16000, 46, 35, 3, 12 | Stopped-car trigger (speed and seconds), yellow flag delay, big-crash collision impulse trigger, AI speed cap and hold gap during the safety car period, track-clear delay, minimum safety car time. |
| `session.{grid_spacing_m, grid_first_offset_m, pit_box_zone_m, pit_stop_speed_mps, stuck_recover_s, stuck_speed_mps, recover_speed_mps, recover_grace_s, light_interval_s, lights_hold_s}` | 8, 8, 9, 2.5, 6.0, 1.2, 10.0, 2.0, [0.72, 0.95], [0.7, 1.5] | Grid spacing and first slot, pit box zone and stop speed, marshal recovery timing and grace period, start light interval and hold range. | Keep `stuck_recover_s` (6 s) above `safety_car.stopped_seconds_sc` (4 s), so a stopped car brings out the safety car before the marshal moves it. |
| `sectors` | 3 | Timing sectors per lap. |

## config/ai.json - opponent skill and strategy

`difficulty.rookie/pro/legend` set `pace` (0.86 / 0.93 / 0.985),
`braking_aggression`, `error_probability` (0.015 / 0.006 / 0.002),
`overtake_willingness`, `tyre_management` and `rubber_band` (0 / 0.03 / 0.05).
`base` holds the driving aids (line smoothing, look-ahead, steering and throttle
gains, speed-control hysteresis, margins), overtake and defend distances,
avoidance, pit approach, start reaction time and flag behaviour. `strategy` holds
the pit window, preferred compounds per difficulty, aggression and compound
preference. `skill_pace_floor`/`skill_pace_span` spread the 11 AI drivers around
the difficulty pace.

## config/career.json - season, money, contracts, shop link

| Key | Default |
| --- | --- |
| `season.{races_min, races_default, races_max, laps, grid_size, teams}` | 6, 8, 10, 3, 12, 6 |
| `points` | 25-18-15-12-10-8-6-4-2-1, plus 1 for fastest lap |
| `qualifying.{rating_weight, driver_weight, noise_std, player_bonus}` | 0.85, 0.15, 0.012, 0.004 |
| `performance_weights` | standings 0.40, teammate 0.20, results 0.15, clean racing 0.15, objective 0.10 |
| `hiring_thresholds` | rank 1: 88, 2: 75, 3: 60, 4: 45, 5: 30, 6: 0 |
| `max_rank_jump` | 2 |
| `top_team_penalty_points_cap` | rank 1: 6, rank 2: 9 |
| `poor_season_score`, `poor_renewal_multiplier`, `poor_renewal_chance` | 20, 0.8, 0.6 |
| `prize_money` | 12000, 9000, 7000, 5500, 4500, 3800, 3200, 2700, 2300, 2000, 1700, 1500 |
| `bonuses.{win, podium, fastest_lap, clean_race, points_finish}` | 2000, 800, 400, 500, 300 |
| `championship_bonus` | 12-entry table by standings position |
| `fines.{pit_speeding, collision}` | 250, 400 |
| `clean_race_max_penalty_points` | 0 |
| `sponsor_challenges`, `sponsor_challenges_per_race` | 4 challenges, 1 per race |
| `team_investment.{max_levels, cost, rating_gain_per_level, renewal_bonus}` | 3, 6000, 1.5, 1000 |
| `dev_training.{cost_per_level, max_level, bonus_percent_per_level, cap_percent}` | 1500, 3, 1.0, 3.0 |
| `appeal.{fee, per_season, success_chance, compensation}` | 1200, 2, 0.5, 500 |
| `agent.{cost, salary_bonus, bonus_multiplier, extra_offer}` | 5000, 0.12, 1.15, true |
| `regulation_shakeup_every`, `team_rating_drift`, `season_drift_momentum` | every 3 seasons, drift 2.0, momentum 0.5 |
| `starting_credits` | 500 |
| `save_filename`, `backup_filename` | `career.json`, `career.bak.json` |

Economy target (plan Section 10.4; a rough estimate from the tables, not checked
by an automated test): a starter-team season with good results should afford
about 2-3 cosmetics and a top-team season about 10. With 8 races, prize money
of roughly 1.5k-3k per race plus occasional win and podium bonuses puts a strong
starter season near 20k-35k credits and a top seat above 80k. Adjust
`prize_money`, `bonuses` or `config/shop.json` prices to move this.

## config/shop.json - 38 items

Each item has `id`, `category`, `name`, `description`, `price` and `effect`.
Categories: driver cosmetics (4), car cosmetics (6), effects and celebrations
(5), garage and trophy room (3), driver development (4), aids (3), team
investment (3), race preparation (2), stewards and legal (1), contract and agent
(1), free-play unlocks (4), endgame (2). Prices run from 1200 to 6000, plus the
two endgame items at 120000 and 250000. Effects of type `cosmetic` write a
colour/slot value used by the garage and car visuals. Effect types
`dev_training`, `team_investment`, `aid`, `unlock`, `appeal`, `agent` and
`endgame` are read by `CareerEngine`.

## config/speed_feel.json - sense of speed

- `speed_feel_multiplier` (1.0) scales the camera speed-feel level and the
  speed-effect strength together. The "Speed effects" setting in Settings picks
  the level (Off 0.0, Low 0.45, Medium 0.75, High 1.0) on top of it.
- `fov.{min_deg, max_deg, start_kmh, full_kmh, smooth}`: 62 to 88 degrees,
  starting at 100 km/h and full at 330 km/h.
- `camera.*`: chase distance 5.6 m, height 1.75 m, pull-back 0.9 on
  acceleration, push-in 1.1 on braking, acceleration lag 0.18 s, shake from
  150 km/h to 330 km/h at 0.05 m and 26 Hz, kerb jolt 0.14, corner roll and
  look-in, cockpit FOV bonus, top-down height 58 m.
- `vignette`, `speed_lines`, `radial_blur`, `chromatic_aberration`: strengths and
  speed windows for the single full-screen shader pass.
- `settings_levels`: off 0.0, low 0.45, medium 0.75, high 1.0.
- `vibration` feeds the camera rig's high-speed vibration effect. Wheel blur is not rendered (see `docs/PROGRESS.md`).

## config/quality.json - presets and adaptive quality

| Setting | Low | Medium | High |
| --- | --- | --- | --- |
| `render_scale` | 0.70 | 0.85 | 1.00 |
| `fps_cap` | 60 | 60 | 120 |
| `shadows` | blob | one_cascade (80 m) | two_cascades (120 m) |
| `speed_effects` | low | medium | high |
| `view_distance_m` | 400 | 600 | 800 |
| `prop_density` | 0.5 | 0.75 | 1.0 |

`adaptive`: enabled, `target_frame_ms` 20.0, `downgrade_after_s` 4.0,
`upgrade_after_s` 12.0. During a race, a smoothed frame time above the target
for `downgrade_after_s` drops one preset; `upgrade_after_s` below 80 percent of
the target raises it again, up to the preset chosen in Settings. A step changes
render scale, frame cap and speed-effect level at runtime (shadows, view
distance and prop density stay as built at race start). The Settings preset is
restored when the race ends.

## tracks/*.json - layout and look

Spline control points, pit lane, sectors, DRS zones, kerbs, runoff widths,
gravel ranges, decoration anchors and `environment` colours
(`sky_top`, `sky_horizon`, `grass`, `asphalt`, `kerb_a`, `kerb_b`,
`barrier_a`, `barrier_b`, sun/ambient energy, fog density). `sample_spacing_m`
is 2.0 m on all tracks. Use `godot --headless --path . -s tools/inspect_tracks.gd`
to see length, minimum radius, pit entry/box/exit distance and samples.

| Track | Length | Min corner radius | Pit entry / box / exit (s) | Pit span | Limit |
| --- | --- | --- | --- | --- | --- |
| Sunny Side Speedway (`sunny_side`, Easy) | 1268.8 m | 66.1 m | 1180.0 / 1237.1 / 22.8 m | 111.7 m | 60 km/h |
| Twisty Creek (`twisty_creek`, Medium) | 1141.2 m | 21.5 m | 1101.3 / 1129.8 / 34.2 m | 74.2 m | 60 km/h |
| Thunder Mile (`thunder_mile`, Hard) | 1456.3 m | 38.6 m | 1354.3 / 1419.9 / 29.1 m | 131.1 m | 60 km/h |

## Measured baselines (Godot 4.7.2 headless, default configs)

- Starter car (Rustbucket, 300 km/h target): top speed **299.7 km/h** on a
  500 m-radius oval; braking from 300 km/h to rest in **140.2 m** (ideal
  `v^2 / 2a` with 27 m/s2 is 128.6 m; the rest is drag/engine-braking model
  differences).
- Full AI race: 12 cars, Sunny Side, 3 laps, seed 2024 - all 12 finish, no
  NaN, no stuck car, lap times inside the tolerance band.
- Time trial, Twisty Creek, 1 lap, smoke autopilot: best lap about 35.4 to
  35.7 s.
- Quick race (smoke, Sunny Side, 2 laps, 12 cars, one player pit stop): finish
  around 1:26 to 1:32 depending on the random race seed; top speed 265 to
  272 km/h; average about 114 km/h; 45 to 48 percent full throttle.

## Tools in `tools/`

These scripts are for tuning and diagnosis. They are excluded from the iOS
export and from the game build.

| Tool | Use |
| --- | --- |
| `inspect_tracks.gd` | Print track length, min radius, corner ranges, pit distances. |
| `race_smoke.tscn` / `race_smoke.gd` | Full headless boot: menus, quick race, time trial, career race. Used by CI. |
| `pit_probe.gd` | Print pit lane timings for one car. |
| `collision_probe.gd` | Check collision fault cases. |
| `ai_probe.gd`, `sim_summary.gd`, `sim_smoke.gd`, `sim_debug.gd`, `grid_probe.gd`, `career_probe.gd`, `winding_test.gd` | Focused simulations for AI pace, grids, career numbers, mesh winding and quick sim checks. |

Run a tool with `godot --headless --path . -s tools/<name>.gd`.

## Change log

| Date | Change | Result |
| --- | --- | --- |
| 2026-12-14 | Initial values from the plan and first headless calibration (braking margin, pit limiter, AI pace). | Top speed 299.7 km/h, braking 140.2 m, full AI race finishes 12/12, player pit stop clean. |
| 2026-12-15 | Docs completed; smoke test drives a full player pit stop. | Quick race ends with `pit_stops: 1`; time trial sets a record. |
| 2026-12-15 | Audit fixes: stuck recovery now works (marshal waits `stuck_recover_s` 6 s, after the 4 s safety car trigger); yellow-flag overtakes ignore stopped, limping and just-recovered cars; `bunch_gap_m` and `big_crash_impulse` wired; session pacing moved to the `session` block; unused `speed_factor`, `wheel_blur_*`, `max_particles` removed. | 51 tests pass; smoke test 28 checks pass. |
