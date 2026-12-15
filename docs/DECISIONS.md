# Apex Doodle - Decisions

This file records choices made while building the game from the plan, including
places where the plan was ambiguous. Numbers are in `docs/TUNING.md`.

## D-001 Engine, language and renderer

Use **Godot 4.7.2-stable** with **typed GDScript** and the **Mobile** renderer.
The exact version is pinned in `tools/ci/install_godot.sh`, `.github/workflows/ci.yml`
and this file. Reason: text-based project files, built-in 3D, touch input, audio
and iOS export. The Mobile renderer is the default forward renderer for mobile
in Godot 4.7.

## D-002 Test framework

Use **GUT 9.7.1** in `addons/gut`, run headless from the command line. Test
configuration is in `.gutconfig.json`. Tests live in `tests/` and mirror `sim/`,
with one test for the save store.

## D-003 Orientation and controls

Confirmed from the plan: **landscape, two thumbs**. Screen layout:

- Left thumb: steering on the left side of the screen. Settings can switch to
  tilt steering or left/right steering buttons.
- Right thumb: analog throttle slider on the right edge (0 to 100 percent), a
  brake button below and left of it, and an ERS hold button above the brake.

Brake choice (plan Section 5.1): the brake is a **full-brake button** (press and
hold). Its pedal value ramps from 0 to 1 in about 0.05 s (rate 18 per second)
and falls back at 14 per second, so it is not pressure sensitive and has no
hold-duration curve. Touch input is sampled every frame and held for the next
fixed simulation step.

## D-004 Deterministic simulation

`sim/` is plain `RefCounted` GDScript with no nodes, no autoload singletons and
no wall-clock reads. The simulation runs at a fixed 60 Hz (`RaceSession.DT`).
All randomness comes from seeded `RandomNumberGenerator` objects owned by the
session or derived from the career state (`CareerEngine._hash_rng`), so the same
seed and the same inputs give the same race.

`game/race/race_scene.gd` steps the simulation from `_physics_process` through an
accumulator and interpolates the visual nodes in `_process`. The renderer only
reads `session.snapshot` and never changes simulation state. Car dynamics do not
use `VehicleBody3D` or any physics body.

## D-005 Simulation and rendering boundary

- `sim/` produces snapshots (plain dictionaries) for rendering and results.
- `game/` owns nodes, input, camera, HUD, menus, audio and saves.
- Config values are loaded from `config/*.json` by `game/app.gd` and passed into
  `sim/` constructors. Tests load the same JSON files.

## D-006 Coordinates and units

- World plane is XZ, stored in simulation as `Vector2(x, z)` in metres.
- Heading `theta` gives forward `(cos theta, sin theta)` and right
  `(-sin theta, cos theta)`.
- Positive curvature is a right turn.
- Elevation and banking are sampled from the track spline for rendering, physics
  stays planar.
- Units: metres, seconds, radians, kg. `km/h` appears only at the UI boundary.

## D-007 Mesh winding

Godot's front faces are clockwise when seen from outside. The mesh helpers in
`game/race/track_mesh_builder.gd` check the geometric normal against the outward
direction and flip the triangle order when needed, so hand-authored control
points cannot produce inside-out faces.

## D-008 Track data

Tracks are closed **centripetal Catmull-Rom splines** (`sim/math/spline.gd`)
through `control_points` in `tracks/<id>.json`. Each track also stores its pit
lane (`entry_t`, `exit_t`, `box_t`, side, width, speed limit, ramp), sectors,
DRS zones, kerb segments, runoff widths, gravel ranges, decoration anchors and
its colour palette in `environment`. Three tracks ship: `sunny_side` (Easy,
1268.8 m), `twisty_creek` (Medium, 1141.2 m) and `thunder_mile` (Hard, 1456.3 m).
All three layouts are original.

## D-009 Car performance source

Top speed, power, launch, braking, grip, downforce, tyre care and reliability
come from the `car` block of each team in `config/teams.json`. The shared
chassis values (mass, wheelbase, steering range, assist, aero, surfaces, walls,
collision, gearbox) are in `config/car.json`.

## D-010 Tyres

Three compounds: soft, medium and hard. Each has grip, wear rate, heat and cool
rate, optimal temperature, temperature window, grip drop outside the window and
a target life (`pit_life_m`). Wear has a linear part and a grip cliff after
`wear_cliff_start` (0.75). Compound details are in `config/tyres.json`.

