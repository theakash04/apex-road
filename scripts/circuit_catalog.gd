class_name CircuitCatalog
extends RefCounted
## The circuits you can race on. Both are real layouts taken from OpenStreetMap (see `tools/`), drawn as
## flat roads; the names are plain place names.
##   line_before_turn1  where the start/finish line sits: this far before the end of the main straight
##                      (the first road node of each data file is the start of the first corner).
##   free_only          optional: the circuit has no race, only free practice.
##   open_road          optional: an open road instead of a race circuit: no barriers, grandstands or pit lane, forest on both sides.

const DEFAULT_ID := "buddh"


static func all() -> Array[Dictionary]:
	return [
		{
			"id": "buddh",
			"name": "Buddh International Circuit",
			"short": "BUDDH",
			"path": "res://data/buddh_centerline.json",
			"line_before_turn1": 400.0,
			"corners": 16,
			"blurb": "Long straights, a tight hairpin and a double-apex sweeper. A test of braking.",
			"level": "MEDIUM",
		},
		{
			"id": "spielberg",
			"name": "Spielberg Circuit",
			"short": "SPIELBERG",
			"path": "res://data/spielberg_centerline.json",
			"line_before_turn1": 370.0,
			"corners": 10,
			"blurb": "The easy one: few corners and long straights. Great for learning.",
			"level": "EASY",
		},
		{
			"id": "monza",
			"name": "Monza Circuit",
			"short": "MONZA",
			"path": "res://data/monza_centerline.json",
			"line_before_turn1": 520.0,
			"corners": 11,
			"blurb": "The temple of speed: flat-out straights, heavy braking into tight chicanes and the long Parabolica.",
			"level": "MEDIUM",
		},
		{
			"id": "barcelona",
			"name": "Barcelona-Catalunya Circuit",
			"short": "BARCELONA",
			"path": "res://data/barcelona_centerline.json",
			"line_before_turn1": 520.0,
			"corners": 14,
			"blurb": "The testing track everyone knows: a long start straight, a fast first corner and a technical middle sector.",
			"level": "MEDIUM",
		},
		{
			"id": "bahrain",
			"name": "Sakhir Circuit",
			"short": "SAKHIR",
			"path": "res://data/bahrain_centerline.json",
			"line_before_turn1": 520.0,
			"corners": 15,
			"blurb": "A desert night-race classic: a long start straight into heavy braking, with plenty of stop-start corners.",
			"level": "MEDIUM",
		},
		{
			"id": "highway",
			"name": "Endless Highway",
			"short": "HIGHWAY",
			"path": "res://data/open_road_centerline.json",
			"line_before_turn1": 400.0,
			"corners": 2,
			"blurb": "A road that never seems to end: 33 km of long, gentle bends through the forest. Free drive only; there is no race here.",
			"level": "FREE DRIVE",
			"free_only": true,
			"open_road": true,
		},
	]


static func by_id(id: String) -> Dictionary:
	for c in all():
		if c.id == id:
			return c
	return all()[0]


static func ids() -> Array[String]:
	var out: Array[String] = []
	for c in all():
		out.append(c.id)
	return out


## Whether a circuit only allows free practice (no race).
static func is_free_only(id: String) -> bool:
	return bool(by_id(id).get("free_only", false))


## Whether a circuit is an open road (no barriers, pit lane or stands).
static func is_open_road(id: String) -> bool:
	return bool(by_id(id).get("open_road", false))
