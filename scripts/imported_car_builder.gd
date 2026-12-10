class_name ImportedCarBuilder
extends RefCounted
## Builds a CarModel from a downloaded 3D model (a .glb under assets/cars, see assets/cars/CREDITS.md).
##
## The model only has to follow two conventions: the wheels are separate meshes with "wheel" in their name
## ("Front" in the name for the front ones), and the car is the right way up. Everything else is worked out here:
##   - the model is turned so the nose points to -Z and scaled to `spec.body_length`;
##   - a mesh that holds both wheels of an axle (the rear pair in these models) is split into two wheels;
##   - the wheels are re-made as steering pivots with a spinning child, as `CarModel.update_visuals` expects, and
##     scaled to the physics wheel radius (`spec.wheel_radius`) so the spin matches the road speed;
##   - the paint materials (`spec.paint_materials`) take `spec.body_color`, the glass and brake lights are tuned;
##   - a steering wheel and a race-number roundel on each door are added.

const WHEEL_MIN_SCALE := 0.8
const WHEEL_MAX_SCALE := 1.6


static func build(m: CarModel) -> void:
	var spec := m.spec
	var packed := load(spec.model_path) as PackedScene
	if packed == null:
		push_error("ImportedCarBuilder: cannot load %s" % spec.model_path)
		return
	var src := packed.instantiate() as Node3D
	var meshes: Array[MeshInstance3D] = []
	for n in src.find_children("*", "MeshInstance3D", true, false):
		meshes.append(n as MeshInstance3D)

	# 1. Which meshes are wheels, and where everything is in the model's own space.
	var wheel_src: Array[MeshInstance3D] = []
	var body_src: Array[MeshInstance3D] = []
	for mi in meshes:
		var lname := mi.name.to_lower()
		if lname.contains("wheel") or lname.contains("tire") or lname.contains("tyre"):
			wheel_src.append(mi)
		else:
			body_src.append(mi)
	var wheels: Array[Dictionary] = []   # {mesh: Mesh, xform: Transform3D (mesh -> model), front: bool}
	for mi in wheel_src:
		var xf := _relative(mi, src)
		var is_front := mi.name.to_lower().contains("front")
		if not spec.model_rear_wheels.is_empty():
			is_front = not spec.model_rear_wheels.has(String(mi.name))
		for part in _split_by_side(mi.mesh, xf):
			wheels.append({"mesh": part, "xform": xf, "front": is_front})

	# 2. Turn the car so the nose is at -Z (these models face +Z) and measure it.
	var front_z := 0.0
	var back_z := 0.0
	var nf := 0
	var nb := 0
	for w in wheels:
		var c: Vector3 = (w.xform * (w.mesh as Mesh).get_aabb()).get_center()
		if w.front:
			front_z += c.z
			nf += 1
		else:
			back_z += c.z
			nb += 1
	var flip := nf > 0 and nb > 0 and (front_z / nf) > (back_z / nb)
	var turn := Basis(Vector3.UP, PI) if flip else Basis.IDENTITY
	var body_box := AABB()
	var first := true
	for mi in body_src:
		var a := _relative(mi, src) * mi.get_aabb()
		body_box = a if first else body_box.merge(a)
		first = false
	var model_len := maxf(body_box.size.z, 0.01)
	var s := spec.body_length / model_len
	var to_car := Transform3D(turn.scaled(Vector3.ONE * s), Vector3.ZERO)

	# 3. Body: the model's body meshes, painted, scaled and turned. The body sits as high as the bigger wheels need.
	var model_r := 0.0
	for w in wheels:
		var sz: Vector3 = (w.xform * (w.mesh as Mesh).get_aabb()).size
		model_r = maxf(model_r, maxf(sz.y, sz.z) * 0.5)
	if model_r <= 0.0:
		model_r = 0.3
	var wheel_scale := clampf(spec.wheel_radius / (model_r * s), WHEEL_MIN_SCALE, WHEEL_MAX_SCALE)
	var wheel_r := model_r * s * wheel_scale
	var lift := wheel_r - model_r * s
	# The car's origin is the middle of its wheelbase.
	var zc := 0.0
	for w in wheels:
		zc += ((to_car * (w.xform as Transform3D)) * (w.mesh as Mesh).get_aabb().get_center()).z
	zc /= float(maxi(wheels.size(), 1))

	var body := Node3D.new()
	body.name = "ImportedBody"
	body.transform = Transform3D(Basis.IDENTITY, Vector3(0, lift, -zc)) * to_car
	m.body_group.add_child(body)
	var paint := _paint(spec.body_color)
	var glass := _glass()
	for mi in body_src:
		var inst := MeshInstance3D.new()
		inst.mesh = mi.mesh
		inst.transform = _relative(mi, src)
		body.add_child(inst)
		for i in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(i)
			var mname := (base.resource_name if base != null else "")
			if spec.paint_materials.has(mname):
				inst.set_surface_override_material(i, paint)
			elif mname == "Windows" or mname.to_lower().contains("glass"):
				inst.set_surface_override_material(i, glass)
			elif mname == "TailLights" or mname == "BrakeLight":
				if m.tail_mat == null:
					m.tail_mat = _light(Color(0.55, 0.03, 0.03), Color(1, 0.05, 0.03), 1.5)
				inst.set_surface_override_material(i, m.tail_mat)
			elif mname == "Headlights":
				if m._head_mat == null:
					m._head_mat = _light(Color(0.9, 0.9, 0.82), Color(1, 0.97, 0.85), 0.35)
				inst.set_surface_override_material(i, m._head_mat)
	if m.tail_mat == null:
		m.tail_mat = _light(Color(0.5, 0.02, 0.02), Color(1, 0.05, 0.03), 1.5)

	# 4. Wheels: a steering pivot per wheel with a spinning child (the wheel mesh, scaled to the physics radius).
	for w in wheels:
		var mesh := w.mesh as Mesh
		var w_to_car := Transform3D(turn.scaled(Vector3.ONE * s), Vector3.ZERO) * (w.xform as Transform3D)
		var centre: Vector3 = w_to_car * mesh.get_aabb().get_center()
		var pivot := Node3D.new()
		pivot.position = Vector3(centre.x, wheel_r, centre.z - zc)
		m.body_group.add_child(pivot)
		var spin := Node3D.new()
		pivot.add_child(spin)
		var inst := MeshInstance3D.new()
		inst.mesh = mesh
		inst.transform = Transform3D(w_to_car.basis.scaled(Vector3.ONE * wheel_scale), (w_to_car.origin - centre) * wheel_scale)
		spin.add_child(inst)
		m.add_wheel(pivot, spin, w.front, centre.x, centre.z - zc)

	# 5. The cockpit: a steering wheel the driver view can see, and a race number on each door.
	#    An open-wheel model comes with its own cockpit and driver, so it gets neither.
	if spec.open_wheel:
		# The race number on each sidepod, where the model's own livery leaves room for it.
		for side in [-1.0, 1.0]:
			var num := Label3D.new()
			num.text = "7"
			num.font_size = 96
			num.pixel_size = 0.0034
			num.modulate = Color(0.05, 0.05, 0.1)
			num.outline_modulate = Color(1, 1, 1)
			num.outline_size = 16
			num.shaded = false
			num.double_sided = false
			num.position = Vector3(side * 0.43, 0.42 + lift, spec.cam_cockpit.z + 0.55)
			num.rotation = Vector3(0, side * PI * 0.5, 0)
			m.body_group.add_child(num)
			m.number_labels.append(num)
		var nose := Label3D.new()
		nose.text = "7"
		nose.font_size = 96
		nose.pixel_size = 0.0034
		nose.modulate = Color(0.05, 0.05, 0.1)
		nose.outline_modulate = Color(1, 1, 1)
		nose.outline_size = 16
		nose.shaded = false
		nose.double_sided = false
		nose.position = Vector3(0.0, 0.40 + lift, -1.55)
		nose.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		m.body_group.add_child(nose)
		m.number_labels.append(nose)
		src.queue_free()
		return
	_add_cockpit(m, body_box, to_car, lift)
	var half_w := body_box.size.x * 0.5 * s
	var door_z := spec.cam_cockpit.z + 0.12
	for side in [-1.0, 1.0]:
		var lab := Label3D.new()
		lab.text = "7"
		lab.font_size = 96
		lab.pixel_size = 0.0032
		lab.modulate = Color(0.05, 0.05, 0.06)
		lab.outline_modulate = Color(1, 1, 1)
		lab.outline_size = 18
		lab.shaded = false
		lab.double_sided = false
		lab.position = Vector3(side * (half_w * 0.97), 0.72 + lift, door_z)
		lab.rotation = Vector3(0, side * PI * 0.5, 0)
		m.body_group.add_child(lab)
		m.number_labels.append(lab)
	src.queue_free()


