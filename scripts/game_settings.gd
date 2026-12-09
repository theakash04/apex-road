class_name GameSettings
extends RefCounted
## The player's choices from the setup screen, remembered between runs in user://settings.cfg.

const PATH := "user://settings.cfg"
## Where settings are read and written (tests point this elsewhere).
static var path: String = PATH
const MAX_NAME := 14

var driver_name: String = "DRIVER"
var car_id: String = ""
## The class being played: "open" (open-wheel) or "gt". It follows the car; `pick_series` / `set_car` keep them together.
var series: String = "open"
## The car last used in each class, so going back to a class brings its car back.
var car_open: String = ""
var car_gt: String = ""
var compound: int = 1
var time_idx: int = 0
var manual: bool = false
var tc_mode: int = 1
## GraphicsQuality preset: -1 = automatic, 0..3 = LOW..ULTRA.
var quality: int = GraphicsQuality.AUTO
var show_fps: bool = true
## 0 = RACE, 1 = FREE PRACTICE (RaceRules.Session).
var session: int = 0
## Index into RaceRules.LAP_OPTIONS.
var laps_idx: int = 1
## Free-practice options (they only apply in free practice; a race always uses the full rules).
var free_damage: bool = true
var free_penalties: bool = true
var free_tyre_wear: bool = true
## The circuit to race on (CircuitCatalog id).
var circuit_id: String = CircuitCatalog.DEFAULT_ID
## Car setup (CarSetup): wing steps, brake bias in percent to the front (-1 = the car's own), gearing steps.
var tune_front_wing: int = 0
var tune_rear_wing: int = 0
var tune_bias: int = -1
var tune_gear: int = 0
var driver_number: int = 7
## Index into HELMETS.
var helmet: int = 0
## Your records on the selected circuit (seconds, -1 = none): best valid lap, and best race time per race length.
var best_lap: float = -1.0
var best_race: Dictionary = {}    # laps (int) -> total time (float)
var races_finished: int = 0
## Records of the other circuit / class pairs, kept so saving does not lose them: key (`rec_key`) -> {lap, races, race: {laps: time}}.
var _other_records: Dictionary = {}

const HELMETS: Array[Color] = [
	Color(0.93, 0.93, 0.95), Color(1.0, 0.2, 0.16), Color(1.0, 0.72, 0.1), Color(0.2, 0.62, 1.0),
	Color(0.22, 0.85, 0.45), Color(0.76, 0.42, 1.0), Color(1.0, 0.45, 0.1), Color(0.08, 0.08, 0.1),
]
const HELMET_NAMES: Array[String] = ["WHITE", "RED", "GOLD", "BLUE", "GREEN", "VIOLET", "ORANGE", "BLACK"]
## Old saves used these ids.
const LEGACY_CARS := {"rb22": "ar26", "rb19": "ar23"}


