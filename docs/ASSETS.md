# Apex Doodle - Assets

Apex Doodle uses **no third-party art, sound, fonts or names**. Every visual and
audio element is original and made in code, so the project is royalty free by
construction. All teams, drivers, tracks and sponsors are fictional.

## What exists and where it comes from

| Asset | Source | Notes |
| --- | --- | --- |
| App icon | `icon.svg` | Simple original doodle of a car on a road. Used by the project and as the fallback app icon. |
| Track surface, kerbs, runoff, gravel, walls, barriers, scenery props | `game/race/track_mesh_builder.gd` | Built in code with `SurfaceTool`/`ArrayMesh` from each track JSON: spline samples, elevation, banking, kerb segments, gravel ranges, decoration anchors (`grandstand`, `gantry`, `bridge`, `tunnel`), braking boards, posts, banners, trees (`MultiMeshInstance3D`) and hills. |
| Cars | `game/race/car_view.tscn` + `game/race/car_view.gd` | One procedural cartoon F1-style car built from boxes, cylinders and wedges. Team colours, helmet colour, livery accent, rims, tyre sidewall and exhaust flame colour come from `config/teams.json` and career cosmetics. Squash and stretch, wheel spin, steering pose, body pitch and roll, kerb bounce, exhaust flame cone. |
| Toon shading | `shaders/toon.gdshader` | Ramp-based cel shading with rim light. |
| Outlines | `shaders/outline.gdshader` | Inverted-hull outline on cars and track props. |
| Road | `shaders/road.gdshader` | Asphalt, racing-line edge, kerb stripes. |
| Blob shadows | `shaders/blob_shadow.gdshader` | Cheap round shadow under cars for the Low preset and distant cars. |
| Speed effects | `shaders/speed_effects.gdshader` | One full-screen pass: vignette, speed lines, radial blur, chromatic aberration. |
| Sky, sun and fog | `game/race/race_scene.gd` + track `environment` colours | Procedural sky colours from the track JSON; no sky textures. |
| HUD and menus | `game/ui_kit.gd`, `game/race/hud/*.gd`, `game/menus/*.gd` | Drawn with Godot `Control` nodes and `_draw()` calls: position/lap/timers, penalty clock, banners, start lights, speedometer, rev lights, tyre panel, minimap, input bars, touch controls, pit menu, pause menu. No image files. |
| Engine, tyre and wind noise | `game/audio/audio_manager.gd` | Synthesized live with `AudioStreamGenerator` at 22.05 kHz: harmonic engine tied to RPM and load, filtered noise for tyres and wind, squeal and kerb rumble. |
| Sound effects | `game/audio/audio_manager.gd` | Generated `AudioStreamWAV` samples: `click`, `beep`, `go`, `penalty`, `lap`, `chime`, `fanfare`, `thud`, `pit` (pit gun), `whoosh`. |
| Menu music | `game/audio/audio_manager.gd` | A generated looping tune made from synthesized notes (`_make_music`). |
| Haptics | `game/audio/audio_manager.gd` | `Input.vibrate_handheld()` pulses (`pulse(ms)`, mobile only) for throttle detents, kerbs, gear shifts, collisions and the player's own penalties. |

`assets/models/`, `assets/textures/` and `assets/audio/` exist but are empty.
They are reserved for future glTF models, textures and recorded audio.

## Naming and style

- Project name: **Apex Doodle**. Team names (`config/teams.json`): Zephyr
  Motorsport, Crimson Comet Racing, Solstice GP, Verde Vitesse, PolarbYte
  Racing and Rustbucket Racing. AI driver names are fictional and listed with
  the teams in `config/teams.json`; the player creates their own driver name,
  number, flag colours and helmet colour.
- Tracks: Sunny Side Speedway, Twisty Creek, Thunder Mile.
- No real F1 team names, logos, liveries, track layouts or driver names. Keep it
  that way when adding assets.
- Tone: chunky, bright, friendly. Bold colours, thick shapes, round numbers.

## How to add assets later

1. **Prefer text formats**: `.glb` for models, `.png`/`.svg` for images,
   `.wav`/`.ogg` for audio, and code or `.gdshader` for materials. Do not commit
   binary `.scn` or `.res` files.
2. Put files in `assets/models`, `assets/textures` or `assets/audio`. Godot
   imports them when you run `godot --headless --path . --import`.
3. For a new car model, keep the node structure expected by
   `game/race/car_view.gd` (body root, four wheel nodes, steering pivot) or add
   a model loader inside `car_view.gd` that swaps the procedural mesh.
4. For audio, replace or mix into `game/audio/audio_manager.gd`. Keep the
   `sfx(name)` names stable or update callers.
5. Check the export filter in `export_presets.cfg`: `assets/` is included,
   `tests/`, `tools/`, `docs/` and `addons/gut/` are excluded.
6. Only add files you made yourself or that are CC0/public domain. Record the
   source and licence in this file.

## Known gaps

- **App icon set**: only `icon.svg` (vector) exists. There are no 1024x1024 PNG
  icons or dark/tinted variants in `export_presets.cfg` yet, and no launch
  storyboard image. The launch screen is the Godot default with the preset
  background colour.
- **Models**: cars and props are procedural block shapes. No glTF models yet.
- **Audio**: no recorded music or voice; the menu loop is simple and
  synthesized.
- **Effects**: there are no particle systems. Tyre smoke, sparks, confetti and
  victory donuts are shop items without a visual effect yet. Wheel blur and skid
  marks are not rendered.
- **Visual review**: the art has been built and parsed headless but has not
  been looked at on a device or in the editor with a GPU. Expect a visual pass
  after the first successful IPA install.
