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

Confirmed from the plan: **landscape, two thumbs**. The right thumb pedal is an
analog slider (0 to 100 percent throttle, brake on the other half). The left
thumb steers with a touch slider. Tilt steering and a steering-buttons mode are
offered in Settings. Touch input is sampled every frame and held for the next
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
- All penalties are finalized in `finish_race()` and shown in results.

## D-013 AI drivers

11 AI drivers per race (`sim/ai/driver_ai.gd`) follow a smoothed racing line
with a speed profile built from curvature and braking limits. Difficulty
presets `rookie`, `pro` and `legend` in `config/ai.json` scale pace, braking
aggression, error probability, overtake willingness, tyre management and
rubber band. AI cars start with a reaction delay, overtake and defend, avoid
slower cars, obey yellow and blue flags, use ERS and DRS, and follow a pit
strategy (wear threshold, preferred compounds).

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
- Shop: 38 items across all plan categories. Cosmetics change helmet, livery
  accent, rims, tyre sidewall, exhaust flame, smoke and celebration styles.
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
`game/race/car_view.tscn` and `tools/race_smoke.tscn`. UI strings are plain
ASCII, so no font glyph gaps on iOS. One shared style helper is `game/ui_kit.gd`.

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

`.github/workflows/ci.yml`:

- `test` job on `ubuntu-24.04`, every push and pull request: installs the pinned
  Godot binary with `tools/ci/install_godot.sh --bin-only`, imports the project,
  runs the GUT suite (including the full-race test) and the headless race smoke
  test.
- `ios` job on `macos-15`, only on `main` and manual runs: installs Godot with
  export templates, imports, exports the Xcode project with the `iOS` preset,
  runs `xcodebuild` with code signing disabled, zips `Payload/<App>.app` into
  `ApexDoodle-unsigned.ipa` and uploads it as an artifact.
- Pinned versions: Godot 4.7.2-stable, export templates 4.7.2.stable, runner
  images `ubuntu-24.04` and `macos-15`, `actions/checkout@v4.4.0`,
  `actions/upload-artifact@v4.6.2`.
- The workflow finds the exported `.xcodeproj` and built `.app` with `find`, so
  it does not depend on the exact product name Godot gives the Xcode target.
- Signing files and certificates are never committed. AltStore, SideStore or
  Sideloadly re-signs the unsigned IPA.
- Why not the plan's starter container image: a third-party `godot-ci` tag for
  4.7.2 could not be confirmed, so the workflow downloads the official Godot
  release archives instead.

## D-020 Cameras

Three cameras: chase (default), cockpit and top-down. Camera shake, FOV,
pull-back on acceleration and look-into-corner come from
`config/speed_feel.json`. The player's camera choice is saved in settings.

## D-021 Speed feel

`shaders/speed_effects.gdshader` does vignette, speed lines, radial blur and
chromatic aberration in one full-screen pass. Strength scales with speed from
`config/speed_feel.json` and with the Settings level (Off, Low, Medium, High).
FOV and camera shake are driven by the same file.

## D-022 Quality presets and adaptive quality

Low, Medium and High presets in `config/quality.json` set 3D render scale
(0.70 / 0.85 / 1.00), frame cap (60 / 60 / 120), shadows (blob / 1 cascade 80 m /
2 cascades 120 m), speed effects, view distance, prop density and particle cap.
Adaptive quality drops one preset when the frame time stays above
`target_frame_ms` (20 ms) for 4 s and raises it again after 12 s of headroom.
The 3D buffer uses bilinear scaling because Godot 4.7 has no FSR1
(`SCALING_3D_MODE_BILINEAR`).

## D-023 Audio and haptics

`game/audio/audio_manager.gd` synthesizes everything at 22.05 kHz: engine and
tyre/wind noise through `AudioStreamGenerator`, one-shot effects (beeps, thuds,
pit gun, penalty, fanfare, clicks) and a menu music loop as generated
`AudioStreamWAV` streams. Haptics use `Input.vibrate_handheld()` for kerbs, gear
shifts, impacts, penalties and throttle detents; they can be switched off in
Settings.

## D-024 Open questions from the plan and how they were answered

| Plan question | Answer |
| --- | --- |
| Tilt or slider steering | Both: touch slider is the default, tilt and buttons are options. |
| How many laps | 3 by default in career, 2 to 5 in quick race, up to 10 with the free-play unlock. |
| Real-world-inspired or original tracks | All three layouts are original. |
| Does career mode matter | Yes, career mode is implemented (M9). |
| Local multiplayer (M11) | Not implemented; serialization hook only. |
