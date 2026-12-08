class_name GameSettings
extends RefCounted
## The player's choices from the setup screen, remembered between runs in user://settings.cfg.

const PATH := "user://settings.cfg"
## Where settings are read and written (tests point this elsewhere).
static var path: String = PATH
const MAX_NAME := 14

var driver_name: String = "DRIVER"
var car_id: String = ""
var compound: int = 1
var time_idx: int = 0
var manual: bool = false
var tc_mode: int = 1
## GraphicsQuality preset: -1 = automatic, 0..3 = LOW..ULTRA.
var quality: int = GraphicsQuality.AUTO
var show_fps: bool = true


static func load_saved() -> GameSettings:
	var s := GameSettings.new()
	s.car_id = CarDatabase.default_car().id
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return s
	s.driver_name = clean_name(str(cf.get_value("driver", "name", s.driver_name)))
	s.car_id = str(cf.get_value("setup", "car", s.car_id))
	s.compound = clampi(int(cf.get_value("setup", "compound", s.compound)), 0, TyreModel.NAMES.size() - 1)
	s.time_idx = clampi(int(cf.get_value("setup", "time", s.time_idx)), 0, TimeOfDay.PRESETS.size() - 1)
	s.manual = bool(cf.get_value("setup", "manual", s.manual))
	s.tc_mode = clampi(int(cf.get_value("setup", "tc", s.tc_mode)), 0, 2)
	s.quality = clampi(int(cf.get_value("graphics", "quality", s.quality)), GraphicsQuality.AUTO, GraphicsQuality.NAMES.size() - 1)
	s.show_fps = bool(cf.get_value("graphics", "show_fps", s.show_fps))
	var known := false
	for c in CarDatabase.selectable():
		known = known or c.id == s.car_id
	if not known:
		s.car_id = CarDatabase.default_car().id
	return s


func save() -> void:
	var cf := ConfigFile.new()
	cf.set_value("driver", "name", driver_name)
	cf.set_value("setup", "car", car_id)
	cf.set_value("setup", "compound", compound)
	cf.set_value("setup", "time", time_idx)
	cf.set_value("setup", "manual", manual)
	cf.set_value("setup", "tc", tc_mode)
	cf.set_value("graphics", "quality", quality)
	cf.set_value("graphics", "show_fps", show_fps)
	cf.save(path)


## Printable, trimmed, upper-case, at most MAX_NAME characters; never empty.
static func clean_name(raw: String) -> String:
	var out := ""
	for ch in raw.strip_edges().to_upper():
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127:
			out += ch
	out = out.substr(0, MAX_NAME).strip_edges()
	return out if out != "" else "DRIVER"
