class_name OpenWheelBuilder
extends RefCounted
## Builds an invented open-wheel racing car (2026-style rules, the AR-26) out of lofted
## shells and primitives. Nothing is downloaded: the whole car is generated in code, so there
## are no logos, sponsor decals or team liveries.
##
## Car space: +X right, +Y up, nose toward -Z, rear toward +Z. Dimensions follow the
## 2026 rules: 3.4 m wheelbase, 1.9 m maximum width, narrower tyres (300 / 375 mm).
## The builder fills in the fields on `CarModel` that the game animates: wheel pivots
## and spinners, the tail light material and the active-aero flaps.

const FRONT_TYRE_W := 0.30
const REAR_TYRE_W := 0.375

static var _mats: Dictionary = {}


static func build(m: CarModel) -> void:
	var spec: CarSpec = m.spec
	_mats = _make_materials(spec)
	var lf: float = spec.wheelbase * (0.5 + 0.48 - spec.front_weight)
	var lr: float = spec.wheelbase - lf
	# Bodywork sits on a "chassis" node 3 cm lower, so the floor skims the road like a real car
	# (about 30-40 mm ride height). The wheels are parented to the body group separately.
	var parent := Node3D.new()
	parent.name = "Chassis"
	parent.position.y = -0.03
	m.body_group.add_child(parent)

	# 2022-2025 ground-effect cars (AR-23) and 2026 cars (AR-26) share the parts but differ in shape.
	var is22: bool = spec.body_style == "gen22"
	# "classic": the naturally aspirated era. It reuses the 2026 shell but has no halo, a fixed front wing and
	# the passive drag-reduction flap, and runs smaller wheels.
	var classic: bool = spec.body_style == "classic"
	m.flap_closed_deg = -28.0
	m.flap_open_deg = -4.0

	_build_monocoque(parent, is22)
	_build_sidepods(parent, is22)
	_build_floor(parent, lf, lr, is22)
	_build_cockpit(parent, m, not classic)
	_build_airbox_and_fin(parent, is22)
	_build_tcam_pod(parent, spec)
	_build_front_wing(parent, m, lf, is22, classic)
	_build_rear_wing(parent, m, lr, is22, classic)
	_build_suspension(parent, spec, lf, lr)
	_build_wheels(m.body_group, m, spec, lf, lr)
	_build_lights_and_exhaust(parent, m, lr)
	_build_details(parent, m, spec, lf, lr, is22)


# ---------------------------------------------------------------- materials

static func _make_materials(spec: CarSpec) -> Dictionary:
	var d := {}
	# Very dark liveries vanish in the car's own shadow: lift them to a saturated mid tone.
	var body := spec.body_color
	if body.v < 0.42:
		body = Color.from_hsv(body.h, minf(body.s, 0.92), clampf(body.v * 1.8 + 0.12, 0.0, 0.66))
	d.paint = _mat(body, 0.14, 0.24, 0.9)
	d.paint_light = _mat(body.lightened(0.08), 0.14, 0.24, 0.9)
	for k in ["paint", "paint_light"]:
		var pm := d[k] as StandardMaterial3D
		pm.clearcoat_enabled = true
		pm.clearcoat = 0.9
		pm.clearcoat_roughness = 0.07
		pm.rim_enabled = true      # a soft edge light so the bodywork keeps its shape in shadow
		pm.rim = 0.22
		pm.rim_tint = 0.55
	d.red = _mat(spec.accent_color, 0.22, 0.26, 0.75)
	d.yellow = _mat(spec.caliper_color, 0.20, 0.30, 0.55)
	d.caliper = _mat(spec.caliper_color, 0.35, 0.28, 0.8)
	var disc := _mat(Color(0.14, 0.14, 0.15), 0.65, 0.42, 0.0)
	disc.emission_enabled = true
	disc.emission = Color(0.95, 0.22, 0.03)
	disc.emission_energy_multiplier = 0.0
	d.brake_disc = disc
	d.carbon = _mat(Color(0.035, 0.038, 0.045), 0.16, 0.60, 0.0)
	var weave := _weave_texture()
	(d.carbon as StandardMaterial3D).albedo_texture = weave
	(d.carbon as StandardMaterial3D).uv1_triplanar = true
	(d.carbon as StandardMaterial3D).uv1_scale = Vector3(9.0, 9.0, 9.0)
	d.number = _mat(Color(0.97, 0.97, 0.98), 0.0, 0.5, 0.0)
	d.black = _mat(Color(0.012, 0.012, 0.014), 0.05, 0.78, 0.0)
	d.tyre = _rubber_mat()
	d.rim = _mat(Color(0.46, 0.48, 0.52), 0.92, 0.28, 0.0)
	d.wheel_cover = _mat(Color(0.055, 0.058, 0.068), 0.55, 0.36, 0.0)
	d.metal = _mat(Color(0.58, 0.60, 0.64), 0.92, 0.26, 0.0)
	d.titanium = _mat(Color(0.35, 0.32, 0.30), 0.92, 0.38, 0.0)
	d.helmet = _mat(Color(0.93, 0.93, 0.95), 0.18, 0.18, 0.9)
	d.visor = _mat(Color(0.02, 0.025, 0.04), 0.9, 0.05, 0.0)
	d.suit = _mat(Color(0.05, 0.08, 0.2), 0.0, 0.75, 0.0)
	return d


## Satin-matte racing rubber: subtle grain without glossy plastic glare.
static func _rubber_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.11
	noise.fractal_octaves = 3
	noise.seed = 11
	var img := noise.get_seamless_image(128, 128)
	img.convert(Image.FORMAT_L8)
	img.adjust_bcs(1.06, 0.22, 1.0)
	var tex := ImageTexture.create_from_image(img)
	m.albedo_texture = tex
	m.albedo_color = Color(0.135, 0.135, 0.145)
	m.roughness = 0.78
	m.metallic = 0.0
	m.metallic_specular = 0.3
	m.uv1_scale = Vector3(2.8, 2.8, 1.0)
	# Fine rubber grain and marbles as a normal map, and an edge light: a black tyre is otherwise a flat hole.
	var nimg := img.duplicate() as Image
	nimg.bump_map_to_normal_map(3.0)
	m.normal_enabled = true
	m.normal_texture = ImageTexture.create_from_image(nimg)
	m.normal_scale = 0.8
	m.rim_enabled = true
	m.rim = 0.45
	m.rim_tint = 0.2
	return m