## The transform from a node's own space up to `root`'s space (root itself not included).
static func _relative(node: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## A mesh with both wheels of an axle in it (one object spanning left and right) becomes two meshes. A mesh that is
## already one wheel comes back as it is.
static func _split_by_side(mesh: Mesh, xf: Transform3D) -> Array[Mesh]:
	var box := xf * mesh.get_aabb()
	if box.size.x < box.size.y * 1.6:
		return [mesh]
	var out: Array[Mesh] = []
	for side in [1.0, -1.0]:
		var part := ArrayMesh.new()
		for si in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if idx.is_empty():
				idx.resize(verts.size())
				for k in verts.size():
					idx[k] = k
			var remap := {}
			var keep := PackedInt32Array()
			var new_idx := PackedInt32Array()
			for t in range(0, idx.size() - 2, 3):
				var cx := (xf * verts[idx[t]]).x + (xf * verts[idx[t + 1]]).x + (xf * verts[idx[t + 2]]).x
				if cx * side <= 0.0:
					continue
				for k in 3:
					var v := idx[t + k]
					if not remap.has(v):
						remap[v] = keep.size()
						keep.append(v)
					new_idx.append(remap[v])
			if new_idx.is_empty():
				continue
			var na: Array = []
			na.resize(Mesh.ARRAY_MAX)
			for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
				var a = arrays[slot]
				if a == null:
					continue
				var packed = a.duplicate()
				packed.resize(keep.size())
				for k in keep.size():
					packed[k] = a[keep[k]]
				na[slot] = packed
			if arrays[Mesh.ARRAY_COLOR] != null:
				var ca: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
				var nc := PackedColorArray()
				nc.resize(keep.size())
				for k in keep.size():
					nc[k] = ca[keep[k]]
				na[Mesh.ARRAY_COLOR] = nc
			if arrays[Mesh.ARRAY_TANGENT] != null:
				var ta: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
				var nt := PackedFloat32Array()
				nt.resize(keep.size() * 4)
				for k in keep.size():
					for c in 4:
						nt[k * 4 + c] = ta[keep[k] * 4 + c]
				na[Mesh.ARRAY_TANGENT] = nt
			na[Mesh.ARRAY_INDEX] = new_idx
			part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, na)
			part.surface_set_material(part.get_surface_count() - 1, mesh.surface_get_material(si))
		if part.get_surface_count() > 0:
			out.append(part)
	return out if out.size() == 2 else [mesh]


