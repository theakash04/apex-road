# Open-wheel notes: the AR-26 and AR-23, the rules and how the game models them

Two cars are drivable, switched with **K**: the **Apex AR-26** (the default; an invented car in the
style of the 2026 open-wheel rules, with active aero) and the **Apex AR-23** (in the style of the
2022-25 ground-effect era, with a drag-reduction flap). Both are made up for this game: they are
not copies of any real team's car, and no team names, sponsor names, logos or numbers appear in
the game. This page records which real-world rules the game borrows from, what it simplifies, and
where each number lives. The GT3 RS from the original game is still in `CarDatabase` (tests use
it) but you can no longer pick it in the game.

> **Naming rule for this project:** do not put real series, team, sponsor, tyre-maker or driver
> names (or their logos and liveries) in the game, the menus or the code. Use generic words:
> "open-wheel", "race control", "chequered flag". The circuit is the real Buddh circuit layout
> (OpenStreetMap data, see README for the licence).

## 1. Rules the game borrows

| Topic | Fact the game is based on |
|---|---|
| Minimum weight | AR-26: 768 kg with the driver (2026-style rules cut about 30 kg) |
| Size | Smaller, more agile cars: 3.4 m wheelbase, 1.9 m width, narrower tyres (front about 280 mm, rear 375 mm on 18-inch wheels, about 705 mm overall) |
| Active aero | Movable front and rear wings. "X mode" (low drag, straights) and "Z mode" (high downforce, corners). About 30 % less downforce and much less drag than the older cars |
| Overtake mode | An electrical power boost for the chasing car (the Shift key) |
| Power unit | 1.6 L V6 turbo hybrid, 15,000 rpm, about 1,000 hp, roughly half of it electric |
| Start procedure | Five red lights come on one per second. After a random delay of 0.2 to 3.0 s they all go out. Moving before that is a jump start (a time penalty) |
| Track limits | A lap is not valid if the car has all four wheels beyond the white line; repeat offenders get warnings and then a time penalty |
| Retirement | A car too damaged or stopped on the track retires from the race (DNF) |
| Tyre rule | In a dry race the driver has to use two different compounds (the game applies it from 3 laps) |

Things not confirmed from a source and not relied on: the exact wheelbase and power split of
any real car, and the exact size of each penalty (series differ, so the game uses 5 s).

### AR-23 (2022-25 style, ground effect)

* 1.6 L V6 turbo hybrid limited to 15,000 rpm, 798 kg, wider tyres (about 305 mm front and 405 mm rear).
* Ground-effect floor with Venturi tunnels, a drag-reduction rear flap, no active front wing.
* The game uses about 1,000 hp; sources quote 900 to 1,080 hp.

How it differs from the AR-26 in the game: heavier (798 vs 768 kg), longer (3.6 vs 3.4 m wheelbase),
more downforce (2.0 vs 1.5) and more drag, wider tyres, and **a drag-reduction flap instead of active aero**: hold **Shift** on
a straight (throttle, nearly straight, 150 km/h or more, gear 3+) and the rear flap opens for about 30 %
less drag. Without it the top speed is about 320 km/h, with it about 351. Its body has the longer,
taller nose, a bigger sidepod inlet with an undercut, a wider floor with floor-edge wings, a
four-element front wing and a rear flap. The AR-26 has the small bargeboards and moving front flaps.

## 2. How the game models the car (AR-26 values; the AR-23 is `CarDatabase._ar23()`)

All of these are in `CarDatabase._ar26()` unless noted.

| Real car | Game | Value |
|---|---|---|
| 768 kg minimum | `mass` | 768 |
| 3.4 m wheelbase | `wheelbase`, used for the axle lever arms and yaw inertia (`vehicle_physics.gd`) | 3.4 |
| About 45 % front weight | `front_weight` | 0.455 |
| 15,000 rpm V6 | `redline` / `max_rpm` / `idle_rpm` | 15,000 / 15,400 / 4,200 |
| About 1,000 hp hybrid | `peak_torque` plus a small `turbo` torque bonus standing in for the electric deploy | 470 Nm base |
| 8-speed seamless gearbox | `gears` (8 ratios), `shift_time` | 8 ratios, 30 ms |
| 280 / 375 mm tyres, about 705 mm overall | `wheel_radius`, `tyre_width_front/rear` (final drive scaled so the gearing is unchanged) | 0.352 m |
| Large downforce, high drag | `downforce`, `drag_coeff` | 1.5, 1.0 |
| Active aero | `active_aero`, `x_mode_drag` (22 %), `x_mode_downforce` (50 %). X mode engages by itself on a flat-out straight (throttle > 85 %, almost straight, 150 km/h or more, gear 3 or higher); the rear flap and front flaps move | |
| Overtake mode | The Shift key (`boost_mult` 1.12, shown as OVERTAKE) | |

