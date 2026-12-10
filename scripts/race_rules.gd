class_name RaceRules
extends RefCounted
## Race control: the rules of a race weekend, applied to one car.
##
## Two sessions:
##   RACE      A fixed number of laps from a standing start. Time penalties are added to your
##             race time, a badly damaged or stranded car retires (DNF), and crossing the line
##             after the last lap shows the chequered flag and the classification.
##   PRACTICE  No lap limit and no retirements. Laps still count (and can be deleted), and
##             the pit stop works anywhere you are stopped.
##
## Rules (modelled on how open-wheel racing is run, with generic wording):
##   * TRACK LIMITS  All four wheels beyond the white line = the lap is deleted and you get a
##                   warning. The third warning is a 5 s time penalty and the count restarts.
##   * DAMAGE        Serious structural damage (a badly hurt corner or 75 % overall) shows the
##                   black-and-orange flag: pit for repairs before the end of the lap or you are
##                   retired. 100 % damage (a destroyed corner or a wrecked car) retires at once.
##                   Wing damage alone is not structural. The repair takes time in the pit box.
##   * STOPPED CAR   Stationary on the track for 20 s = retired. A warning starts at 10 s.
##   * PIT LANE      Enter by the entry road on the left of the main straight. The speed limit is
##                   80 km/h from the entry to the exit; going faster is a 5 s penalty (once per
##                   visit). The track-limit line does not apply there.
##   * PIT STOP      Stop inside the marked pit box in the pit lane and choose tyres
##                   (1 SOFT, 2 MEDIUM, 3 HARD, or P for the next set). Tyres take 2.4 s and
##                   repairs about 10 s per 100 % damage, while the car is held.
##   * SERVING       Time penalties (track limits, pit-lane speeding) are owed until you serve them:
##                   in the pit box the car first stands still for the penalty seconds (nothing may
##                   be done to it), then the crew work. A served penalty is not added to your
##                   race time; penalties still owed at the flag are. The 20 s tyre-rule penalty
##                   cannot be served and is always added.
##   * TYRE RULE     In a race of three laps or more you must use two different compounds, or
##                   you get a 20 s penalty at the flag.
##   * CHEQUERED FLAG Race time = time from lights out to the line after the final lap, plus
##                   penalties.
##
## `update` is called once per physics step with the car and its road projection.

signal message(text: String, severity: int)      ## race-control message; see Severity
signal phase_changed(phase: int)
signal pit_stop_started(seconds: float)
signal pit_stop_finished
signal lap_deleted
signal finished(result: Dictionary)              ## chequered flag or retirement

enum Session { RACE, PRACTICE }
enum Phase { GRID, RACING, FINISHED, RETIRED }
enum Severity { INFO, GOOD, WARNING, PENALTY }

const LINE_LAT := CircuitWorld.ROAD_HALF - 0.45      # the white line, metres from the centre line
const STRIKES_PER_PENALTY := 3
const PENALTY_SECONDS := 5.0
const TYRE_RULE_PENALTY := 20.0
const TYRE_RULE_MIN_LAPS := 3
const SUSPENSION_FAILURE := 1.0
const FLAG_CORNER := 0.6                              # a corner this damaged is a structural problem: black-and-orange flag
const FLAG_TOTAL := 0.75
const STOPPED_KMH := 4.0
const STOPPED_WARN := 10.0
const STOPPED_RETIRE := 20.0
const PIT_TYRE_SECONDS := 2.4
const PIT_REPAIR_SECONDS := 10.0                      # per 1.0 of damage
const PIT_BOX_LENGTH := 14.0
const PIT_BOX_FROM := -PitLane.BOX_TO                  # box lateral range (left of the road: the work lane)
const PIT_BOX_TO := -PitLane.BOX_FROM
const PIT_BOX_AFTER_LINE := PitLane.BOX_R             # box centre, metres after the start line
const PIT_SPEED_LIMIT_KMH := PitLane.SPEED_LIMIT_KMH
const PIT_SPEEDING_PENALTY := 5.0
const LAP_OPTIONS: Array[int] = [1, 3, 5, 10]
const SESSION_NAMES: Array[String] = ["RACE", "FREE PRACTICE"]

