# Apex Roads (Godot)

A Godot 4 port of **APEX ROADS**, a browser (Three.js) ICE driving simulator.
The goal is a faithful port of the original `car.html`: same cars, same physics
feel, same endless roads, built stage by stage. (Two deliberate changes: the road is the real Buddh circuit, and the car is an invented open-wheel racer, the AR-26. See `docs/OPEN_WHEEL_NOTES.md`.)

Developed against **Godot 4.7.2** (Forward+). Any 4.4+ build should work.

## Run

New here? See [`docs/GETTING_STARTED.md`](docs/GETTING_STARTED.md) for install, run, test and troubleshooting.

Open the folder in Godot and press **F5**, or:

```sh
godot --path .
```

The game opens on the **welcome screen**. First choose what to drive: **OPEN-WHEEL** (four cars) or **GT CARS** (three road-going
race cars with downloaded 3D bodies); the choice picks the cars, the records and the car key. Then RACE, FREE PRACTICE, GARAGE, OPTIONS, CONTROLS, QUIT (with
your driver card, records and the circuit map over the orbiting car). RACE and FREE PRACTICE open the
**garage and session setup**: driver name, race number and helmet colour, the car (cards with stat
bars: AR-26 / AR-23 / AR-10 / AR-04, opened from a CHANGE CAR screen), the circuit (CHANGE CIRCUIT opens a screen with every circuit), CAR SETUP (wings, brake bias, gearing), session type and race length (1, 3, 5 or 10 laps), tyres, time of day, gearbox and
driver aids (the car, tyres and sky change live in the middle), then **START RACE** (or Enter). The
warm-up, five red lights and lights out run by themselves. **Esc** pauses (resume, restart, change
setup, graphics, sound, retire, main menu, quit). Your choices and records are remembered in
`user://settings.cfg`.

### Race rules

A race is a fixed number of laps from a standing start, against the clock (no other cars yet):

* **Track limits:** all four tyres beyond the white line deletes the lap and gives a warning; the third
  warning is a +5 s penalty.
* **Damage:** a collapsed corner (suspension) or a wrecked car retires you (**DNF**); stopped on the track for
  20 s also retires you. Critical damage is flagged so you can pit instead.
* **Pit lane:** a real pit lane runs beside the main straight on the left: an entry road leaves the track
  about 230 m before the line, a pit wall separates the lane from the track, the garages stand along it and
  an exit road rejoins after the line. The limit is **80 km/h** from entry to exit (the pit limiter, **L**,
  switches on by itself); speeding is a **+5 s** penalty once per visit. The white-line rule does not apply there.
* **Serving penalties:** time penalties are served in the pit box: the car stands still for the penalty seconds before the crew
  work. A penalty you have not served by the flag is added to your race time.
* **Pit stop:** stop in the blue pit box in front of your garage and press **1 / 2 / 3** (soft /
  medium / hard) or **P** (next set). Tyres take 2.4 s, repairs about 10 s per 100 % damage.
* **Three circuits:** pick the circuit with CHANGE CIRCUIT (title screen beside the map, or the setup screen): Buddh (medium), Spielberg (easy: a short lap with few corners and long
  straights, a good place to learn) or the **Endless Highway**, a free-drive-only road: 33 km of gentle bends through the forest with no barriers or pit lane,
  which loops back on itself so it never ends (no race there, only free practice). Records are kept per circuit and per class.
* **GT class:** AG-3 (flat-six, rear-engined, the most grip), AG-2 (twin-turbo V6, all-wheel drive) and AG-5 (front-engined V8 with lots of torque and little grip). Invented cars
  with the same circuit rules (walls, pit lane, tyres, penalties) and the car setup screen as the open-wheel cars. Their bodies are free CC0 models by Quaternius
  (credits in `assets/cars/CREDITS.md`).
* **Free practice options:** car damage, penalties and tyre wear can each be switched off (setup screen).
* **Tyre rule:** in races of 3+ laps use two different compounds or take +20 s.
* **Chequered flag:** after the last lap you get the classification (total time = race time + penalties,
  best lap, penalties, tyres, top speed) and your personal-best records are updated.

Free practice has no lap limit or retirement; laps still count and are deleted for leaving the track.
`docs/OPEN_WHEEL_NOTES.md` has the details.

## Controls

