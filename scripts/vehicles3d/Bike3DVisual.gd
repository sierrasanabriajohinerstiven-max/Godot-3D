class_name Bike3DVisual
extends Node3D
## Dibujo de una Bike3D con el modelo importado moto_34.glb (moto y piloto) recoloreado con el
## color del equipo. Se coloca según el estado de la física 3D: ruedas que giran, dirección,
## suspensión, polvo y salpicaduras de barro.
## Ejes del modelo: x adelante, y arriba, z derecha. Ejes de Bike3D: −Z adelante, +X derecha.

const MODEL_Y := 0.15   ## m: altura del origen del modelo sobre el origen de la moto.

var bike: Bike3D
var _model: Node3D   ## Contenedor con los ejes del modelo (x adelante).
const GLB := "res://assets/models/moto34/Moto_34/moto_34.glb"
const GLB_WHEELBASE := 1.336   ## m entre ejes en el modelo importado.
const GLB_WHEEL_Y := 0.47      ## m: el eje de las ruedas está esta distancia bajo el origen.
var _glb: Node3D
var _skel: Skeleton3D
var _bones: Dictionary = {}
var _axle: Dictionary = {}
var _wheel_f: Node3D
var _wheel_r: Node3D
var _tint: ShaderMaterial
var _shift := Vector3.ZERO   ## Cuerpo del piloto: adelante, arriba, derecha (m).
var _last_v := 0.0
var _dirt: float = 0.15   ## 0 limpia, 1 llena de barro.
var _dust: CPUParticles3D
var _mud: CPUParticles3D


func setup(p_bike: Bike3D, data: VehicleData = null, _number: int = 7, tag: String = "") -> void:
	bike = p_bike
	if data == null:
		data = GameData.vehicle(&"rookie")
	_model = Node3D.new()
	add_child(_model)
	_model.rotation.y = PI * 0.5        # x del modelo → −Z de la moto
	_model.position.y = MODEL_Y
	# Moto, ruedas y piloto vienen del modelo importado (moto_34.glb).
	if tag != "":
		var lbl := Label3D.new()
		lbl.text = tag
		lbl.font_size = 48
		lbl.pixel_size = 0.006
		lbl.outline_size = 12
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.position = Vector3(0, 1.75, 0)
		lbl.visibility_range_begin = 9.0   # de cerca no tapa la pantalla
		add_child(lbl)
	_glb = (load(GLB) as PackedScene).instantiate() as Node3D
	_model.add_child(_glb)
	var s := bike.tuning.wheelbase / GLB_WHEELBASE
	_glb.scale = Vector3.ONE * s
	_glb.position.y = 0.12 - bike.tuning.susp_rest - MODEL_Y + GLB_WHEEL_Y * s
	_skel = _glb.find_child("Skeleton3D", true, false)
	# Color del equipo: el naranja de la textura pasa al color principal de la moto.
	var body: MeshInstance3D = _glb.find_child("Moto_34_v2", true, false)
	var src := body.mesh.surface_get_material(0) as StandardMaterial3D
	var tint := ShaderMaterial.new()
	tint.shader = preload("res://shaders/bike_tint.gdshader")
	tint.set_shader_parameter("tex", src.albedo_texture)
	var col := data.color_primary
	tint.set_shader_parameter("team_hsv", Vector3(col.h, clampf(col.s * 1.1, 0.0, 1.0), col.v))
	body.material_override = tint
	var ab := body.get_aabb()
	tint.set_shader_parameter("dirt_y", Vector2(ab.position.y, ab.position.y + ab.size.y * 0.5))
	tint.set_shader_parameter("splat", Circuit3D.noise_tex(0.12, number_seed(tag), 256))
	_tint = tint
	for n in ["Steer", "ForkLower", "WheelF", "Swingarm", "WheelR"]:
		_bones[n] = _skel.find_bone(n)
	# Eje de cada rueda/basculante en el espacio local del hueso (el eje es z del modelo).
	_wheel_f = _glb.find_child("Rueda_Delantera", true, false)
	_wheel_r = _glb.find_child("Rueda_Trasera", true, false)
	(_wheel_f as MeshInstance3D).mesh = BikeWheel3D.mesh(false)
	(_wheel_r as MeshInstance3D).mesh = BikeWheel3D.mesh(true)
	for n in ["Swingarm"]:
		_axle[n] = (_skel.get_bone_global_rest(_bones[n]).basis.inverse() * Vector3.BACK).normalized()
	var tracks := TireTracks3D.new()
	add_child(tracks)
	tracks.setup(bike)
	_dust = _make_dust()
	add_child(_dust)
	_mud = _make_mud()
	add_child(_mud)