var session: Session = Session.RACE
var total_laps: int = 3
var phase: Phase = Phase.GRID
var race_time: float = 0.0
## Penalty seconds that will be added to the race time: the ones still owed plus the ones that cannot be served.
var penalty_seconds: float = 0.0
## Seconds owed that a pit stop can still serve (part of penalty_seconds).
var penalty_owed: float = 0.0
## Seconds already served in a pit stop (not added to the race time).
var penalty_served: float = 0.0
## Each entry: {seconds: float, reason: String, lap: int, servable: bool, served: bool}.
var penalties: Array[Dictionary] = []
var warnings: int = 0                 # track-limit strikes towards the next penalty (0..2)
var warnings_total: int = 0
var laps_completed: int = 0
## One entry per finished lap: {time: float, valid: bool}.
var laps: Array[Dictionary] = []
var compounds_used: Array[int] = []
var pit_stops: int = 0
var retire_reason: String = ""
var beyond_line: bool = false         # all four wheels are over the white line right now
## Off on an open road, which has no pit lane.
var pit_enabled: bool = true
var in_pit_box: bool = false
## Free practice can turn penalties off: no warnings, no deleted laps, no time penalties.
var penalties_enabled: bool = true
## Off: leaving the track costs nothing (no deleted laps, no warnings, no time penalty). Pit-lane speeding still counts.
var track_limits_enabled: bool = true
var in_pit_lane: bool = false          # on the pit-lane tarmac (entry road to exit road)
var pit_speeding: bool = false         # over the limit right now
var pit_lane_visits: int = 0
var pit_entry_ahead: float = 9999.0    # metres to the start of the entry road (negative = passed)
var box_ahead: float = 9999.0          # metres to the pit box along the track (negative = passed)
var pit_remaining: float = 0.0
var pit_total: float = 0.0
var pit_work: float = 0.0              # the part of the stop that is tyres and repairs (after the penalty is served)
var stopped_for: float = 0.0
var damage_critical: bool = false
var flag_laps: int = 0                  # laps completed when the black-and-orange flag was shown
var pit_compound: int = -1            # the tyres being fitted while a stop runs
var last_result: Dictionary = {}

var _box_s: float = 0.0
var _speeding_punished: bool = false
var _line_s: float = 0.0
var _length: float = 1.0


func configure(p_session: Session, p_laps: int) -> void:
	session = p_session
	total_laps = clampi(p_laps, 1, 99)


## Where the pit box is: `line_s` is the start line's arc length, `length` the lap length.
func set_track(line_s: float, length: float) -> void:
	_line_s = line_s
	_length = length
	_box_s = fposmod(line_s + PIT_BOX_AFTER_LINE, length)


func box_s() -> float:
	return _box_s


func reset() -> void:
	phase = Phase.GRID
	race_time = 0.0
	penalty_seconds = 0.0
	penalty_owed = 0.0
	penalty_served = 0.0
	penalties.clear()
	warnings = 0
	warnings_total = 0
	laps_completed = 0
	laps.clear()
	compounds_used.clear()
	pit_stops = 0
	retire_reason = ""
	beyond_line = false
	in_pit_box = false
	in_pit_lane = false
	pit_speeding = false
	pit_lane_visits = 0
	_speeding_punished = false
	pit_remaining = 0.0
	pit_total = 0.0
	stopped_for = 0.0
	damage_critical = false
	pit_compound = -1
	last_result = {}


## Lights out (or straight onto the road for a dev shot): the race clock starts.
func begin_race(compound: int) -> void:
	if phase != Phase.GRID:
		return
	phase = Phase.RACING
	compounds_used.clear()
	if compound >= 0:
		compounds_used.append(compound)
	phase_changed.emit(phase)


func is_racing() -> bool:
	return phase == Phase.RACING


func is_over() -> bool:
	return phase == Phase.FINISHED or phase == Phase.RETIRED


func in_pit_stop() -> bool:
	return pit_remaining > 0.0


## The first part of a stop with a penalty owed: the car is held and nothing is done to it yet.
func is_serving_penalty() -> bool:
	return pit_remaining > pit_work and penalty_owed > 0.0


