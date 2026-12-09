class_name Playground3D
extends Node3D
## Pista de pruebas de la física 3D (fase 1): recta, rampa de salto con aterrizaje, lomas
## (whoops), una cuesta lateral y conos para hacer slalom. Se juega con W/S, A/D, Q/E y Espacio.
## También la usan las pruebas automáticas (build_world).

const KICKER_Z := -80.0

var bike: Bike3D
var camera: Camera3D
var hud: Label
var _cam_yaw: float = 0.0


func _ready() -> void:
	build_world(self, true)
	bike = spawn_bike(self, Transform3D(Basis.IDENTITY, Vector3(0, 0.9, 0)))
	var vis := Bike3DVisual.new()
	add_child(vis)
	vis.setup(bike)
	camera = Camera3D.new()
	camera.fov = 68.0
	camera.far = 800.0
	add_child(camera)
	camera.current = true
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(16, 12)
	hud.add_theme_font_size_override("font_size", 20)
	hud.add_theme_color_override("font_color", Color.WHITE)
	hud.add_theme_color_override("font_outline_color", Color(0.25, 0.1, 0.4))
	hud.add_theme_constant_override("outline_size", 6)
	layer.add_child(hud)
	# --autodrive: recorre la recta, salta la rampa y pasa las lomas solo (capturas y demostración).
	var args := OS.get_cmdline_user_args()
	if args.has("--autodrive"):
		bike.player_controlled = false
	for a in args:
		if a.begins_with("--shot="):
			_shot_path = a.substr(7)
		elif a.begins_with("--quit-at="):
			_quit_at = float(a.substr(10))


var _shot_path := ""
var _quit_at := 0.0
var _t := 0.0
var _next_shot := 1.0
var _shot_n := 0


## --shot=ruta.png guarda ruta_01.png, ruta_02.png... cada segundo; --quit-at=S cierra el juego.
func _dev_capture(delta: float) -> void:
	_t += delta
	if _shot_path != "" and _t >= _next_shot:
		_next_shot += 1.0
		_shot_n += 1
		get_viewport().get_texture().get_image().save_png(_shot_path.get_basename() + "_%02d.png" % _shot_n)
	if _quit_at > 0.0 and _t >= _quit_at:
		get_tree().quit()


func _physics_process(_delta: float) -> void:
	if bike == null or bike.player_controlled:
		return
	var f := bike.forward()
	var heading := atan2(-f.x, -f.z)
	bike.throttle = 1.0 if bike.speed_kmh() < 50.0 else 0.3
	bike.steer_input = clampf(-bike.global_position.x * 0.08 + heading * 1.5, -1.0, 1.0)


static func spawn_bike(parent: Node, xf: Transform3D, tuning: BikeTuning3D = null) -> Bike3D:
	var b := Bike3D.new()
	b.tuning = tuning if tuning != null else BikeTuning3D.new()
	b.transform = xf
	parent.add_child(b)
	b.set_respawn(xf)
	return b


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m


## Caja estática (con su malla si `visual`).
static func add_box(parent: Node, size: Vector3, xf: Transform3D, col: Color, visual: bool) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.transform = xf
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	if visual:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = _mat(col)
		body.add_child(mi)
	parent.add_child(body)
	return body


## Rampa que sube hacia −Z desde z0 (borde bajo en el suelo).
static func add_ramp(parent: Node, x: float, z0: float, length: float, angle: float, width: float, col: Color, visual: bool) -> void:
	var th := 0.6
	var c := Vector3(x, length * 0.5 * sin(angle) - th * 0.5 * cos(angle), z0 - length * 0.5 * cos(angle))
	add_box(parent, Vector3(width, th, length), Transform3D(Basis(Vector3.RIGHT, angle), c), col, visual)