Measured on the flat test road (`tests/open_wheel_smoke.gd`):

| | AR-26 | A real 2026-rules car (rough) |
|---|---|---|
| 0-100 km/h | 2.6 s | about 2.6 s |
| 0-200 km/h | 4.5 s | about 4.5-5 s |
| 0-300 km/h | 8.8 s | about 9-11 s |
| Top speed | 357 km/h (top-gear rev limit) | about 340-350 km/h |
| Braking 300 to 0 | 3.1 s, 113 m, 4.0 g peak (limited by the tyres) | about 4 s, 4-5 g peak |
| Cornering | 4.5 g peak lap with the test driver | 4-6 g |

These are tuned to feel right, not to match telemetry.

### Things the game does not model
Energy store (battery state of charge and the deployment taper above about 290 km/h), fuel,
flap zones, brake-by-wire, other cars.

## 3. Start sequence (`race_start.gd`)

1. **Grid.** Engine idling. Rev with W to warm it up. A bar at the bottom right shows engine
   temperature. A cold engine makes up to 10 % less power (`VehiclePhysics.power_scale`).
2. **Enter or G (X on a pad)**: warm-up. The engine auto-blips three times, each rev higher.
3. **Lights.** One red column every second: five columns of two lamps, on the gantry over the
   start line and on the HUD, so every camera sees them.
4. **Hold.** All five lit for a random 0.2 to 3.0 s.
5. **Lights out.** The lamps turn green for two seconds, the launch clutch lets go and the
   HUD shows your reaction time (or the rpm you launched at if you were already on the gas).

The car is held by `VehiclePhysics.launch_hold`, so a jump start is impossible; the game shows
reaction time instead of a penalty. R returns to the grid. `--shot` runs skip the sequence
unless you pass `--seq` or `--grid`.

## 4. Gearbox

* **AUTO** (default): upshifts near the redline, downshifts under braking and when the engine
  falls below the power band. Upshifts are held back while the clutch slips on a standing
  start, which stopped an 8-gear box from cascading through the gears on launch.
* **MANUAL**: E / Q (or the shoulder buttons) shift. Touching a paddle switches to manual by
  itself. M toggles. The HUD shows AUTO or MANUAL next to the gear.
* A row of 15 shift lights (5 green, 5 red, 5 blue) fills from 80 % of the rev range and
  flashes at the limiter.

`tests/gearbox_test.gd` covers both modes on both cars.

## 5. Tyres (`tyre_model.gd`)

What real open-wheel racing tyres do, and what the game does about it:

| Real behaviour | In the game |
|---|---|
| A race has three dry compounds (from hard to soft), marked white / yellow / red | SOFT, MEDIUM, HARD with a coloured sidewall band. **P** (or 1 2 3) fits a new set in the pit box |
| Grip peaks in a narrow temperature window (roughly 90-120 C); cold tyres cannot conform to the road and grain, hot ones lose strength and degrade | Grip rises to each compound's best temperature and falls off on both sides (soft 98 +/- 18 C, medium 102 +/- 22, hard 108 +/- 26). Overheating hurts a bit more than being cold |
| Tyres heat up from the work they do (cornering, braking, traction, wheelspin, sliding) and cool in the airflow | Four separate tyres. Heat comes from lateral and longitudinal load, wheelspin and lock-ups; the outside tyres in a corner work hardest. They cool faster at speed. Asphalt temperature follows the time of day (41 C at midday, 22 C at night) |
| Wear is lost rubber; it is gentle at first, then falls off steeply (the "cliff"); overheating and cold sliding accelerate it | Wear 0-100 % per tyre, soft wears about 1.7x and hard 0.6x as fast as medium. Grip drops 14 % over the life and a further 22 % in the last 30 % |
| Locking a wheel under braking flat-spots the tyre | With TC OFF, full pedal locks the fronts: less braking, front wheels stop turning, smoke, a flat spot that costs front grip |
| Braking is limited by tyre grip, which grows with downforce, so you can brake much harder at 300 km/h than at 100 | The brake force is capped by the load and grip of each axle (65 % front bias). With TC SPORT or ON a brake assist, like ABS, holds the car at the limit |

