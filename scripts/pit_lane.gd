class_name PitLane
extends RefCounted
## Geometry of the pit lane, shared by the physics (barriers), the visuals, the scenery and the rules.
##
## Everything is described by `r`, the distance along the track from the start line (negative before
## it), and by the lateral offset from the centre line (negative = left, where the garages are).
##
##   r:  -230        -170                                    230        290
##        |  entry    |            pit lane                    |   exit   |
##        |  ramp     |  pit wall ##############################  ramp    |
##   track edge       |<- lane 8.6 m wide, garages on its left ->|
##
## The lane is a separate strip of tarmac between the pit wall and the garage fronts. At the entry and
## exit ramps the tarmac widens out of the track edge and there is no pit wall, so cars can move in
## and out. Inside the lane the speed limit applies (see RaceRules).

const ENTRY_START := -230.0     # the ramp starts to widen
const ENTRY_END := -170.0       # fully open; the pit wall begins
const EXIT_START := 230.0       # the pit wall ends; the ramp starts to narrow
const EXIT_END := 290.0         # back to the track
const WALL_IN := 9.0            # the pit wall's track-side face (lateral distance from the centre line)
const WALL_OUT := 9.6           # its pit-side face
const WALL_MID := 9.3
const GARAGE_LAT := 18.2        # outer limit of the lane (the garage fronts are just beyond it)
const FAST_LANE_LAT := 14.2     # the painted line between the fast lane (track side) and the work lane
const SPEED_LIMIT_KMH := 80.0
const SPEED_TOLERANCE_KMH := 3.0
## How far past the track edge a car counts as "in the pit lane" for the speed limit.
const LANE_MIN_LAT := CircuitWorld.ROAD_HALF + 0.9
## The player's pit box: in the work lane, this far after the line.
const BOX_R := 60.0
const BOX_LENGTH := 14.0
const BOX_FROM := 14.5           # lateral distance range of the painted box (to the left)
const BOX_TO := 17.7


static func rel(s: float, start_s: float, length: float) -> float:
	return wrapf(s - start_s, -length * 0.5, length * 0.5)


static func in_zone(r: float) -> bool:
	return r >= ENTRY_START and r <= EXIT_END


## True between the two ramps, where the pit wall stands.
static func has_wall(r: float) -> bool:
	return r >= ENTRY_END and r <= EXIT_START


## 0 = just the track, 1 = the full pit lane width.
static func openness(r: float) -> float:
	if not in_zone(r):
		return 0.0
	return minf(smoothstep(ENTRY_START, ENTRY_END, r), 1.0 - smoothstep(EXIT_START, EXIT_END, r))


## Left edge of the tarmac (a positive distance) at `r`.
static func tarmac_left(r: float) -> float:
	return CircuitWorld.ROAD_HALF + openness(r) * (GARAGE_LAT - CircuitWorld.ROAD_HALF)


## Is this spot in the pit lane (for the speed limit and the track-limits exemption)?
static func in_lane(r: float, lat: float) -> bool:
	return in_zone(r) and lat < -LANE_MIN_LAT and -lat <= tarmac_left(r) + 0.5


## Is this spot on the pit tarmac (any grip penalty for "off road" is skipped)?
static func is_paved(r: float, lat: float) -> bool:
	return in_zone(r) and lat <= 0.0 and -lat <= tarmac_left(r) + 0.3