static func load_saved() -> GameSettings:
	var s := GameSettings.new()
	s.car_id = CarDatabase.default_car().id
	s.car_open = CarDatabase.default_in("open").id
	s.car_gt = CarDatabase.default_in("gt").id
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return s
	s.driver_name = clean_name(str(cf.get_value("driver", "name", s.driver_name)))
	s.car_id = str(cf.get_value("setup", "car", s.car_id))
	s.car_open = str(cf.get_value("setup", "car_open", s.car_open))
	s.car_gt = str(cf.get_value("setup", "car_gt", s.car_gt))
	s.compound = clampi(int(cf.get_value("setup", "compound", s.compound)), 0, TyreModel.NAMES.size() - 1)
	s.time_idx = clampi(int(cf.get_value("setup", "time", s.time_idx)), 0, TimeOfDay.PRESETS.size() - 1)
	s.manual = bool(cf.get_value("setup", "manual", s.manual))
	s.tc_mode = clampi(int(cf.get_value("setup", "tc", s.tc_mode)), 0, 2)
	s.quality = clampi(int(cf.get_value("graphics", "quality", s.quality)), GraphicsQuality.AUTO, GraphicsQuality.NAMES.size() - 1)
	s.show_fps = bool(cf.get_value("graphics", "show_fps", s.show_fps))
	s.session = clampi(int(cf.get_value("setup", "session", s.session)), 0, 1)
	s.laps_idx = clampi(int(cf.get_value("setup", "laps", s.laps_idx)), 0, RaceRules.LAP_OPTIONS.size() - 1)
	s.free_damage = bool(cf.get_value("free", "damage", s.free_damage))
	s.free_penalties = bool(cf.get_value("free", "penalties", s.free_penalties))
	s.free_tyre_wear = bool(cf.get_value("free", "tyre_wear", s.free_tyre_wear))
	s.tune_front_wing = clampi(int(cf.get_value("tune", "front_wing", s.tune_front_wing)), CarSetup.WING_MIN, CarSetup.WING_MAX)
	s.tune_rear_wing = clampi(int(cf.get_value("tune", "rear_wing", s.tune_rear_wing)), CarSetup.WING_MIN, CarSetup.WING_MAX)
	s.tune_bias = int(cf.get_value("tune", "bias", s.tune_bias))
	s.tune_gear = clampi(int(cf.get_value("tune", "gear", s.tune_gear)), CarSetup.GEAR_MIN, CarSetup.GEAR_MAX)
	s.driver_number = clampi(int(cf.get_value("driver", "number", s.driver_number)), 0, 99)
	s.helmet = clampi(int(cf.get_value("driver", "helmet", s.helmet)), 0, HELMETS.size() - 1)
	s.circuit_id = CircuitCatalog.by_id(str(cf.get_value("setup", "circuit", s.circuit_id))).id
	if s.session_locked():
		s.session = 1
	if LEGACY_CARS.has(s.car_id):
		s.car_id = LEGACY_CARS[s.car_id]
	var known := false
	for c in CarDatabase.selectable():
		known = known or c.id == s.car_id
	if not known:
		s.car_id = CarDatabase.default_car().id
	# Each class remembers its own car; a bad or mismatched entry falls back to the class's first car.
	if CarDatabase.series_of(s.car_open) != "open" or CarDatabase.by_id(s.car_open).id != s.car_open:
		s.car_open = CarDatabase.default_in("open").id
	if CarDatabase.series_of(s.car_gt) != "gt" or CarDatabase.by_id(s.car_gt).id != s.car_gt:
		s.car_gt = CarDatabase.default_in("gt").id
	s.series = CarDatabase.series_of(s.car_id)
	s._remember_car()
	for key in all_keys():
		var rec := _read_records(cf, key)
		if key == s.rec_key_now():
			s.best_lap = rec.lap
			s.races_finished = rec.races
			s.best_race = rec.race
		else:
			s._other_records[key] = rec
	return s


func save() -> void:
	var cf := ConfigFile.new()
	cf.set_value("driver", "name", driver_name)
	cf.set_value("setup", "car", car_id)
	cf.set_value("setup", "car_open", car_open)
	cf.set_value("setup", "car_gt", car_gt)
	cf.set_value("setup", "compound", compound)
	cf.set_value("setup", "time", time_idx)
	cf.set_value("setup", "manual", manual)
	cf.set_value("setup", "tc", tc_mode)
	cf.set_value("graphics", "quality", quality)
	cf.set_value("graphics", "show_fps", show_fps)
	cf.set_value("setup", "session", session)
	cf.set_value("setup", "laps", laps_idx)
	cf.set_value("free", "damage", free_damage)
	cf.set_value("free", "penalties", free_penalties)
	cf.set_value("free", "tyre_wear", free_tyre_wear)
	cf.set_value("tune", "front_wing", tune_front_wing)
	cf.set_value("tune", "rear_wing", tune_rear_wing)
	cf.set_value("tune", "bias", tune_bias)
	cf.set_value("tune", "gear", tune_gear)
	cf.set_value("driver", "number", driver_number)
	cf.set_value("driver", "helmet", helmet)
	cf.set_value("setup", "circuit", circuit_id)
	_write_records(cf, rec_key_now(), {"lap": best_lap, "races": races_finished, "race": best_race})
	for key: String in _other_records:
		if key != rec_key_now():
			_write_records(cf, key, _other_records[key])
	cf.save(path)


## The setup chosen in the garage, for a car (brake bias falls back to the car's own).
func setup_for(spec: CarSpec) -> CarSetup:
	var s := CarSetup.for_car(spec)
	s.front_wing = tune_front_wing
	s.rear_wing = tune_rear_wing
	s.gearing = tune_gear
	if tune_bias >= 0:
		s.brake_bias = tune_bias
	s.clamp_values()
	return s


func reset_setup() -> void:
	tune_front_wing = 0
	tune_rear_wing = 0
	tune_bias = -1
	tune_gear = 0


## Records are kept per circuit and per class: open-wheel laps and GT laps are never mixed. The key of the open-wheel
## records is the circuit id itself (so old saves still load), the GT ones add "_gt".
static func rec_key(cid: String, ser: String) -> String:
	return cid if ser == "open" else cid + "_gt"


static func all_keys() -> Array[String]:
	var out: Array[String] = []
	for cid in CircuitCatalog.ids():
		out.append(rec_key(cid, "open"))
		out.append(rec_key(cid, "gt"))
	return out