## Race time including penalties, the number the classification uses.
func total_time() -> float:
	return race_time + penalty_seconds


func laps_left() -> int:
	return maxi(total_laps - laps_completed, 0)


## 1-based lap number the driver is on (capped at the race length).
func current_lap(timer: LapTimer) -> int:
	return clampi(maxi(timer.lap, 1), 1, total_laps if session == Session.RACE else 999)


# ---------------------------------------------------------------- per-step update

func update(dt: float, p: VehiclePhysics, proj: RoadProjection, timer: LapTimer) -> void:
	if pit_enabled:
		_check_pit_box(p, proj)
		_check_pit_lane(p, proj)
	if phase == Phase.RACING:
		race_time += dt
		if penalties_enabled and track_limits_enabled:
			_check_track_limits(p, proj, timer)
		else:
			beyond_line = false
		_check_stopped(dt, p)
		if session == Session.RACE:
			_check_damage(p)
	_update_pit_stop(dt, p)


## Whether the car is inside the painted pit box, from its road projection.
func _check_pit_box(p: VehiclePhysics, proj: RoadProjection) -> void:
	var ds := wrapf(proj.s - _box_s, -_length * 0.5, _length * 0.5)
	box_ahead = -ds
	in_pit_box = absf(ds) < PIT_BOX_LENGTH * 0.5 and proj.lat_offset > PIT_BOX_FROM - 0.4 and proj.lat_offset < PIT_BOX_TO + 0.4 \
		and absf(p.speed) < 40.0


## Pit-lane speed limit: one penalty per visit, a warning in practice.
func _check_pit_lane(p: VehiclePhysics, proj: RoadProjection) -> void:
	var r := PitLane.rel(proj.s, _line_s, _length)
	var was := in_pit_lane
	pit_entry_ahead = PitLane.ENTRY_START - r
	in_pit_lane = PitLane.in_lane(r, proj.lat_offset)
	if in_pit_lane and not was:
		pit_lane_visits += 1
		_speeding_punished = false
		message.emit("PIT LANE: SPEED LIMIT %d km/h" % int(PIT_SPEED_LIMIT_KMH), Severity.INFO)
	pit_speeding = in_pit_lane and absf(p.speed) * 3.6 > PIT_SPEED_LIMIT_KMH + PitLane.SPEED_TOLERANCE_KMH
	if pit_speeding and not _speeding_punished and phase == Phase.RACING and penalties_enabled:
		_speeding_punished = true
		if session == Session.RACE:
			add_penalty(PIT_SPEEDING_PENALTY, "SPEEDING IN THE PIT LANE")
		else:
			message.emit("SPEEDING IN THE PIT LANE (%d km/h LIMIT)" % int(PIT_SPEED_LIMIT_KMH), Severity.WARNING)


## All four tyres beyond the white line on the same side = a violation.
func wheels_beyond_line(p: VehiclePhysics, proj: RoadProjection) -> bool:
	var fwd := Vector3(-sin(p.yaw), 0.0, -cos(p.yaw))
	var right := Vector3(cos(p.yaw), 0.0, -sin(p.yaw))
	var hw := p.spec.track_half
	var hl := p.spec.wheelbase * 0.5
	var tw := p.spec.tyre_width_front * 0.5
	var all_right := true
	var all_left := true
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var off: Vector3 = right * (hw * sx) + fwd * (hl * sz)
			var lat: float = proj.lat_offset + off.dot(proj.right)
			all_right = all_right and lat - tw > LINE_LAT
			all_left = all_left and lat + tw < -LINE_LAT
	return all_right or all_left


func _check_track_limits(p: VehiclePhysics, proj: RoadProjection, timer: LapTimer) -> void:
	var out := wheels_beyond_line(p, proj)
	if proj.lat_offset < 0.0 and PitLane.in_zone(PitLane.rel(proj.s, _line_s, _length)):
		out = false          # the pit entry and exit roads are not "off the track"
	if out and not beyond_line:
		# Just went over the line: the lap is deleted right away, one warning per visit.
		if timer.running and not timer.lap_invalid:
			timer.invalidate()
			lap_deleted.emit()
		warnings += 1
		warnings_total += 1
		if session == Session.RACE and warnings >= STRIKES_PER_PENALTY:
			warnings = 0
			add_penalty(PENALTY_SECONDS, "TRACK LIMITS: THIRD WARNING")
		else:
			var shown := warnings if session == Session.RACE else warnings_total
			var of := STRIKES_PER_PENALTY if session == Session.RACE else 0
			message.emit("TRACK LIMITS: LAP DELETED  (WARNING %d%s)" % [shown, "/%d" % of if of > 0 else ""], Severity.WARNING)
	beyond_line = out


