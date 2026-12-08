// Third-octave band levels (dB re full scale) of the original (ref_*.wav) vs the port (gd_*.wav) for the same states.
// Usage: node compare_audio.mjs <dir>. See render_original_audio.mjs.
import fs from "fs";
const SR = 44100, dir = process.argv[2];
function readWav(p) { const b = fs.readFileSync(p); const n = (b.length - 44) >> 1; const d = new Float32Array(n); for (let i = 0; i < n; i++) d[i] = b.readInt16LE(44 + 2 * i) / 32768; return d; }
function fft(re, im) { const n = re.length; for (let i = 1, j = 0; i < n; i++) { let bit = n >> 1; for (; j & bit; bit >>= 1) j ^= bit; j ^= bit; if (i < j) { [re[i], re[j]] = [re[j], re[i]]; [im[i], im[j]] = [im[j], im[i]]; } }
  for (let len = 2; len <= n; len <<= 1) { const ang = -2 * Math.PI / len, wr = Math.cos(ang), wi = Math.sin(ang); for (let i = 0; i < n; i += len) { let cr = 1, ci = 0; for (let k = 0; k < len / 2; k++) { const a = i + k, b = i + k + len / 2; const tr = re[b] * cr - im[b] * ci, ti = re[b] * ci + im[b] * cr; re[b] = re[a] - tr; im[b] = im[a] - ti; re[a] += tr; im[a] += ti; const t = cr * wr - ci * wi; ci = cr * wi + ci * wr; cr = t; } } } }
const centres = [63, 125, 250, 500, 1000, 2000, 4000, 8000, 12000];
function bands(d) { const N = 65536, s = Math.max(0, d.length - N - 1000); const re = new Float64Array(N), im = new Float64Array(N);
  for (let i = 0; i < N; i++) re[i] = (d[s + i] || 0) * (0.5 - 0.5 * Math.cos(2 * Math.PI * i / (N - 1))); fft(re, im);
  const out = []; for (const c of centres) { let e = 0; const lo = c / 2 ** (1 / 6), hi = c * 2 ** (1 / 6); for (let k = Math.ceil(lo * N / SR); k <= Math.floor(hi * N / SR); k++) e += (re[k] ** 2 + im[k] ** 2); out.push(10 * Math.log10(e * 2 / (N * N * 0.375) + 1e-20)); } return out; }
const names = ["idle", "r3000", "r6000", "r9000", "coast4000", "squeal", "gravel", "wind"];
console.log("band Hz      " + centres.map((c) => String(c).padStart(6)).join(" "));
for (const n of names) { const r = bands(readWav(`${dir}/ref_${n}.wav`)), g = bands(readWav(`${dir}/gd_${n}.wav`));
  console.log(n.padEnd(10) + " ref " + r.map((v) => v.toFixed(0).padStart(6)).join(" ")); console.log("           gd  " + g.map((v) => v.toFixed(0).padStart(6)).join(" ")); console.log("           dif " + g.map((v, i) => (v - r[i]).toFixed(0).padStart(6)).join(" ")); }