func rec_key_now() -> String:
	return rec_key(circuit_id, series)


## Best valid lap on a circuit (-1 = none yet) in the class being played.
func best_lap_of(id: String) -> float:
	if id == circuit_id:
		return best_lap
	var rec: Dictionary = _other_records.get(rec_key(id, series), {})
	return float(rec.get("lap", -1.0))


## Swap to the records of another circuit / class pair; the current ones are kept for later.
func _swap_records(new_key: String) -> void:
	var old_key := rec_key_now()
	if new_key == old_key:
		return
	_other_records[old_key] = {"lap": best_lap, "races": races_finished, "race": best_race}
	var rec: Dictionary = _other_records.get(new_key, {"lap": -1.0, "races": 0, "race": {}})
	_other_records.erase(new_key)
	best_lap = rec.lap
	races_finished = rec.races
	best_race = rec.race


## Choose another circuit: its own records replace the current ones (which are kept for later).
func switch_circuit(id: String) -> void:
	id = CircuitCatalog.by_id(id).id
	if id == circuit_id:
		return
	_swap_records(rec_key(id, series))
	circuit_id = id
	if session_locked():
		session = 1


## Choose the class to play ("open" or "gt"): its last car and its records come back.
func pick_series(ser: String) -> void:
	ser = "gt" if ser == "gt" else "open"
	if ser == series:
		return
	_swap_records(rec_key(circuit_id, ser))
	series = ser
	car_id = car_gt if ser == "gt" else car_open


## Choose a car; the class follows it.
func set_car(id: String) -> void:
	var ser := CarDatabase.series_of(id)
	if ser != series:
		pick_series(ser)
	car_id = CarDatabase.by_id(id).id
	_remember_car()


func _remember_car() -> void:
	if series == "gt":
		car_gt = car_id
	else:
		car_open = car_id


## The records section of a key. The first circuit's open-wheel records keep the original section name.
static func _section(key: String) -> String:
	return "records" if key == CircuitCatalog.DEFAULT_ID else "records_" + key


static func _read_records(cf: ConfigFile, cid: String) -> Dictionary:
	var sec := _section(cid)
	var race := {}
	for laps: int in RaceRules.LAP_OPTIONS:
		var t := float(cf.get_value(sec, "race_%d" % laps, -1.0))
		if t > 0.0:
			race[laps] = t
	return {
		"lap": float(cf.get_value(sec, "best_lap", -1.0)),
		"races": int(cf.get_value(sec, "races", 0)),
		"race": race,
	}


static func _write_records(cf: ConfigFile, cid: String, rec: Dictionary) -> void:
	var sec := _section(cid)
	cf.set_value(sec, "best_lap", rec.lap)
	cf.set_value(sec, "races", rec.races)
	for laps: int in rec.race:
		cf.set_value(sec, "race_%d" % laps, rec.race[laps])


## A free-drive circuit (the open road) has no race: the session is always free practice there.
func session_locked() -> bool:
	return CircuitCatalog.is_free_only(circuit_id)


func race_laps() -> int:
	return RaceRules.LAP_OPTIONS[clampi(laps_idx, 0, RaceRules.LAP_OPTIONS.size() - 1)]


## Damage, penalties and tyre wear are only switched off in free practice.
func damage_on() -> bool:
	return session == 0 or free_damage


func penalties_on() -> bool:
	return not CircuitCatalog.is_open_road(circuit_id) and (session == 0 or free_penalties)


func tyre_wear_on() -> bool:
	return session == 0 or free_tyre_wear


func helmet_color() -> Color:
	return HELMETS[clampi(helmet, 0, HELMETS.size() - 1)]


## Remember a finished session. Returns which records it broke: {"lap": bool, "race": bool}.
func record_result(result: Dictionary) -> Dictionary:
	var broke := {"lap": false, "race": false}
	var lap: float = result.best_lap
	if lap > 0.0 and (best_lap < 0.0 or lap < best_lap):
		best_lap = lap
		broke.lap = true
	if result.status == "FINISHED" and int(result.session) == 0:
		races_finished += 1
		var laps: int = result.total_laps
		var t: float = result.total_time
		if not best_race.has(laps) or t < float(best_race[laps]):
			best_race[laps] = t
			broke.race = true
	save()
	return broke


## Printable, trimmed, upper-case, at most MAX_NAME characters; never empty.
static func clean_name(raw: String) -> String:
	var out := ""
	for ch in raw.strip_edges().to_upper():
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127:
			out += ch
	out = out.substr(0, MAX_NAME).strip_edges()
	return out if out != "" else "DRIVER"
