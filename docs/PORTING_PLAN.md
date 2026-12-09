# Apex Roads: porting plan and handoff

Self-contained brief for anyone (human or AI) continuing this port. Read this
first, then `AGENTS.md` for working rules.

## 1. What we are doing

Port **APEX ROADS**, a single-file browser game (`reference/car.html`, ~9,400
lines, Three.js 0.174 + Web Audio), to **Godot 4** (developed on 4.7.2,
Forward+, GDScript). It's a 3D driving simulator: 12 real-spec cars, 4 biomes,
4 times of day, an endless procedurally generated winding road (replaced in this port by the real Buddh circuit, see stage 2), a custom
(non-rigid-body) vehicle physics model, synthesized engine sound and a
glass-style HUD.

Goal: **faithful port**: same feel, same numbers, same look. Not a redesign.
When unsure how something should behave, read the original and match it.

Work is split into 6 stages. Each stage must end in a runnable, committed game.

| Stage | Scope | Status |
|---|---|---|
| 1 | One car on a flat road: physics, camera, input, minimal HUD | **Done** |
| 2 | **Changed scope:** real circuits (closed loop, lap timing, minimap) instead of the endless road: Buddh International Circuit and the easier Spielberg Circuit, chosen on the setup screen (`circuit_catalog.gd`) | **Done** (autopilot not ported yet) |
| 3 | Time-of-day presets, the other 3 biomes, ocean, foliage | **Partly done:** 4 times of day, sky shader and street lamps (`time_of_day.gd`, `street_lights.gd`); trees, fence, grandstands, a pit lane with pit wall, garages and entry/exit roads (`pit_lane.gd`), hills and photo textures (`scenery.gd`, `shaders/surface_common.gdshaderinc`); other biomes and ocean are not |
| 4 | Engine audio synthesis, skid marks, particles | **Partly done:** engine audio, wall-impact sparks, tyre smoke, dust, skid marks and exhaust flames are in (`tyre_fx.gd`, `skid_marks.gd`) |
| 5 | Full HUD, splash/garage menus, all 12 cars, real car bodies | **Partly done:** the default car is now an open-wheel AR-26 (`open_wheel_builder.gd`), with G-meter, AUTO/MANUAL, shift lights and a race start; the other 11 cars are not |
| 6 | Polish: touch controls, pause, settings, export builds | **Partly done:** welcome screen, garage / session setup, options, pause, results, quit, saved settings and records (`game_menus.gd`, `game_settings.gd`), the race rules (`race_rules.gd`) and a rebuilt HUD (`hud.gd`, `ui_style.gd`); touch controls and export builds are not |