| Key | Action |
|---|---|
| W / ↑ | Throttle |
| S / ↓ | Brake / reverse |
| A D / ← → | Steer |
| Space | Handbrake |
| E / Q (Ctrl) | Shift up / down (switches to manual) |
| F | Neutral rev |
| Shift | AR-26: overtake mode. AR-23 and AR-10: hold for the flap on a straight (AR-04 has none) |
| M | Manual / automatic gearbox (shown as AUTO / MANUAL) |
| T | Driver aids: OFF / SPORT / ON (traction control; on the open-wheel cars also the brake assist that stops lock-ups) |
| B | Parking brake |
| C | Cycle camera (Chase, T-Cam, T-Cam Rear, Helmet, Halo, Nose, Shoulder, Orbit; Helmet, Halo and Shoulder use the close cabin sound) |
| Esc | Pause menu (Resume / Restart / Change setup / Graphics / Sound / Retire / Main menu / Quit game) |
| K | Switch car inside the chosen class: AR-26 / AR-23 / AR-10 / AR-04, or AG-3 / AG-2 / AG-5 (puts it on the grid; only when stopped) |
| L | Pit limiter (80 km/h; automatic in the pit lane) |
| P, 1 2 3 | Pit stop in the pit box (in free practice anywhere you are stopped): next set / soft / medium / hard; new tyres and the car repaired |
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
| `scripts/vehicle_physics.gd` | Bicycle-model physics, engine, gearbox, turbo, collisions (rigid wall impacts and damage for the open-wheel cars) | `VehiclePhysics` |
| `scripts/car_spec.gd`, `car_database.gd` | Car data | `CAR_SPECS` |
| `scripts/circuit_world.gd`, `circuit_visuals.gd`, `track_data.gd`, `circuit_catalog.gd` | Stage 2: the circuits (Buddh, Spielberg) as a closed loop of 6 m road nodes, with the world interface the physics uses | `EndlessWorld` (replaced by a real circuit) |
| `scripts/lap_timer.gd` | Lap, last and best time, sector times, delta to the best lap, deleted laps | n/a |
| `scripts/race_rules.gd`, `pit_box.gd`, `pit_lane.gd` | Race control: track limits, penalties, damage retirement, pit stops and the pit-lane speed limit, tyre rule, chequered flag; the painted pit box; the pit-lane geometry shared by physics, visuals and rules | n/a |
| `scripts/hud.gd`, `ui_style.gd`, `track_map.gd` | The HUD (driver plate, lap panel, car status, rev arc, race-control messages) and the shared UI style | n/a |
| `scripts/game_menus.gd`, `game_settings.gd` | Welcome, garage / setup, options, controls, pause and results screens; saved choices and records | n/a |
| `scripts/engine_synth.gd`, `biquad.gd` | Procedural engine sound: oscillators, waveshaper, filters, tyres, wind, pops, collisions. No audio files. | `EngineAudioSystem` |
| `scripts/engine_audio.gd` | Runs the synth on a thread and feeds the speakers | `EngineAudioSystem` (Web Audio part) |
| `scripts/flat_road.gd` | Stage 1 straight test track (kept for the physics smoke test) | n/a |
| `data/buddh_centerline.json`, `data/spielberg_centerline.json`, `tools/fetch_buddh.js`, `tools/fetch_spielberg.js` | Circuit centre lines from OpenStreetMap and the scripts that build them | n/a |
| `data/open_road_centerline.json`, `tools/make_open_road.js` | The Endless Highway: a generated 33 km loop with gentle bends (not a real place) | n/a |
| `scripts/road_projection.gd` | What the road tells the physics about the car's position | `projectOntoRoad` result |
| `scripts/camera_controller.gd` | 8 camera views | `CameraController` |
| `scripts/graphics_quality.gd` | LOW / MEDIUM / HIGH / ULTRA presets, AUTO | `GraphicsQuality` |
| `scripts/perf_overlay.gd` | FPS counter (F3) | `PerfOverlay` |
| `scripts/input_manager.gd` | Keyboard + gamepad | `InputManager` |
| `scripts/car_model.gd`, `open_wheel_builder.gd`, `imported_car_builder.gd` | Car body: the open-wheel cars are built in code; the GT cars are downloaded .glb models (`assets/cars`) turned into drivable cars (wheels split off, resized, painted) | `CarModel` |
| `scripts/tyre_model.gd` | Open-wheel tyres: compound, temperature window, wear, lock-ups | n/a |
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

# the open-wheel car (or `--car=gt3rs`): 0-100/200/300, top speed, braking, cornering
godot --headless --path . --script res://tests/open_wheel_smoke.gd -- --car=ar26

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

The game's cars are the AR-26 and AR-23 (2.7 s to 100 km/h, about 350 km/h), plus two older, lighter, naturally aspirated cars: the AR-10 (2010-13 rules, 2.4 L V8, 18,000 rpm) and the AR-04 (2004 rules, 3.0 L V10, 19,000 rpm, 605 kg). For the GT3 RS the port reproduces the original's numbers: 0-100 km/h in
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
