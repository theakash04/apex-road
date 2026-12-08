// Runs the ORIGINAL JS VehiclePhysics (extracted from reference/car.html) on a
// flat road and prints the same numbers as tests/physics_smoke.gd, so the two
// can be diffed after any physics change:
//
//   node tests/reference/compare_physics.js
//   godot --headless --path . --script res://tests/physics_smoke.gd
//
// Only needs Node. THREE is stubbed with the few Vector3 methods used.
const fs = require("fs");
const path = require("path");
const src = fs.readFileSync(path.join(__dirname, "../../reference/car.html"), "utf8");

const start = src.indexOf("class VehiclePhysics");
const end = src.lastIndexOf("/* ====", src.indexOf("10. DYNAMIC DRIFT"));
const cls = src.slice(start, end);

const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
const lerp = (a, b, t) => a + (b - a) * t;
class Vector3 {
  constructor(x = 0, y = 0, z = 0) { this.x = x; this.y = y; this.z = z; }
  clone() { return new Vector3(this.x, this.y, this.z); }
  copy(v) { this.x = v.x; this.y = v.y; this.z = v.z; return this; }
  lerp(v, t) { this.x += (v.x - this.x) * t; this.y += (v.y - this.y) * t; this.z += (v.z - this.z) * t; return this; }
  normalize() { const l = Math.hypot(this.x, this.y, this.z) || 1; this.x /= l; this.y /= l; this.z /= l; return this; }
  multiplyScalar(s) { this.x *= s; this.y *= s; this.z *= s; return this; }
}
const THREE = { Vector3, MathUtils: { radToDeg: (r) => (r * 180) / Math.PI } };
globalThis.window = { speedPresetMult: 1 };

const VehiclePhysics = new Function("clamp", "lerp", "THREE", cls + "\nreturn VehiclePhysics;")(clamp, lerp, THREE);

// GT3 RS spec (first entry of CAR_SPECS)
const spec = {
  mass: 1430, driveType: "RWD", idleRpm: 950, redline: 9000, maxRpm: 9250, limiterHz: 18,
  flywheelInertia: 0.16, shiftTime: 0.085, peakTorque: 485,
  torqueCurve: [[1000, 0.62], [2500, 0.72], [4500, 0.85], [6250, 1.0], [8200, 0.96], [9000, 0.89]],
  gears: [3.75, 2.38, 1.72, 1.34, 1.09, 0.91], finalDrive: 4.18, wheelRadius: 0.35,
  gripFront: 1.36, gripRear: 1.42, downforce: 0.82, dragCoeff: 0.33, brakeForce: 20500, turbo: null,
};
const world = {
  ROAD_HALF: 6.6, nodes: [],
  projectOntoRoad: (x) => ({ nodeIdx: 0, latOffset: x, groundY: 0, up: new Vector3(0, 1, 0), right: new Vector3(1, 0, 0), tangent: new Vector3(0, 0, -1), curvature: 0, latSlope: 0, hasLeftRail: true, hasRightRail: true }),
  getNearbyColliders: () => [],
};
const audio = new Proxy({}, { get: () => () => {} });
const p = new VehiclePhysics(spec);
const dt = 1 / 120;
const inp = { throttle: 1, brake: 0, steer: 0, handbrake: 0, neutralRev: false, boost: false };
const step = () => p.step(dt, inp, world, audio, null, null);

let t = 0, t100 = -1;
const marks = [3, 6, 10, 15];
for (let i = 1; i <= 120 * 20; i++) {
  step(); t = i * dt;
  if (t100 < 0 && p.speed * 3.6 >= 100) t100 = t;
  if (marks.includes(i / 120)) console.log(`t=${(i / 120).toFixed(1).padStart(4)}s  v=${(p.speed * 3.6).toFixed(1).padStart(6)} km/h  gear=${p.gear}  rpm=${p.rpm.toFixed(0)}  z=${p.pos.z.toFixed(1)}`);
}
console.log(`0-100 km/h: ${t100.toFixed(2)}s   top: ${p.peakKmh.toFixed(0)} km/h`);
inp.throttle = 0; inp.brake = 1;
let tb = 0; while (p.speed > 0.5 && tb < 20) { step(); tb += dt; }
console.log(`brake to stop: ${tb.toFixed(2)}s  (gear ${p.gear})`);
p.reset(0, 0, 0, 0); inp.brake = 0; inp.throttle = 0.6;
for (let i = 0; i < 960; i++) step();
console.log(`pre-corner ${(p.speed * 3.6).toFixed(0)} km/h`);
inp.steer = 1; for (let i = 0; i < 240; i++) step();
console.log(`after 2s left: yaw=${p.yaw.toFixed(2)} rad  x=${p.pos.x.toFixed(2)}  gLat=${p.gLat.toFixed(2)}  drift=${p.driftAngleDeg.toFixed(1)} deg  steer=${p.steerAngle.toFixed(3)}`);