static func build_world(parent: Node, visual: bool) -> void:
	var dirt := Color(0.55, 0.38, 0.24)
	var grass := Color(0.25, 0.45, 0.16)
	add_box(parent, Vector3(800, 2, 800), Transform3D(Basis.IDENTITY, Vector3(0, -1, 0)), grass, visual)
	# Recta de tierra.
	add_box(parent, Vector3(10, 0.1, 260), Transform3D(Basis.IDENTITY, Vector3(0, 0.0, -110)), dirt, visual)
	# Salto: rampa de 7 m a 18° y aterrizaje en bajada.
	add_ramp(parent, 0, KICKER_Z, 7.0, deg_to_rad(18.0), 6.0, dirt.lightened(0.1), visual)
	# Mesa (tabletop) a la altura del borde de la rampa: un salto corto cae sobre ella sin chocar.
	var kick_top := 7.0 * sin(deg_to_rad(18.0))
	var kick_end := KICKER_Z - 7.0 * cos(deg_to_rad(18.0))
	var land_top_z := KICKER_Z - 20.0
	add_box(parent, Vector3(6, kick_top, kick_end - land_top_z), Transform3D(Basis.IDENTITY, Vector3(0, kick_top * 0.5, (kick_end + land_top_z) * 0.5)), dirt.darkened(0.12), visual)
	var la := deg_to_rad(13.0)
	var land_len := kick_top / sin(la)
	var c := Vector3(0, land_len * 0.5 * sin(la) - 0.3 * cos(la), land_top_z - land_len * 0.5 * cos(la))
	add_box(parent, Vector3(6, 0.6, land_len), Transform3D(Basis(Vector3.RIGHT, -la), c), dirt.lightened(0.1), visual)
	# Lomas (whoops).
	for i in 8:
		var body := StaticBody3D.new()
		body.position = Vector3(0, -2.5, -150.0 - i * 5.0)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 3.0
		cyl.height = 8.0
		cs.shape = cyl
		cs.rotation.z = PI * 0.5
		body.add_child(cs)
		if visual:
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 3.0
			cm.bottom_radius = 3.0
			cm.height = 8.0
			mi.mesh = cm
			mi.rotation.z = PI * 0.5
			mi.material_override = _mat(dirt)
			body.add_child(mi)
		parent.add_child(body)
	# Cuesta lateral de 15° y conos de slalom.
	add_ramp(parent, 40, -40.0, 40.0, deg_to_rad(15.0), 12.0, dirt.darkened(0.1), visual)
	if visual:
		for i in 10:
			var cone := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.02
			cm.bottom_radius = 0.25
			cm.height = 0.7
			cone.mesh = cm
			cone.material_override = _mat(Color(1.0, 0.45, 0.1))
			cone.position = Vector3(-30.0 + (2.5 if i % 2 == 0 else -2.5), 0.35, -20.0 - i * 9.0)
			parent.add_child(cone)
		var env := WorldEnvironment.new()
		var e := Environment.new()
		var sky := Sky.new()
		var sm := ProceduralSkyMaterial.new()
		sm.sky_top_color = Color(0.25, 0.5, 0.9)
		sm.sky_horizon_color = Color(0.7, 0.82, 0.95)
		sky.sky_material = sm
		e.background_mode = Environment.BG_SKY
		e.sky = sky
		e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		e.tonemap_mode = Environment.TONE_MAPPER_ACES
		e.tonemap_exposure = 0.85
		e.ambient_light_energy = 0.5
		env.environment = e
		parent.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-45, -30, 0)
		sun.shadow_enabled = true
		parent.add_child(sun)


func _process(delta: float) -> void:
	if bike == null:
		return
	_dev_capture(delta)
	# Cámara de persecución simple (la definitiva llega en la fase 3).
	var fwd := bike.forward()
	var flat := Vector3(fwd.x, 0, fwd.z)
	if flat.length() > 0.2:
		var want := atan2(-flat.x, -flat.z)
		_cam_yaw = lerp_angle(_cam_yaw, want, 1.0 - exp(-4.0 * delta))
	var dir := Vector3(-sin(_cam_yaw), 0, -cos(_cam_yaw))
	var p := bike.global_position
	var target := p - dir * (5.0 + bike.speed() * 0.04) + Vector3(0, 2.0, 0)
	camera.global_position = camera.global_position.lerp(target, 1.0 - exp(-8.0 * delta)) if camera.global_position != Vector3.ZERO else target
	camera.look_at(p + dir * 4.0 + Vector3(0, 0.6, 0), Vector3.UP)
	hud.text = "%d km/h   Marcha %d   Inclinación %d°   %s\n%s\nW/S acelerar/frenar · A/D girar · Q/E peso atrás/adelante · Espacio freno trasero · R reaparecer" % [
		int(bike.speed_kmh()), bike.gear + 1, int(rad_to_deg(bike.lean_angle)),
		"AIRE %.1fs" % bike.air_time if not (bike.grounded_f or bike.grounded_r) else "",
		"¡CAÍDA!" if bike.state == Bike3D.State.CRASHED else ""]


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and (e as InputEventKey).keycode == KEY_R:
		bike.respawn()
