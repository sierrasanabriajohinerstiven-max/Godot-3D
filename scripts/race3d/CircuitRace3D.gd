class_name CircuitRace3D
extends Node3D
## Carrera en el circuito 3D de motocross: el jugador contra 3 rivales con piloto automático,
## 3 vueltas, cuenta atrás, cámara de persecución y un marcador sencillo (la interfaz definitiva
## llega en la fase 5). Argumentos de desarrollo: --autodrive (el jugador también va solo),
## --shot=ruta.png (captura cada segundo) y --quit-at=S.

const RIVALS := [["MAX", &"rookie", Color(0.2, 0.55, 0.95)], ["LUNA", &"rookie", Color(0.95, 0.8, 0.15)], ["RAY", &"rookie", Color(0.92, 0.25, 0.3)]]
const COUNTDOWN := 3.0

var circuit: Circuit3D
var tracker: RaceTracker3D
var player: Bike3D
var bikes: Array[Bike3D] = []
var camera: ChaseCamera3D
var hud: Hud3D
var colors: Array[Color] = []          ## Color de cada moto (tabla y minimapa).
var _results_shown: bool = false
var visual: bool = true
var _countdown: float = COUNTDOWN
var _autodrive: bool = false
var _shot_path := ""
var _quit_at := 0.0
var _t := 0.0
var _next_shot := 1.0
var _shot_n := 0
var _perf := false
var _next_perf := 2.0
var _worst_ms := 0.0


func _ready() -> void:
	# Interpolación de física: la pantalla (60/144 Hz) y la física (120 Hz) no van al mismo ritmo;
	# sin esto unos fotogramas se repiten y otros saltan (tirones y estela).
	get_tree().physics_interpolation = true
	var args := OS.get_cmdline_user_args()
	_autodrive = args.has("--autodrive")
	_perf = args.has("--perf")
	CircuitDecor3D.force_low = args.has("--low")
	for a in args:
		if a.begins_with("--shot="):
			_shot_path = a.substr(7)
		elif a.begins_with("--quit-at="):
			_quit_at = float(a.substr(10))
	if circuit == null:
		setup(visual)
	for a in args:
		if a.begins_with("--cam-yaw=") and camera:   # solo desarrollo: cámara lateral para capturas
			camera.orbit_yaw = deg_to_rad(float(a.substr(10)))
			camera.hold_orbit = true
	for a in args:
		if a.begins_with("--start-at="):   # solo desarrollo: empezar en un punto del circuito
			var xf := circuit.transform_at(float(a.substr(11)))
			xf.origin.y += 0.6
			player.global_transform = xf
			player.set_respawn(xf)


## Crea el circuito, las motos y el control de carrera. `p_visual` = false en las pruebas.
func setup(p_visual: bool) -> void:
	_build_world(p_visual)
	for i in 4:
		var xf := grid_xf(i)
		var b := Bike3D.new()
		b.tuning = BikeTuning3D.new()
		b.transform = xf
		b.player_controlled = false
		add_child(b)
		b.set_respawn(xf)
		bikes.append(b)
		var is_player := i == 0
		var rider_name: String = "TÚ" if is_player else String(RIVALS[i - 1][0])
		tracker.add_rider(b, rider_name)
		# Empiezan en el último sector para que cruzar la meta inicie la vuelta 1 sin contarla.
		tracker.riders[i].sector = RaceTracker3D.SECTORS - 1
		tracker.riders[i].lap = -1
		if not is_player or _autodrive or not visual:
			var pilot := BikePilot3D.new()
			pilot.bike = b
			pilot.circuit = circuit
			pilot.skill = 1.0 if is_player else [0.95, 0.9, 0.85][i - 1]
			pilot.lane = [-1.5, 1.5, -0.5, 0.5][i]
			pilot.process_mode = Node.PROCESS_MODE_DISABLED
			pilot.name = "Pilot"
			b.add_child(pilot)
		if visual:
			colors.append(MotoApp.player_color() if is_player else RIVALS[i - 1][2])
			var vis := Bike3DVisual.new()
			add_child(vis)
			var data := GameData.vehicle(&"rookie").duplicate()
			if is_player:
				data.color_primary = MotoApp.player_color()
				data.color_rider = Color(0.18, 0.1, 0.3)
			else:
				data = data.duplicate()
				data.color_primary = RIVALS[i - 1][2]
				data.color_rider = (RIVALS[i - 1][2] as Color).darkened(0.3)
			vis.setup(b, data, i + 1, "" if is_player else rider_name)
	player = bikes[0]
	_build_view()


func _build_world(p_visual: bool) -> void:
	visual = p_visual
	circuit = Circuit3D.new()
	add_child(circuit)
	circuit.build(visual)
	if visual:
		var decor := CircuitDecor3D.new()
		add_child(decor)
		decor.build(circuit)
	tracker = RaceTracker3D.new()
	tracker.circuit = circuit
	add_child(tracker)


## Parrilla: 2 filas de 2 detrás de la línea de salida.
func grid_xf(i: int) -> Transform3D:
	var xf := circuit.transform_at(circuit.length - 5.0 - float(i / 2) * 5.0, -2.2 if i % 2 == 0 else 2.2)
	xf.origin.y += 0.6
	return xf