## D-011 Pit lane and limiter

- A pit request is latched on the car and taken at the next pit entry crossing.
- In the pit lane the limiter **cuts engine power** above the limit (60 km/h on
  all three tracks). It does not brake the car. Entering too fast can carry the
  car over the limit and trigger the pit-speeding rule. This is on purpose: the
  plan makes speeding in the pit lane a stewards offence.
- The stop triggers when the car is inside the box zone (`abs(box_delta) < 9 m`)
  and slower than 2.5 m/s. Stationary time is `pit_stop_base_s` plus up to
  `pit_stop_variance_s` (2.2 to 2.9 s). The car leaves with the selected compound.
- AI cars pull to the pit-side edge before the entry, slow to the limit before
  the line and stop in the box.
- The pit box zone (9 m), the stop speed threshold (2.5 m/s), grid spacing
  (8 m), start light timings and marshal recovery timings are read from the
  `session` block of `config/rules.json`.

## D-012 Stewards

`sim/rules/stewards.gd` turns driving events into warnings and penalties:

- Track limits: warning counter, penalty on the next offence after the allowed
  warnings. Standard allows 2 warnings; Relaxed adds 1, Strict removes 1.
- Strictness also scales time penalties (Relaxed x0.75, Standard x1.0, Strict x1.25).
- Pit speeding: 5 s plus 2 s per 10 km/h over the limit, capped at 15 s, with a
  0.5 km/h tolerance.
- Collisions: racing incident, minor (5 s, 1 point) or major (10 s, 2 points),
  judged from impact impulse and fault (rear car, abnormal braking, steering
  into a side-by-side car).
- False start: 5 s, or a 10 s stop-go for a big jump.
- Corner cutting, yellow-flag overtaking, blue-flag ignoring, mandatory tyre
  compounds (10 s when a race of 3+ laps uses fewer than 2 compounds), repeat
  offender grid drop.
- Yellow-flag overtakes: a pass counts as an overtake under yellow only when
  the passed car is moving at or above `safety_car.stopped_speed_mps` (4 m/s)
  and is not in its recovery grace period. Passing a stopped, limping or
  just-recovered car does not give a penalty.
- All penalties are finalized in `finish_race()` and shown in results.

## D-013 AI drivers

11 AI drivers per race (`sim/ai/driver_ai.gd`) follow a smoothed racing line
with a speed profile built from curvature and braking limits. Difficulty
presets `rookie`, `pro` and `legend` in `config/ai.json` scale pace, braking
aggression, error probability, overtake willingness, tyre management and
rubber band. AI cars start with a reaction delay, overtake and defend, avoid
slower cars, obey yellow and blue flags, use ERS and DRS, and follow a pit
strategy (wear threshold, preferred compounds).

Safety car period (`sim/rules/race_control.gd`): this is a virtual safety car,
not a physical car on the track. It deploys when a car stays below 4 m/s for 4 s
or when a collision impulse reaches `safety_car.big_crash_impulse`, flags every
sector yellow, caps the AI target speed at `safety_car.max_speed_mps` (46 m/s),
and makes AI cars hold station behind the car ahead with `safety_car.bunch_gap_m`
(35 m). It is called in after the track is clear for `clear_seconds` and the
period has lasted `min_sc_seconds` (12 s), then ends when the safety car crosses
the start/finish line and the green flag is shown.

Stuck car recovery: a car slower than `stuck_speed_mps` (1.2 m/s) for
`stuck_recover_s` (6 s) while not in the pit lane is placed back on the centre
line at `recover_speed_mps` (10 m/s). The recovery waits longer than the safety
car trigger (4 s), so a stopped car brings out the safety car first. For
`recover_grace_s` (2 s) after a recovery, passing that car under yellow is not
penalised.

## D-014 Career mode

- 6 teams of 2 drivers = 12 cars; the player takes the worst team seat first.
- Season: 8 races by default (6 to 10 allowed), 3 laps each, on the three tracks
  with ten calendar names. Qualifying is simulated from car rating, driver skill
  and seeded noise.
- After each race: prize money, bonuses (win, podium, fastest lap, clean race,
  points finish), fines for penalties, sponsor challenge reward, points and
  standings.