func _check_stopped(dt: float, p: VehiclePhysics) -> void:
	if absf(p.speed) * 3.6 < STOPPED_KMH and not in_pit_stop() and not in_pit_box and not in_pit_lane:
		var before := stopped_for
		stopped_for += dt
		if session == Session.RACE:
			if before < STOPPED_WARN and stopped_for >= STOPPED_WARN:
				message.emit("CAR STOPPED: RESUME OR RETIRE", Severity.WARNING)
			if stopped_for >= STOPPED_RETIRE:
				retire("STOPPED ON TRACK")
	else:
		stopped_for = 0.0


## Damage, as race control handles it: serious structural damage gets the black-and-orange flag (the
## car must pit for repairs at the end of the lap it is shown); a car that cannot continue (100 %
## damage, or a corner torn off) is retired; a driver who ignores the flag is retired too. Cosmetic
## damage (a bent wing endplate) never does.
func _check_damage(p: VehiclePhysics) -> void:
	var worst_corner := maxf(p.damage_left, p.damage_right)
	var total := p.damage_total()
	var crit := worst_corner >= FLAG_CORNER or total >= FLAG_TOTAL
	if crit and not damage_critical:
		flag_laps = laps_completed
		message.emit("BLACK AND ORANGE FLAG: PIT FOR REPAIRS THIS LAP", Severity.PENALTY)
	damage_critical = crit
	if worst_corner >= SUSPENSION_FAILURE:
		retire("SUSPENSION FAILURE" + (" (LEFT SIDE)" if p.damage_left >= p.damage_right else " (RIGHT SIDE)"))
	elif total >= 0.999:
		retire("CAR WRECKED")
	elif crit and laps_completed > flag_laps and not in_pit_lane:
		retire("IGNORED BLACK AND ORANGE FLAG")


# ---------------------------------------------------------------- penalties, laps, finish

## A time penalty. `servable` ones stay owed until a pit stop serves them (the car waits in the box);
## the others are added to the race time at once.
func add_penalty(seconds: float, reason: String, servable: bool = true) -> void:
	if not penalties_enabled:
		return
	penalty_seconds += seconds
	var can_serve := servable and session == Session.RACE
	if can_serve:
		penalty_owed += seconds
	penalties.append({"seconds": seconds, "reason": reason, "lap": laps_completed + 1, "servable": can_serve, "served": false})
	if can_serve:
		message.emit("+%d s PENALTY: %s. SERVE IT IN THE PIT BOX" % [int(seconds), reason], Severity.PENALTY)
	else:
		message.emit("+%d s TIME PENALTY: %s" % [int(seconds), reason], Severity.PENALTY)


## The pit stop has held the car for the owed seconds: they no longer count against the race time.
func _serve_penalties() -> void:
	if penalty_owed <= 0.0:
		return
	var served := penalty_owed
	for pen: Dictionary in penalties:
		if pen.servable and not pen.served:
			pen.served = true
	penalty_seconds = maxf(penalty_seconds - served, 0.0)
	penalty_served += served
	penalty_owed = 0.0
	message.emit("PENALTY SERVED (%d s)" % int(served), Severity.GOOD)


## Called when a lap is completed. `valid` is false when the lap was deleted.
func on_lap(time: float, valid: bool, p: VehiclePhysics, sectors: Array = []) -> void:
	if phase != Phase.RACING:
		return
	laps.append({"time": time, "valid": valid, "sectors": sectors.duplicate()})
	laps_completed += 1
	if session == Session.RACE:
		if laps_completed >= total_laps:
			_chequered(p)
		elif laps_completed == total_laps - 1:
			message.emit("FINAL LAP", Severity.INFO)


