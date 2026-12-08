# Working on Apex Roads (Godot)

Read `docs/PORTING_PLAN.md` first: goal, conventions, the road/physics
contract, where everything lives in the original, and each stage in detail.

Rules of the road:

- This is a **faithful port** of `reference/car.html`. When behaviour is unclear,
  read the original and match it; don't redesign.
- GDScript, Godot 4.4+ (developed on 4.7.2). Typed code; declare types
  explicitly when inference fails.
- Keep the conventions in plan section 3 (axes, yaw sign, 120 Hz fixed step,
  no Godot physics bodies for the car, signals for audio/particles/shake).
- Work one stage at a time. Each stage ends runnable and committed.
- Verify before committing:
  1. `godot --headless --path . --quit-after 120` prints no script errors.
  2. Physics changes: `node tests/reference/compare_physics.js` and
     `godot --headless --path . --script res://tests/physics_smoke.gd` agree.
  3. Visual changes: `godot --path . -- --shot=/tmp/x.png --cam=0` and look at it.
- Commit the `.uid` files Godot generates. Never commit `.godot/`.
- Update the stage table in `docs/PORTING_PLAN.md` when a stage completes.