- Season end: performance score (standings 0.40, teammate 0.20, results 0.15,
  clean racing 0.15, objective 0.10), prize pool, contract offers (max 3 plus
  renewal), rank jump capped at 2, top teams refuse high penalty points, poor
  seasons get reduced-pay renewal or lower-team offers only.
- Between seasons: team ratings drift with momentum, a regulation shake-up
  happens every 3 seasons, AI drivers move between teams.
- Shop: 38 items across all plan categories. Cosmetics change helmet colour,
  livery accent, rims, tyre sidewall and exhaust flame colour. Smoke and
  celebration items (smoke colours, confetti, victory donuts) are owned flags
  only: they have no visual effect yet (see `docs/PROGRESS.md`).
  Driver development and team investment give small capped bonuses. Aids toggle
  HUD helpers. Free-play unlocks enable extra quick-race and time-trial options.
  Endgame items are tracked as owned purchases.

## D-015 Saves and files

`user://` files written by `game/persistence/save_store.gd`:

- `career.json` - versioned career state (`CURRENT_SCHEMA = 1`). Written to
  `career.tmp.json`, then renamed; the previous good file is kept as
  `career.bak.json` and loaded if the main file is missing or corrupt.
- `records.json` - quick race and time-trial records, top speed.
- `settings.cfg` - settings via `ConfigFile`.

JSON text is parsed with `JSON.new().parse()` so a corrupt save is handled
without engine errors. Unknown schema versions are rejected and the backup or a
fresh career is used.

## D-016 UI built in code

Menus, HUD and controls are `Control` nodes built in GDScript. Only four scene
files exist: `game/main.tscn`, `game/race/race_scene.tscn`,
`game/race/car_view.tscn` and `tools/race_smoke.tscn`. UI strings use ASCII plus
the bullet (`•`), em dash (`—`) and guillemet (`»`) characters, which are in the
default theme font. The arrow, filled circle and hollow circle glyphs that the
font lacked were replaced with ASCII (`<`, `#`, `-`). One shared style helper is
`game/ui_kit.gd`.

## D-017 Original art and audio only

No third-party assets are used. Geometry is procedural, shaders are in
`shaders/`, audio is synthesized at runtime in `game/audio/audio_manager.gd`,
and every team, driver and track name is fictional. Details in `docs/ASSETS.md`.

## D-018 iOS export preset

`export_presets.cfg` has one preset named `iOS`:

- `application/export_project_only=true` so Godot stops at the Xcode project.
- `application/app_store_team_id="YOURTEAMID"` and
  `application/bundle_identifier="com.example.apexdoodle"` are placeholders.
  Change the bundle identifier before installing on a device if it clashes.
- iPhone only (`targeted_device_family=0`), arm64, minimum iOS 17.0.
- Export path `build/ios/ApexDoodle.ipa`.
- `tests/`, `tools/`, `docs/`, `addons/gut/`, `.github/`, `build/` and the
  workspace-only folders are excluded from the export.

## D-019 CI and IPA build

`.github/workflows/ci.yml` (repo `DominicL-Main/apex-doodle`, branch `main`):

- `test` job on `ubuntu-24.04`, every push and pull request: installs the Linux
  runtime libraries, then the pinned Godot binary with
  `bash tools/ci/install_godot.sh --bin-only`, imports the project, runs the GUT
  suite (including the full-race test) and the headless race smoke test.
- `ios` job on `macos-15`, only on `main` and manual runs: selects the newest
  Xcode in `/Applications` and exports `DEVELOPER_DIR` to later steps, installs
  Godot with export templates, imports, exports the Xcode project with the `iOS`
  preset, builds the exported shared scheme with `xcodebuild` and code signing
  disabled, zips `Payload/<App>.app` into `ApexDoodle-unsigned.ipa` and uploads
  it as the artifact `ApexDoodle-unsigned-ipa` (30-day retention).
- Pinned versions: Godot 4.7.2-stable, export templates 4.7.2.stable, runner
  images `ubuntu-24.04` and `macos-15`, `actions/checkout@v4.4.0`,
  `actions/upload-artifact@v4.6.2`.
- The workflow finds the exported `.xcodeproj` and the built `.app` with `find`,
  so it does not hard-code the product name. `xcodebuild` uses `-scheme` with
  the project name (Godot exports a shared scheme) because `-derivedDataPath`
  is rejected together with `-target`. Products land in
  `build/derived/Build/Products/Release-iphoneos`.