static func _mat(c: Color, metallic: float, rough: float, clearcoat: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metallic
	m.roughness = rough
	if clearcoat > 0.0:
		m.clearcoat_enabled = true
		m.clearcoat = clearcoat
		m.clearcoat_roughness = 0.08
	return m


# ---------------------------------------------------------------- geometry helpers

## Loft a smooth shell through cross-sections. Each section is
## [z, centre_x, centre_y, half_width, half_height]. `p` shapes the cross-section:
## 2 = ellipse, higher = boxier.
static func _loft(sections: Array, p: float = 3.0, n: int = 16) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	for sec: Array in sections:
		var ring: Array[Vector3] = []
		for j in n:
			var t: float = TAU * float(j) / float(n)
			var c := cos(t)
			var s := sin(t)
			var x: float = sec[1] + sec[3] * signf(c) * pow(absf(c), 2.0 / p)
			var y: float = sec[2] + sec[4] * signf(s) * pow(absf(s), 2.0 / p)
			ring.append(Vector3(x, y, sec[0]))
		rings.append(ring)
	for i in rings.size() - 1:
		var a: Array = rings[i]
		var b: Array = rings[i + 1]
		for j in n:
			var j2 := (j + 1) % n
			# Quad a[j], a[j2], b[j2], b[j]; front faces are clockwise seen from outside.
			_tri(st, a[j], b[j], a[j2])
			_tri(st, a[j2], b[j], b[j2])
	# End caps
	for end in [0, rings.size() - 1]:
		var ring: Array = rings[end]
		var sec: Array = sections[end]
		var centre := Vector3(sec[1], sec[2], sec[0])
		for j in n:
			var j2 := (j + 1) % n
			if end == 0:
				_tri(st, centre, ring[j2], ring[j])
			else:
				_tri(st, centre, ring[j], ring[j2])
	st.generate_normals()
	return st.commit()


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


static func _add_mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := _add_mesh(parent, bm, mat, pos)
	mi.rotation_degrees = rot_deg
	return mi


## A thin cylinder between two points (suspension arms, halo tubes).
static func _tube(parent: Node3D, a: Vector3, b: Vector3, radius: float, mat: Material) -> void:
	var len := a.distance_to(b)
	if len < 0.001:
		return
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = len
	cm.radial_segments = 8
	cm.rings = 1
	var mi := _add_mesh(parent, cm, mat, (a + b) * 0.5)
	var dir := (b - a).normalized()
	var axis := Vector3.UP.cross(dir)
	if axis.length() < 0.0001:
		return
	mi.basis = Basis(axis.normalized(), Vector3.UP.angle_to(dir))


# ---------------------------------------------------------------- body

static func _build_monocoque(parent: Node3D, is22: bool = false) -> void:
	# Nose tip -> cockpit -> engine cover -> gearbox tail.
	var nose: Array = [
		[-2.62, 0, 0.185, 0.035, 0.032],
		[-2.35, 0, 0.21, 0.075, 0.058],
		[-1.95, 0, 0.25, 0.115, 0.085],
		[-1.45, 0, 0.31, 0.165, 0.125],
		[-0.95, 0, 0.39, 0.215, 0.18],
	]
	if is22:
		# 2022-25 noses are longer and taller, with a blunter tip that carries the front wing pylons.
		nose = [
			[-2.82, 0, 0.23, 0.04, 0.038],
			[-2.5, 0, 0.26, 0.09, 0.072],
			[-2.05, 0, 0.30, 0.13, 0.10],
			[-1.5, 0, 0.36, 0.18, 0.14],
			[-0.95, 0, 0.42, 0.225, 0.19],
		]
	var secs: Array = nose + [
		[-0.50, 0, 0.46, 0.265, 0.215],
		[-0.05, 0, 0.465, 0.28, 0.21],
		[0.45, 0, 0.50, 0.265, 0.245],
		[0.95, 0, 0.515, 0.23, 0.24],
		[1.45, 0, 0.475, 0.175, 0.195],
		[1.90, 0, 0.425, 0.115, 0.145],
		[2.28, 0, 0.395, 0.075, 0.105],
	]
	_add_mesh(parent, _loft(secs, 3.2, 24), _mats.paint)
	# Yellow nose band (a thin ring slightly proud of the nose cone)
	var band := _loft([
		[-2.50, 0, 0.20, 0.058, 0.048],
		[-2.38, 0, 0.212, 0.077, 0.06],
	] if not is22 else [
		[-2.70, 0, 0.246, 0.062, 0.056],
		[-2.56, 0, 0.260, 0.085, 0.068],
	], 3.2, 24)
	_add_mesh(parent, band, _mats.yellow)


static func _build_sidepods(parent: Node3D, is22: bool = false) -> void:
	# Inlets sit beside the cockpit, then a steep downwash ramp tapers to the rear ("coke bottle").
	for side in [-1.0, 1.0]:
		var secs: Array = [
			[-0.56, side * 0.40, 0.28, 0.13, 0.145],
			[-0.25, side * 0.45, 0.30, 0.165, 0.18],
			[0.25, side * 0.47, 0.30, 0.18, 0.185],
			[0.80, side * 0.42, 0.265, 0.15, 0.16],
			[1.35, side * 0.32, 0.22, 0.105, 0.12],
			[1.85, side * 0.21, 0.185, 0.065, 0.08],
			[2.12, side * 0.14, 0.175, 0.042, 0.058],
		]
		if is22:
			secs = [
				[-0.62, side * 0.41, 0.30, 0.145, 0.17],
				[-0.25, side * 0.48, 0.325, 0.195, 0.21],
				[0.30, side * 0.475, 0.31, 0.185, 0.195],
				[0.85, side * 0.39, 0.265, 0.145, 0.16],
				[1.40, side * 0.27, 0.21, 0.095, 0.11],
				[1.90, side * 0.16, 0.18, 0.06, 0.075],
				[2.22, side * 0.11, 0.17, 0.04, 0.055],
			]
		_add_mesh(parent, _loft(secs, 3.0, 22), _mats.paint)
		# Sculpted carbon inlet lip + recessed intake cavity (no floating flat rectangle)
		var in_z := -0.63 if is22 else -0.57
		var in_y := 0.295 if is22 else 0.275
		var in_w := 0.135 if is22 else 0.12
		var in_h := 0.145 if is22 else 0.125
		var cowl := _loft([
			[in_z - 0.05, side * 0.41, in_y + 0.02, in_w, in_h],
			[in_z + 0.04, side * 0.41, in_y, in_w * 1.05, in_h * 1.04],
		], 3.2, 18)
		_add_mesh(parent, cowl, _mats.carbon)
		_add_mesh(parent, _loft([
			[in_z - 0.052, side * 0.41, in_y + 0.015, in_w * 0.80, in_h * 0.72],
			[in_z + 0.01, side * 0.41, in_y, in_w * 0.72, in_h * 0.64],
		], 3.2, 16), _mats.black)
		# Upper edge accent stripe on the sidepod
		_box(parent, Vector3(0.028, 0.022, 1.15), Vector3(side * (0.45 if is22 else 0.435), 0.485 if is22 else 0.47, 0.28), _mats.red, Vector3(0, 0, -side * 8.0))
		if is22:
			_box(parent, Vector3(0.024, 0.018, 1.25), Vector3(side * 0.50, 0.215, 0.30), _mats.yellow, Vector3(0, 0, side * 10.0))
		else:
			# Low-mounted floor-edge turning strakes tucked cleanly into the floor
			_box(parent, Vector3(0.014, 0.12, 0.42), Vector3(side * 0.60, 0.135, -0.82), _mats.carbon, Vector3(0, side * 8.0, 0))
			_box(parent, Vector3(0.014, 0.10, 0.36), Vector3(side * 0.56, 0.125, -0.58), _mats.carbon, Vector3(0, side * 6.0, 0))


static func _build_floor(parent: Node3D, lf: float, lr: float, is22: bool = false) -> void:
	# Flat floor tucked cleanly within the rear axle, with an integrated sculpted diffuser.
	var fw := 1.26 if not is22 else 1.48
	_box(parent, Vector3(fw, 0.022, 2.85), Vector3(0, 0.075, 0.28), _mats.carbon)
	# Diffuser ramp nestled cleanly between the rear tyres and beneath the beam wing
	_box(parent, Vector3(1.02 if not is22 else 1.14, 0.02, 0.66), Vector3(0, 0.15, lr + 0.36), _mats.carbon, Vector3(-16, 0, 0))
	# Diffuser vertical strakes
	for x in [-0.38, -0.15, 0.15, 0.38]:
		_box(parent, Vector3(0.008, 0.11, 0.58), Vector3(x, 0.155, lr + 0.34), _mats.carbon, Vector3(-16, 0, 0))
	# Front floor / tea-tray splitter edge
	_box(parent, Vector3(0.86, 0.02, 0.54), Vector3(0, 0.085, -lf + 0.26), _mats.carbon)
	if is22:
		for side in [-1.0, 1.0]:
			_box(parent, Vector3(0.02, 0.065, 2.15), Vector3(side * (fw * 0.5 - 0.01), 0.11, 0.38), _mats.carbon, Vector3(0, 0, side * 14.0))
			_box(parent, Vector3(0.012, 0.09, 0.44), Vector3(side * 0.54, 0.135, -0.55), _mats.carbon)
			_box(parent, Vector3(0.012, 0.08, 0.40), Vector3(side * 0.61, 0.125, -0.15), _mats.carbon)


static func _build_cockpit(parent: Node3D, m: CarModel, with_halo: bool = true) -> void:
	var cockpit := Node3D.new()
	cockpit.name = "Cockpit"
	parent.add_child(cockpit)
	# Driver: torso/shoulders, helmet, curved visor. Hidden in the helmet camera.
	m.driver = Node3D.new()
	cockpit.add_child(m.driver)
	_box(m.driver, Vector3(0.35, 0.16, 0.32), Vector3(0, 0.66, 0.2), _mats.suit)
	# The head pivots at the neck so it can look into corners (CarModel.update_visuals).
	m.head = Node3D.new()
	m.head.position = Vector3(0, 0.76, 0.08)
	m.driver.add_child(m.head)
	var helmet := SphereMesh.new()
	helmet.radius = 0.132
	helmet.height = 0.255
	helmet.radial_segments = 24
	helmet.rings = 14
	m.helmet_mat = _mats.helmet
	var hm := _add_mesh(m.head, helmet, _mats.helmet, Vector3(0, 0.06, 0.01))
	hm.scale = Vector3(0.95, 1.0, 1.12)
	# Curved wrap-around visor + sleek aero chin/crown trim instead of boxy blocks
	var visor_mesh := CylinderMesh.new()
	visor_mesh.top_radius = 0.132
	visor_mesh.bottom_radius = 0.136
	visor_mesh.height = 0.056
	visor_mesh.radial_segments = 24
	var vm := _add_mesh(m.head, visor_mesh, _mats.visor, Vector3(0, 0.066, -0.008))
	vm.scale = Vector3(0.95, 1.0, 1.11)
	_add_mesh(m.head, _loft([
		[-0.08, 0, 0.184, 0.04, 0.012],
		[0.02, 0, 0.193, 0.055, 0.012],
		[0.12, 0, 0.175, 0.05, 0.014],
	], 2.2, 12), _mats.red)
	# Sculpted cockpit collar / side bolsters + rear headrest pad flush with the monocoque (no flat shelf)
	for side in [-1.0, 1.0]:
		_add_mesh(cockpit, _loft([
			[-0.38, side * 0.245, 0.635, 0.036, 0.028],
			[-0.05, side * 0.265, 0.655, 0.042, 0.032],
			[0.24, side * 0.235, 0.695, 0.048, 0.040],
		], 2.6, 12), _mats.carbon)
	_add_mesh(cockpit, _loft([
		[0.16, 0, 0.72, 0.145, 0.05],
		[0.32, 0, 0.74, 0.135, 0.05],
	], 2.8, 14), _mats.carbon)
	# Steering wheel (spins with the steering input)
	m.steering_wheel = Node3D.new()
	m.steering_wheel.position = Vector3(0, 0.66, -0.34)
	m.steering_wheel.rotation_degrees = Vector3(-65, 0, 0)
	cockpit.add_child(m.steering_wheel)
	_box(m.steering_wheel, Vector3(0.28, 0.11, 0.03), Vector3.ZERO, _mats.carbon)
	_box(m.steering_wheel, Vector3(0.12, 0.07, 0.035), Vector3(0, 0.0, -0.002), _mats.red)
	_box(m.steering_wheel, Vector3(0.03, 0.14, 0.03), Vector3(-0.14, -0.02, 0), _mats.black)
	_box(m.steering_wheel, Vector3(0.03, 0.14, 0.03), Vector3(0.14, -0.02, 0), _mats.black)
	# Gloves on the grips and arms back to the shoulders (re-aimed every frame as the wheel turns).
	for side in [-1.0, 1.0]:
		_box(m.steering_wheel, Vector3(0.07, 0.1, 0.07), Vector3(side * 0.14, -0.02, 0.0), _mats.red)
		var arm := CylinderMesh.new()
		arm.top_radius = 0.035
		arm.bottom_radius = 0.045
		arm.height = 1.0
		arm.radial_segments = 8
		arm.rings = 1
		var mi := MeshInstance3D.new()
		mi.mesh = arm
		mi.material_override = _mats.suit
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cockpit.add_child(mi)
		m.arms.append(mi)
		m.arm_shoulders.append(Vector3(side * 0.2, 0.7, 0.2))
		m.arm_hands.append(Vector3(side * 0.14, -0.02, 0.0))

	# Halo: front pillar from the nose, a swept arc over the cockpit, two rear mounts.
	if with_halo:
		var halo_top := Vector3(0.0, 0.93, -0.62)
		var halo_front_base := Vector3(0.0, 0.62, -0.78)
		_tube(parent, halo_front_base, halo_top, 0.024, _mats.titanium)
		for side in [-1.0, 1.0]:
			var pts: Array[Vector3] = [
				halo_top,
				Vector3(side * 0.1, 0.915, -0.52),
				Vector3(side * 0.23, 0.87, -0.3),
				Vector3(side * 0.29, 0.8, -0.05),
				Vector3(side * 0.3, 0.7, 0.18),
			]
			for i in pts.size() - 1:
				_tube(parent, pts[i], pts[i + 1], 0.02, _mats.titanium)
	else:
		# Without a halo the driver's head and the open cockpit show: a tall padded headrest and roll-over hoop.
		_box(parent, Vector3(0.3, 0.1, 0.1), Vector3(0.0, 0.83, 0.3), _mats.carbon)

	# Mirrors on short stalks
	for side in [-1.0, 1.0]:
		_tube(parent, Vector3(side * 0.28, 0.62, -0.5), Vector3(side * 0.55, 0.68, -0.52), 0.01, _mats.carbon)
		_box(parent, Vector3(0.14, 0.07, 0.03), Vector3(side * 0.6, 0.69, -0.5), _mats.paint)


static func _build_airbox_and_fin(parent: Node3D, is22: bool = false) -> void:
	# Roll-hoop airbox above and behind the driver's head.
	var secs: Array = [
		[0.10, 0, 0.78, 0.165, 0.11],
		[0.30, 0, 0.89, 0.15, 0.135],
		[0.75, 0, 0.84, 0.115, 0.16],
		[1.25, 0, 0.68, 0.065, 0.095],
	]
	_add_mesh(parent, _loft(secs, 2.6, 20), _mats.paint)
	# Sculpted intake cowl + dark recessed duct
	_add_mesh(parent, _loft([
		[0.06, 0, 0.90, 0.115, 0.095],
		[0.15, 0, 0.89, 0.125, 0.10],
	], 2.8, 16), _mats.carbon)
	_add_mesh(parent, _loft([
		[0.058, 0, 0.90, 0.088, 0.068],
		[0.12, 0, 0.89, 0.08, 0.06],
	], 2.8, 14), _mats.black)
	# Tapered engine-cover shark fin from the airbox to the rear wing
	_add_mesh(parent, _loft([
		[0.85, 0, 0.76, 0.012, 0.14],
		[1.45, 0, 0.69, 0.010, 0.15],
		[2.05, 0, 0.58, 0.008, 0.11],
	], 6.0, 10), _mats.paint)
	_box(parent, Vector3(0.016, 0.022, 1.15), Vector3(0, 0.835, 1.44), _mats.red, Vector3(8.5, 0, 0))


## The roll-hoop camera pod on top of the airbox, in the car's identifying colour.
static func _build_tcam_pod(parent: Node3D, spec: CarSpec) -> void:
	# Matt, so it never mirrors the sky as a red-to-blue smear. The body sits BEHIND the T-Cam eye
	# (the car's front is -z): from the cockpit view the camera looks out of the lens, not at the pod.
	var pod_mat := _mat(spec.tcam_color, 0.0, 0.6, 0.0)
	var p := spec.cam_tcam + Vector3(0, 0.03, 0)
	_tube(parent, Vector3(p.x, 1.0, p.z + 0.08), p + Vector3(0, -0.02, 0.08), 0.016, _mats.carbon)
	_box(parent, Vector3(0.075, 0.055, 0.12), p + Vector3(0, 0.02, 0.09), pod_mat)
	_box(parent, Vector3(0.04, 0.03, 0.02), p + Vector3(0, 0.022, 0.02), _mats.black)   # lens


# ---------------------------------------------------------------- wings

static func _build_front_wing(parent: Node3D, m: CarModel, lf: float, is22: bool = false, classic: bool = false) -> void:
	var wing := Node3D.new()   # whole front wing: bends and droops when it hits something
	parent.add_child(wing)
	m.front_wing = wing
	var wz := -lf - (0.9 if is22 else 0.78)  # leading edge sits ahead of the front axle
	m.front_wing_pivot = Vector3(0, 0.15, wz + 0.15)
	var hw := 0.95 if is22 else 0.89
	# Main plane + flaps (each a thin sloped box, stepped up and back)
	_box(wing, Vector3(hw * 2.0, 0.022, 0.34), Vector3(0, 0.095, wz), _mats.carbon, Vector3(-4, 0, 0))
	m.front_flaps = []
	var n := 4 if is22 else 3
	for i in n:
		var flap := Node3D.new()
		flap.position = Vector3(0, 0.13 + 0.05 * i, wz + 0.14 + 0.07 * i)
		wing.add_child(flap)
		_box(flap, Vector3(hw * 2.0 - 0.04 - 0.06 * i, 0.016, 0.2), Vector3.ZERO, _mats.red if i == n - 1 else _mats.carbon, Vector3(-14.0 - 6.0 * i, 0, 0))
		if not is22 and not classic:
			m.front_flaps.append(flap)   # only the 2026 front wing is active
	# Endplates (sleek tapered profile + integrated lower footplates, no floating winglets)
	for side in [-1.0, 1.0]:
		_box(wing, Vector3(0.02, 0.18 if is22 else 0.16, 0.56 if is22 else 0.52), Vector3(side * (hw + 0.01), 0.18, wz + 0.1), _mats.red)
		_box(wing, Vector3(0.022, 0.04, 0.42), Vector3(side * (hw - 0.015), 0.28, wz + 0.12), _mats.yellow, Vector3(-6, 0, 0))
		_box(wing, Vector3(0.11, 0.014, 0.48), Vector3(side * (hw - 0.055), 0.088, wz + 0.1), _mats.carbon, Vector3(0, 0, side * 5.0))
	# Nose pylons
	for side in [-1.0, 1.0]:
		_box(parent, Vector3(0.022, 0.09, 0.28), Vector3(side * 0.068, 0.155 if not is22 else 0.185, wz + 0.2), _mats.paint)


static func wy_pivot(is22: bool) -> float:
	return 0.86 if is22 else 0.80


static func _build_rear_wing(parent: Node3D, m: CarModel, lr: float, is22: bool = false, classic: bool = false) -> void:
	var wz := lr + 0.78
	var wing := Node3D.new()   # whole rear wing: droops when damaged
	parent.add_child(wing)
	m.rear_wing = wing
	m.rear_wing_pivot = Vector3(0, wy_pivot(is22), wz)
	var wy := 0.80 if not is22 else 0.86
	var hw := 0.5 if not is22 else 0.53
	# Tapered sculpted endplates (upper aero chord + slimmed lower mount + accent trim)
	for side in [-1.0, 1.0]:
		_box(wing, Vector3(0.016, 0.28 if not is22 else 0.32, 0.50 if not is22 else 0.56), Vector3(side * hw, wy + 0.11, wz + 0.04), _mats.paint)
		_box(wing, Vector3(0.014, 0.34, 0.24), Vector3(side * hw, wy - 0.16, wz - 0.02), _mats.carbon, Vector3(-8, 0, 0))
		_box(wing, Vector3(0.018, 0.05, 0.42), Vector3(side * (hw - 0.008), wy + 0.22, wz + 0.04), _mats.yellow)
	# Cambered fixed main plane (2-piece curved airfoil look)
	_box(wing, Vector3(hw * 2.0 - 0.02, 0.022, 0.18), Vector3(0, wy - 0.09, wz + 0.03), _mats.carbon, Vector3(-6, 0, 0))
	_box(wing, Vector3(hw * 2.0 - 0.02, 0.020, 0.14), Vector3(0, wy - 0.04, wz + 0.14), _mats.carbon, Vector3(-22, 0, 0))
	m.rear_flap = Node3D.new()
	if is22 or classic:
		# Drag-reduction flap, hinged at its trailing edge: opening lifts the leading edge, slotting the wing.
		m.rear_flap.position = Vector3(0, wy + 0.11, wz + 0.15)
		wing.add_child(m.rear_flap)
		_box(m.rear_flap, Vector3(hw * 2.0 - 0.02, 0.022, 0.23), Vector3(0, 0, -0.115), _mats.red)
		m.flap_closed_deg = -6.0
		m.flap_open_deg = 16.0
	else:
		# Active flap: tilts flat in "X mode" for low drag. Pivot sits at its leading edge.
		m.rear_flap.position = Vector3(0, wy + 0.11, wz - 0.08)
		wing.add_child(m.rear_flap)
		_box(m.rear_flap, Vector3(hw * 2.0 - 0.02, 0.022, 0.23), Vector3(0, 0, 0.115), _mats.red)
	m.rear_flap.rotation_degrees = Vector3(m.flap_closed_deg, 0, 0)
	# Twin swan-neck wing pylons + central actuator pod
	for side in [-1.0, 1.0]:
		_box(wing, Vector3(0.016, 0.38, 0.13), Vector3(side * 0.075, wy - 0.28, wz - 0.06), _mats.carbon, Vector3(10, 0, 0))
	_box(wing, Vector3(0.042, 0.055, 0.15), Vector3(0, wy + 0.05, wz + 0.02), _mats.carbon)
	# Twin-element beam wing tucked cleanly over the diffuser
	_box(wing, Vector3(0.84 if not is22 else 0.9, 0.016, 0.14), Vector3(0, 0.44, wz - 0.16), _mats.carbon, Vector3(-10, 0, 0))
	# Crash structure / gearbox end
	_box(parent, Vector3(0.14, 0.12, 0.16), Vector3(0, 0.40, lr + 0.62), _mats.carbon)


# ---------------------------------------------------------------- running gear

static func _build_suspension(parent: Node3D, spec: CarSpec, lf: float, lr: float) -> void:
	var th := spec.track_half
	var r := spec.wheel_radius
	for side in [-1.0, 1.0]:
		var hub_f := Vector3(side * (th - 0.14), r + 0.03, -lf)
		var hub_r := Vector3(side * (th - 0.19), r + 0.03, lr)
		# Front: upper and lower wishbones plus a pushrod; rear: upper/lower arms, pullrod
		for dz in [-0.14, 0.14]:
			_tube(parent, Vector3(side * 0.2, 0.36 if dz < 0 else 0.34, -lf + dz * 1.6), hub_f + Vector3(0, 0.12, 0), 0.012, _mats.carbon)
			_tube(parent, Vector3(side * 0.24, 0.13, -lf + dz * 1.6), hub_f + Vector3(0, -0.14, 0), 0.012, _mats.carbon)
		_tube(parent, Vector3(side * 0.22, 0.28, -lf), hub_f + Vector3(0, 0.1, 0), 0.015, _mats.carbon)
		for dz in [-0.14, 0.14]:
			_tube(parent, Vector3(side * 0.18, 0.4, lr + dz * 1.4), hub_r + Vector3(0, 0.12, 0), 0.013, _mats.carbon)
			_tube(parent, Vector3(side * 0.2, 0.14, lr + dz * 1.4), hub_r + Vector3(0, -0.13, 0), 0.013, _mats.carbon)
		# Driveshaft
		_tube(parent, Vector3(side * 0.12, 0.3, lr), hub_r, 0.018, _mats.metal)
		# Brake ducts
		_box(parent, Vector3(0.1, 0.16, 0.2), Vector3(side * (th - 0.1), r + 0.03, -lf + 0.0), _mats.carbon)
		_box(parent, Vector3(0.1, 0.18, 0.22), Vector3(side * (th - 0.12), r + 0.03, lr), _mats.carbon)


## Revolve a profile of (lateral x, radius) points around the X axis. The profile must run so that
## turning the travel direction 90 degrees counter-clockwise (in the x/radius plane) points out of
## the surface. Pass `flip` for a mirrored profile. UVs: u = angle, v = distance along the profile.
static func _lathe(prof: Array[Vector2], segs: int, flip: bool = false, v_scale: float = 1.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dist: Array[float] = [0.0]
	for k in range(1, prof.size()):
		dist.append(dist[k - 1] + prof[k].distance_to(prof[k - 1]))
	for k in prof.size() - 1:
		for j in segs:
			var a0 := TAU * float(j) / float(segs)
			var a1 := TAU * float(j + 1) / float(segs)
			var p00 := Vector3(prof[k].x, prof[k].y * cos(a0), prof[k].y * sin(a0))
			var p01 := Vector3(prof[k].x, prof[k].y * cos(a1), prof[k].y * sin(a1))
			var p10 := Vector3(prof[k + 1].x, prof[k + 1].y * cos(a0), prof[k + 1].y * sin(a0))
			var p11 := Vector3(prof[k + 1].x, prof[k + 1].y * cos(a1), prof[k + 1].y * sin(a1))
			var u0 := float(j) / float(segs) * 8.0
			var u1 := float(j + 1) / float(segs) * 8.0
			var v0 := dist[k] * v_scale
			var v1 := dist[k + 1] * v_scale
			var quad: Array = [
				[p00, Vector2(u0, v0)], [p01, Vector2(u1, v0)], [p10, Vector2(u0, v1)],
				[p01, Vector2(u1, v0)], [p11, Vector2(u1, v1)], [p10, Vector2(u0, v1)]]
			if not flip:
				quad = [quad[0], quad[2], quad[1], quad[3], quad[5], quad[4]]
			for q: Array in quad:
				st.set_uv(q[1])
				st.add_vertex(q[0])
	st.generate_normals()
	return st.commit()


## Sidewall of a modern slick, bead (rim) to shoulder, as (|x|, radius): gently bulged, with a few
## fine moulded ridges. `lift` pushes it outwards (used for the coloured compound band).
static func _sidewall(hw: float, r_rim: float, r_out: float, t0: float = 0.0, t1: float = 1.0,
		lift: float = 0.0, ridges: bool = true) -> Array[Vector2]:
	var pts: Array[Vector2] = []
	var n := 26
	var r_top := r_out - 0.058
	for i in n + 1:
		var t := lerpf(t0, t1, float(i) / float(n))
		var x := hw * (0.905 + 0.095 * pow(t, 1.7)) + hw * 0.06 * sin(PI * t)
		if ridges:
			x += 0.0016 * (exp(-pow((t - 0.14) / 0.02, 2.0)) + exp(-pow((t - 0.24) / 0.02, 2.0))
				+ exp(-pow((t - 0.66) / 0.02, 2.0)) + exp(-pow((t - 0.76) / 0.02, 2.0)))
		pts.append(Vector2(minf(x, hw) + lift, lerpf(r_rim + 0.004, r_top, t)))
	return pts


## A tyre as a lathe: crowned tread, rounded shoulders and a bulged, ridged sidewall,
## revolved around the X axis. `r_out` outer radius, `r_rim` rim radius, `w` tread width.
static func _tyre_mesh(r_out: float, r_rim: float, w: float, segs: int = 56) -> ArrayMesh:
	var hw := w * 0.5
	var half: Array[Vector2] = [Vector2(hw * 0.90, r_rim - 0.004)]
	half.append_array(_sidewall(hw, r_rim, r_out))
	var r_top := r_out - 0.058
	for k in range(1, 8):
		var a := float(k) / 7.0 * PI * 0.5
		half.append(Vector2(hw - 0.07 + 0.07 * cos(a), r_top + 0.058 * sin(a)))
	half.append(Vector2(hw * 0.55, r_out))
	half.append(Vector2(0.0, r_out + 0.0015))
	# Full profile from the -X bead, over the tread, to the +X bead.
	var prof: Array[Vector2] = []
	for i in half.size():
		prof.append(Vector2(-half[i].x, half[i].y))
	for i in range(half.size() - 2, -1, -1):
		prof.append(Vector2(half[i].x, half[i].y))
	return _lathe(prof, segs, false, 6.0)


## The coloured compound band on one sidewall (side -1 or +1).
static func _tyre_band(hw: float, r_rim: float, r_out: float, side: float, segs: int = 56) -> ArrayMesh:
	var pts := _sidewall(hw, r_rim, r_out, 0.40, 0.52, 0.0013, false)
	var prof: Array[Vector2] = []
	if side < 0.0:
		for p in pts:
			prof.append(Vector2(-p.x, p.y))
	else:
		for i in range(pts.size() - 1, -1, -1):
			prof.append(Vector2(pts[i].x, pts[i].y))
	return _lathe(prof, segs)


## Wheel face seen from outside: recessed open rim lip + inner hub cap, revealing the rotor & caliper.
static func _wheel_face(hw: float, r_rim: float, side: float, segs: int = 40) -> ArrayMesh:
	var prof: Array[Vector2] = []
	var pts: Array[Vector2] = [
		Vector2(hw * 0.88, r_rim - 0.032),
		Vector2(hw * 0.935, r_rim - 0.016), Vector2(hw * 0.945, r_rim - 0.004),
		Vector2(hw * 0.945, r_rim + 0.011), Vector2(hw * 0.915, r_rim + 0.013),
	]
	if side < 0.0:
		for p in pts:
			prof.append(Vector2(-p.x, p.y))
	else:
		for i in range(pts.size() - 1, -1, -1):
			prof.append(Vector2(pts[i].x, pts[i].y))
	return _lathe(prof, segs)


static func _disc(radius: float, height: float, segs: int = 36) -> CylinderMesh:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = segs
	cm.rings = 1
	return cm


static func _build_wheels(parent: Node3D, m: CarModel, spec: CarSpec, lf: float, lr: float) -> void:
	var r := spec.wheel_radius
	var r_rim := spec.rim_radius   # 18-inch rim (0.2286) on the modern cars, 13-inch (0.165) on the older ones
	m.brake_disc_mat = _mats.brake_disc
	m.tyre_ring_mat = _mat(TyreModel.COLORS[1], 0.0, 0.55, 0.0)
	m.tyre_ring_mat.emission_enabled = true
	m.tyre_ring_mat.emission = TyreModel.COLORS[1]
	m.tyre_ring_mat.emission_energy_multiplier = 0.25
	# Loaded radius: the tyre squashes a little under the car's weight, so the hub sits a touch
	# below the unloaded radius and the tread flattens onto the road.
	m.wheel_sag = 0.009

	for front in [true, false]:
		var w: float = spec.tyre_width_front if front else spec.tyre_width_rear
		var z: float = -lf if front else lr
		var tyre_mesh := _tyre_mesh(r, r_rim, w)
		var hw := w * 0.5
		for side in [-1.0, 1.0]:
			var x: float = side * (spec.track_half + (0.0 if front else -0.03))
			var pivot := Node3D.new()
			pivot.position = Vector3(x, r - m.wheel_sag, z)
			parent.add_child(pivot)
			var spin := Node3D.new()
			pivot.add_child(spin)

			_add_mesh(spin, tyre_mesh, _mats.tyre)

			# Compound-coloured band on both sidewalls (red soft / yellow medium / white hard),
			# and on each side the rim lip.
			for sd in [-1.0, 1.0]:
				_add_mesh(spin, _tyre_band(hw, r_rim, r, sd), m.tyre_ring_mat)
				_add_mesh(spin, _wheel_face(hw, r_rim, sd), _mats.wheel_cover)
			# Inner rim barrel + ventilated carbon-ceramic brake disc (glows under heavy braking).
			var barrel := _add_mesh(spin, _disc(r_rim - 0.018, w * 0.72, 30), _mats.wheel_cover, Vector3(-side * hw * 0.08, 0, 0))
			barrel.rotation.z = PI * 0.5
			var rotor := _add_mesh(spin, _disc(r_rim * 0.72, 0.026, 28), m.brake_disc_mat, Vector3(side * hw * 0.34, 0, 0))
			rotor.rotation.z = PI * 0.5
			# Fixed brake caliper mounted on the steering pivot (does not spin with the wheel).
			_box(pivot, Vector3(0.06, r_rim * 0.42, 0.105), Vector3(side * hw * 0.34, 0.02, 0.085 if front else -0.085), _mats.caliper)

			# Spokes / Y-spoke metallic pattern on the outer cover, hidden when the wheel is a blur
			var face := Node3D.new()
			face.position = Vector3(side * hw * 0.84, 0, 0)
			spin.add_child(face)
			for k in 5:
				for ang_off in [-0.14, 0.14]:
					var sp := _box(face, Vector3(0.012, r_rim * 0.88, 0.018), Vector3(side * 0.008, 0, 0), _mats.metal)
					sp.rotation.x = TAU * float(k) / 5.0 + ang_off
					sp.position += Vector3(0, cos(sp.rotation.x), sin(sp.rotation.x)) * (r_rim * 0.42)
			var hub := _add_mesh(face, _disc(0.062, 0.018, 24), _mats.titanium, Vector3(side * 0.008, 0, 0))
			hub.rotation.z = PI * 0.5
			var nut := _add_mesh(face, _disc(0.026, 0.024, 16), _mats.red, Vector3(side * 0.016, 0, 0))
			nut.rotation.z = PI * 0.5

			# Motion blur disc: fades in above ~40 km/h so fast wheels do not strobe
			var blur_mat := StandardMaterial3D.new()
			blur_mat.albedo_color = Color(0.1, 0.1, 0.11, 0.0)
			blur_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			blur_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			blur_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			var blur := _add_mesh(face, _disc(r_rim * 0.94, 0.002, 36), blur_mat, Vector3(side * 0.012, 0, 0))
			blur.rotation.z = PI * 0.5

			# Rubber contact patch on the road under the tyre (a little wider than the tread)
			var patch := _box(pivot, Vector3(w * 0.9, 0.004, 0.2), Vector3(0, -(r - m.wheel_sag) + 0.003, 0), _mats.black)
			patch.name = "ContactPatch"

			m.add_wheel(pivot, spin, front, x, z)
			m.add_wheel_blur(face, blur_mat)


# ---------------------------------------------------------------- details

## A fine twill weave for the carbon-fibre parts: light and dark diagonal tows.
static func _weave_texture() -> ImageTexture:
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var tow := ((x + y) / 2) % 2          # diagonal bands, two pixels wide
			var cell := ((x / 8) + (y / 8)) % 2   # the weave direction flips between cells
			var lit := (tow == 0) != (cell == 0)
			var v := 0.62 if lit else 0.34
			img.set_pixel(x, y, Color(v, v, v * 1.04))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Race number, wordmark, livery stripe and the smaller mechanical details that make the car read as
## a real machine up close.
static func _build_details(parent: Node3D, m: CarModel, spec: CarSpec, lf: float, lr: float, is22: bool) -> void:
	# --- livery stripe: a narrow ridge down the nose and the engine cover
	var stripe_a: Array = []
	var nose_secs: Array = [[-2.55, 0.22, 0.04], [-1.95, 0.25, 0.085], [-1.45, 0.31, 0.125], [-0.95, 0.39, 0.18]]
	if is22:
		nose_secs = [[-2.75, 0.26, 0.05], [-2.05, 0.30, 0.10], [-1.5, 0.36, 0.14], [-0.95, 0.42, 0.19]]
	for ns: Array in nose_secs:
		stripe_a.append([ns[0], 0.0, float(ns[1]) + float(ns[2]) * 0.55, 0.036, float(ns[2]) * 0.5])
	_add_mesh(parent, _loft(stripe_a, 2.0, 10), _mats.red)
	var stripe_b: Array = [[1.05, 0.0, 0.545 + 0.255 * 0.55, 0.034, 0.255 * 0.5], [1.6, 0.0, 0.5 + 0.2 * 0.55, 0.03, 0.2 * 0.5], [2.15, 0.0, 0.44 + 0.14 * 0.55, 0.026, 0.14 * 0.5]]
	_add_mesh(parent, _loft(stripe_b, 2.0, 10), _mats.red)

	# --- decals: race number (nose top and both sidepods) and the wordmark on the engine-cover fin
	m.number_labels.clear()
	var nose_top := Vector3(0.0, 0.355 + (0.04 if is22 else 0.0), -1.68)
	var tilt := 16.0                        # the nose slopes up towards the cockpit
	_decal(m, parent, "07", Vector3(0.0, nose_top.y + 0.012, nose_top.z), Vector3(-90.0 + tilt, 0.0, 0.0), 0.11, true)
	for side in [-1.0, 1.0]:
		_decal(m, parent, "07", Vector3(side * (0.655 if not is22 else 0.675), 0.31, 0.25), Vector3(0.0, side * 90.0, 0.0), 0.2, true)
		_decal(m, parent, "APEX", Vector3(side * 0.0125, 0.74, 1.5), Vector3(0.0, side * 90.0, 0.0), 0.13, false)
	# wordmark on the front wing main plane (read from the front) and on the rear wing endplates
	var wz := -lf - (0.9 if is22 else 0.78)
	_decal(m, parent, "APEX", Vector3(0.0, 0.112, wz + 0.02), Vector3(-90.0 - 4.0, 0.0, 180.0), 0.09, false)
	var rwz := lr + 0.78
	var rwy := 0.80 if not is22 else 0.86
	var rhw := 0.5 if not is22 else 0.53
	for side in [-1.0, 1.0]:
		_decal(m, parent, "APEX", Vector3(side * (rhw + 0.012), rwy + 0.11, rwz + 0.04), Vector3(0.0, side * 90.0, 0.0), 0.085, false)

	# --- engine-cover cooling louvres
	for side in [-1.0, 1.0]:
		for k in 5:
			_box(parent, Vector3(0.012, 0.022, 0.11), Vector3(side * (0.195 - 0.018 * float(k)), 0.62 - 0.024 * float(k), 1.05 + 0.15 * float(k)), _mats.black, Vector3(0, 0, side * (-28.0 + 4.0 * float(k))))
	# --- sidepod cooling gills
	for side in [-1.0, 1.0]:
		for k in 4:
			_box(parent, Vector3(0.012, 0.04, 0.11), Vector3(side * (0.61 - 0.02 * float(k)), 0.39, 0.76 + 0.15 * float(k)), _mats.black)
	# --- front wing: vertical strakes (vortex generators) tucked cleanly onto the main plane
	for side in [-1.0, 1.0]:
		for x in [0.28, 0.48, 0.68]:
			_box(parent, Vector3(0.01, 0.055, 0.24), Vector3(side * x, 0.11, wz + 0.1), _mats.carbon)

	# --- driver: shoulder harness and the head-and-neck collar
	if m.driver != null:
		for side in [-1.0, 1.0]:
			_box(m.driver, Vector3(0.05, 0.015, 0.3), Vector3(side * 0.09, 0.765, 0.12), _mats.red, Vector3(-18.0, 0, 0))
		_box(m.driver, Vector3(0.26, 0.06, 0.12), Vector3(0.0, 0.775, 0.19), _mats.carbon)
	# --- mirror glass
	for side in [-1.0, 1.0]:
		_box(parent, Vector3(0.12, 0.055, 0.004), Vector3(side * 0.6, 0.69, -0.484), _mats.visor)
	# --- sidewall lettering that turns with the wheels
	var r := spec.wheel_radius
	for w_i in m._wheel_spins.size():
		var spin: Node3D = m._wheel_spins[w_i]
		var front: bool = m._wheel_is_front[w_i]
		var tw: float = spec.tyre_width_front if front else spec.tyre_width_rear
		for sd in [-1.0, 1.0]:
			var lab := _label3d("APEX", 0.055, _mats.number)
			lab.position = Vector3(sd * tw * 0.5 * 0.97, r * 0.84, 0.0)
			spin.add_child(lab)
			lab.rotation_degrees = Vector3(0.0, sd * 90.0, 0.0)
			lab.modulate = Color(1, 1, 1, 0.55)


## A flat text decal (race number or wordmark) on a body surface.
static func _decal(m: CarModel, parent: Node3D, text: String, pos: Vector3, rot_deg: Vector3, size: float, is_number: bool) -> void:
	var lab := _label3d(text, size, _mats.number)
	lab.position = pos
	lab.rotation_degrees = rot_deg
	parent.add_child(lab)
	if is_number:
		m.number_labels.append(lab)


static func _label3d(text: String, size: float, _mat: Material) -> Label3D:
	var lab := Label3D.new()
	lab.text = text
	lab.font = UiStyle.title()
	lab.font_size = 96
	lab.pixel_size = size / 96.0
	lab.outline_size = 10
	lab.outline_modulate = Color(0.02, 0.02, 0.03, 1.0)
	lab.modulate = Color(1, 1, 1, 1)
	lab.shaded = true
	lab.double_sided = false
	lab.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	lab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return lab


# ---------------------------------------------------------------- lights, exhaust

static func _build_lights_and_exhaust(parent: Node3D, m: CarModel, lr: float) -> void:
	m.tail_mat = StandardMaterial3D.new()
	m.tail_mat.albedo_color = Color(0.5, 0.02, 0.02)
	m.tail_mat.emission_enabled = true
	m.tail_mat.emission = Color(1, 0.05, 0.03)
	m.tail_mat.emission_energy_multiplier = 1.2
	# Rain light on the rear of the crash structure + brake light on the wing endplates
	_box(parent, Vector3(0.11, 0.065, 0.02), Vector3(0, 0.42, lr + 0.71), m.tail_mat)
	for side in [-1.0, 1.0]:
		_box(parent, Vector3(0.016, 0.07, 0.07), Vector3(side * 0.505, 0.62, lr + 0.98), m.tail_mat)
	# Single central tailpipe
	var pipe := CylinderMesh.new()
	pipe.top_radius = 0.048
	pipe.bottom_radius = 0.048
	pipe.height = 0.20
	pipe.radial_segments = 14
	var pi_ := _add_mesh(parent, pipe, _mats.titanium, Vector3(0, 0.51, lr + 0.52))
	pi_.rotation.x = PI * 0.5 - 0.12
	m.exhaust_marker = Marker3D.new()
	m.exhaust_marker.position = Vector3(0, 0.51, lr + 0.64)
	parent.add_child(m.exhaust_marker)