static func _paint(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.45
	mat.roughness = 0.26
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.7
	mat.clearcoat_roughness = 0.08
	return mat


static func _glass() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.05, 0.07, 0.09)
	mat.metallic = 0.85
	mat.roughness = 0.07
	return mat


static func _light(albedo: Color, emit: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.emission_enabled = true
	mat.emission = emit
	mat.emission_energy_multiplier = energy
	return mat


static func _add_cockpit(m: CarModel, body_box: AABB, to_car: Transform3D, lift: float) -> void:
	var cam := m.spec.cam_cockpit
	var rim := TorusMesh.new()
	rim.inner_radius = 0.125
	rim.outer_radius = 0.15
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.04, 0.04, 0.05)
	mat.roughness = 0.6
	var wheel := Node3D.new()
	wheel.position = Vector3(cam.x, cam.y - 0.22, cam.z - 0.55)
	m.body_group.add_child(wheel)
	var ring := MeshInstance3D.new()
	ring.mesh = rim
	ring.material_override = mat
	ring.rotation_degrees = Vector3(65.0, 0.0, 0.0)
	wheel.add_child(ring)
	m.steering_wheel = wheel
	# A dash panel behind it, so the cockpit view is not an empty shell.
	var dash := BoxMesh.new()
	dash.size = Vector3(1.3, 0.22, 0.35)
	var dm := MeshInstance3D.new()
	dm.mesh = dash
	dm.material_override = mat
	dm.position = Vector3(0.0, cam.y - 0.28, cam.z - 0.8)
	m.body_group.add_child(dm)
