# Apex Roads (Godot)

A Godot 4 port of **APEX ROADS**, a browser (Three.js) ICE driving simulator.
The goal is a faithful port of the original `car.html`: same cars, same physics
feel, same endless roads, built stage by stage.

Developed against **Godot 4.7.2** (Forward+). Any 4.4+ build should work.

## Run

Open the folder in Godot and press **F5**, or:

```sh
godot --path .
```

## Controls

| Key | Action |
|---|---|
| W / ↑ | Throttle |
| S / ↓ | Brake / reverse |
| A D / ← → | Steer |
| Space | Handbrake |
| E / Q (Ctrl) | Shift up / down (switches to manual) |
| F | Neutral rev |
| Shift | Boost |
| M | Manual / automatic |
| T | Traction control: OFF / SPORT / ON |
| B | Parking brake |
| C | Cycle camera (Chase, Cockpit, Hood, Bumper, Orbit) |
| R | Reset car |
| H | Hide HUD |

Gamepad: left stick steer, triggers gas/brake, A handbrake, bumpers shift,
Y camera, Back reset.

## Layout

| Path | What it is | Original (`car.html`) |
|---|---|---|
| `scripts/vehicle_physics.gd` | Bicycle-model physics, engine, gearbox, turbo, collisions | `VehiclePhysics` |
| `scripts/car_spec.gd`, `car_database.gd` | Car data | `CAR_SPECS` |
| `scripts/flat_road.gd` | Stage 1 straight test track. Implements the same world interface the endless road will. | `EndlessWorld` (stage 2) |
| `scripts/road_projection.gd` | What the road tells the physics about the car's position | `projectOntoRoad` result |
| `scripts/camera_controller.gd` | 5 camera modes | `CameraController` |
| `scripts/input_manager.gd` | Keyboard + gamepad | `InputManager` |
| `scripts/car_model.gd` | **Placeholder** primitive car body | `CarModel` (later stage) |
| `scripts/hud.gd` | Minimal HUD | `HUDController` (stage 5) |
| `shaders/road_ground.gdshader` | Asphalt, lane markings, shoulder, grass from world position | road textures |
| `tests/physics_smoke.gd` | Headless physics check | n/a |

The physics runs at a fixed **120 Hz** (`project.godot`), like the original.
It reports events through signals (`shift_bang`, `exhaust_pop`, `flame`,
`collision`, `impact`) that audio, particles and camera shake hook into later.

## Dev helpers

```sh
# headless physics smoke test (0-100, top speed, braking, cornering)
godot --headless --path . --script res://tests/physics_smoke.gd

# render a screenshot after ~4 s at full throttle; --cam=0..4 picks the camera
godot --path . -- --shot=/tmp/shot.png --cam=0
```

For the GT3 RS the port reproduces the original's numbers: 0-100 km/h in
3.12 s, 275 km/h top speed, 4.9 s from top speed to a stop.

## Roadmap

Full stage-by-stage plan, conventions and a map of the original code: [`docs/PORTING_PLAN.md`](docs/PORTING_PLAN.md) (written so it can be handed to another developer or AI). The original game is kept in `reference/car.html`.

1. **Done:** drive one car on a flat road (physics, chase camera, input, HUD).
2. Endless procedural road and terrain for one biome (also brings back autopilot).
3. Time-of-day presets and the other three biomes.
4. Synthesised engine audio, skid marks, particles.
5. Full HUD, garage/menu, all 12 cars, proper car bodies.
6. Polish: touch, export builds.
