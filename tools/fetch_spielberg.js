// Builds data/spielberg_centerline.json: the centre line of the short Styrian circuit near Spielberg,
// from OpenStreetMap (highway=raceway ways), chained into one closed loop in the direction of travel
// and rotated so that point 0 is the start of the first corner (the end of the main straight).
//
//   node tools/fetch_spielberg.js                 # query Overpass, write the file
//   node tools/fetch_spielberg.js overpass.json   # reuse a saved Overpass response
//
// Data (c) OpenStreetMap contributors, ODbL: https://www.openstreetmap.org/copyright
const fs = require("fs");
const path = require("path");

const OUT = path.join(__dirname, "../data/spielberg_centerline.json");
const QUERY = '[out:json][timeout:25];way["highway"="raceway"](47.205,14.745,47.235,14.785);out geom;';
const ENDPOINTS = [
  "https://overpass-api.de/api/interpreter",
  "https://overpass.private.coffee/api/interpreter",
];
// Ways that are not part of the grand-prix loop: the pit lane, the motorcycle long-lap and chicane,
// the south loop, and the links that do not start where a loop way ends.
const EXCLUDE = new Set([289111668, 823820476, 1077423714, 84416610]);
// The loop starts on the way that follows the last corner; the main straight is 560 m long and the
// first corner starts this far (m) after the node where the file's point 0 is taken.
const FIRST_WAY = 822592398;
const START_ARC = 3325; // arc length (m) from the first node of FIRST_WAY to the end of the main straight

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
  const ways = src.elements.filter((e) => e.type === "way" && e.tags && e.tags.oneway === "yes" && !EXCLUDE.has(e.id));
  const byStart = new Map(ways.map((w) => [w.nodes[0], w]));
  let w = ways.find((x) => x.id === FIRST_WAY);
  if (!w) throw new Error("first way not found");
  const loop = [];
  const seen = new Set();
  while (!seen.has(w.id)) {
    seen.add(w.id);
    loop.push(w);
    w = byStart.get(w.nodes[w.nodes.length - 1]);
    if (!w) throw new Error("loop is not closed");
  }
  let points = [];
  for (const way of loop) {
    way.geometry.forEach((p, i) => {
      if (i === 0 && points.length) return;
      points.push([+p.lat.toFixed(7), +p.lon.toFixed(7)]);
    });
  }
  if (points[0][0] === points[points.length - 1][0] && points[0][1] === points[points.length - 1][1]) points.pop();

  // Rotate so point 0 is the last node at or before START_ARC.
  const kx = 111320 * Math.cos((points[0][0] * Math.PI) / 180);
  let arc = 0, k = 0;
  for (let i = 1; i < points.length; i++) {
    arc += Math.hypot((points[i][0] - points[i - 1][0]) * 111320, (points[i][1] - points[i - 1][1]) * kx);
    if (arc <= START_ARC) k = i;
  }
  points = points.slice(k).concat(points.slice(0, k));
  fs.writeFileSync(OUT, JSON.stringify({
    name: "Spielberg Circuit",
    source: "OpenStreetMap contributors (ODbL), highway=raceway ways, chained in direction of travel",
    turn1_index: 0,
    points,
  }) + "\n");
  console.log(`wrote ${points.length} points from ${loop.length} ways to ${OUT}`);
})();
