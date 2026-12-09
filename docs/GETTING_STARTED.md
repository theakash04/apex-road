# Getting started

How to install, run, test and start hacking on the Godot port of Apex Roads.
For the *why* and the stage-by-stage plan, read [`PORTING_PLAN.md`](PORTING_PLAN.md).
For working rules, read [`../AGENTS.md`](../AGENTS.md).

## 1. What you need

| Tool | Version | Used for |
|---|---|---|
| [Godot](https://godotengine.org/download) (standard build, **not** .NET) | 4.4 or newer (developed on 4.7.2) | Running and editing the game |
| Node.js | any recent LTS | Only for the physics comparison test |
| Git | any | Cloning and committing |

The project uses the **Forward+** renderer, so you need a GPU/driver with
Vulkan support. There are no add-ons, plugins or asset downloads: the whole
game is GDScript plus one shader.

### Installing Godot

Pick one:

- Download the binary from godotengine.org, unzip it, and put it somewhere on
  your `PATH` as `godot`.
- Linux (Flatpak): `flatpak install flathub org.godotengine.Godot`
- macOS (Homebrew): `brew install --cask godot`
- Windows (winget): `winget install GodotEngine.GodotEngine`

Check it with `godot --version`. Every command below assumes `godot` is on your
`PATH`. If your binary has another name (for example `godot4` or
`Godot_v4.7.2-stable_linux.x86_64`), use that name instead.

## 2. Get the code

```sh
git clone <repo-url> apex-roads-godot
cd apex-roads-godot
```

## 3. Run the game

**From the editor**

1. Start Godot, click **Import**, and select `project.godot` in this folder.
2. Wait for the first import to finish. This creates the `.godot/` cache
   folder, which is git-ignored.
3. Press **F5** (Play). The main scene (`scenes/main.tscn`) is already set.

**From the command line**

```sh
godot --path .
```

The window opens at 1600x900 on the **welcome screen**. Choose RACE or FREE PRACTICE, then in the
garage type your driver name, pick a race number, helmet colour and the class (OPEN-WHEEL or GT CARS, chosen on the welcome screen), the car (AR-26, AR-23, AR-10 or AR-04; AG-3, AG-2 or AG-5), the circuit (the Endless Highway is free drive only) and the car setup, the
race length, tyre compound, time of day, gearbox and driver aids, and press **START RACE**
(or Enter). The race begins by itself: warm-up blips, five red lights, lights out. **Esc**
pauses the game (resume, restart, change setup, sound, quit); the Quit buttons close the
application. Drive over the
chequered line to start lap 1; the HUD shows lap, last and best times, a minimap, a G-meter and
shift lights. See [`OPEN_WHEEL_NOTES.md`](OPEN_WHEEL_NOTES.md) for the car and the rules.

### Controls

| Key | Action |
|---|---|
| W / Up | Throttle |
| S / Down | Brake / reverse |
| A D / Left Right | Steer |
| Space | Handbrake |
| E / Q (or Ctrl) | Shift up / down (switches to manual) |
| F | Neutral rev |
| Shift | AR-26: overtake mode. AR-23 and AR-10: hold for the flap on a straight (AR-04 has none) |
| M | Manual / automatic gearbox (the HUD shows AUTO or MANUAL) |
| T | Driver aids: OFF / SPORT / ON (traction control; on the open-wheel cars also the brake assist that stops lock-ups) |
| B | Parking brake |
| C | Cycle camera (Chase, T-Cam, T-Cam Rear, Helmet, Halo, Nose, Shoulder, Orbit; Helmet, Halo and Shoulder use the close cabin sound) |
| F2 | Cycle graphics quality (LOW, MEDIUM, HIGH, ULTRA) |
| F3 | Show / hide the FPS counter |
| Esc | Pause menu (resume, restart, change setup, sound, quit game) |
| K | Switch car inside the chosen class (only when stopped) |
| P | Pit stop when stopped: next compound, new tyres, car repaired |
| L | Pit limiter (80 km/h). It also switches on by itself at the pit entry and off at the exit |
| Y | Time of day: Midday / Golden hour / Dusk / Night |
| N | Mute / unmute sound |
| R | Restart the race from the grid |
| H | Hide HUD |

Gamepad: left stick steers, right/left trigger is gas/brake, A is handbrake,
bumpers shift, Y cycles the camera, Back resets.

## 4. Verify your setup

Run these checks. They are also the checks to run before every commit
(see `AGENTS.md`).

```sh
# 1. The project loads and runs 120 frames with no script errors.
godot --headless --path . --quit-after 120

# 2. Physics: GT3 RS 0-100, top speed, braking, cornering (the original's numbers).
godot --headless --path . --script res://tests/physics_smoke.gd

# 3. The same test against the ORIGINAL JavaScript physics.
node tests/reference/compare_physics.js

# 4. Circuit: geometry, road projection, lap timing and a full lap by a simple AI driver.
godot --headless --path . --script res://tests/circuit_test.gd

# 5. Engine audio: pitch tracking, levels, events and CPU cost (no sound device needed).
#    Add `-- --car=ar26` to test the open-wheel sound profile.
godot --headless --path . --script res://tests/audio_test.gd

# 6. The open-wheel car numbers, the start procedure, and both gearbox modes.
godot --headless --path . --script res://tests/open_wheel_smoke.gd -- --car=ar26
godot --headless --path . --script res://tests/race_start_test.gd
godot --headless --path . --script res://tests/gearbox_test.gd
godot --headless --path . --script res://tests/tyre_test.gd
godot --headless --path . --script res://tests/collision_test.gd
godot --headless --path . --script res://tests/menu_test.gd
godot --headless --path . --script res://tests/scenery_test.gd
godot --headless --path . --script res://tests/camera_quality_test.gd
godot --headless --path . --script res://tests/race_rules_test.gd   # track limits, penalties, DNF, pit stop, tyre rule
godot --headless --path . --script res://tests/pit_lane_test.gd     # pit wall and garages, paved lane, a pass entry -> box -> exit
godot --headless --path . --script res://tests/race_flow_test.gd    # a whole race through Main, results, restart
godot --headless --path . --script res://tests/wall_fuzz_test.gd    # random approaches to the walls and pit wall: nothing ends inside a barrier
godot --headless --path . --script res://tests/circuit_select_test.gd # circuit catalog, records per circuit, setup-screen selector
```

Check 5 can also write a short scripted drive (start, idle, three pulls with
upshifts, lift-off crackle, tyre squeal, gravel, a wall hit) so you can hear the
engine without driving: add `-- --out=/tmp/engine.wav`.

Checks 2 and 3 print the same set of numbers (the layout of the lines differs
slightly) and should agree. Checks 4 and 5 end with `RESULT: PASS`. A healthy run
shows 0-100 km/h in about 3.12 s, a top speed near 275 km/h, and about 4.9 s
from top speed to a stop.

The first time you run a command on a fresh clone, Godot may import the
project and print some import messages. That is normal. If a command seems to
do nothing, run `godot --headless --path . --import` once, then retry.

### Take a screenshot

```sh
godot --path . -- --shot=/tmp/shot.png --cam=0
```

This holds full throttle, saves a PNG after about 4 s and exits. Add
`--at=<metres>` to start that far into the lap (the lap is about 5120 m, the start
line is at 4720 m) so you can look at a corner or the kerbs. `--cam=0..7`
picks the camera (Chase, T-Cam, T-Cam Rear, Helmet, Halo, Nose, Shoulder, Orbit), `--quality=0..3` the graphics preset, `--time=0..3` the time of day,
`--menu` shows the welcome screen (`--screen=setup|options|controls|results|dnf` another menu screen, `--menu --pause` the pause menu), `--seq` runs the start sequence (with `--frames=470` you get the lights). The arguments after
the lone `--` go to the game, not to Godot. Use this to check visual changes.

To "play" without a keyboard, `--bot` hands the car to a scripted driver (`auto_driver.gd`);
`--botshots=<dir> --botevery=<seconds> --botcount=<n>` saves a screenshot every few seconds of its lap.

### If the game is slow

Press **F2** (or use GRAPHICS in the setup screen / pause menu) to step down to LOW or MEDIUM; the
3D picture is drawn at a lower resolution and upscaled, so the HUD stays sharp. **F3** shows the FPS.
AUTO already picks LOW or MEDIUM on an integrated GPU such as Intel UHD. To measure:
`godot --path . -- --perflog=8 --quality=0` prints average fps and the 1 % low.

## 5. Find your way around

```
project.godot        120 Hz physics tick, main scene, MSAA
scenes/main.tscn     a single Node3D running scripts/main.gd
scripts/main.gd      builds everything in code: environment, road, car, camera, HUD, game loop
scripts/             physics, car data, circuit, camera, input, HUD, engine audio (see README.md for the table)
shaders/             circuit road/ground shaders (plus the older flat-road one)
data/                buddh_centerline.json: the circuit centre line (OpenStreetMap, ODbL)
tools/               fetch_buddh.js rebuilds that file (needs network, or a saved Overpass response)
tests/               physics_smoke.gd, circuit_test.gd, plus reference/compare_physics.js
reference/car.html   the original game; source of truth for behaviour
docs/                this guide and the porting plan
```

Most of the game is created by `main.gd` at start-up rather than placed in the
scene editor. If you look for nodes in `main.tscn` you will find only the root.

Where to start reading:

1. `scripts/main.gd`: wiring and the game loop.
2. `scripts/vehicle_physics.gd`: the physics (a port of the JS `VehiclePhysics`).
3. `docs/PORTING_PLAN.md` sections 3 and 4: the conventions and the road/physics contract.

## 6. Making a change

The port is **faithful**. When behaviour is unclear, open `reference/car.html`
and match it rather than redesigning.

Conventions that must hold (details in `PORTING_PLAN.md` section 3):

- Y up, car faces **-Z**. Positive yaw and steer mean turning **left**.
- Physics runs at a fixed **120 Hz**. Rendering syncs from the latest physics
  state in `_process`.
- No Godot physics bodies for the car. The physics emits signals
  (`shift_bang`, `exhaust_pop`, `flame`, `collision`, `impact`) that audio,
  particles and camera shake will connect to later.
- Typed GDScript. Add explicit types where inference fails.

Workflow:

1. Work on one stage at a time (the stage table is in `PORTING_PLAN.md`).
2. Run the three checks in section 4. For physics changes, make sure the Godot
   and Node outputs still agree. For visual changes, take a screenshot and look
   at it.
3. Commit, including the `.uid` files Godot generates next to new scripts.
   Never commit `.godot/`.
4. When a stage completes, update the stage table in `PORTING_PLAN.md`.

## 7. Troubleshooting

| Symptom | Fix |
|---|---|
| `godot: command not found` | Put the binary on your `PATH`, or call it by its full path. |
| Window is black or the game fails to start with a Vulkan error | Update your GPU driver. The project needs the Forward+ renderer. As a quick test you can try `godot --path . --rendering-driver opengl3`, but expect visual differences. |
| Parse errors about missing `CarDatabase`, `VehiclePhysics` and similar | The class cache is stale. Run `godot --headless --path . --import`, or open the project once in the editor. |
| No sound | Press N (it may be muted). The sound is generated live and needs a working audio output; it is skipped in `--headless` runs. If it crackles, the machine is struggling: the synth uses about 10% of one core. |
| Keys do nothing | Click the game window to focus it. Actions are registered in code in `input_manager.gd`, so they will not show in Project Settings, Input Map. |
| `--shot` saves nothing | Pass the arguments after a bare `--` and give a writable path. |
| Smoke test and Node output differ | You changed physics behaviour. Compare the two outputs line by line, then check the change against `reference/car.html`. |
| Strange behaviour after switching Godot versions | Delete the `.godot/` folder and reopen the project. It is only a cache. |

## 8. Where the project is heading

Stages 1 (flat road) and 2 (Buddh International Circuit) are done, plus an open-wheel car, a race start,
four times of day and street lamps. Circuit follow-ups: elevation, scenery (trees,
grandstands), autopilot. Then the garage and the other cars. The full roadmap is in
[`PORTING_PLAN.md`](PORTING_PLAN.md).
