class_name RoadProjection
extends RefCounted
## Result of asking a road "where is this world position relative to you?".
## The vehicle physics only ever talks to the road through this structure,
## so a flat test track (stage 1) and the endless winding road (stage 2)
## are interchangeable.

var node_idx: int = 0
## Arc length along the centre line (m). Only closed circuits fill this in;
## it drives lap timing and the minimap.
var s: float = 0.0
## Signed distance from the road centre line. Positive = right of travel direction.
var lat_offset: float = 0.0
var ground_y: float = 0.0
var up: Vector3 = Vector3.UP
var right: Vector3 = Vector3.RIGHT
var tangent: Vector3 = Vector3(0, 0, -1)
var curvature: float = 0.0
## Terrain slope sideways off the road edge (used to detect cliff walls).
var lat_slope: float = 0.0
var has_left_rail: bool = true
var has_right_rail: bool = true