func _process(delta: float) -> void:
	if bike == null or _glb == null:
		return
	var t := bike.tuning
	global_transform = bike.get_global_transform_interpolated()
	var drop_f := t.susp_rest - bike.compression_f * t.susp_travel if bike.grounded_f else t.susp_rest
	var drop_r := t.susp_rest - bike.compression_r * t.susp_travel if bike.grounded_r else t.susp_rest
	var sc := _glb.scale.x
	_pose_rot("Steer", Quaternion(Vector3.UP, bike.steer_angle))
	var fl: int = _bones.ForkLower
	_skel.set_bone_pose_position(fl, _skel.get_bone_rest(fl).origin - Vector3(0, (t.susp_rest - drop_f) / sc, 0))
	_pose_rot("Swingarm", Quaternion(_axle.Swingarm, -(t.susp_rest - drop_r) / 0.43))
	# Las ruedas giran sobre el eje de su propia malla (z local = eje de la rueda). Girar el
	# hueso con otro eje volteaba la llanta y se veía de frente como un disco negro.
	_wheel_f.rotation.z = -bike.wheel_spin_f
	_wheel_r.rotation.z = -bike.wheel_spin_r
	_body_language(delta)
	# Polvo de la rueda trasera (nube suave que se queda flotando) y, en el barro, salpicaduras
	# pesadas en "cola de gallo". Más intensos cuanto más rápido; al aterrizar, una nube extra.
	var v := bike.linear_velocity.length()
	var riding := bike.grounded_r and bike.state == Bike3D.State.RIDING
	var in_mud := bike.surface_grip < 0.9
	var rear_p := bike.global_transform * Vector3(0, 0.1, 0.78)
	var back := -bike.linear_velocity.normalized() if v > 0.5 else bike.global_basis.z
	_dust.emitting = riding and not in_mud and v > 6.0
	_dust.global_position = rear_p
	_dust.direction = back + Vector3.UP * 0.35
	_dust.initial_velocity_min = v * 0.05
	_dust.initial_velocity_max = v * 0.12
	_dust.speed_scale = clampf(0.6 + v / 25.0, 0.6, 1.6)
	_mud.emitting = riding and in_mud and v > 2.0
	_mud.global_position = rear_p
	_mud.direction = back + Vector3.UP * 0.5
	_mud.initial_velocity_min = 1.0 + v * 0.1
	_mud.initial_velocity_max = 1.5 + v * 0.18
	# La moto se ensucia con la carrera: polvo poco a poco, barro y charcos mucho más rápido.
	if riding:
		_dirt = minf(_dirt + v * delta * (0.004 if in_mud else 0.0002), 1.0)
		_tint.set_shader_parameter("dirt", _dirt)


## El piloto acompaña a la moto: se cuelga hacia dentro en las curvas, se echa atrás al acelerar
## y adelante al frenar, encaja los golpes y en el aire se levanta o se tira según la pirueta.
func _body_language(delta: float) -> void:
	var v := bike.speed()
	var acc := clampf((v - _last_v) / maxf(delta, 0.001) / 9.0, -1.0, 1.0)
	_last_v = v
	var want := Vector3(-acc * 0.05, 0.0, clampf(bike.lean_angle, -0.8, 0.8) * 0.1)
	if bike.grounded_f or bike.grounded_r:
		want.y = 0.03 - maxf(bike.compression_f, bike.compression_r) * 0.09
	else:
		want = Vector3(-0.07 - bike.rider_lean * 0.06, 0.06, -bike.steer_input * 0.07)
		if bike.trick_input:
			want.y = -0.06 if bike.rider_lean > 0.3 else 0.02
	_shift = _shift.lerp(want, 1.0 - exp(-9.0 * delta))
	_tint.set_shader_parameter("rider_shift", _shift)


func _pose_rot(bone: String, q: Quaternion) -> void:
	var i: int = _bones[bone]
	_skel.set_bone_pose_rotation(i, _skel.get_bone_rest(i).basis.get_rotation_quaternion() * q)


static func _soft_quad(size: float, shade: float = 1.0) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/particle_soft.gdshader")
	m.set_shader_parameter("lit", shade)
	quad.material = m
	return quad


static func _ramp(a: Color, b: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, a)
	g.set_color(1, b)
	return g


static func _grow(from: float, to: float) -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0, from))
	c.add_point(Vector2(1, to))
	return c


static func _make_dust() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.local_coords = false
	p.amount = 40
	p.lifetime = 1.2
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.2
	p.spread = 30.0
	p.gravity = Vector3(0, 0.35, 0)
	p.damping_min = 2.5
	p.damping_max = 4.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	p.scale_amount_curve = _grow(0.5, 1.9)
	p.angle_max = 360.0
	p.color_ramp = _ramp(Color(0.6, 0.5, 0.38, 0.2), Color(0.7, 0.62, 0.5, 0.0))
	p.mesh = _soft_quad(0.9)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


static func _make_mud() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.local_coords = false
	p.amount = 24
	p.lifetime = 0.5
	p.spread = 18.0
	p.gravity = Vector3(0, -12.0, 0)
	p.scale_amount_min = 0.1
	p.scale_amount_max = 0.25
	p.scale_amount_curve = _grow(1.0, 0.6)
	p.color_ramp = _ramp(Color(0.22, 0.14, 0.08, 1.0), Color(0.25, 0.16, 0.09, 0.6))
	p.mesh = _soft_quad(0.35, 0.75)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


static func number_seed(tag: String) -> int:
	return 5 + tag.hash() % 97
