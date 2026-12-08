// Builds data/buddh_centerline.json: the Buddh International Circuit centre
// line, from OpenStreetMap (highway=raceway ways), chained into one closed loop
// in the direction of travel.
//
//   node tools/fetch_buddh.js                 # query Overpass, write the file
//   node tools/fetch_buddh.js overpass.json   # reuse a saved Overpass response
//
// Data (c) OpenStreetMap contributors, ODbL: https://www.openstreetmap.org/copyright
const fs = require("fs");
const path = require("path");

const OUT = path.join(__dirname, "../data/buddh_centerline.json");
const QUERY = '[out:json][timeout:25];way["highway"="raceway"](28.340,77.520,28.360,77.545);out geom;';
const ENDPOINTS = [
  "https://overpass-api.de/api/interpreter",
  "https://overpass.private.coffee/api/interpreter",
];

async function fetchOverpass() {
  for (let attempt = 0; attempt < 5; attempt++) {
    for (const url of ENDPOINTS) {
      try {
        const res = await fetch(url, {
          method: "POST",
          headers: { "User-Agent": "apex-roads-godot-port/0.1", "Content-Type": "application/x-www-form-urlencoded" },
          body: "data=" + encodeURIComponent(QUERY),
        });
        const text = await res.text();
        if (text.includes('"elements"')) return JSON.parse(text);
      } catch (e) { /* try next */ }
    }
    await new Promise((r) => setTimeout(r, 15000 * (attempt + 1)));
  }
  throw new Error("Overpass unavailable; try again later");
}

(async () => {
  const src = process.argv[2] ? JSON.parse(fs.readFileSync(process.argv[2], "utf8")) : await fetchOverpass();
  const ways = src.elements.filter((e) => e.type === "way" && e.tags && e.tags.oneway === "yes");

  // Follow the one-way chain that starts at Turn 1 until it closes. The
  // main-straight/pit-lane duplicate and the run-off links never start where a
  // loop way ends, so they drop out on their own.
  const byStart = new Map(ways.map((w) => [w.nodes[0], w]));
  const first = ways.find((w) => w.tags["raceway:corner_number"] === "1");
  if (!first) throw new Error("Turn 1 way not found");
  const loop = [];
  let w = first;
  do {
    loop.push(w);
    w = byStart.get(w.nodes[w.nodes.length - 1]);
    if (!w) throw new Error("Loop is not closed");
  } while (w !== first);

  const points = [];
  for (const way of loop) {
    way.geometry.forEach((p, i) => {
      if (i === 0 && points.length) return; // shared node with the previous way
      points.push([+p.lat.toFixed(7), +p.lon.toFixed(7)]);
    });
  }
  points.pop(); // last point == first point
  fs.writeFileSync(OUT, JSON.stringify({
    name: "Buddh International Circuit",
    source: "OpenStreetMap contributors (ODbL), highway=raceway ways, chained in direction of travel",
    turn1_index: 0,
    points,
  }) + "\n");
  console.log(`wrote ${points.length} points from ${loop.length} ways to ${OUT}`);
})();
