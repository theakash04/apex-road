// Renders the ORIGINAL EngineAudioSystem (extracted from reference/car.html) offline
// with node-web-audio-api, for several steady states, as ref_<state>.wav (16-bit mono).
// Not a project dependency: install it here when you need this (node_modules is git-ignored).
//   cd tests/reference && npm install --no-save node-web-audio-api
//   node render_original_audio.mjs <out-dir>
// Then render the port's version and diff the third-octave bands:
//   godot --headless --path . --script res://tests/reference/render_port_audio.gd -- --dir=<out-dir> --mix=0
//   node compare_audio.mjs <out-dir>
import fs from "fs";
import { OfflineAudioContext } from "node-web-audio-api";
const SRC = fs.readFileSync(new URL("../../reference/car.html", import.meta.url), "utf8");
const T = 3.0, SR = 44100;

const specStart = SRC.indexOf("const CAR_SPECS = [");
const specEnd = SRC.indexOf("/* ====", specStart);
const specsJs = SRC.slice(specStart, specEnd).replace(/^const CAR_SPECS = /, "").replace(/;\s*$/, "");
const CAR_SPECS = new Function("return " + specsJs)();

const cs = SRC.indexOf("class EngineAudioSystem");
const ce = SRC.indexOf("/* ====", cs);
const clsSrc = SRC.slice(cs, ce).replace("this.updateDistortionCurve(3.6);", "");
const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
const lerp = (a, b, t) => a + (b - a) * t;

function makeClass(seconds) {
  const win = { AudioContext: class extends OfflineAudioContext { constructor() { super(1, Math.round(SR * seconds), SR); } } };
  return new Function("CAR_SPECS", "clamp", "lerp", "window", clsSrc + "; return EngineAudioSystem;")(CAR_SPECS, clamp, lerp, win);
}

function wav(path, data) {
  const buf = Buffer.alloc(44 + data.length * 2);
  buf.write("RIFF", 0); buf.writeUInt32LE(36 + data.length * 2, 4); buf.write("WAVEfmt ", 8);
  buf.writeUInt32LE(16, 16); buf.writeUInt16LE(1, 20); buf.writeUInt16LE(1, 22);
  buf.writeUInt32LE(SR, 24); buf.writeUInt32LE(SR * 2, 28); buf.writeUInt16LE(2, 32); buf.writeUInt16LE(16, 34);
  buf.write("data", 36); buf.writeUInt32LE(data.length * 2, 40);
  for (let i = 0; i < data.length; i++) buf.writeInt16LE(Math.round(clamp(data[i], -1, 1) * 32767), 44 + i * 2);
  fs.writeFileSync(path, buf);
}

const base = { rpm: 950, throttle: 0, limiterCut: false, isShifting: false, boostNorm: 0, speed: 0, gear: 3, tireSlip: 0, offRoad: false, onShoulder: false };
const cases = {
  idle: { rpm: 950, throttle: 0 },
  r3000: { rpm: 3000, throttle: 0.6, speed: 20 },
  r6000: { rpm: 6000, throttle: 1, speed: 50 },
  r9000: { rpm: 9000, throttle: 1, speed: 75 },
  coast4000: { rpm: 4000, throttle: 0, speed: 40 },
  squeal: { rpm: 950, throttle: 0, speed: 40, tireSlip: 1.0 },
  gravel: { rpm: 950, throttle: 0, speed: 40, offRoad: true },
  wind: { rpm: 950, throttle: 0, speed: 70 },
};
const outdir = process.argv[2];
for (const [name, c] of Object.entries(cases)) {
  const EAS = makeClass(T);
  const a = new EAS();
  a.init();
  a.update({ ...base, ...c }, 1 / 60, null);
  const buf = await a.ctx.startRendering();
  const d = buf.getChannelData(0);
  wav(`${outdir}/ref_${name}.wav`, d);
  let acc = 0, pk = 0; const from = d.length >> 1;
  for (let i = from; i < d.length; i++) { acc += d[i] * d[i]; pk = Math.max(pk, Math.abs(d[i])); }
  console.log(name.padEnd(10), "rms", Math.sqrt(acc / (d.length - from)).toFixed(3), "peak", pk.toFixed(3));
}
