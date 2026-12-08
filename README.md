# Apex Roads (Godot)

A Godot 4 port of **APEX ROADS**, a browser (Three.js) ICE driving simulator.
The goal is a faithful port of the original `car.html`: same cars, same physics
feel, same endless roads, built stage by stage. (Two deliberate changes: the road is the real Buddh circuit, and the car is a 2026 F1 car modelled on the Red Bull RB22. See `docs/F1_NOTES.md`.)

Developed against **Godot 4.7.2** (Forward+). Any 4.4+ build should work.

## Run

New here? See [`docs/GETTING_STARTED.md`](docs/GETTING_STARTED.md) for install, run, test and troubleshooting.

Open the folder in Godot and press **F5**, or:

```sh
godot --path .
```

The game opens on the **setup screen**: type your driver name, pick the car (RB22 / RB19), tyre
compound, time of day, gearbox and driver aids (the car, tyres and sky change live behind the
panel), then press **START RACE** (or Enter). The warm-up, five red lights and lights out run by
themselves. **Esc** pauses (resume, restart, back to setup, sound, quit). Your choices are
remembered in `user://settings.cfg`.

## Controls

| Key | Action |
|---|---|
| W / ↑ | Throttle |
| S / ↓ | Brake / reverse |
| A D / ← → | Steer |
| Space | Handbrake |
| E / Q (Ctrl) | Shift up / down (switches to manual) |
| F | Neutral rev |
| Shift | RB22: overtake mode. RB19: hold for DRS on a straight |
| M | Manual / automatic gearbox (shown as AUTO / MANUAL) |
| T | Driver aids: OFF / SPORT / ON (traction control; on the F1 car also the brake assist that stops lock-ups) |
| B | Parking brake |
| C | Cycle camera (Chase, T-Cam, T-Cam Rear, Helmet, Halo, Nose, Shoulder, Orbit; Helmet, Halo and Shoulder use the close cabin sound) |
| Esc | Pause menu (Resume / Restart / Change setup / Sound / Quit game) |
| K | Switch car: RB22 / RB19 (puts it on the grid; only when stopped) |
| P | Pit stop when stopped: next compound, new tyres and the car repaired |
| Y | Time of day: Midday / Golden hour / Dusk / Night (street lamps at dusk and night) |
| N | Mute / unmute sound |
| R | Restart: back on the grid and the start sequence runs again |
| H | Hide HUD |
| F2 | Graphics quality: LOW / MEDIUM / HIGH / ULTRA (also in the setup screen and pause menu; AUTO by default) |
| F3 | Show / hide the FPS counter |

Gamepad: left stick steer, triggers gas/brake, A handbrake, bumpers shift,
Y camera, Back reset.

## Layout

| Path | What it is | Original (`car.html`) |
|---|---|---|
| `scripts/vehicle_physics.gd` | Bicycle-model physics, engine, gearbox, turbo, collisions (rigid wall impacts and damage for the F1 cars) | `VehiclePhysics` |
| `scripts/car_spec.gd`, `car_database.gd` | Car data | `CAR_SPECS` |
| `scripts/circuit_world.gd`, `circuit_visuals.gd`, `track_data.gd` | Stage 2: the Buddh International Circuit as a closed loop of 6 m road nodes, with the world interface the physics uses | `EndlessWorld` (replaced by a real circuit) |
| `scripts/lap_timer.gd` | Lap, last and best time | n/a |
| `scripts/engine_synth.gd`, `biquad.gd` | Procedural engine sound: oscillators, waveshaper, filters, tyres, wind, pops, collisions. No audio files. | `EngineAudioSystem` |
| `scripts/engine_audio.gd` | Runs the synth on a thread and feeds the speakers | `EngineAudioSystem` (Web Audio part) |
| `scripts/flat_road.gd` | Stage 1 straight test track (kept for the physics smoke test) | n/a |
| `data/buddh_centerline.json`, `tools/fetch_buddh.js` | Circuit centre line from OpenStreetMap and the script that builds it | n/a |
| `scripts/road_projection.gd` | What the road tells the physics about the car's position | `projectOntoRoad` result |
| `scripts/camera_controller.gd` | 8 camera views | `CameraController` |
| `scripts/graphics_quality.gd` | LOW / MEDIUM / HIGH / ULTRA presets, AUTO | `GraphicsQuality` |
| `scripts/perf_overlay.gd` | FPS counter (F3) | `PerfOverlay` |
| `scripts/input_manager.gd` | Keyboard + gamepad | `InputManager` |
| `scripts/car_model.gd`, `f1_car_builder.gd` | Car body: an RB22-style F1 car built in code (the GT3 keeps the placeholder body) | `CarModel` |
| `scripts/tyre_model.gd` | F1 tyres: compound, temperature window, wear, lock-ups | n/a |
| `scripts/race_start.gd` | Grid start: warm-up, five red lights, green, reaction time | n/a |
| `scripts/time_of_day.gd`, `street_lights.gd`, `shaders/apex_sky.gdshader` | Four times of day, sky, street lamps | `TIME_PRESETS` |
| `scripts/hud.gd` | HUD: name plate, lap times, minimap, G-meter, shift lights, tyres, damage diagram | `HUDController` (stage 5) |
| `scripts/game_menus.gd`, `game_settings.gd` | Setup screen (name, car, tyres, time, aids), pause menu, quit, saved choices | splash screen |
| `scripts/scenery.gd`, `shaders/surface_common.gdshaderinc`, `shaders/catch_fence.gdshader`, `assets/textures/` | Trees, catch fence, grandstands, pit complex, hills; CC0 photo textures | foliage, terrain |
| `shaders/circuit_*.gdshader` | Circuit asphalt/kerbs/gravel (from ribbon UVs) and ground | road textures |
| `shaders/road_ground.gdshader` | Flat-road asphalt and grass from world position | road textures |
| `tests/physics_smoke.gd` | Headless physics check | n/a |