func _build_view() -> void:
	if visual:
		camera = ChaseCamera3D.new()
		camera.target = player
		camera.ground_y = circuit.ground_y
		add_child(camera)
		camera.current = true
		add_child(FramePacer.new())
		hud = Hud3D.new()
		add_child(hud)
		hud.set_track(circuit.points)
		hud.bind_tricks(player.tricks)


## Arranca la carrera (al acabar la cuenta atrás).
func go() -> void:
	tracker.start()
	player.player_controlled = not _autodrive and visual
	for b in bikes:
		var p := b.get_node_or_null("Pilot")
		if p != null:
			p.process_mode = Node.PROCESS_MODE_INHERIT


func _physics_process(delta: float) -> void:
	if _countdown > 0.0:
		_countdown -= delta
		if _countdown <= 0.0:
			go()


func _process(delta: float) -> void:
	if not visual:
		return
	_dev(delta)
	var me: Dictionary = tracker.riders[0]
	var rows: Array = []
	var dots: Array = []
	var order := tracker.riders.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.position) < int(b.position))
	for r: Dictionary in order:
		var i := tracker.riders.find(r)
		rows.append({"name": r.name, "color": colors[i], "me": i == 0, "finished": r.finished, "time": r.time})
	for i in tracker.riders.size():
		dots.append({"pos": (tracker.riders[i].bike as Node3D).global_position, "color": colors[i], "me": i == 0})
	hud.show_state({"lap": clampi(int(me.lap) + 1, 1, tracker.laps), "laps": tracker.laps, "pos": me.position,
		"total": tracker.riders.size(), "time": tracker.race_time, "best": me.best_lap, "speed": player.speed_kmh(),
		"gear": player.gear + 1, "rpm": player.rpm, "manual": player.manual_gears, "standings": rows, "dots": dots})
	if _countdown > 0.0:
		hud.show_center(str(ceili(_countdown)), "¡Prepárate!")
	elif tracker.race_time < 1.0:
		hud.show_center("¡YA!")
	elif me.finished:
		hud.show_center("META", "%dº lugar · %s · %d pts de piruetas" % [me.position, Hud3D.fmt(me.time), hud.trick_points()])
		if not _results_shown and (tracker.all_finished() or tracker.race_time > float(me.time) + 20.0):
			_results_shown = true
			var res: Array = []
			for r: Dictionary in rows:
				var rr: Dictionary = r.duplicate()
				rr["pos"] = res.size() + 1
				res.append(rr)
			hud.show_results("RESULTADOS", res)
	elif player.state == Bike3D.State.CRASHED:
		hud.show_center("¡CAÍDA!", "reapareces enseguida")
	elif int(me.lap) == tracker.laps - 1 and tracker.race_time > 5.0:
		hud.show_center("", "ÚLTIMA VUELTA")
	else:
		hud.show_center("")

static func _fmt(t: float) -> String:
	return "%d:%05.2f" % [int(t) / 60, fmod(t, 60.0)]


func _exit_tree() -> void:
	get_tree().physics_interpolation = false


func _dev(delta: float) -> void:
	_t += delta
	if _t > 1.0:
		_worst_ms = maxf(_worst_ms, delta * 1000.0)
	if _perf and _next_perf == 2.0 and _t >= 2.0:
		_perf_dump()
	if _perf and _t >= _next_perf:
		_next_perf += 2.0
		print("PERF worst=%.1fms " % _worst_ms, "t=%.0f fps=%d frame=%.1fms process=%.1fms physics=%.1fms draws=%d prims=%dk objs=%d vram=%dMB nodes=%d" % [_t, Engine.get_frames_per_second(), 1000.0 / maxf(Engine.get_frames_per_second(), 1), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
		_worst_ms = 0.0
	if _shot_path != "" and _t >= _next_shot:
		_next_shot += 1.0
		_shot_n += 1
		get_viewport().get_texture().get_image().save_png(_shot_path.get_basename() + "_%02d.png" % _shot_n)
	if _quit_at > 0.0 and _t >= _quit_at:
		get_tree().quit()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match (e as InputEventKey).keycode:
			KEY_R:
				player.respawn()
			KEY_ESCAPE:
				SceneManager.goto_scene(MotoApp.menu_scene())


func _perf_dump() -> void:
	var stats := {}
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is GeometryInstance3D and (n as Node3D).is_visible_in_tree():
			var top := n
			while top.get_parent() != self and top.get_parent() != null:
				top = top.get_parent()
			var key := "%s/%s" % [top.get_class(), top.name]
			if top is CircuitDecor3D:
				var mesh_name := ""
				if n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
					var mm0 := (n as MultiMeshInstance3D).multimesh
					mesh_name = "%s x%d" % [mm0.mesh.get_class(), mm0.instance_count]
				key += " " + n.name + " " + mesh_name
			var tris := 0
			var count := 1
			if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
				tris = _tris((n as MeshInstance3D).mesh)
			elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
				var mm := (n as MultiMeshInstance3D).multimesh
				tris = _tris(mm.mesh) * mm.instance_count
			var s: Array = stats.get(key, [0, 0, 0])
			s[0] += count
			s[1] += tris
			s[2] += 1 if (n as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF else 0
			stats[key] = s
	for k in stats:
		print("DUMP %s instances=%d tris=%dk shadowcasters=%d" % [k, stats[k][0], stats[k][1] / 1000, stats[k][2]])


static func _tris(m: Mesh) -> int:
	if m == null:
		return 0
	var t := 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		t += (idx.size() if idx.size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return t