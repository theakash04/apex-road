// Builds data/<id>_centerline.json from OpenStreetMap (highway=raceway ways, one-way, motor sport): finds the closed
// loop that is closest to the circuit's known lap length, chains the ways in the direction of travel and rotates the
// list so that point 0 is the start of the first corner (the end of the main straight).
//
//   node tools/fetch_circuit.js monza               # query Overpass, write data/monza_centerline.json
//   node tools/fetch_circuit.js monza saved.json    # reuse a saved Overpass response
//
// Data (c) OpenStreetMap contributors, ODbL: https://www.openstreetmap.org/copyright
const fs = require("fs");
const path = require("path");

// bbox: south,west,north,east.  length: official lap length (m), to choose between possible loops.
// first_node: OSM node where the first corner starts.  exclude: way ids that are not part of the grand-prix loop.
const CIRCUITS = {
  monza: { name: "Monza Circuit", bbox: "45.595,9.265,45.635,9.305", length: 5793, first_node: 1828499271, exclude: [38168756] },
  barcelona: { name: "Barcelona-Catalunya Circuit", bbox: "41.560,2.245,41.585,2.275", length: 4657, seed_node: 1300807861, exclude: [] },
  // No first_node: any node of the loop is the seed, and the file is rotated to the end of its longest straight.
  bahrain: { name: "Sakhir Circuit", bbox: "26.020,50.500,26.050,50.525", length: 5412, seed_node: 30957859, exclude: [] },
};
const ENDPOINTS = ["https://overpass-api.de/api/interpreter", "https://overpass.private.coffee/api/interpreter"];

async function fetchOverpass(bbox) {
  const q = `[out:json][timeout:25];way["highway"="raceway"](${bbox});out geom;`;
  for (let attempt = 0; attempt < 6; attempt++) {
    for (const url of ENDPOINTS) {
      try {
        const res = await fetch(url, {
          method: "POST",
          headers: { "User-Agent": "apex-roads-godot-port/0.1", "Content-Type": "application/x-www-form-urlencoded" },
          body: "data=" + encodeURIComponent(q),
        });
        const text = await res.text();
        if (text.includes('"elements"')) return JSON.parse(text);
      } catch (e) { /* try the next endpoint */ }
    }
    await new Promise((r) => setTimeout(r, 10000 * (attempt + 1)));
  }
  throw new Error("Overpass unavailable; try again later");
}

const KX = (lat) => 111320 * Math.cos((lat * Math.PI) / 180);
function wayLength(w) {
  let L = 0;
  for (let i = 1; i < w.geometry.length; i++) {
    const a = w.geometry[i - 1], b = w.geometry[i];
    L += Math.hypot((b.lat - a.lat) * 111320, (b.lon - a.lon) * KX(a.lat));
  }
  return L;
}

(async () => {
  const id = process.argv[2];
  const cfg = CIRCUITS[id];
  if (!cfg) throw new Error("unknown circuit; choose one of " + Object.keys(CIRCUITS).join(", "));
  const src = process.argv[3] ? JSON.parse(fs.readFileSync(process.argv[3], "utf8")) : await fetchOverpass(cfg.bbox);
  const skip = new Set(cfg.exclude);
  const ways = src.elements.filter((e) => {
    if (e.type !== "way" || skip.has(e.id) || !e.tags) return false;
    const t = e.tags;
    if (t.historic === "ruins" || t.oneway !== "yes" || t.sport === "karting" || t.raceway === "pit_lane" || t.surface === "unpaved" || t.surface === "dirt") return false;
    if (/pit ?lane|circuit ?pit/i.test(t.name || "") || /moto/i.test(t.name || "")) return false;
    return true;
  });
  const out = new Map();
  for (const w of ways) {
    const k = w.nodes[0];
    if (!out.has(k)) out.set(k, []);
    out.get(k).push(w);
  }
  // Depth-first search for closed loops through the first-corner node; keep the one nearest the real lap length.
  let best = null;
  const start = cfg.first_node || cfg.seed_node;
  const lens = new Map(ways.map((w) => [w.id, wayLength(w)]));
  let budget = 2000000;
  function dfs(node, path, total, used) {
    if (budget-- <= 0) return;
    if (total > cfg.length * 1.12) return;
    for (const w of out.get(node) || []) {
      if (used.has(w.id)) continue;
      const end = w.nodes[w.nodes.length - 1];
      const L = total + lens.get(w.id);
      path.push(w);
      if (end === start) {
        if (!best || Math.abs(L - cfg.length) < Math.abs(best.len - cfg.length)) best = { len: L, ways: path.slice() };
      } else {
        used.add(w.id);
        dfs(end, path, L, used);
        used.delete(w.id);
      }
      path.pop();
    }
  }
  if (!start) throw new Error("set first_node in CIRCUITS first (nodes at the start of each way: use tools/fetch_circuit.js " + id + " --list)");
  dfs(start, [], 0, new Set());
  if (!best) throw new Error("no closed loop found through node " + start);
  const points = [];
  for (const way of best.ways) {
    way.geometry.forEach((p, i) => {
      if (i === 0 && points.length) return;
      points.push([+p.lat.toFixed(7), +p.lon.toFixed(7)]);
    });
  }
  if (points[0][0] === points[points.length - 1][0] && points[0][1] === points[points.length - 1][1]) points.pop();
  if (!cfg.first_node) {
    // Rotate so point 0 is where the longest straight (heading steady over 60 m either side) ends.
    const n = points.length;
    const xy = points.map((p) => [(p[1] - points[0][1]) * KX(points[0][0]), (p[0] - points[0][0]) * 111320]);
    const head = (i) => { const a = xy[i % n], b = xy[(i + 1) % n]; return Math.atan2(b[1] - a[1], b[0] - a[0]); };
    const straight = new Array(n).fill(false);
    for (let i = 0; i < n; i++) {
      let L = 0, j = i, dh = 0;
      const h0 = head(i);
      while (L < 80 && j < i + n) { const a = xy[j % n], b = xy[(j + 1) % n]; L += Math.hypot(b[0] - a[0], b[1] - a[1]); dh = Math.max(dh, Math.abs(Math.atan2(Math.sin(head(j) - h0), Math.cos(head(j) - h0)))); j++; }
      straight[i] = dh < 0.045;
    }
    let bestRun = 0, bestEnd = 0, run = 0, runLen = 0;
    for (let i = 0; i < 2 * n; i++) {
      if (straight[i % n]) { const a = xy[i % n], b = xy[(i + 1) % n]; run++; runLen += Math.hypot(b[0] - a[0], b[1] - a[1]); if (runLen > bestRun) { bestRun = runLen; bestEnd = (i + 1) % n; } } else { run = 0; runLen = 0; }
    }
    points.push(...points.splice(0, bestEnd));
    console.log(`main straight ~${Math.round(bestRun)} m, point 0 moved to its end`);
  }
  const file = path.join(__dirname, `../data/${id}_centerline.json`);
  fs.writeFileSync(file, JSON.stringify({
    name: cfg.name,
    source: "OpenStreetMap contributors (ODbL), highway=raceway ways, chained in direction of travel",
    turn1_index: 0,
    points,
  }) + "\n");
  console.log(`${id}: ${best.ways.length} ways, ${Math.round(best.len)} m (official ${cfg.length} m), ${points.length} points -> ${file}`);
})();
