extends Node3D
## Escaparate de la moto y el piloto (desarrollo): gira la cámara alrededor y guarda capturas.
##   godot --path . res://scenes/race3d/BikeShowcase3D.tscn -- --shot=ruta.png

var _shot := ""
var _t := 0.0
var _n := 0
var _cam: Camera3D
const VIEWS := [Vector3(2.6, 1.1, 0.0), Vector3(1.9, 1.2, 1.9), Vector3(-0.3, 1.0, 2.7), Vector3(-2.2, 1.3, 1.4), Vector3(0.9, 0.7, -2.3)]


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			_shot = a.substr(7)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.2, 0.18, 0.24)
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.8)
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	floor_mi.mesh = pm
	add_child(floor_mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	body.add_child(cs)
	add_child(body)
	var bike := Bike3D.new()
	bike.player_controlled = false
	bike.position = Vector3(0, 0.6, 0)
	bike.freeze = true
	add_child(bike)
	var vis := Bike3DVisual.new()
	add_child(vis)
	var data := GameData.vehicle(&"rookie").duplicate()
	data.color_primary = Color(0.56, 0.24, 1.0)
	data.color_rider = Color(0.18, 0.1, 0.3)
	vis.setup(bike, data, 7, "")
	_cam = Camera3D.new()
	_cam.fov = 45
	add_child(_cam)
	_cam.current = true


func _process(delta: float) -> void:
	_t += delta
	var i := mini(int(_t / 0.6), VIEWS.size() - 1)
	_cam.position = VIEWS[i] + Vector3(0, 0.6, 0)
	_cam.look_at(Vector3(0, 0.95, 0))
	if _shot != "" and _t > 0.6 * (_n + 1) - 0.05 and _n < VIEWS.size():
		_n += 1
		get_viewport().get_texture().get_image().save_png(_shot.get_basename() + "_%d.png" % _n)
		if _n == VIEWS.size():
			get_tree().quit()