The physics runs at a fixed **120 Hz** (`project.godot`), like the original.
It reports events through signals (`shift_bang`, `exhaust_pop`, `flame`,
`collision`, `impact`) that audio, particles and camera shake hook into later.

## Dev helpers

```sh
# headless physics smoke test (0-100, top speed, braking, cornering)
godot --headless --path . --script res://tests/physics_smoke.gd

# circuit geometry, projection, lap timing and a lap driven by a simple AI
godot --headless --path . --script res://tests/circuit_test.gd

# engine audio: pitch tracking, levels, events, CPU cost, versus the original's levels.
# Add `-- --out=/tmp/engine.wav` to write a short scripted drive you can listen to.
godot --headless --path . --script res://tests/audio_test.gd

# the F1 car (or `--car=gt3rs`): 0-100/200/300, top speed, braking, cornering
godot --headless --path . --script res://tests/f1_smoke.gd -- --car=rb22

# grid start procedure: warm-up, five lights, random hold, release
godot --headless --path . --script res://tests/race_start_test.gd

# tyres: grip window, heating, wear, compounds, lock-ups
godot --headless --path . --script res://tests/tyre_test.gd

# switching cars at runtime (K)
godot --headless --path . --script res://tests/car_switch_test.gd

# automatic and manual gearbox on every car
godot --headless --path . --script res://tests/gearbox_test.gd

# wall impacts: no tunnelling, damage, speed loss, sparks events
godot --headless --path . --script res://tests/collision_test.gd

# setup screen, automatic start, pause and restart
godot --headless --path . --script res://tests/menu_test.gd

# no tree, grandstand or pit building touches the track (brute-force distance check)
godot --headless --path . --script res://tests/scenery_test.gd

# the eight camera views and the graphics presets
godot --headless --path . --script res://tests/camera_quality_test.gd

# render a screenshot after ~4 s at full throttle; --cam=0..4 picks the camera
godot --path . -- --shot=/tmp/shot.png --cam=0
```

Screenshot options: `--at=<metres>` starts that far into the lap (the lap is about 5120 m; the
start line is at 4720 m), `--time=0..3` picks the time of day, `--still` parks the car,
`--oa=<radians>` fixes the orbit camera angle, `--seq` runs the start sequence and
`--frames=<n>` sets when the picture is taken.

The game's cars are the RB22 and RB19 (2.7 s to 100 km/h, about 350 km/h). For the GT3 RS the port reproduces the original's numbers: 0-100 km/h in
3.12 s, 275 km/h top speed, 4.9 s from top speed to a stop.

## Roadmap

Full stage-by-stage plan, conventions and a map of the original code: [`docs/PORTING_PLAN.md`](docs/PORTING_PLAN.md) (written so it can be handed to another developer or AI). The original game is kept in `reference/car.html`.

1. **Done:** drive one car on a flat road (physics, chase camera, input, HUD).
2. **Done:** the Buddh International Circuit (closed loop, lap timing, minimap). Still to do for it: elevation, scenery, autopilot.
3. Time-of-day presets and the other three biomes.
4. **Partly done:** synthesised engine audio (engine, turbo, tyres, wind, pops, collisions). Still to do: skid marks, particles, camera-shake hooks.
5. Full HUD, garage/menu, all 12 cars, proper car bodies.
6. Polish: touch, export builds.

## Credits

Circuit geometry: Buddh International Circuit centre line derived from
OpenStreetMap data, © OpenStreetMap contributors, available under the
[Open Database Licence](https://www.openstreetmap.org/copyright).
