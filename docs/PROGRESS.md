# Apex Doodle - Progress

Last update: 2026-12-15

Engine: Godot 4.7.2-stable (Mobile renderer), typed GDScript. Tests: GUT 9.7.1.

## Status at a glance

| Area | State | How it was checked |
| --- | --- | --- |
| Simulation (`sim/`) | Complete for the single-player MVP | 45 GUT tests in 7 scripts, all green headless |
| Game layer (`game/`) | Full menu flow, race scene, HUD, controls, audio, saves | Headless race smoke test (`tools/race_smoke.tscn`): quick race with pit stop, time trial, career race |
| Art and audio | Procedural only: meshes built in code, toon shaders, synthesized audio | Runs headless; visuals and audio have NOT been checked on a device |
| iOS export and CI | Workflow, install script and export preset are written | Godot 4.7.2 accepts the `iOS` preset; the Xcode build and IPA have NOT been run yet (no GitHub push, no Mac, templates not installed locally) |
| Local multiplayer (M11, post-MVP) | Codec stub only | Snapshot codec tests |

## Milestones

| # | Milestone | State | Notes |
| --- | --- | --- | --- |
| M0 | Project setup | Code done, CI not yet run | `project.godot`, `export_presets.cfg`, `.github/workflows/ci.yml`, `tools/ci/install_godot.sh`, headless sim smoke test. The first GitHub Actions run will happen after the first push. |
| M1 | Track and car on screen | Done (headless only) | `TrackMeshBuilder` builds road, kerbs, runoff, gravel, walls and barriers from the JSON spline with elevation and banking. `CarView` builds the car body from code. Chase camera follows the car. |
| M2 | Analog controls and physics | Done | Touch pedal sliders, tilt steering and a buttons fallback. Input bars on the HUD. FOV, camera shake and the speed-effect shader respond to speed. Physics checks: top speed 299.7 km/h (config 300), braking distance from 300 km/h 140.2 m. |
| M3 | Laps and timing | Done | Start/finish line, lap counter, 3 sectors, best lap, time trial mode, lap HUD. Surface grip and drag slow the car off the racing surface. |
| M4 | Tyres and pit stops | Done | Soft, medium and hard compounds with wear, temperature window and grip falloff. Pit lane limiter, box stop, pit menu for the next compound, AI pit strategy. A player pit stop was confirmed with a headless probe (entry, stop, compound change, no pit-speeding penalty). |
| M5 | Stewards: core penalties | Done | Track limits (warning, then time penalty), corner cutting, pit speeding, false start, collision fault, yellow and blue flag rules, mandatory compounds, repeat offender grid drop. Penalty clock and steward report in the HUD and results. |
| M6 | AI opponents and collisions | Done | 11 AI cars on a racing line with speed profile, overtaking, defending, avoidance, mistakes, ERS/DRS use, pit strategy and blue-flag yielding. Car-to-car collisions use OBB overlap with fault logic. |
| M7 | Race flow and results | Done | Grid with start lights, formation rules, race over N laps, chequered flag, post-race penalties, results screen with the steward report, quick race records. |
| M8 | Flags, safety car, slipstream, DRS boost | Done | Yellow flag sectors, safety car (deploy, bunch, pit, restart), blue flags, slipstream (draft), DRS-style boost, ERS. Rules and AI responses are config-driven. Covered by the full-race test and the smoke test; no dedicated unit test yet. |
| M9 | Menus, settings, persistence, career | Done | Screens: main menu, quick setup with track map, career hub, driver create, race weekend (qualifying preview), standings, results, season review, garage, records, settings. Settings saved to `settings.cfg`. Career engine: calendar, qualifying order, grid build, race result scoring, season review, contract offers, signing, team drift, regulation shake-up, shop (38 items), appeals, agent, sponsor challenges, free-play unlocks. Saves: versioned `career.json` with atomic write, backup and recovery. |
| M10 | Polish | Code done, device tuning NOT done | Synthesized engine, tyre and wind noise, generated SFX and menu music, haptics, exhaust flame, squash and stretch, three tracks, speed-feel pass, quality presets with adaptive quality, camera modes, accessibility options. No particle systems (smoke, sparks, confetti). No profiling on a real iPhone yet. |
| M11 | Local multiplayer (post-MVP) | Not started | Only the hook: `sim/net/snapshot_codec.gd` serializes snapshots and inputs to bytes, with tests. No network transport. |

