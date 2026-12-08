# F1 notes: the RB22 and RB19, the rules and how the game models them

Two cars are drivable, switched with **K**: the **Oracle Red Bull Racing RB22** (the default; Red Bull's
2026 car) and the **RB19** (the 2023 champion, 21 wins from 22 races). Both are approximations. This page records what is real, what the game
simplifies, and where each number lives. The GT3 RS from the original game is still in
`CarDatabase` (tests use it) but you can no longer pick it in the game.

No logos, sponsor names or numbers are drawn on the car. Colours are Red Bull's blue, red and
yellow. The exact livery layout was not checked against photos.

## 1. What the 2026 rules say (sources)

| Topic | Fact | Source |
|---|---|---|
| Minimum weight | 768 kg (about 30 kg less than 2025) | [formula1.com, 2026 rule changes](https://www.formula1.com/en/latest/article/from-smaller-cars-to-a-bigger-budget-cap-12-rule-changes-you-need-to-know-about-in.56uUTFhB0z5j3iZfhC0rGP) |
| Size | Smaller, lighter and more agile cars: 3.4 m maximum wheelbase, 1.9 m width, narrower tyres (front about 280 mm, rear 375 mm on 18-inch wheels, about 705 mm overall) | [FIA regulations overview](https://www.formula1.com/en/latest/article/fia-unveils-formula-1-regulations-for-2026-and-beyond-featuring-more-agile.75qJiYOHXgeJqsVQtDr2UB) |
| Active aero | Movable front and rear wings replace DRS. "X mode" (low drag, straights) and "Z mode" (high downforce, corners). About 30 % less downforce and much less drag than 2025 | [formula1.com, aerodynamics explained](https://www.formula1.com/en/latest/article/explained-2026-aerodynamic-regulations-fia-x-mode-z-mode-.26c1CtOzCmN3GfLMywrgb2) |
| Overtake mode | An electrical power boost for the chasing car replaces DRS | [formula1.com](https://www.formula1.com/en/latest/article/2026-regulations-explained-all-you-need-to-know-about-f1s-new-aerodynamics.7IAt0auc32UkCEFE5ypkTB) |
| Power unit | 1.6 L V6 turbo hybrid, 15,000 rpm, more than 1,000 hp, roughly half of the power electric (no MGU-H, bigger MGU-K) | [Red Bull Racing, RB22](https://www.redbullracing.com/int-en/cars/rb22) |
| RB22 | Red Bull Ford powertrain (in-house Red Bull Powertrains with Ford). Pull-rod front, push-rod rear suspension | [Wikipedia, RB22](https://en.wikipedia.org/wiki/Red_Bull_Racing_RB22) |
| Start procedure | Five red lights come on one per second. After a random delay of 0.2 to 3.0 s they all go out. Moving before that is a jump start (a time or stop-go penalty, depending on the case) | [flowracers.com, how the start lights work](https://flowracers.com/blog/how-f1-start-lights-work/), [FIA light signals](https://FIA.com/sites/default/files/regulation/file/03__Recommended_light_signals.pdf) |

Things I could not confirm and did not rely on: the exact RB22 wheelbase, its power split in
numbers, the livery colour placement, the exact jump-start penalty (sources disagree between 5 s
and 10 s or a drive-through), and a reported extra 5 s hold before the lights at the 2026
Australian GP (the game's warm-up phase plays that role).

### RB19 (2022-25 ground-effect regulations)

| Topic | Fact | Source |
|---|---|---|
| Engine | Honda RBPT 1.6 L V6 turbo hybrid, 15,000 rpm limit, 90-degree vee | [Red Bull Racing, RB19](https://redbullracing.com/int-en/cars/rb19), [Wikipedia](https://en.wikipedia.org/wiki/Red_Bull_Racing_RB19) |
| Weight | 798 kg minimum | [Wikipedia](https://en.wikipedia.org/wiki/Red_Bull_Racing_RB19) |
| Power | Quoted between 900 and 1,080 hp depending on the source; the game uses about 1,000 | same |
| Aero | Ground-effect floor with Venturi tunnels, DRS rear wing, no active front wing | [Honda, RB19](https://global.honda/en/F1/machine/2023_RedBullRB19/) |

Not confirmed from a source: the wheelbase (3.6 m is the rule maximum) and the tyre widths
(Pirelli's 305 mm front and 405 mm rear on 18-inch wheels, from memory).

How it differs from the RB22 in the game: heavier (798 vs 768 kg), longer (3.6 vs 3.4 m wheelbase),
more downforce (2.0 vs 1.5) and more drag, wider tyres, and **DRS instead of active aero**: hold **Shift** on
a straight (throttle, nearly straight, 150 km/h or more, gear 3+) and the rear flap opens for about 30 %
less drag. Without DRS the top speed is about 320 km/h, with it about 351. Its body has the longer,
taller nose, a bigger sidepod inlet with an undercut, a wider floor with floor-edge wings, a
four-element front wing and a DRS flap. The RB22 has the small bargeboards and moving front flaps.

## 2. How the game models the car (RB22 values; the RB19 is `CarDatabase._rb19()`)

All of these are in `CarDatabase._rb22()` unless noted.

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

Measured on the flat test road (`tests/f1_smoke.gd`):

| | RB22 | A real 2026 F1 car (rough) |
|---|---|---|
| 0-100 km/h | 2.6 s | about 2.6 s |
| 0-200 km/h | 4.5 s | about 4.5-5 s |
| 0-300 km/h | 8.8 s | about 9-11 s |
| Top speed | 357 km/h (top-gear rev limit) | about 340-350 km/h |
| Braking 300 to 0 | 3.1 s, 113 m, 4.0 g peak (limited by the tyres) | about 4 s, 4-5 g peak |
| Cornering | 4.5 g peak lap with the test driver | 4-6 g |

These are tuned to feel right, not to match telemetry.

### Things the game does not model
Energy store (battery state of charge and the deployment taper above about 290 km/h), tyre
wear and temperature, fuel, DRS zones, brake-by-wire, pit stops, other cars, penalties.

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

What real Formula 1 tyres do, and what the game does about it:

| Real behaviour | In the game |
|---|---|
| Pirelli brings three dry compounds (from C1 hard to C5 soft) to each race, painted white / yellow / red | SOFT, MEDIUM, HARD with a coloured sidewall band. **P** fits a new set when stopped |
| Grip peaks in a narrow temperature window (roughly 90-120 C); cold tyres cannot conform to the road and grain, hot ones lose strength and degrade | Grip rises to each compound's best temperature and falls off on both sides (soft 98 +/- 18 C, medium 102 +/- 22, hard 108 +/- 26). Overheating hurts a bit more than being cold |
| Tyres heat up from the work they do (cornering, braking, traction, wheelspin, sliding) and cool in the airflow | Four separate tyres. Heat comes from lateral and longitudinal load, wheelspin and lock-ups; the outside tyres in a corner work hardest. They cool faster at speed. Asphalt temperature follows the time of day (41 C at midday, 22 C at night) |
| Wear is lost rubber; it is gentle at first, then falls off steeply (the "cliff"); overheating and cold sliding accelerate it | Wear 0-100 % per tyre, soft wears about 1.7x and hard 0.6x as fast as medium. Grip drops 14 % over the life and a further 22 % in the last 30 % |
| Locking a wheel under braking flat-spots the tyre | With TC OFF, full pedal locks the fronts: less braking, front wheels stop turning, smoke, a flat spot that costs front grip |
| Braking is limited by tyre grip, which grows with downforce, so you can brake much harder at 300 km/h than at 100 | The brake force is capped by the load and grip of each axle (65 % front bias). With TC SPORT or ON a brake assist, like ABS, holds the car at the limit |

Typical numbers from `tests/circuit_test.gd`: on a medium set the fronts average about 85 C and the
rears about 104 C over a lap, with 3-4 % wear per lap. The HUD (top left) draws the four tyres seen from
above: colour is temperature (blue, green, red), the white bar beside each is the rubber left.

Sources: [formula1.com, the beginner's guide to F1 tyres](https://www.formula1.com/en/latest/article/the-beginners-guide-to-f1-tyres.61SvF0Kfg29UR2SPhakDqd),
[Pirelli's 2026 compound range](https://press.pirelli.com/the-range-of-compounds-for-the-2026-season-has-been-set/),
[Pirelli, seeing through the window](https://www.pirelli.com/global/en-ww/race/seeing-through-the-window),
[Autosport, why peak tyre temperature is elusive](https://www.autosport.com/f1/news/why-peak-tyre-temperature-is-an-elusive-state-for-f1-cars-to-attain/10680110/).
The temperature windows, heat and wear rates are tuned numbers; Pirelli does not publish them.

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
  `tcam_color`, yellow on the RB22 and black on the RB19), **T-Cam Rear** (same pod looking back),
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
* The car is built in code (`f1_car_builder.gd`): lofted monocoque, sidepods, floor and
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
  a knocked wheel toes out. The HUD has a four-zone damage diagram. **P** (stopped) is a pit stop:
  new tyres and repairs; **R** and the car switch also repair.
* `impact` events spawn sparks (`Main._on_impact`) and shake the camera; scraping emits a
  steady stream. `tests/collision_test.gd` throws both cars at both walls at several angles.

## 8. Setup screen, pause and scenery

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

## 9. Exhaust

There is one exhaust now: the open race exhaust. The V key and the STREET / SPORT / RACE /
TITANIUM presets are gone (`engine_synth.gd`). The synth also handles up to 16,200 rpm.
