class_name SkidMarks
extends MultiMeshInstance3D
## Rubber left on the road by locked or spinning tyres: a ring of flat dark quads that the oldest
## marks are overwritten in. One draw call for all of them.

const MAX_MARKS := 2600
var _next: int = 0
var _used: int = 0


func _init() -> void:
	name = "SkidMarks"
	var quad := PlaneMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.0, 0.0, 0.0, 1.0)
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 2
	quad.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = MAX_MARKS
	mm.visible_instance_count = 0
	multimesh = mm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# One huge box so the whole ring is never culled by its (moving) bounds.
	custom_aabb = AABB(Vector3(-4000, -5, -4000), Vector3(8000, 10, 8000))


## A mark centred at `at`, pointing along the direction `yaw` (the car's travel), `len` metres long.
func add(at: Vector3, yaw: float, width: float, len: float, alpha: float) -> void:
	var basis := Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(width, 1.0, len))
	multimesh.set_instance_transform(_next, Transform3D(basis, at))
	multimesh.set_instance_color(_next, Color(0.02, 0.02, 0.025, clampf(alpha, 0.0, 0.7)))
	_next = (_next + 1) % MAX_MARKS
	_used = mini(_used + 1, MAX_MARKS)
	multimesh.visible_instance_count = _used


func clear() -> void:
	_next = 0
	_used = 0
	multimesh.visible_instance_count = 0
