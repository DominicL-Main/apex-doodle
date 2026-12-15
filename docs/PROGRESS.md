# Apex Doodle - Progress

Last update: 2026-12-15

Engine: Godot 4.7.2-stable (Mobile renderer), typed GDScript. Tests: GUT 9.7.1.

## Status at a glance

| Area | State | How it was checked |
| --- | --- | --- |
| Simulation (`sim/`) | Complete for the single-player MVP | 51 GUT tests in 8 scripts, all green headless |
| Game layer (`game/`) | Full menu flow, race scene, HUD, controls, audio, saves | Headless race smoke test (`tools/race_smoke.tscn`): quick race with pit stop, time trial, career race |
| Art and audio | Procedural only: meshes built in code, toon shaders, synthesized audio | Runs headless; visuals and audio have NOT been checked on a device |
| iOS export and CI | Verified on GitHub Actions | Push to `DominicL-Main/apex-doodle`: `test` job (Linux) and `ios` job (macOS, Xcode 26.3) green; artifact `ApexDoodle-unsigned-ipa` holds `Payload/ApexDoodle.app` with an arm64 binary, `ApexDoodle.pck` and no code signature; release `v1.0.0` on the Releases tab holds `ApexDoodle-unsigned.ipa`. NOT installed on a device |
| Local multiplayer (M11, post-MVP) | Codec stub only | Snapshot codec tests |

## Milestones

| # | Milestone | State | Notes |
| --- | --- | --- | --- |
| M0 | Project setup | Done | `project.godot`, `export_presets.cfg`, `.github/workflows/ci.yml`, `tools/ci/install_godot.sh`, headless sim smoke test. GitHub Actions CI is green on `main` in `DominicL-Main/apex-doodle`: `test` job (GUT, smoke test) and `ios` job (unsigned IPA artifact `ApexDoodle-unsigned-ipa`). |
| M1 | Track and car on screen | Done (headless only) | `TrackMeshBuilder` builds road, kerbs, runoff, gravel, walls and barriers from the JSON spline with elevation and banking. `CarView` builds the car body from code. Chase camera follows the car. |
| M2 | Analog controls and physics | Done | Touch pedal sliders, tilt steering and a buttons fallback. Input bars on the HUD. FOV, camera shake and the speed-effect shader respond to speed. Physics checks: top speed 299.7 km/h (config 300), braking distance from 300 km/h 140.2 m. |
| M3 | Laps and timing | Done | Start/finish line, lap counter, 3 sectors, best lap, time trial mode, lap HUD. Surface grip and drag slow the car off the racing surface. |
| M4 | Tyres and pit stops | Done | Soft, medium and hard compounds with wear, temperature window and grip falloff. Pit lane limiter, box stop, pit menu for the next compound, AI pit strategy. A player pit stop was confirmed with a headless probe (entry, stop, compound change, no pit-speeding penalty). |
| M5 | Stewards: core penalties | Done | Track limits (warning, then time penalty), corner cutting, pit speeding, false start, collision fault, yellow and blue flag rules, mandatory compounds, repeat offender grid drop. Penalty clock and steward report in the HUD and results. |
| M6 | AI opponents and collisions | Done | 11 AI cars on a racing line with speed profile, overtaking, defending, avoidance, mistakes, ERS/DRS use, pit strategy and blue-flag yielding. Car-to-car collisions use OBB overlap with fault logic. |
| M7 | Race flow and results | Done | Grid with start lights, formation rules, race over N laps, chequered flag, post-race penalties, results screen with the steward report, quick race records. |
| M8 | Flags, safety car, slipstream, DRS boost | Done | Yellow flags for a stopped car, a virtual safety car period (all sectors yellow, AI speed cap, hold gap; deploys on a stopped car or a big crash, ends with the green flag when the safety car crosses the line), blue flags, slipstream, DRS-style boost, ERS. Covered by 6 tests in `tests/sim/race/test_flags.gd` and the full-race test. There is no physical safety car model on track. Stuck cars are recovered by a marshal after 6 s. |
| M9 | Menus, settings, persistence, career | Done | Screens: main menu, quick setup with track map, career hub, driver create, race weekend (qualifying preview), standings, results, season review, garage, records, settings. Settings saved to `settings.cfg`. Career engine: calendar, qualifying order, grid build, race result scoring, season review, contract offers, signing, team drift, regulation shake-up, shop (38 items), appeals, agent, sponsor challenges, free-play unlocks. Saves: versioned `career.json` with atomic write, backup and recovery. |
| M10 | Polish | Mostly done; device tuning NOT done | Synthesized engine, tyre and wind noise, generated SFX and menu music, haptics (throttle detents, kerbs, gear shifts, collisions, penalties), exhaust flame, squash and stretch, three tracks, speed-feel pass, quality presets, adaptive quality (render scale, frame cap and speed-effect level at runtime), camera modes, accessibility options. Missing: particle systems (smoke, sparks, confetti, donuts), wheel blur, skid marks, debug overlay. No profiling on a real iPhone yet. |
| M11 | Local multiplayer (post-MVP) | Not started | Only the hook: `sim/net/snapshot_codec.gd` serializes snapshots and inputs to bytes, with tests. No network transport. |

## What works (verified headless)

- `sim/` runs with no scene tree: `RaceSession.new(config, track, grid, seed)` and `session.step(inputs, 1/60)`.
- 51 GUT tests pass: car physics (3), stewards (14), race session and pit stop (6), flags / safety car / recovery / DRS / ERS (6), full 12-car race (1), snapshot codec (5), career engine (9), save store (7).
- The race smoke test boots the real game, walks the menu flow and runs three races. It exits with code 1 on a failed check, a stage over 30000 sim steps or a run over 240 s:
  - quick race on Sunny Side (2 laps, 12 cars, player pit stop, results screen):
    classified P12, top speed about 270 km/h, `pit_stops: 1`;
  - time trial on Twisty Creek (1 lap, new record written to `records.json`);
  - career race (3 laps, 12-car grid, credits = starting credits + race earnings, `career.json` and standings updated).
- The smoke test runs 28 checks and ends with `[smoke] ALL OK errors=0 checks=28`.

## What is stubbed or simplified

- **iOS build**: CI builds an unsigned IPA artifact (`ApexDoodle-unsigned-ipa`) on every push to `main` and on manual runs. Release `v1.0.0` on the Releases tab holds the `ApexDoodle-unsigned.ipa` from the green run (commit `8eda10c`). It has NOT been installed or launched on a device or simulator. The preset still has a placeholder team ID and bundle identifier (`com.example.apexdoodle`), and the app has no 1024x1024 icon yet.
- **App icon and launch screen**: only `icon.svg` exists. No 1024x1024 icon set and no launch storyboard image yet; the preset uses the project icon and a plain background colour.
- **Audio**: everything is synthesized at runtime, so there are no recorded music tracks or voice lines.
- **Car and track visuals**: one shared procedural car shape (colours per team and cosmetics) and no glTF models. `assets/models`, `assets/textures` and `assets/audio` are empty and reserved for later.
- **Not built from the polish list**: particle effects (tyre smoke, sparks, confetti, victory donuts), wheel blur, skid marks, and a debug overlay with frame time, draw calls and triangle count. The related shop items (smoke colours, confetti, donuts) are tracked as owned and listed in the garage and records screens only. The exhaust flame on the car is a cone mesh.
- **Adaptive quality**: changes 3D render scale, frame cap and speed-effect strength at runtime. Shadow cascades, view distance and prop density still come from the Settings preset when the race scene is built.
- **HUD aids**: race engineer, coach and data analyst items toggle simple HUD helpers; there is no telemetry replay viewer yet.
- **Garage trophy room**: cosmetics and equipped items are shown in the garage preview; the trophy shelf and poster wall are tracked as owned items only.
- **Career depth**: team rating drift, the three-season regulation shake-up and AI driver moves between teams are in `CareerEngine.advance_to_next_season`. Named rivalries between drivers are not implemented.
- **M11 multiplayer**: only the serialization stub and its tests exist.
- **Performance**: 60 fps on iPhone 12 has not been measured. Adaptive quality exists but is untested on hardware.

## What is next

1. Download `ApexDoodle-unsigned.ipa` from the Releases tab (release `v1.0.0`, no GitHub login needed) or from the `ApexDoodle-unsigned-ipa` artifact on the latest green run on `main` (Actions -> CI -> Artifacts), then sideload it with AltStore, SideStore or Sideloadly.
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

- GUT: scripts 8, tests 51, passing 51, failing 0, asserts 482, time 57.8 s.
- Race smoke test: 28 checks, exit 0, `[smoke] ALL OK errors=0 checks=28`.
- iOS preset check: `--export-release "iOS"` recognises the preset and stops only because the export templates are not installed on this machine.
- Not verified locally: the GitHub Actions runs, Xcode build and IPA packaging (see CI verification below); anything visual or audible on a device is still unverified.

## CI verification (GitHub Actions, 2026-12-15)

Repo: https://github.com/DominicL-Main/apex-doodle (branch `main`).

- `test` job (Headless tests (Linux)): green. GUT: 8 scripts, 51 tests, 482 asserts, `All tests passed!`; smoke test `[smoke] ALL OK errors=0 checks=28`.
- `ios` job (Unsigned IPA (macOS), runner `macos-15`, Xcode 26.3): green. Exported the Xcode project with the `iOS` preset, built the app with `CODE_SIGNING_ALLOWED=NO`, packaged `ApexDoodle-unsigned.ipa`.
- Artifact `ApexDoodle-unsigned-ipa` (24.9 MB): contains `ApexDoodle-unsigned.ipa` -> `Payload/ApexDoodle.app/` with `ApexDoodle` (arm64 Mach-O, about 86 MB), `ApexDoodle.pck` (478 KB, `GDPC`), `Info.plist` (`CFBundleIdentifier=com.example.apexdoodle`, `MinimumOSVersion=17.0`, iPhone only), `PrivacyInfo.xcprivacy`, app icons and launch screen; no `_CodeSignature` folder (unsigned).
- Workflow fixes found on the first runs: call `install_godot.sh` with `bash` (the executable bit is lost on Windows checkouts); install the Linux libraries before downloading Godot; build with the exported shared scheme (`-scheme`) because `-derivedDataPath` needs a scheme; select the newest Xcode in `/Applications` (`DEVELOPER_DIR`) because the `macos-15` default, Xcode 16.4, cannot link the Godot 4.7.2 template symbols.
- Release `v1.0.0` (https://github.com/DominicL-Main/apex-doodle/releases/tag/v1.0.0) holds `ApexDoodle-unsigned.ipa` (25,039,887 bytes, SHA-256 `804fb37da5af9d382f407c5734248e5e82fc090b293ab48fd52c5b0cbe917a74`), attached from run 49449797600 (commit `8eda10c`). Release assets download without a GitHub login. A later push to `main` does not update the release.
- Not checked on a device: install and launch the IPA, visuals, audio, touch input, haptics, frame rate.