func _chequered(p: VehiclePhysics) -> void:
	if total_laps >= TYRE_RULE_MIN_LAPS and compounds_used.size() < 2 and p.tyres != null:
		add_penalty(TYRE_RULE_PENALTY, "TYRE RULE: TWO COMPOUNDS REQUIRED", false)
	phase = Phase.FINISHED
	phase_changed.emit(phase)
	message.emit("CHEQUERED FLAG", Severity.GOOD)
	last_result = build_result(p)
	finished.emit(last_result)


## Give up (pause menu) or break the rules of survival.
func retire(reason: String) -> void:
	if phase != Phase.RACING and phase != Phase.GRID:
		return
	retire_reason = reason
	phase = Phase.RETIRED
	phase_changed.emit(phase)
	message.emit("RETIRED: " + reason, Severity.PENALTY)
	last_result = build_result(null)
	finished.emit(last_result)


## End a practice session from the pause menu: show the session summary.
func end_practice(p: VehiclePhysics) -> void:
	if session != Session.PRACTICE or is_over():
		return
	phase = Phase.FINISHED
	phase_changed.emit(phase)
	last_result = build_result(p)
	finished.emit(last_result)


func build_result(p: VehiclePhysics) -> Dictionary:
	var best := -1.0
	for l in laps:
		if l.valid and (best < 0.0 or float(l.time) < best):
			best = l.time
	var status := "FINISHED"
	if phase == Phase.RETIRED:
		status = "DNF"
	elif session == Session.PRACTICE:
		status = "SESSION"
	return {
		"status": status,
		"reason": retire_reason,
		"session": session,
		"total_laps": total_laps,
		"laps_completed": laps_completed,
		"race_time": race_time,
		"penalty_seconds": penalty_seconds,
		"penalty_served": penalty_served,
		"total_time": total_time(),
		"penalties": penalties.duplicate(true),
		"laps": laps.duplicate(true),
		"best_lap": best,
		"pit_stops": pit_stops,
		"compounds": compounds_used.duplicate(),
		"warnings": warnings_total,
		"top_speed": p.peak_kmh if p != null else 0.0,
	}


# ---------------------------------------------------------------- pit stops

## Ask for a pit stop with `compound` (-1 = the next one in the cycle). Returns a message when
## it is refused, or "" when the stop has started.
func request_pit(p: VehiclePhysics, compound: int) -> String:
	if p.tyres == null:
		return "THIS CAR HAS FIXED TYRES"
	if in_pit_stop():
		return "PIT STOP IN PROGRESS"
	if is_over():
		return "THE SESSION IS OVER"
	if absf(p.speed) * 3.6 > 3.0:
		return "STOP FIRST" if session == Session.PRACTICE else "STOP IN THE PIT BOX FIRST"
	if session == Session.RACE and phase == Phase.RACING and not in_pit_box:
		return "NOT IN THE PIT BOX"
	if session == Session.RACE and phase == Phase.GRID:
		return "THE RACE HAS NOT STARTED"
	pit_compound = compound if compound >= 0 else (p.tyres.compound + 1) % TyreModel.NAMES.size()
	pit_work = PIT_TYRE_SECONDS + p.damage_total() * PIT_REPAIR_SECONDS
	# Owed penalties are served first: the car stands still before any work starts.
	var seconds := pit_work + penalty_owed
	pit_total = seconds
	pit_remaining = seconds
	pit_stops += 1
	pit_stop_started.emit(seconds)
	return ""


func _update_pit_stop(dt: float, p: VehiclePhysics) -> void:
	if pit_remaining <= 0.0:
		return
	var was_serving := is_serving_penalty()
	pit_remaining -= dt
	if was_serving and not is_serving_penalty():
		_serve_penalties()
	if pit_remaining <= 0.0:
		pit_remaining = 0.0
		if p.tyres != null:
			p.tyres.fit(pit_compound)
		p.repair()
		if phase == Phase.RACING and not compounds_used.has(pit_compound):
			compounds_used.append(pit_compound)
		damage_critical = false
		stopped_for = 0.0
		message.emit("PIT STOP COMPLETE: %s TYRES" % TyreModel.NAMES[pit_compound], Severity.GOOD)
		pit_stop_finished.emit()