> **Divergence from the original:** the default car is the AR-26 (an invented open-wheel racer), built for this
> port, and the game starts with a standing grid start. See [`OPEN_WHEEL_NOTES.md`](OPEN_WHEEL_NOTES.md). The
> GT3 RS is kept (it reproduces the original's numbers) and is what the physics comparison uses.

## 2. Repository map

```
project.godot              120 Hz physics tick, main scene, MSAA
scenes/main.tscn           one Node3D with scripts/main.gd (everything else is built in code)
scripts/
  main.gd                  wiring: environment, sun, road, car, camera, input, HUD, game loop
  vehicle_physics.gd       port of VehiclePhysics (the heart of the game)
  car_spec.gd              CarSpec resource (one car's data)
  car_database.gd          CarDatabase.all(): currently only the GT3 RS
  car_model.gd             PLACEHOLDER box car (pitch/roll/heave, wheel spin/steer)
  flat_road.gd             stage-1 test track (still used by tests/physics_smoke.gd)
  circuit_world.gd         stage-2 Buddh circuit, implements the "world interface"
  circuit_visuals.gd       road/kerb/gravel/wall meshes, start gantry, ground plane
  circuit_catalog.gd       the circuits you can choose (id, name, data file, start-line offset)
  track_data.gd            lat/lon polyline -> smooth closed loop of 6 m road nodes
  lap_timer.gd             lap/best/last timing from arc length
  engine_synth.gd          stage-4 engine sound model + DSP (port of EngineAudioSystem), no device code
  engine_audio.gd          Node: runs the synth on a thread, feeds an AudioStreamGenerator
  biquad.gd                Web Audio-compatible biquad filter used by the synth
  road_projection.gd       RoadProjection: what a road reports about a position
  camera_controller.gd     Chase / T-Cam / T-Cam Rear / Helmet / Halo / Nose / Shoulder / Orbit
  input_manager.gd         keyboard + gamepad, actions registered in code
  hud.gd                   minimal HUD
data/buddh_centerline.json circuit centre line from OpenStreetMap (ODbL)
tools/fetch_buddh.js       regenerates that file (node; needs network unless given a saved response)
data/spielberg_centerline.json, tools/fetch_spielberg.js   the second, easier circuit
shaders/road_ground.gdshader   flat-road asphalt/markings/grass from WORLD position
shaders/circuit_*.gdshader     circuit surfaces (UV-based ribbon) and ground
tests/
  physics_smoke.gd         headless Godot physics check
  circuit_test.gd          circuit geometry, projection, lap timing, a driven lap
  pit_lane_test.gd         pit wall / garage barriers, paved lane, a driven pass entry -> box -> exit
  wall_fuzz_test.gd        random wall / pit-wall approaches never end inside a barrier
  circuit_select_test.gd   the circuit catalog, per-circuit records, the setup screen's circuit buttons
  gt_test.gd               the GT class (downloaded bodies built into cars, a lap each), the Endless Highway, the class choice and per-class records
  car_setup_test.gd        the four cars (specs, builds, no real names), car setup effects on the road, saved tune
  race_flow_test.gd        a whole race through Main: finish, DNF (stops, never reverses), practice, restart
  audio_test.gd            engine audio checks (pitch, levels, events, CPU); can write a demo WAV
  reference/compare_physics.js   runs the ORIGINAL JS physics for comparison
  reference/*audio*              render the ORIGINAL engine audio offline and diff its spectrum against the port
reference/car.html         the original game. Source of truth.
```

`.uid` files are Godot's script IDs. Commit them.

## 3. Conventions that must not change

These make the physics port 1:1, so keep them even where Godot would do it
differently.

- **Axes:** Y up, right-handed, car faces **-Z**, same as Three.js.
- **Yaw:** `forward = (-sin yaw, 0, -cos yaw)`, `right = (cos yaw, 0, -sin yaw)`.
  Positive yaw / steer / yaw-rate = turning **left** (counter-clockwise from above).
- **Steering input:** `+1` = left, `-1` = right.
- **Physics step:** fixed **120 Hz** (`physics/common/physics_ticks_per_second=120`,
  max 4 steps per frame). The original runs `FIXED_DT = 1/120` with an accumulator.
- **Visual sync happens in `_process`** (every rendered frame) from the latest
  physics state, as the original does. Do not use Godot's physics-interpolation.
- **No Godot physics bodies for the car.** The car is a `Node3D` placed by
  `CarModel.sync_transform()`; collisions are hand-written inside `step()`.
- **Units:** metres, seconds, kg, N, rpm. Angles in radians internally.
- **Signals, not an audio object:** the JS calls `audio.triggerShiftBang(...)`,
  `audio.triggerExhaustPop`, `audio.triggerCollisionSound`, plus
  `onFlame` / `onImpact` callbacks. In Godot, `VehiclePhysics` emits
  `shift_bang`, `exhaust_pop`, `collision`, `flame`, `impact`. Stage 4 audio,
  particles and camera shake connect to them. Do not call audio from physics.
- **Colliders** are `Vector3(x, z, radius)` (note: `.y` holds Z).
- **Data stays in code:** specs, biomes and time presets are built in GDScript
  (`CarDatabase`) rather than hand-edited `.tres`, so a port can be a straight
  copy of the JS objects.

## 4. The "world interface" (the contract between road and physics)

`VehiclePhysics.step(dt, input, world)` only needs this from `world`:

| Member | Meaning |
|---|---|
| `ROAD_HALF` (const) | Half road width in metres. **6.6** |
| `project_onto_road(x, z, hint_idx) -> RoadProjection` | Where is this point relative to the road? |
| `get_nearby_colliders(node_idx) -> Array[Vector3]` | Circle colliders (boulders, trunks) near that road node |

`RoadProjection` fields: `node_idx, lat_offset (+ = right), ground_y, up, right,
tangent, curvature, lat_slope, has_left_rail, has_right_rail`.

`FlatRoad` (stage 1) and `CircuitWorld` (stage 2) implement the same interface,
so physics, camera and HUD don't change when the road is swapped. The autopilot
(stage 2) additionally needs `world.nodes` (see §6, stage 2).

`step()` input dictionary: `throttle, brake, steer, handbrake` (floats 0..1 / -1..1),
`neutral_rev, boost` (bools). `step()` returns the final `RoadProjection`.

## 5. Where things are in the original (`reference/car.html`)

Line numbers are approximate; search for the section titles.

| Lines | Section | Ported to |
|---|---|---|
| 1054-1405 | HTML/DOM: splash, HUD, drawer, touch buttons | `hud.gd` (+ stage 5 scenes) |
| 1418 | `CAR_SPECS`, 12 cars incl. per-car `audio` tables | `car_database.gd`, stage 5 |
| 2290 | `BIOMES` (4) and `TIME_PRESETS` (4) | stage 3 |
| 2453 | noise helpers `hash2 / noise2D / fbm2D` | stage 2 |
| 2493 | procedural textures (road, roughness, chevron sign, shadow, soft particle) | stages 2-4 |
| 2666 | `EngineAudioSystem` (Web Audio synth) | stage 4 |
| 3553 | `buildLoftedShell`, `createRoundedTireGeometry`, `CarModel` | stage 5 |
| 5360 | foliage geometry (pine, maple, cypress, boulder) | stage 3 |
| 5445 | `EndlessWorld` (road nodes, terrain chunks, props, sky, ocean, `projectOntoRoad`) | stages 2-3 |
| 6635 | `VehiclePhysics` | **done** `vehicle_physics.gd` |
| 7531 | `SkidMarkSystem` | stage 4 |
| 7665 | `ParticleSystem` (smoke, dust, backfire, sparks) | stage 4 |
| 7837 | `CameraController` | **done** `camera_controller.gd` |
| 8048 | `HUDController` (SVG speedometer arc, G-meter, corner radar, drawer) | stage 5 |
| 8712 | `InputManager` | **done** `input_manager.gd` (touch in stage 6) |
| 8874 | bootstrap + fixed-step loop, `swapCar/swapBiome/swapTime`, speed lines, perf metrics | `main.gd` |

## 6. Stages in detail

### Stage 1: done

Built: Godot project scaffold; 1:1 port of `VehiclePhysics` (minus autopilot);
flat straight road with rails, barrels and a ground shader; all five camera
modes; keyboard + gamepad; minimal HUD; placeholder car body; GT3 RS spec.

Verified: GT3 RS 0-100 km/h = 3.12 s, top speed 275 km/h, 4.91 s from top
speed to standstill, and an identical 2 s left-corner result, matching the JS
(`tests/reference/compare_physics.js`).

Known gaps carried forward: autopilot, any audio, skid marks, particles, real
car body, full HUD.

### Stage 2: Buddh International Circuit (scope changed from the endless road)

Decision (by the project owner): instead of porting the procedural `EndlessWorld`,
stage 2 builds a real, closed circuit, the Buddh International Circuit (Greater
Noida, India; 5.125 km, 16 corners). This is a deliberate departure from the
original, which has no fixed track. The endless road can still be added later
as a second "world" behind the same interface (see section 4).

Built:

- `tools/fetch_buddh.js` pulls the circuit's `highway=raceway` ways from
  OpenStreetMap, chains them into one loop in the direction of travel and writes
  `data/buddh_centerline.json` (166 lat/lon points). Data (c) OpenStreetMap
  contributors, ODbL. The tool takes a saved Overpass response as an argument,
  so the file can be rebuilt offline.
- `scripts/track_data.gd` (`TrackData`): lat/lon to local metres (x east,
  z = -north), centripetal Catmull-Rom, light smoothing, resample to ~6 m nodes
  (the original's `DS`). Gives per-node position, yaw and curvature
  (positive = left). 854 nodes, 5120 m, tightest corner about 15 m radius.
- `scripts/circuit_world.gd` (`CircuitWorld`): the world interface
  (`ROAD_HALF = 6.6`, `project_onto_road`, `get_nearby_colliders`). Projection
  searches +/-16 nodes around the hint (wrapping the loop), falls back to every
  node after a teleport, then refines on the two touching segments.
  `RoadProjection` gained an `s` field (arc length) for lap timing and the map.
- `scripts/circuit_visuals.gd` (`CircuitVisuals`) plus `shaders/circuit_road.gdshader`
  and `circuit_ground.gdshader`: asphalt ribbon with edge lines and a chequered
  start line, red/white kerbs on corners tighter than 260 m, gravel run-off to
  9 m, red/white barrier walls at 11 m, a start gantry and a grass ground plane
  that follows the car.
- `scripts/lap_timer.gd` (`LapTimer`) and HUD additions: lap, current, last and
  best time, and a north-up minimap with the start line and the car.
- The start/finish line is 400 m before Turn 1 (`LINE_BEFORE_TURN1`); the car
  starts 12 m behind it on the grid. Key R returns to the grid.

How the physics sees the track: no rails (`has_*_rail = false`), so the physics
clamps the car at `ROAD_HALF + 3.4 = 10.0 m` and the visible wall sits at 11 m.
`vehicle_physics.gd` is untouched.

Not done / known gaps:

- **Flat ground.** OSM has no elevation. The real circuit has gentle relief
  (a few metres); add a height profile to `data/` and feed `ground_y`, `up`
  and `lat_slope` from it.
- (Stage 1 note, now outdated: grandstands, trees and a pit lane were added later.)
  `get_nearby_colliders` returns an empty list.
- Autopilot ("Zen Cruise", key P) is not ported. `tests/circuit_test.gd` has a
  small look-ahead driver that could be the starting point.
- Track width is the original's 13.2 m (`ROAD_HALF = 6.6`); the real circuit
  is about 15 m.
- `data/*.json` is not a Godot resource: add it to the export include filter
  in stage 6.

Verified: `godot --headless --path . --script res://tests/circuit_test.gd`
(lap length, clearance between distant sections, projection round-trips, lap
timing, and a full timed lap by a look-ahead driver with no collisions).

### Stage 4 (partly done): engine audio

Done so far: the procedural engine sound, ported from `EngineAudioSystem`
(original ~2668-3550). Skid marks and particles (and wiring the `flame` signal to
visible exhaust flames) are still to do.

- `scripts/engine_synth.gd` (`EngineSynth`) holds the whole model and the DSP, with
  no audio-device code: `update(physics, dt)` turns vehicle state into target
  parameters (call it every frame, from the game thread) and `render_block()`
  returns the next 128 mono samples (from the audio thread). It is built from the
  same graph as the Web Audio original: 4 harmonic oscillators (A, detuned B, sub,
  intake) plus a pulse-AM noise "rasp", a tanh waveshaper, a load low-pass, 3
  formant peaks, DC high-pass, cabin low-pass, compressor, bass/treble shelves;
  plus turbo whistle, gear whine, tyre squeal, rumble strip/gravel and wind; and
  one-shot voices for exhaust pops, shift clunk, blow-off valve (hiss and flutter),
  collision and the starter motor. Parameters glide like `setTargetAtTime`.
- `scripts/biquad.gd` uses the Web Audio biquad formulas (for lowpass/highpass the
  `q` is in dB, as there).
- `scripts/engine_audio.gd` (`EngineAudio`) renders on a worker thread into an
  `AudioStreamGenerator`, keeping ~50 ms buffered. It is skipped in `--headless`.
- Per-car data is `CarSpec.audio` (the original's `audio` table, in snake_case);
  turbo cars also use the `whistle_*` and `bov_type` keys of `CarSpec.turbo`. Only the
  GT3 RS exists so far, so everything turbo/BOV-related is implemented and unit
  tested through the synth but not yet heard on a real car.
- Hooks: `VehiclePhysics` signals `shift_bang`, `exhaust_pop`, `collision` call the
  synth's `trigger_*`; the camera mode sets `cabin_mode` (Cockpit muffles); V cycles
  the exhaust preset, N mutes. `EngineSynth.flame` is emitted for pops that should
  flash (limiter bounce, lift-off crackle) and is not connected to anything yet.
- Cost: about 10% of one core (`audio_test.gd` prints it).

How it was checked against the original: `tests/reference/render_original_audio.mjs`
extracts `EngineAudioSystem` from `car.html` and renders it offline with the
`node-web-audio-api` package (not a project dependency; see the script header);
`render_port_audio.gd` renders the port for the same 8 steady states (idle, 3000,
6000, 9000 rpm, coasting, tyre squeal, gravel, wind) and `compare_audio.mjs` prints
third-octave band levels side by side. With the mix stage off, the spectra match in
shape and sit 3-4 dB under the original everywhere. `audio_test.gd` also asserts that
the port is within 6 dB of the original's RMS.

Differences from the original, on purpose or not:

- **Mix stage** (`mix_stage`, `PRE_TRIM`, `LOUDNESS_IDLE`, `EVENT_BOOST` in the synth):
  the original is very hot (its output peaks near 2.0, i.e. it clips, and idle is as
  loud as full throttle). The port trims every layer before the compressor, makes
  idle about 8 dB quieter than flat out, boosts one-shot events by 6 dB and uses a
  tanh soft limiter. Set `mix_stage = false` to get the original levels. These
  numbers were tuned by measurement, not by ear: adjust them to taste.
- The waveshaper is not 4x oversampled (cheap, fine for the GT3 RS's low drive; a
  high-drive car such as the default 25 may alias, so add oversampling when porting one).
- The compressor is a soft-knee feed-forward one with the original's threshold, knee,
  ratio, attack, release and Chromium's make-up gain; no look-ahead.
- Noise layers read the same 3 s pink-ish buffer but from different start points.

### Stage 3: time of day, biomes, ocean

- `TIME_PRESETS` (golden, noon, dusk, night): sun elevation/azimuth/colour/
  intensity, hemisphere light, sky gradient (top/mid/horizon), fog colour +
  density, stars, exposure, headlights auto. Map to `WorldEnvironment`
  (`ProceduralSkyMaterial` or a custom sky shader that matches the original's
  top/mid/horizon/sun-disc/stars), `DirectionalLight3D`, fog. `applyTimePreset`
  at ~5695 has the sun-direction maths already used in `main.gd`.
- `BIOMES` (Alpine Pass, Pacific Coast, Red Canyon, Autumn Touge): base
  elevation, hill/cliff amplitude, curve scale, ground/rock/peak/shoulder
  colours, tree type + density + colours, ocean flag, dust colour.
  `setBiome` rebuilds the world.
- Foliage: `createTieredPineGeometry`, `createClusterMapleGeometry`,
  `createCypressGeometry`, `createSculptedBoulderGeometry`, desert plants,
  merged via `mergeBufferGeometries` (use `SurfaceTool` / `ArrayMesh.add_surface`).
- Ocean (`buildOcean`, Pacific Coast): animated water plane/shader.
- Environment-map reflections for the car (`rebuildEnvMap`): Godot's sky
  reflections cover this; make sure the car looks right.
- Headlights switch on at night / key L.
- Atmosphere updates each frame (`updateAtmosphere`): dust/haze following the car.

Acceptance: 4 biomes x 4 times of day all selectable at runtime, switching
keeps the car in place and does not leak nodes or memory.

### Stage 4 remaining: skid marks, particles

- **Engine audio**: done, see "Stage 4 (partly done)" above. Still open here: the
  cold-start sequence on car swap and the rest of the cars' `audio` tables (stage 5).
- **Skid marks** (`SkidMarkSystem`, 7533): rubber ribbons that hug the road,
  appended while `tire_slip` is high. Ribbon meshes in a ring buffer.
- **Particles** (`ParticleSystem`, 7667): drift smoke, off-road dust (biome
  dust colour), exhaust backfire flames (`flame` signal), impact sparks
  (`impact` signal). `GPUParticles3D` or a `MultiMesh` pool.
- Camera shake from collisions is already wired in `main.gd`.
- Speed lines overlay at high speed (original ~9218): a `CanvasLayer` effect.

Acceptance: skid marks sit on
the road surface (also on slopes); no particle spam at idle.

### Stage 5: HUD, menus, all cars, car bodies

- Port the remaining **11 cars** in `CAR_SPECS` into `CarDatabase`:
  `v8muscle` GT350R, `lfa_v10`, `r34gtr`, `f40lm`, `f1_apex`, `quattro_s1`,
  `valkyrie_amr`, `chiron_w16`, `boxer_v4` (Impreza 22B), `lambo_svj`,
  `huracan_sto`. Several have `turbo` dictionaries (`spool_rate, max_psi,
  boost_torque_mult`) and different `drive_type` (RWD/AWD). Include
  `exhaust_pos` and the `audio` table in `CarSpec`.
- **Car bodies**: port `buildLoftedShell` (cross-section stations lofted into a
  mesh, `R = 9` segments per section) and `CarModel` (body styles, glass, wheels
  with rims/brake discs/calipers, lights, exhaust flame meshes, steering wheel,
  cockpit). Option: use `.glb` models instead; keep the `CarModel` public
  surface (`sync_transform`, `update_visuals`, `body_group`, headlights).
- **HUD** (`HUDController`, 8061): glass panels, SVG-style speedometer arc
  (replace SVG with `_draw()` arcs or a shader), rpm arc with redline,
  gear/mode readouts, boost gauge, G-meter, drift banner, corner radar,
  brake-rotor glow, top-bar buttons (drawer, camera, transmission, exhaust
  valve, TC, autopilot, reverse), drawer with car/biome/time pickers, lights,
  reset, hide HUD, 0-100 / milestone tracker, toasts.
- **Splash/ignition screen** and **onboarding/garage view**: orbit camera,
  car spec card, speed-preset buttons (0.75 / 1.0 / 1.22 -> `speed_mult`),
  sound preview, Start button. `isSplash` state in the loop.
- `swapCar`, `swapBiome`, `swapTime` flows from `main.gd` (~8997-9060).
- Fonts: Inter + JetBrains Mono (import TTFs into the project).

Acceptance: pick any of 12 cars at runtime; each behaves like the JS (use
`compare_physics.js` with that car's spec, adapting the spec block).

### Stage 6: polish

On-screen touch controls (`touch-controls`), pause/settings (graphics,
volume, units), key remapping, gamepad rumble, performance pass (LOD,
chunk budget, shadow settings), Linux/Windows/Web export presets, an icon and
splash, README screenshots.

## 7. Testing and verification

```sh
# 1. Script/parse errors (fast). Must print only the engine banner.
godot --headless --path . --quit-after 120

# 2. Physics regression: compare both outputs by eye (within one 1/120 s tick)
node tests/reference/compare_physics.js
godot --headless --path . --script res://tests/physics_smoke.gd

# 3. Visual check: saves a PNG after ~4 s at full throttle (needs a display/GPU)
godot --path . -- --shot=/tmp/shot.png --cam=0     # cam: 0 Chase .. 7 Orbit
```

When physics or a car spec changes, extend `compare_physics.js` /
`physics_smoke.gd` and confirm both still agree. For other systems, compare
against the web game side by side (open `reference/car.html` in a browser).

Tips that bit us:
- Typed GDScript: `var x := a and b` fails to infer; declare `: bool` explicitly.
- Stray keyboard input reaching a running test window steers the car; don't
  trust one weird run, rerun it.
- Fog also tints the sky; `env.fog_sky_affect = 0.2` keeps the sky colour.
- Godot's `Camera3D.fov` is vertical; the same as Three.js.

## 8. Decisions already made

- Language: **GDScript** (no C#).
- Procedural look: **no external art assets** at first (cars and world are
  generated from code like the original). Real `.glb` cars are an optional
  stage-5 upgrade.
- Renderer: Forward+. A compatibility/web renderer pass belongs in stage 6.
- Physics stays custom; Godot's `RigidBody3D`/`VehicleBody3D` are deliberately
  not used.