- The script is called with `bash tools/ci/install_godot.sh` because the
  executable bit is lost on Windows checkouts.
- Xcode selection: the `macos-15` image default is Xcode 16.4 (iOS 18.5 SDK).
  The Godot 4.7.2 iOS template references symbols that exist only in the iOS 26
  SDK (`CADynamicRange*`, `MTLTensorDomain`), so linking fails on 16.4. The
  workflow picks the highest Xcode version found in `/Applications` (26.3 on
  the first green run) instead of hard-coding a path.
- Signing files and certificates are never committed. AltStore, SideStore or
  Sideloadly re-signs the unsigned IPA.
- Why not the plan's starter container image: a third-party `godot-ci` tag for
  4.7.2 could not be confirmed, so the workflow downloads the official Godot
  release archives instead.
- Verified on 2026-12-15: both jobs green; artifact `ApexDoodle-unsigned-ipa`
  holds `ApexDoodle-unsigned.ipa` -> `Payload/ApexDoodle.app/` (arm64 binary,
  `ApexDoodle.pck`, `Info.plist`, no `_CodeSignature`).
- Release `v1.0.0` on the Releases tab holds `ApexDoodle-unsigned.ipa` from
  run 49449797600 (commit `8eda10c`), SHA-256
  `804fb37da5af9d382f407c5734248e5e82fc090b293ab48fd52c5b0cbe917a74`. Release
  assets can be downloaded without a GitHub login; Actions artifacts need one.
  Publishing the release is manual: the workflow neither creates nor updates
  releases.

## D-020 Cameras

Three cameras: chase (default), cockpit and top-down. Camera shake, FOV,
pull-back on acceleration and look-into-corner come from
`config/speed_feel.json`. The player's camera choice is saved in settings.

## D-021 Speed feel

`shaders/speed_effects.gdshader` does vignette, speed lines, radial blur and
chromatic aberration in one full-screen pass. Strength scales with speed from
`config/speed_feel.json` and with the Settings level (Off, Low, Medium, High).
FOV and camera shake are driven by the same file. `speed_feel_multiplier`
scales the camera level and the speed-effect strength together.

## D-022 Quality presets and adaptive quality

Low, Medium and High presets in `config/quality.json` set 3D render scale
(0.70 / 0.85 / 1.00), frame cap (60 / 60 / 120), shadows (blob / 1 cascade 80 m /
2 cascades 120 m), speed effects, view distance and prop density. The 3D buffer
uses bilinear scaling because Godot 4.7 has no FSR1
(`SCALING_3D_MODE_BILINEAR`).

Adaptive quality (toggle in Settings, `adaptive` block in `config/quality.json`):
during a race the scene keeps a smoothed frame time. If it stays above
`target_frame_ms` (20 ms) for `downgrade_after_s` (4 s), the game steps down one
preset. After `upgrade_after_s` (12 s) below 80 percent of the target it steps
back up, never above the preset chosen in Settings. A step changes the 3D
render scale, the frame cap and the speed-effect level at runtime and shows a
short `QUALITY: LOW` / `MEDIUM` / `HIGH` banner. Shadow cascades, view distance
and prop density are fixed when the race scene is built. The Settings preset is
restored when the race ends or is left.

## D-023 Audio and haptics

`game/audio/audio_manager.gd` synthesizes everything at 22.05 kHz: engine and
tyre/wind noise through `AudioStreamGenerator`, one-shot effects (beeps, thuds,
pit gun, penalty, fanfare, clicks) and a menu music loop as generated
`AudioStreamWAV` streams. Haptics use `Input.vibrate_handheld()` on mobile
devices for throttle detents, kerbs, gear shifts, collisions and the player's own
penalties; they can be switched off in Settings.

## D-024 Open questions from the plan and how they were answered

| Plan question | Answer |
| --- | --- |
| Tilt or slider steering | Both: touch slider is the default, tilt and buttons are options. |
| How many laps | 3 by default in career, 2 to 5 in quick race, up to 10 with the free-play unlock. |
| Real-world-inspired or original tracks | All three layouts are original. |
| Does career mode matter | Yes, career mode is implemented (M9). |
| Local multiplayer (M11) | Not implemented; serialization hook only. |