## What works (verified headless)

- `sim/` runs with no scene tree: `RaceSession.new(config, track, grid, seed)` and `session.step(inputs, 1/60)`.
- 45 GUT tests pass: car physics (3), stewards (14), race session and pit stop (6), full 12-car race (1), snapshot codec (5), career engine (9), save store (7).
- The race smoke test boots the real game, walks the menu flow and runs three races:
  - quick race on Sunny Side (2 laps, 12 cars, player pit stop, results screen):
    finished P12 in 1:26.333, top speed 264.8 km/h, `pit_stops: 1`;
  - time trial (1 lap, lap record saved): best lap 35.350 s;
  - career race (3 laps, grid from qualifying order, credits and standings updated, career save written):
    finished P12, 700 credits earned.
- The smoke test ends with `[smoke] ALL OK errors=0`.

## What is stubbed or simplified

- **iOS build**: the GitHub Actions workflow and the project-only iOS preset are written but have never run. Treat the first Actions run as the real test of `xcodebuild` and IPA packaging.
- **App icon and launch screen**: only `icon.svg` exists. No 1024x1024 icon set and no launch storyboard image yet; the preset uses the project icon and a plain background colour.
- **Audio**: everything is synthesized at runtime, so there are no recorded music tracks or voice lines.
- **Car and track visuals**: one shared procedural car shape (colours per team and cosmetics) and no glTF models. `assets/models`, `assets/textures` and `assets/audio` are empty and reserved for later.
- **Particle effects**: tyre smoke, sparks, confetti and victory donuts are not rendered. The related shop items (smoke colours, confetti, donuts) are tracked as owned and listed in the garage and records screens only. The exhaust flame on the car is a cone mesh.
- **HUD aids**: race engineer, coach and data analyst items toggle simple HUD helpers; there is no telemetry replay viewer yet.
- **Garage trophy room**: cosmetics and equipped items are shown in the garage preview; the trophy shelf and poster wall are tracked as owned items only.
- **Career depth**: team rating drift, the three-season regulation shake-up and AI driver moves between teams are in `CareerEngine.advance_to_next_season`. Named rivalries between drivers are not implemented.
- **M11 multiplayer**: only the serialization stub and its tests exist.
- **Performance**: 60 fps on iPhone 12 has not been measured. Adaptive quality exists but is untested on hardware.

## What is next

1. Push the repo to GitHub and make the `test` job and the `ios` job green. Download the unsigned IPA artifact and sideload it with AltStore, SideStore or Sideloadly.
2. Check visuals, audio, touch input, haptics and frame rate on a real iPhone. Tune `config/speed_feel.json`, `config/quality.json` and `config/ai.json` from that feedback.
3. Add an app icon set and a launch storyboard.
4. Optional: telemetry replay, more car shapes, M11 LAN multiplayer on top of the snapshot codec.

## How to run the checks

```bash
# Import assets (creates .godot/)
godot --headless --path . --import

# GUT unit tests and full-race simulation test
godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests -ginclude_subdirs -gexit -glog=1

# Headless race smoke test (menus, quick race, time trial, career)
godot --headless --path . res://tools/race_smoke.tscn

# Track data summary
godot --headless --path . -s tools/inspect_tracks.gd
```

## Last local verification (Windows, Godot 4.7.2-stable, 2026-12-15)

- GUT: scripts 7, tests 45, passing 45, failing 0, asserts 456, time 59.9 s.
- Race smoke test: exit 0, `[smoke] ALL OK errors=0`.
- iOS preset check: `--export-release "iOS"` recognises the preset and stops only because the export templates are not installed on this machine.
- Not verified locally: Xcode build, IPA packaging, anything visual or audible on a device.
