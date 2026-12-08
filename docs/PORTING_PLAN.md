# Apex Roads: porting plan and handoff

Self-contained brief for anyone (human or AI) continuing this port. Read this
first, then `AGENTS.md` for working rules.

## 1. What we are doing

Port **APEX ROADS**, a single-file browser game (`reference/car.html`, ~9,400
lines, Three.js 0.174 + Web Audio), to **Godot 4** (developed on 4.7.2,
Forward+, GDScript). It's a 3D driving simulator: 12 real-spec cars, 4 biomes,
4 times of day, an endless procedurally generated winding road, a custom
(non-rigid-body) vehicle physics model, synthesized engine sound and a
glass-style HUD.

Goal: **faithful port**: same feel, same numbers, same look. Not a redesign.
When unsure how something should behave, read the original and match it.

Work is split into 6 stages. Each stage must end in a runnable, committed game.

| Stage | Scope | Status |
|---|---|---|
| 1 | One car on a flat road: physics, camera, input, minimal HUD | **Done** |
| 2 | Endless procedural road + terrain (one biome), autopilot | Todo |
| 3 | Time-of-day presets, the other 3 biomes, ocean, foliage | Todo |
| 4 | Engine audio synthesis, skid marks, particles | Todo |
| 5 | Full HUD, splash/garage menus, all 12 cars, real car bodies | Todo |
| 6 | Polish: touch controls, pause, settings, export builds | Todo |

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
  flat_road.gd             stage-1 test track, implements the "world interface"
  road_projection.gd       RoadProjection: what a road reports about a position
  camera_controller.gd     Chase / Cockpit / Hood / Bumper / Orbit
  input_manager.gd         keyboard + gamepad, actions registered in code
  hud.gd                   minimal HUD
shaders/road_ground.gdshader   asphalt/markings/shoulder/grass from WORLD position
tests/
  physics_smoke.gd         headless Godot physics check
  reference/compare_physics.js   runs the ORIGINAL JS physics for comparison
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

`FlatRoad` (stage 1) and the stage-2 endless road implement the same interface,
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

### Stage 2: endless road and terrain (one biome: Alpine Pass)

Port `EndlessWorld` (original ~5445-6635) minus sky/ocean/atmosphere (stage 3):

1. **Road node generation**: `ensureNodesUpTo`, `computeYawAtS`,
   `computeElevationAtS`. Nodes every `DS = 6.0` m. Each node:
   `index, s, pos, yaw, curvature, bank, slope, tangent, right, macroRight, up,
   hasLeftRail, hasRightRail`. Use a small `RoadNode` RefCounted class.
   Generation is deterministic (seeded noise); port `hash2 / noise2D / fbm2D` exactly.
2. **Terrain/road mesh chunks**: `sampleTerrainPoint`, `buildChunk`. A chunk is
   `CHUNK_NODES = 12` nodes; keep `AHEAD_CHUNKS = 18` ahead and
   `BEHIND_CHUNKS = 4` behind (`updateChunks`, `disposeChunk`). Build with
   `ArrayMesh`/`SurfaceTool` (road ribbon, shoulders, terrain skirt, cliffs, rails).
   Vertex colours encode grass/rock/peak blending. Use a shader or vertex-colour
   material. Trees via `MultiMeshInstance3D`.
3. **Collider lists** per chunk, and `get_nearby_colliders(node_idx)` which
   returns chunks `centre-1 .. centre+1` (see original ~6436).
4. **`project_onto_road`** (original ~6510): nearest node search with hint
   index, lateral offset, ground height, up/right/tangent, curvature,
   `lat_slope`, rails. Must be **fast** (called 2-3 times per physics step at
   120 Hz). Return a fresh `RoadProjection` or reuse an instance; either is fine.
5. **Swap `FlatRoad` for `EndlessWorld`** in `main.gd`; keep `ROAD_HALF = 6.6`.
   Add `placeCarOnRoad(nodeIdx = 6)` equivalent for reset and start.
6. **Autopilot ("Zen Cruise", key P)**: port the block inside the original
   `step()` marked `ZEN CRUISE AUTOPILOT` (look-ahead nodes, desired yaw, target
   speed from curvature, normal/aggressive modes). Add `auto_pilot` and
   `auto_pilot_mode` to `vehicle_physics.gd`. Re-add the commented hook (search
   `Zen Cruise` in `vehicle_physics.gd`).
7. Road surface texture: port `createRoadTexture` / `createRoadRoughnessTexture`
   (or extend the existing world-space shader) plus the chevron sign texture.

Acceptance: drive 10+ km without a visible seam, pop-in gap or hitch; the car
follows the road height and banking; rails and cliffs stop the car; boulders
and trees collide; autopilot completes a lap of ~5 km without leaving the road;
`compare_physics.js` numbers still match on a flat stretch.

Gotchas: float precision far from origin (original recentres nothing, 10 km is
fine in float32 but watch the shader's `mod(z, 12)`); chunk building cost per
frame (spread over frames or use a `WorkerThreadPool`); `ArrayMesh` winding is
clockwise-front in Godot.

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

### Stage 4: audio, skid marks, particles

- **Engine audio** (`EngineAudioSystem`, original 2668-3552): additive
  synthesis driven by rpm, throttle, load, gear. Per-car `audio` tables
  (`primaryHarmonics, subHarmonics, intakeHarmonics, detuneCents, formants,
  driveAmount, camLope, whineGain, popChance, popIntensity, raspyNoise`...).
  In Godot use `AudioStreamGenerator` + `AudioStreamGeneratorPlayback`, filling
  buffers from a GDScript/`Callable` DSP loop, or pre-render harmonic loops and
  crossfade by rpm if CPU is a problem. Needs: idle/rev, limiter cut, turbo
  whistle/blow-off, exhaust pops and shift bangs, valve (key V) open/closed,
  collision sounds, cold-start sequence, tyre squeal, wind. Connect to the
  physics signals listed in §3.
- **Skid marks** (`SkidMarkSystem`, 7533): rubber ribbons that hug the road,
  appended while `tire_slip` is high. Ribbon meshes in a ring buffer.
- **Particles** (`ParticleSystem`, 7667): drift smoke, off-road dust (biome
  dust colour), exhaust backfire flames (`flame` signal), impact sparks
  (`impact` signal). `GPUParticles3D` or a `MultiMesh` pool.
- Camera shake from collisions is already wired in `main.gd`.
- Speed lines overlay at high speed (original ~9218): a `CanvasLayer` effect.

Acceptance: sound follows rpm without clicks, no CPU spikes; skid marks sit on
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
godot --path . -- --shot=/tmp/shot.png --cam=0     # cam: 0 Chase .. 4 Orbit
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
