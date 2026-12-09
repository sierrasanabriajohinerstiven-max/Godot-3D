class_name Bike3DVisual
extends Node3D
## Dibujo de una Bike3D con el modelo detallado de la vista 3D (chasis tubular, motor, aletas,
## escape, ruedas con tacos y radios, piloto con casco y equipo). El modelo lo construye
## World3DView._make_bike; aquí solo se coloca según el estado de la física 3D: ruedas con su
## suspensión y giro, horquilla con el manillar, basculante y peso del piloto.
## Ejes del modelo: x adelante, y arriba, z derecha. Ejes de Bike3D: −Z adelante, +X derecha.

const MODEL_Y := 0.15   ## m: altura del origen del modelo sobre el origen de la moto.

var bike: Bike3D
var _model: World3DView   ## Solo se usa como constructor y contenedor del modelo (no es una vista).
var _parts: Dictionary = {}
const GLB := "res://assets/models/moto34/Moto_34/moto_34.glb"
const GLB_WHEELBASE := 1.336   ## m entre ejes en el modelo importado.
const GLB_WHEEL_Y := 0.47      ## m: el eje de las ruedas está esta distancia bajo el origen.
var _glb: Node3D
var _skel: Skeleton3D
var _bones: Dictionary = {}
var _axle: Dictionary = {}
var _dust: CPUParticles3D
var _mud: CPUParticles3D


func setup(p_bike: Bike3D, data: VehicleData = null, number: int = 7, tag: String = "") -> void:
	bike = p_bike
	if data == null:
		data = GameData.vehicle(&"rookie")
	_model = World3DView.new()
	_model.enabled_3d = false
	add_child(_model)
	_model.set_process(false)
	_model.set_physics_process(false)
	_model.set_process_unhandled_input(false)
	_model.rotation.y = PI * 0.5        # x del modelo → −Z de la moto
	_model.position.y = MODEL_Y
	_parts = _model._make_bike(data, number, tag)
	(_parts.blob as Node3D).visible = false
	# Moto: modelo importado (moto_34.glb). Del modelo procedural solo queda el piloto.
	for ch in (_parts.bike as Node3D).get_children():
		if ch != _parts.rider:
			ch.free()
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
	tint.set_shader_parameter("team_hsv", Vector3(col.h, clampf(col.s * 1.1, 0.0, 1.0), clampf(col.v * 1.15, 0.0, 1.3)))
	body.material_override = tint
	for n in ["Steer", "ForkLower", "WheelF", "Swingarm", "WheelR"]:
		_bones[n] = _skel.find_bone(n)
	# Eje de cada rueda/basculante en el espacio local del hueso (el eje es z del modelo).
	for n in ["WheelF", "WheelR", "Swingarm"]:
		_axle[n] = (_skel.get_bone_global_rest(_bones[n]).basis.inverse() * Vector3.BACK).normalized()
	# Rendimiento: las ~110 piezas del modelo se funden en una malla por grupo rígido.
	(_parts.rider as Node3D).visible = false   # el modelo importado ya trae su piloto
	_dust = _make_dust()
	add_child(_dust)
	_mud = _make_mud()
	add_child(_mud)
   # aquí hay sombras reales


func _process(delta: float) -> void:
	if bike == null or _parts.is_empty():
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
	_pose_rot("WheelF", Quaternion(_axle.WheelF, -bike.wheel_spin_f))
	_pose_rot("WheelR", Quaternion(_axle.WheelR, -bike.wheel_spin_r))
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


func _pose_rot(bone: String, q: Quaternion) -> void:
	var i: int = _bones[bone]
	_skel.set_bone_pose_rotation(i, _skel.get_bone_rest(i).basis.get_rotation_quaternion() * q)


static func _soft_quad(size: float, unshaded: bool = false) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = World3DView._blob_texture()
	m.roughness = 1.0
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # el polvo es claro aunque esté a la sombra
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
	p.color_ramp = _ramp(Color(0.76, 0.65, 0.5, 0.2), Color(0.84, 0.76, 0.64, 0.0))
	p.mesh = _soft_quad(0.9, true)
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
	p.mesh = _soft_quad(0.35)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p