Typical numbers from `tests/circuit_test.gd`: on a medium set the fronts average about 85 C and the
rears about 104 C over a lap, with 3-4 % wear per lap. The HUD (top left) draws the four tyres seen from
above: colour is temperature (blue, green, red), the white bar beside each is the rubber left.

The temperature windows, heat and wear rates are tuned numbers; makers do not publish them.

Not modelled: tyre pressure, wet and intermediate tyres, marbles, carcass versus surface temperature.

### How the car sits on the road

The wheels used to ride on the body, so they lifted off the road whenever the body pitched or rolled
(the "floating" look). Now each hub moves along the body's up axis so the tyre's lowest point stays at
road height; open-wheelers also pitch and roll 60 % less, as a stiff aero platform does. The floor sits
about 35 mm up, the tyre is squashed 9 mm under load and has a rubber contact patch, a soft contact
shadow (a `Decal`) and screen-space ambient occlusion fill the gap, and the sun shadow is sharper.
Tyres are lathe-turned with rounded shoulders and a bulged sidewall.

The tyres used to look hollow: the sidewall triangles were wound backwards, so back-face culling
removed them and you saw the inside of the tread. They are now solid: a bulged sidewall with
moulded ridges, a rubber grain texture, a coloured compound band on both sides, a recessed wheel
cover with a bright rim lip, and a rim barrel that closes the inside. Above about 40 km/h the
spokes fade into a motion-blur disc so a fast wheel no longer strobes.

## 6. Camera and graphics changes

* The chase camera keeps its offset in the car's heading instead of lerping its world
  position, so it no longer trails metres behind at 300 km/h. It leans toward where the car is
  sliding, shifts to the outside of a corner and widens the field of view with speed.
