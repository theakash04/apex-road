class_name PitBox
extends Node3D
## The painted pit box in the work lane of the pit lane, in front of its garage. Stop inside the white rectangle to change tyres and repair
## (see RaceRules.request_pit). The box turns green while the car is in it.

var _fill_mat: StandardMaterial3D
var _line_mat: StandardMaterial3D


## `s` is the arc length of the box centre; `lat_from`/`lat_to` its sides measured to the right (negative = left, where the pit lane is).
func build(world: CircuitWorld, s: float, length: float, lat_from: float, lat_to: float) -> void:
	var slot := world.slot_at(s)
	var yaw: float = slot.yaw
	var pos: Vector3 = slot.pos
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var centre := pos + right * (lat_from + lat_to) * 0.5
	position = centre
	basis = Basis(Vector3.UP, yaw)   # local -Z = travel direction
	var width := lat_to - lat_from

	_fill_mat = StandardMaterial3D.new()
	_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fill_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fill_mat.albedo_color = Color(0.15, 0.45, 1.0, 0.28)
	_fill_mat.no_depth_test = false
	_line_mat = StandardMaterial3D.new()
	_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_mat.albedo_color = Color(0.95, 0.96, 1.0)

	var y := 0.035
	_slab(Vector3(width, 0.012, length), Vector3(0, y, 0), _fill_mat)
	var t := 0.16
	_slab(Vector3(width, 0.014, t), Vector3(0, y + 0.004, -length * 0.5 + t * 0.5), _line_mat)
	_slab(Vector3(width, 0.014, t), Vector3(0, y + 0.004, length * 0.5 - t * 0.5), _line_mat)
	_slab(Vector3(t, 0.014, length), Vector3(-width * 0.5 + t * 0.5, y + 0.004, 0), _line_mat)
	_slab(Vector3(t, 0.014, length), Vector3(width * 0.5 - t * 0.5, y + 0.004, 0), _line_mat)

	var lab := Label3D.new()
	lab.text = "PIT"
	lab.font = UiStyle.title()
	lab.font_size = 160
	lab.pixel_size = 0.012
	lab.modulate = Color(0.95, 0.96, 1.0)
	lab.outline_size = 0
	lab.shaded = false
	lab.double_sided = false
	lab.rotation_degrees = Vector3(-90, 0, 0)       # lying flat, readable from behind (driving direction)
	lab.position = Vector3(0, y + 0.012, 0)
	add_child(lab)


## Green while the car is inside the box and stopped.
func set_active(active: bool) -> void:
	if _fill_mat != null:
		_fill_mat.albedo_color = Color(0.2, 1.0, 0.45, 0.4) if active else Color(0.15, 0.45, 1.0, 0.28)


func _slab(size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi
