class_name Garage3D
extends Node3D
## Taller de motocross para el menú: suelo de hormigón pulido, pared de chapa y ladrillo, banco
## de trabajo con herramientas, ruedas, bidones y luz de tubos LED sobre la moto.

const W := 6.2
const BACK := -3.4
const FRONT := 7.0
const H := 4.0

var _noise: NoiseTexture2D
var _mats: Dictionary = {}
var accent: SpotLight3D


func build() -> void:
	_noise = Circuit3D.noise_tex(0.03, 19, 512)
	_environment()
	_room()
	_lights()
	_bench(Vector3(-2.6, 0, BACK + 0.45))
	_tool_board(Vector3(-2.6, 1.75, BACK + 0.06))
	_chest(Vector3(-0.55, 0, BACK + 0.42))
	_shelf(Vector3(3.6, 0, BACK + 0.4))
	_wheels()
	_floor_props()


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.01, 0.012)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.58, 0.7)
	env.ambient_light_energy = 0.34
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	var high := not CircuitDecor3D.low_quality()
	env.ssao_enabled = high
	env.ssao_radius = 0.7
	env.ssao_intensity = 2.0
	env.ssil_enabled = high
	env.ssil_radius = 3.0
	env.ssr_enabled = high
	env.ssr_max_steps = 64
	env.ssr_fade_in = 0.1
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.glow_hdr_threshold = 2.2
	env.volumetric_fog_enabled = high
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_albedo = Color(0.8, 0.85, 0.9)
	env.volumetric_fog_length = 14.0
	env.volumetric_fog_ambient_inject = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var probe := ReflectionProbe.new()
	probe.size = Vector3(W * 2.0, H, FRONT - BACK)
	probe.position = Vector3(0, H * 0.5, (FRONT + BACK) * 0.5)
	probe.interior = true
	probe.box_projection = true
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	add_child(probe)


func _surface(kind: int, tint: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/garage.gdshader")
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("noise", _noise)
	return m


func _mat(c: Color, metal: float = 0.0, rough: float = 0.6, glow: float = 0.0) -> StandardMaterial3D:
	var key := [c, metal, rough, glow]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.metallic = metal
		m.roughness = rough
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = glow
		_mats[key] = m
	return _mats[key]


func _mesh(mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if mat:
		mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	add_child(mi)
	return mi


func _box(mat: Material, size: Vector3, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mesh(b, mat, pos, rot)


func _cyl(mat: Material, r: float, h: float, pos: Vector3, rot: Vector3 = Vector3.ZERO, r_top: float = -1.0) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.bottom_radius = r
	c.top_radius = r if r_top < 0.0 else r_top
	c.height = h
	c.radial_segments = 28
	return _mesh(c, mat, pos, rot)


func _room() -> void:
	var zc := (FRONT + BACK) * 0.5
	var depth := FRONT - BACK
	_box(_surface(0, Color(0.36, 0.36, 0.37)), Vector3(W * 2, 0.2, depth), Vector3(0, -0.1, zc))
	_box(_surface(1, Color(0.2, 0.22, 0.25)), Vector3(W * 2, H, 0.1), Vector3(0, H * 0.5, BACK - 0.05))
	var brick := _surface(2, Color(0.42, 0.3, 0.25))
	_box(brick, Vector3(0.1, H, depth), Vector3(-W, H * 0.5, zc))
	_box(brick, Vector3(0.1, H, depth), Vector3(W, H * 0.5, zc))
	_box(_mat(Color(0.1, 0.1, 0.11), 0.0, 0.95), Vector3(W * 2, 0.1, depth), Vector3(0, H, zc))
	var steel := _mat(Color(0.13, 0.13, 0.14), 0.7, 0.55)
	for z: float in [-2.2, 0.4, 3.0, 5.6]:   # vigas del techo
		_box(steel, Vector3(W * 2, 0.22, 0.14), Vector3(0, H - 0.16, z))
	for x: float in [-W + 0.15, -1.55, 1.75, W - 0.15]:
		_box(steel, Vector3(0.16, H, 0.14), Vector3(x, H * 0.5, BACK + 0.07))
	_box(_mat(Color(0.07, 0.07, 0.075), 0.0, 0.7), Vector3(W * 2, 0.14, 0.03), Vector3(0, 0.07, BACK + 0.02))
	# Tubo eléctrico y caja de interruptores.
	var pipe := _mat(Color(0.4, 0.4, 0.42), 0.8, 0.45)
	_cyl(pipe, 0.02, H - 1.5, Vector3(1.45, 1.5 + (H - 1.5) * 0.5, BACK + 0.06))
	_box(pipe, Vector3(0.16, 0.24, 0.09), Vector3(1.45, 1.42, BACK + 0.06))


func _lights() -> void:
	var tube := _mat(Color(0.86, 0.93, 1.0), 0.0, 0.5, 7.0)
	var case := _mat(Color(0.16, 0.16, 0.17), 0.6, 0.5)
	for spec: Array in [[Vector3(0.9, 3.3, -0.7), 2.4], [Vector3(0.9, 3.3, 1.5), 2.4], [Vector3(-3.0, 3.3, -0.9), 2.0]]:
		var p: Vector3 = spec[0]
		var l: float = spec[1]
		_box(tube, Vector3(l, 0.035, 0.09), p)
		_box(case, Vector3(l + 0.08, 0.05, 0.17), p + Vector3(0, 0.05, 0))
		for x: float in [-l * 0.4, l * 0.4]:
			_cyl(case, 0.006, H - p.y, Vector3(p.x + x, (H + p.y) * 0.5, p.z))
	_spot(Vector3(0.9, 3.25, 1.6), Vector3(1.0, 0.4, 0.1), Color(0.93, 0.96, 1.0), 5.5, 50.0, 0.9)
	_spot(Vector3(2.2, 3.25, -1.6), Vector3(1.0, 0.7, 0.2), Color(0.85, 0.92, 1.0), 4.5, 44.0, 0.6)
	_spot(Vector3(-1.4, 2.3, 4.4), Vector3(1.0, 0.8, 0.0), Color(1.0, 0.93, 0.84), 4.5, 34.0, 1.2)
	accent = _spot(Vector3(4.8, 1.6, -1.8), Vector3(1.0, 0.8, 0.0), Color.WHITE, 3.0, 40.0, 0.5)
	var lamp := OmniLight3D.new()   # lámpara cálida del banco
	lamp.position = Vector3(-2.7, 1.75, BACK + 0.7)
	lamp.light_color = Color(1.0, 0.7, 0.4)
	lamp.light_energy = 1.5
	lamp.light_volumetric_fog_energy = 0.2
	lamp.omni_range = 3.4
	lamp.shadow_enabled = true
	add_child(lamp)
	for p: Vector3 in [Vector3(-3.0, 3.1, -0.9), Vector3(3.6, 3.0, -1.2)]:
		var o := OmniLight3D.new()
		o.position = p
		o.light_color = Color(0.86, 0.92, 1.0)
		o.light_energy = 1.7
		o.omni_range = 7.0
		add_child(o)


func _spot(from: Vector3, to: Vector3, color: Color, energy: float, angle: float, size: float) -> SpotLight3D:
	var s := SpotLight3D.new()
	s.light_color = color
	s.light_energy = energy
	s.spot_range = 8.0
	s.spot_angle = angle
	s.spot_attenuation = 1.1
	s.light_size = size * 0.25
	s.shadow_enabled = true
	s.shadow_blur = 1.5
	s.light_volumetric_fog_energy = 0.5
	add_child(s)
	s.look_at_from_position(from, to, Vector3.UP)
	return s


func _bench(p: Vector3) -> void:
	var wood := _mat(Color(0.36, 0.25, 0.16), 0.0, 0.75)
	var steel := _mat(Color(0.12, 0.13, 0.15), 0.6, 0.5)
	_box(wood, Vector3(2.1, 0.07, 0.75), p + Vector3(0, 0.92, 0))
	for x: float in [-0.98, 0.98]:
		for z: float in [-0.3, 0.3]:
			_box(steel, Vector3(0.07, 0.9, 0.07), p + Vector3(x, 0.45, z))
	_box(steel, Vector3(1.96, 0.04, 0.62), p + Vector3(0, 0.22, 0))
	for k in 3:
		_box(_mat(Color(0.2, 0.21, 0.23), 0.5, 0.5), Vector3(0.44, 0.15, 0.02), p + Vector3(-0.6 + k * 0.6, 0.78, 0.36))
		_box(_mat(Color(0.6, 0.6, 0.62), 0.9, 0.35), Vector3(0.14, 0.015, 0.02), p + Vector3(-0.6 + k * 0.6, 0.79, 0.385))
	# Tornillo de banco, botes de aceite y una batería con trapo.
	var iron := _mat(Color(0.1, 0.16, 0.24), 0.5, 0.5)
	_box(iron, Vector3(0.16, 0.12, 0.28), p + Vector3(0.75, 1.02, 0.12))
	_box(iron, Vector3(0.2, 0.1, 0.05), p + Vector3(0.75, 1.13, 0.2))
	_box(iron, Vector3(0.2, 0.1, 0.05), p + Vector3(0.75, 1.13, 0.09))
	var i := 0
	for c: Color in [Color(0.7, 0.14, 0.1), Color(0.12, 0.12, 0.13), Color(0.75, 0.7, 0.6), Color(0.1, 0.2, 0.4)]:
		_cyl(_mat(c, 0.1, 0.35), 0.045, 0.2, p + Vector3(-0.8 + i * 0.12, 1.06, -0.2))
		_cyl(_mat(Color(0.85, 0.85, 0.85), 0.2, 0.4), 0.02, 0.05, p + Vector3(-0.8 + i * 0.12, 1.185, -0.2))
		i += 1
	_box(_mat(Color(0.09, 0.09, 0.1), 0.0, 0.5), Vector3(0.24, 0.17, 0.17), p + Vector3(0.1, 1.04, -0.1))
	_box(_mat(Color(0.5, 0.48, 0.44), 0.0, 0.95), Vector3(0.3, 0.012, 0.24), p + Vector3(-0.25, 0.962, 0.18), Vector3(0, 0.4, 0))
	for j in 2:   # ruedas de repuesto bajo el banco
		_cyl(_mat(Color(0.05, 0.05, 0.05), 0.0, 0.9), 0.15, 0.24, p + Vector3(-0.55 + j * 0.42, 0.36, 0.05))


## Tablero perforado con llaves y destornilladores colgados.
func _tool_board(p: Vector3) -> void:
	_box(_mat(Color(0.09, 0.1, 0.11), 0.0, 0.8), Vector3(2.0, 0.95, 0.03), p)
	var chrome := _mat(Color(0.72, 0.73, 0.75), 1.0, 0.3)
	for k in 8:   # llaves fijas, de mayor a menor
		var l := 0.34 - k * 0.026
		var x := -0.85 + k * 0.11
		_box(chrome, Vector3(0.018, l, 0.01), p + Vector3(x, 0.2, 0.03))
		for s: float in [-1.0, 1.0]:
			var ring := TorusMesh.new()
			ring.inner_radius = 0.012
			ring.outer_radius = 0.026 - k * 0.001
			ring.rings = 20
			_mesh(ring, chrome, p + Vector3(x, 0.2 + s * l * 0.5, 0.03), Vector3(PI * 0.5, 0, 0))
	for k in 5:
		var x := 0.2 + k * 0.1
		_cyl(_mat(Color(0.75, 0.2, 0.08) if k % 2 == 0 else Color(0.1, 0.1, 0.1), 0.0, 0.4), 0.017, 0.12, p + Vector3(x, 0.33, 0.04))
		_cyl(chrome, 0.005, 0.2 - k * 0.02, p + Vector3(x, 0.18 + k * 0.01, 0.04))
	_box(_mat(Color(0.3, 0.2, 0.12), 0.0, 0.7), Vector3(0.028, 0.34, 0.03), p + Vector3(0.82, 0.18, 0.04))   # martillo
	_box(_mat(Color(0.25, 0.25, 0.27), 0.9, 0.4), Vector3(0.15, 0.045, 0.045), p + Vector3(0.82, 0.36, 0.04))
	var chain := TorusMesh.new()   # cadena y neumático colgados
	chain.inner_radius = 0.1
	chain.outer_radius = 0.125
	_mesh(chain, _mat(Color(0.35, 0.32, 0.28), 0.9, 0.45), p + Vector3(-0.6, -0.22, 0.03), Vector3(PI * 0.5, 0, 0))
	_box(chrome, Vector3(0.34, 0.022, 0.018), p + Vector3(0.1, -0.18, 0.04), Vector3(0, 0, 0.5))
	_box(chrome, Vector3(0.28, 0.022, 0.018), p + Vector3(0.5, -0.2, 0.04), Vector3(0, 0, -0.4))


## Carro de herramientas rojo con cajones.
func _chest(p: Vector3) -> void:
	var red := _mat(Color(0.45, 0.035, 0.03), 0.35, 0.35)
	var trim := _mat(Color(0.65, 0.65, 0.67), 0.95, 0.3)
	_box(red, Vector3(0.95, 0.86, 0.55), p + Vector3(0, 0.6, 0))
	_box(_mat(Color(0.06, 0.06, 0.065), 0.1, 0.7), Vector3(1.0, 0.04, 0.6), p + Vector3(0, 1.05, 0))
	var y := 0.95
	for h: float in [0.1, 0.1, 0.13, 0.17, 0.2]:
		_box(red, Vector3(0.87, h - 0.018, 0.02), p + Vector3(0, y - h * 0.5, 0.282))
		_box(trim, Vector3(0.83, 0.014, 0.024), p + Vector3(0, y - 0.022, 0.292))
		y -= h
	for x: float in [-0.4, 0.4]:
		for z: float in [-0.2, 0.2]:
			_cyl(_mat(Color(0.04, 0.04, 0.04), 0.0, 0.8), 0.075, 0.045, p + Vector3(x, 0.075, z), Vector3(0, 0, PI * 0.5))
	_box(_mat(Color(0.1, 0.1, 0.11), 0.2, 0.5), Vector3(0.38, 0.18, 0.2), p + Vector3(-0.2, 1.16, 0))   # caja portátil
	_cyl(trim, 0.012, 0.26, p + Vector3(-0.2, 1.28, 0), Vector3(0, 0, PI * 0.5))


func _shelf(p: Vector3) -> void:
	var steel := _mat(Color(0.16, 0.17, 0.19), 0.7, 0.5)
	for x: float in [-1.0, 1.0]:
		for z: float in [-0.25, 0.25]:
			_box(steel, Vector3(0.045, 2.2, 0.045), p + Vector3(x, 1.1, z))
	for y: float in [0.25, 0.95, 1.6, 2.18]:
		_box(steel, Vector3(2.05, 0.035, 0.56), p + Vector3(0, y, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for y: float in [0.27, 0.97, 1.62]:
		var x := -0.85
		while x < 0.8:
			var w := rng.randf_range(0.16, 0.36)
			var h := rng.randf_range(0.16, 0.38)
			if rng.randf() < 0.55:
				var c: Color = [Color(0.4, 0.29, 0.18), Color(0.32, 0.24, 0.16), Color(0.1, 0.1, 0.11), Color(0.2, 0.22, 0.25)][rng.randi() % 4]
				_box(_mat(c, 0.0, 0.8), Vector3(w, h, 0.36), p + Vector3(x + w * 0.5, y + h * 0.5, rng.randf_range(-0.05, 0.05)), Vector3(0, rng.randf_range(-0.1, 0.1), 0))
			else:
				_cyl(_mat([Color(0.12, 0.16, 0.22), Color(0.5, 0.46, 0.1), Color(0.35, 0.35, 0.36)][rng.randi() % 3], 0.4, 0.4), 0.09, h, p + Vector3(x + 0.1, y + h * 0.5, 0.02))
			x += w + rng.randf_range(0.04, 0.14)


## Ruedas de repuesto: una pila y dos apoyadas en la pared.
func _wheels() -> void:
	for k in 3:
		_mesh(BikeWheel3D.mesh(true), null, Vector3(2.55, 0.085 + k * 0.15, -2.75), Vector3(PI * 0.5, 0, k * 0.4))
	_mesh(BikeWheel3D.mesh(false), null, Vector3(0.75, 0.35, BACK + 0.2), Vector3(-0.22, 0.05, 0.3))
	_mesh(BikeWheel3D.mesh(true), null, Vector3(1.3, 0.35, BACK + 0.24), Vector3(-0.25, -0.1, 0))


func _floor_props() -> void:
	var red := _mat(Color(0.5, 0.04, 0.03), 0.0, 0.45)
	_box(red, Vector3(0.3, 0.36, 0.17), Vector3(-1.25, 0.18, BACK + 0.75), Vector3(0, 0.5, 0))   # bidón de gasolina
	_box(red, Vector3(0.2, 0.035, 0.05), Vector3(-1.25, 0.42, BACK + 0.75), Vector3(0, 0.5, 0))
	_cyl(_mat(Color(0.06, 0.06, 0.06), 0.0, 0.5), 0.028, 0.1, Vector3(-1.15, 0.41, BACK + 0.81), Vector3(0, 0, -0.5))
	# Banderín de cuadros y tablón de madera apoyado.
	_box(_mat(Color(0.34, 0.25, 0.16), 0.0, 0.85), Vector3(0.24, 2.5, 0.035), Vector3(2.05, 1.23, BACK + 0.28), Vector3(-0.1, 0, 0.02))
	# Manguera de aire enrollada en la pared.
	for k in 4:
		var t := TorusMesh.new()
		t.inner_radius = 0.2 + k * 0.004
		t.outer_radius = 0.226 + k * 0.004
		_mesh(t, _mat(Color(0.55, 0.22, 0.03), 0.0, 0.5), Vector3(0.6, 1.9 + k * 0.012, BACK + 0.07 + k * 0.022), Vector3(PI * 0.5, 0, 0))
	# Tapete de goma bajo la moto.
	_box(_mat(Color(0.035, 0.035, 0.038), 0.0, 0.85), Vector3(2.6, 0.012, 1.15), Vector3(1.0, 0.006, 0.0), Vector3(0, 2.21 - PI * 0.5, 0))