* On-board cameras use per-car anchors from the spec (`cam_cockpit`, `cam_tcam`, `cam_halo`,
  `cam_shoulder`, `cam_bumper`): **T-Cam** (the pod on the roll hoop, looking forward; its colour is
  `tcam_color`, yellow on the AR-26 and black on the AR-23), **T-Cam Rear** (same pod looking back),
  **Helmet** (first person from inside the helmet: the head turns into corners, leans with the
  g-force and nods under braking, and the HUD draws a visor frame), **Halo** (on the front of the
  halo, looking back at the driver's face and hands), **Nose** (low at the front) and
  **Shoulder** (beside the cockpit, looking across at the driver). The driver has a head that
  pivots and two arms that follow the steering wheel (`CarModel.update_visuals`). Orbit is the
  showcase camera. `tests/camera_quality_test.gd` checks all eight.

## Performance and graphics quality

* `graphics_quality.gd` has four presets and AUTO. On an integrated GPU (the Intel UHD this was
  tuned on) AUTO picks MEDIUM for a window up to about 1.6 M pixels and LOW above that, a discrete
  GPU gets HIGH. Choose in the setup screen, in the pause menu, or press **F2**; **F3** shows the FPS.
* What a preset changes: the 3D render scale (FSR 1.0 upscaling when below 100 %; the HUD stays
  sharp), MSAA, SSAO, sun shadow resolution / cascades / distance / softness, glow, anisotropic
  filtering, the `apex_detail` shader global (one texture lookup and no noise on LOW), tree and
  grandstand draw distance, the number of real street-lamp lights, and a flat film instead of the
  lattice on the catch fence.
* Measured on the Intel UHD (TGL GT2) at 1600x900, driving the bot, vsync off: LOW about 115 fps,
  MEDIUM about 110, HIGH about 50, ULTRA about 36 (the old fixed settings gave about 30).
  `godot --path . -- --perflog=8 --quality=1` prints these numbers (it uses the bot and turns vsync off);
  the numbers move by +-20 % between runs when the machine is busy. `APEX_GFX="scale=0.6,shadows=0"`
  overrides single preset values for tuning (see `PRESETS`).
* Scenery is batched for culling: trees in one MultiMesh per 260 m map cell, one mesh per
  grandstand (hidden faces left out, no stand shadows below ULTRA).
* Gotcha: a `return` inside a shader's `fragment()` is a compile error. The fence shader failed that
  way once and the fence rendered as a solid white wall, so check the log for `SHADER ERROR`.
* The sky is a custom shader with a small soft sun and a tight halo instead of the large orange
  glow. Four times of day on Y: Midday, Golden hour, Dusk, Night. Dusk and night switch on the
  street lamps (a pool of real spot lights follows the car; the rest are glowing heads).
* The car is built in code (`open_wheel_builder.gd`): lofted monocoque, sidepods, floor and
  diffuser, halo, airbox and fin, three-element front wing, active rear wing, wishbones and
  pushrods, tyres with a compound ring.

### Lateral load sign (bug fix)

`g_lat` is the g you *feel*: positive in a left-hand corner. The tyre model had the opposite
assumption, so the inside tyres were heated more. Fixed in `TyreModel.update`; `tyre_test` checks that
a left turn heats the right (outside) tyres more.

## 7. Wall contact and damage (`VehiclePhysics._wall_collision`)

Only the open-wheel cars use this; the original soft guardrail code is untouched for the GT3 so
`compare_physics.js` still matches.

* The body is eight contact points: wing tips, the four tyres' outer edges and the rear wing,
  tested against the barrier face (`CircuitWorld.WALL_LAT`, 11 m from the centre line).
* Each point inside the wall gets a proper rigid-body impulse using the car's mass and yaw
  inertia, with a little restitution (carbon crumples rather than bounces) and Coulomb friction
  along the wall. A front corner hit therefore spins the car, a glancing hit scrapes speed off, and
  a head-on hit stops it.
* Damage per zone (front wing, rear wing, left and right corner) grows with impact speed
  and with grinding along the wall. It costs downforce (up to 40 % for a lost front wing), pulls the
  car toward the damaged side, and shows: the wings droop and tilt (and drop off when destroyed),
  a knocked wheel toes out. The HUD has a four-zone damage diagram. Repairs happen in a pit stop (section 8);
  **R** and the car switch also repair.
* `impact` events spawn sparks (`Main._on_impact`) and shake the camera; scraping emits a
  steady stream. `tests/collision_test.gd` throws both cars at both walls at several angles.

## 8. Race rules (`race_rules.gd`)

`RaceRules` is one object owned by Main. Main feeds it the car and its road projection every physics
step and listens to its signals (`message`, `finished`, `pit_stop_started`, ...). Two sessions: RACE and
FREE PRACTICE (`RaceRules.Session`).

| Rule | What the game does | Constants |
|---|---|---|
| Race length | 1, 3, 5 or 10 laps from a standing start. The race clock starts at lights out; lap 1 is timed from the first crossing of the line | `LAP_OPTIONS` |
| Track limits | All four tyres beyond the white line (wheel positions from the car's yaw, tyre width, `LINE_LAT` = road edge - 0.45 m) on the same side: the lap in progress is deleted (`LapTimer.invalidate`), one warning per excursion. The third warning is a 5 s penalty and the count restarts. Practice deletes laps but gives no penalty | `STRIKES_PER_PENALTY` 3, `PENALTY_SECONDS` 5 |
| Damage | A collapsed corner (left or right damage >= 97 %) or a wrecked car (total >= 97 % with the four zones adding up to 2.4) retires the car: DNF. At 75 % corner or 80 % total damage race control says "DAMAGE CRITICAL: PIT FOR REPAIRS" and the HUD flashes the damage diagram. A destroyed front wing alone is only critical | `SUSPENSION_FAILURE` |
| Stopped car | Under 4 km/h for 10 s: a warning with a countdown; 20 s: retired (not in the pit box or during a stop) | `STOPPED_WARN`, `STOPPED_RETIRE` |
| Pit lane | See "Pit lane" below. Speed limit 80 km/h from the entry road to the exit road (+3 km/h tolerance); over it is a 5 s penalty once per visit (a warning in practice). The track-limit line and the stopped-car timer do not apply in the lane | `PIT_SPEED_LIMIT_KMH`, `PIT_SPEEDING_PENALTY` |
| Pit stop | The pit box is a painted blue rectangle (`pit_box.gd`) in the work lane of the pit lane, 60 m after the line. Stopped inside it, press 1 / 2 / 3 (soft / medium / hard) or P (next set). The car is held while the crew works: 2.4 s for tyres plus 10 s per 100 % damage, then the new set is fitted and the car repaired. In practice it works anywhere once stopped. The HUD shows a progress panel and "PIT BOX AHEAD" prompts when you are damaged or the tyres are worn | `PIT_TYRE_SECONDS`, `PIT_REPAIR_SECONDS` |
| Tyre rule | In a race of 3+ laps you must have used two different compounds by the flag, or +20 s | `TYRE_RULE_PENALTY` |
| Chequered flag | After the last lap: the flag banner, the classification after five seconds (total time = race time + penalties not yet served; the best lap ignores deleted laps). Penalties are served standing in the pit box, see section 8a2b | |
| Retire | Pause menu: RETIRE FROM RACE (DNF) / END SESSION (practice summary) | |

Not modelled: other cars, safety cars and
flags, jump-start penalties (the launch clutch makes a jump start impossible; the reaction time is shown),
fuel, race starts with a formation lap.

`LapTimer` also keeps sector times (the lap split in thirds, purple = a new best sector) and a profile of the best lap
(256 distance bins), which gives the live delta bar on the HUD. `GameSettings.record_result` keeps the best lap,
the best race time per race length and the number of races finished in `user://settings.cfg`.

Tests: `tests/race_rules_test.gd` (every rule on its own) and `tests/race_flow_test.gd` (a one-lap race
driven by the bot to the chequered flag and the results screen, a wreck to DNF, practice, restarting).

## 8a. Pit lane (`pit_lane.gd`)

A real pit lane runs on the garage side (left) of the main straight, measured from the start line
(`r`, negative before the line):

```
 r =   -230   -170                         230   290
        |entry |                           | exit |
        | road |==== pit wall =============| road |   track  (right)
        |      |  fast lane | work lane    |      |
        |      |            |   garages    |      |
```

| Part | Value | Where |
|---|---|---|
| Entry road | tarmac widens out of the left edge of the track from r = -230 to -170 (smooth curve) | `PitLane.ENTRY_START/END`, `openness()` |
| Pit wall | concrete barrier 8.4-9.0 m left of the centre line from r = -170 to 230, with the teams' timing stands on its lane side | `WALL_IN/OUT` |
| Lane | 8.6 m of tarmac between the wall and the garage fronts (17.6 m), a white line splits the fast lane (next to the wall) from the work lane | `GARAGE_LAT`, `FAST_LANE_LAT` |
| Exit road | the tarmac narrows back into the track from r = 230 to 290 | `EXIT_START/END` |
| Speed limit | 80 km/h, "80" painted in the fast lane and boards at the entry, exit and along the lane | `SPEED_LIMIT_KMH` |
| Your box | blue rectangle in the work lane, 60 m after the line (lateral 13.9-17.1 m) | `BOX_R`, `pit_box.gd` |

Physics: `CircuitWorld.wall_limits(s, lat)` returns the left and right barrier faces at a place, and
`_wall_collision` uses them. Beyond the ramps the left face is the pit wall for a car on the track side of
it, and the pit wall plus the garages for a car in the lane. The ramps push the left barrier out to the
tarmac edge. `is_pit_paved` keeps the lane from counting as off-road.

Rules and controls: `RaceRules._check_pit_lane` flags the lane (`in_pit_lane`), counts a speeding penalty once per visit, and the
track-limit check ignores the left side in the pit zone. In the game the **pit limiter** (L) clamps the throttle
to 79 km/h; it switches on by itself at the entry and off after the exit. The HUD shows PIT 80 beside the speed,
"PIT ENTRY n m" (when damaged or the tyres are worn), "PIT BOX AHEAD" and a flashing "SLOW DOWN".
Test: `tests/pit_lane_test.gd` (barriers, paved surface, a driven pass entry -> box -> stop -> exit).

## 8a2. Two circuits

`scripts/circuit_catalog.gd` lists the circuits; the title screen and the setup screen both have a circuit selector (a different choice reloads the world and
comes back to the setup screen). Both layouts are real centre lines from OpenStreetMap (ODbL), flat roads, named by place only:

| id | name | length | level |
|---|---|---|---|
| `buddh` | Buddh International Circuit | 5.12 km, 16 corners | MEDIUM |
| `spielberg` | Spielberg Circuit | 4.29 km, 10 corners (3 hard braking points, long straights, a 560 m main straight) | EASY |

`tools/fetch_spielberg.js` builds `data/spielberg_centerline.json` (chains the grand-prix loop and rotates it so point 0 is the end of
the main straight); the start line sits `line_before_turn1` metres before that point (370 m here, 400 m at the first circuit),
so the pit lane geometry (230 m before the line to 290 m after) fits on both. Records (best lap, best race times) are kept per circuit
in the settings file (`records` for the first one, `records_<id>` for the others).

## 8a2b. Penalties are served in the pit box

Time penalties from track limits and pit-lane speeding stay *owed* (`RaceRules.penalty_owed`) until a pit stop serves them: the stop
holds the car still for the owed seconds first (HUD: "SERVING PENALTY: HANDS OFF", nothing is fitted or repaired yet), then the
tyres and repairs run. Served seconds are removed from the race time (`penalty_served`); anything still owed at the flag is
added, and the 20 s tyre-rule penalty cannot be served. The HUD says "(SERVE IN PIT)" and the pit-entry prompt turns into
"SERVE n s PENALTY". Practice has no time penalties (a deleted lap only). Test: the "penalties are served in the pit box" section of
`tests/race_rules_test.gd`.

## 8a2c. Car details

The AR-26 and AR-23 got a detail pass in `OpenWheelBuilder._build_details`: carbon-fibre twill weave on the carbon parts (a generated
texture), a clear-coated carbon, a livery ridge down the nose and engine cover, the race number on the nose and both sidepods
(`CarModel.set_number`), the "APEX" wordmark on the engine-cover fin, rear endplates and front wing, cooling louvres and sidepod gills,
front-wing strakes and cascade winglets, shoulder harness and collar on the driver, mirror glass, and lettering on the tyre
sidewalls that turns with the wheel.

## 8a2d. More cars, engines and eras

Two older cars were added (`CarDatabase._ar10()`, `_ar04()`); all four are invented, with generic names. Each `CarSpec` now has `era`,
`rim_radius` (13-inch wheels on the old cars, so taller tyres), `aero_front_share` and `brake_bias`.

| car | era | engine | mass | redline | character |
|---|---|---|---|---|---|
| AR-26 | 2026 rules | 1.6 L V6 hybrid | 768 kg | 15,000 | active wings (X-mode), overtake boost |
| AR-23 | 2022-25 rules | 1.6 L V6 hybrid | 798 kg | 15,000 | ground-effect downforce, flap on straights |
| AR-10 | 2010-13 rules | 2.4 L V8, no turbo | 640 kg | 17,800 | loud, less grip, flap on straights |
| AR-04 | 2004 rules | 3.0 L V10, no turbo | 605 kg | 18,500 | little downforce, huge power for its weight, no flap |

The engine note follows the cylinder count (`audio.primary_harmonics`: 5 orders per revolution for the V10, 4 for the V8). Both old
cars need a small flywheel inertia (0.065) and a short shift time (0.03 s) or the automatic gearbox hunts between gears. The
"classic" `body_style` has no halo, a passive front flap and the small rims. The numbers are tuned for this game's physics, not copied
from real cars. Test: `tests/car_setup_test.gd` (cars section), `tests/circuit_test.gd` (a lap with each car on both circuits).

## 8a2e. Car setup and the new screens

`scripts/car_setup.gd` (`CarSetup`) holds four steps per car, saved in the settings file (`tune_front_wing`, `tune_rear_wing`,
`tune_bias`, `tune_gear`): front and rear wing (-4..+4: more downforce and drag, and the front/rear wing split moves the balance via
`aero_front_share`), brake bias (52-72 % front; moves the braking split and which axle locks first) and gearing (-3..+3 on the final
drive). `CarSetup.apply(spec)` returns a modified copy (the database car is never changed) and `Main._tuned` applies it when a car is
spawned. The CAR SETUP screen has presets (STANDARD, DOWNFORCE, LOW DRAG) and a readout of the effects.
Tests (`car_setup_test.gd`): low drag is fastest on the straight, high downforce corners harder, bias changes the braking distance,
gearing changes acceleration, values are clamped and saved.

The garage shows a summary box for the circuit and for the car, with CHANGE CIRCUIT (a screen of cards: track map, level, length,
corners, your best lap; more circuits just need a new `CircuitCatalog` entry), CHANGE CAR (cards with stat bars) and CAR SETUP buttons.

## 8a2f. Retiring

After a retirement (suspension failure, 20 s stopped, or RETIRE in the pause menu) the car is no longer driven: it brakes gently to a
stop and the parking brake holds it where it stopped (before, the brake input at a standstill engaged reverse and the car drove
backwards to the pit). The camera switches to a slow orbit around the stopped car for the result screen (`Main._retire_camera`). The
parking brake is released by `VehiclePhysics.reset`. Test: "a wrecked car retires" in `tests/race_flow_test.gd` (never reverses,
stays put).

## 8a2g. GT class, downloaded car bodies and the Endless Highway

**Class choice.** `CarSpec.series` is `"open"` or `"gt"`. The welcome screen has a card for each; `GameSettings.pick_series` / `set_car` keep the
class, the car and the records together (each class remembers its own last car, `car_open` / `car_gt`; records are per circuit *and* per class, section
`records_<circuit>_gt` for GT). The car key, the car screen and the garage only show the class being played; `Main._next_car` cycles inside it.

**GT cars** (`CarDatabase._gt_mako/_gt_lynx/_gt_bison`, invented; physics tuned for this game, six-speed gearboxes, tyre model on, `circuit_car = true` so
they use the circuit walls and pit rules like the open-wheel cars): AG-3 "Mako" (4.0 L flat-six, 9,000 rpm, RWD, 1,310 kg, most grip), AG-2 "Lynx" (3.0 L
twin-turbo V6, AWD, 1,420 kg, big mid-range torque), AG-5 "Bison" (6.2 L V8, front-engined, RWD, 1,560 kg, 660 N·m, little grip or downforce). A lap of
Spielberg with the test driver: about 1:50 to 1:58 (the open-wheel cars: under 1:35). The old placeholder road car `gt3rs` stays in the database for the
physics tests only.

**Downloaded bodies** (`assets/cars/*.glb`, CC0 by Quaternius via Poly Pizza, credits and sources in `assets/cars/CREDITS.md`). Free realistic models that
are not copies of real cars are very rare: the Sketchfab search has no CC0 car at all, most downloadable cars are real production models (a trademark
problem for this project, which never uses real car names), and Kenney's Car Kit (also CC0) is a toy-like style. The Quaternius sports cars are low poly
but fit the look of the game. `ImportedCarBuilder` turns a model into a `CarModel`: it finds the wheel meshes by name, turns the car so the nose
points to -Z, scales it to `spec.body_length`, splits a mesh that holds both wheels of an axle into two, scales the wheels to the physics radius (so the spin
matches the road speed), repaints the materials in `spec.paint_materials` with `spec.body_color` (clear-coat), makes the brake lights glow when braking, and
adds a steering wheel, a dash and a race number on each door. To add another downloaded car: put the .glb in `assets/cars`, add its credit, and add a
`CarSpec` with `model_path`, `body_length`, `paint_materials` and the wheelbase / track the builder prints for it (see `tests/gt_test.gd`).
The cars with no driver model have no halo, shoulder or rear roll-hoop camera view (`CameraController.set_car_kind`).

**Endless Highway** (`data/open_road_centerline.json`, made by `tools/make_open_road.js`): a closed stadium, two 12 km straights joined by two 1.5 km radius bends
(33.4 km, tightest radius about 1.4 km), with two slow sine waves of heading on the straights so the road wanders but never turns tightly. The loop is closed,
so driving on never reaches an end. `CircuitCatalog` flags: `free_only` (the session is always free practice: `GameSettings.session_locked`, the RACE buttons are
disabled, no time penalties) and `open_road` (`CircuitWorld.open_road`: no walls, grandstands, catch fence, start gantry or pit lane; the invisible limit is 70 m
from the centre line, with a band of dense forest there; a dashed centre line; `RaceRules.pit_enabled = false`; `TrackData` reads `"local": true` points in metres).

## 8a3. Smoke, dust and skid marks

`scripts/tyre_fx.gd` (`TyreFx`) drives white smoke from locking or sliding wheels, tan dust off the tarmac and dark skid marks
(`scripts/skid_marks.gd`, a ring of 2,600 quads laid every 0.35 m of travel). Backfires on the overrun emit flames
(`CarModel.flame_burst`). Paint has a clearcoat and the sky/tone-mapping got a mild contrast and saturation lift.
Set the environment variable `APEX_FX_DEMO=1` to force smoke on every wheel when taking screenshots.

## 8a4. Free practice options

Free practice has three switches (setup screen, saved in the settings file): **car damage**, **penalties** (track limits and pit
speeding) and **tyre wear**. They map to `VehiclePhysics.damage_enabled`, `RaceRules.penalties_enabled` and
`TyreModel.wear_enabled`; in a race all three are always on.

## 8b. UI: menus and HUD

Design notes (`ui_style.gd`): dark translucent panels with a thin edge, one accent colour for actions and
warnings, the same few status colours everywhere (green good, purple best, yellow caution, red bad), big
condensed numbers for what you read at a glance and small caps labels for the rest, and an empty middle of
the screen except for race-control messages. The fonts are Rajdhani and Chakra Petch (SIL OFL, downloaded
into `assets/fonts/`, see `assets/fonts/LICENSE.md`).

* **Welcome screen:** logo, six buttons, driver card, records, circuit map, over the orbiting car.
* **Garage / setup:** driver name, number and helmet colour (painted on the 3D driver and the HUD plate);
  car cards with stat bars (`rating_*` in `CarSpec`); session, laps, tyres, time of day, gearbox, aids.
  Esc goes back to the welcome screen. Graphics, FPS and sound are on the Options screen.
* **HUD:** driver plate (number, name, car, camera), lap panel (lap x / y, lap time, delta to your best, last,
  best, three sector chips, race clock and penalties), circuit map with track-limit warnings and penalties,
  car status (four tyres with temperature and wear, damage diagram, G meter), rev arc with gear, speed, mode,
  throttle / brake / steering bars, shift lights, race-control messages, pit-stop panel and prompts.
* **Results:** the classification, tiles for best lap, race time, penalties, top speed, pit stops and tyres,
  the lap table with deleted laps marked, record badges.
* Dev: `--screen=setup|options|controls|results|dnf` opens a menu screen for a screenshot.

## 9. Setup screen, pause and scenery (first version)

* `game_menus.gd` builds the setup screen and the pause menu in code (no scene files):
  driver name, car, tyre compound, time of day, gearbox, aids, START RACE and QUIT GAME. Choices
  preview live behind the panel and are saved by `game_settings.gd` (`user://settings.cfg`).
  START RACE drops the car on the grid and runs the whole start procedure itself.
* Main has three modes: MENU (car waits on the grid, orbit camera, HUD hidden, sound off),
  PLAYING and PAUSED (`get_tree().paused`, engine sound muted, menus keep running). Quit calls
  `get_tree().quit()`.
* Scenery (`scenery.gd`): trees (MultiMesh, round and conifer), a diamond-mesh catch fence on
  both barriers, grandstands full of spectators, the pit/paddock building with garage doors and a
  race-control tower, and a ring of hazy hills that follows the camera like a backdrop.
* Photo textures from [Poly Haven](https://polyhaven.com) (CC0, see `assets/textures/LICENSE.md`)
  drive the asphalt, gravel and grass shaders, blended at two scales so the repeat is not visible.

* Placement bug worth knowing: the scenery keeps a spatial grid of the track so trees and
  stands can ask "how far is the road?". GDScript copies packed arrays on read, so appending to
  `(dict[key] as PackedInt32Array)` was silently lost, the grid stayed empty and everything was
  placed as if there were no track. Read the cell, append, write it back. Grandstands are built
  in 8 m chunks and each chunk is skipped if any of its sample points is too close to a road
  piece (they used to be one straight slab across curves). `tests/scenery_test.gd` guards this.
* Keyboard feel: keys are binary, so `input_manager.gd` eases them through `key_filter.gd`
  (steering about 0.25 s to full lock, quick return to centre and faster reversal; pedals ease
  too). Gamepad values between 0 and 1 pass through untouched. The physics still applies its own
  speed-sensitive steering limit and smoothing on top.

## 10. Exhaust

There is one exhaust now: the open race exhaust. The V key and the STREET / SPORT / RACE /
TITANIUM presets are gone (`engine_synth.gd`). The synth also handles up to 16,200 rpm.
