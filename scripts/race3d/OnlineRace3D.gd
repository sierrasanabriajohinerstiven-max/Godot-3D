class_name OnlineRace3D
extends CircuitRace3D
## Carrera en línea en el circuito 3D (hasta 4 jugadores). Cada cliente simula su propia moto
## y envía su estado 20 veces por segundo; el servidor valida, cuenta vueltas, decide los puestos
## y difunde a todos. Las motos de los demás se dibujan interpoladas (RemoteBike3D).

const SEND_HZ := 20.0

var net_override: NetworkNode = null
var info_override: Dictionary = {}
var remote_collision: bool = true    ## false en pruebas con varios clientes en el mismo mundo.
var net: NetworkNode
var info: Dictionary = {}
var my_slot: int = 0
var start_ms: int = 0
var interp := NetInterpolator3D.new()
var remotes: Dictionary = {}          ## slot → RemoteBike3D
var names: Dictionary = {}            ## slot → nombre
var results: Dictionary = {}
var finished_locally: bool = false
var _started: bool = false
var _send_accum: float = 0.0
var _seq: int = 0
var _note: String = ""
var _note_t: float = 0.0
var _closing: bool = false
var _slot_color: Dictionary = {}


func _ready() -> void:
	get_tree().physics_interpolation = true
	net = net_override if net_override != null else NetworkManager
	info = info_override if not info_override.is_empty() else GameManager.online_info
	if info.is_empty() or not net.is_client_connected():
		Log.error("Online 3D race without data or connection; back to the menu", "OnlineRace3D")
		_exit()
		return
	my_slot = int(info.your_slot)
	start_ms = int(info.start_server_msec)
	if circuit == null:
		setup(visual)
	net.snapshot_received.connect(interp.add_packet)
	net.event_received.connect(_on_event)
	net.results_received.connect(_on_results)
	net.disconnected.connect(_on_connection_lost)


func setup(p_visual: bool) -> void:
	_build_world(p_visual)
	for p: Dictionary in info.players:
		var slot := int(p.slot)
		names[slot] = str(p.name)
		var is_me := slot == my_slot
		var xf := grid_xf(slot)
		var b: Bike3D = Bike3D.new() if is_me else RemoteBike3D.new()
		b.tuning = BikeTuning3D.new()
		b.transform = xf
		b.player_controlled = false
		b.name = "Bike%d" % slot
		add_child(b)
		if is_me:
			b.set_respawn(xf)
			player = b
			bikes.append(b)
			tracker.add_rider(b, str(p.name))
			tracker.riders[0].sector = RaceTracker3D.SECTORS - 1
			tracker.riders[0].lap = -1
		else:
			(b as RemoteBike3D).slot = slot
			if not remote_collision:
				b.collision_layer = 0
				b.collision_mask = 0
			remotes[slot] = b
		if visual:
			var vis := Bike3DVisual.new()
			add_child(vis)
			var data := Customization.with_indices(GameData.vehicle(&"rookie"), int(p.get("paint", 0)), int(p.get("suit", 0)))
			_slot_color[slot] = Color(0.56, 0.24, 1.0) if is_me else data.color_primary
			vis.setup(b, data, slot + 1, "" if is_me else str(p.name))
	_build_view()


## Reloj de carrera del servidor (ms desde el pistoletazo; negativo durante la cuenta atrás).
func race_ms() -> int:
	return net.server_now_msec() - start_ms


func _physics_process(delta: float) -> void:
	if _closing or player == null:
		return
	_countdown = maxf(0.0, -race_ms() / 1000.0)
	if not _started and race_ms() >= 0:
		_started = true
		go()
	var render_t := race_ms() - NetInterpolator3D.INTERP_DELAY_MS
	for slot: int in remotes:
		(remotes[slot] as RemoteBike3D).apply(interp.sample(slot, render_t), delta)
	if _started:
		_send_accum += delta
		if _send_accum >= 1.0 / SEND_HZ:
			_send_accum = fmod(_send_accum, 1.0 / SEND_HZ)
			send_state()
	if not finished_locally and bool(tracker.riders[0].finished):
		finished_locally = true
		player.player_controlled = false
		player.throttle = 0.0
		player.brake_f = 0.6


func go() -> void:
	tracker.start()
	player.player_controlled = visual and not _autodrive
	if _autodrive or not visual:
		var pilot := BikePilot3D.new()
		pilot.bike = player
		pilot.circuit = circuit
		pilot.lane = [-1.5, 1.5, -0.5, 0.5][my_slot % 4]
		pilot.name = "Pilot"
		player.add_child(pilot)


func send_state() -> void:
	var flags := 0
	if player.state == Bike3D.State.CRASHED:
		flags |= NetSnapshot3D.FLAG_CRASHED
	if not (player.grounded_f or player.grounded_r):
		flags |= NetSnapshot3D.FLAG_AIRBORNE
	if finished_locally:
		flags |= NetSnapshot3D.FLAG_FINISHED
	_seq = (_seq + 1) & 0xFFFF
	net.send_state(NetSnapshot3D.encode_client(maxi(race_ms(), 0), _seq, flags, player.gear, NetSnapshot3D.state_of(player)))


func my_rank() -> int:
	return int((interp.latest.get(my_slot, {}) as Dictionary).get("rank", my_slot + 1))


func _process(delta: float) -> void:
	if not visual or player == null:
		return
	_dev(delta)
	var me: Dictionary = tracker.riders[0]
	var order: Array = interp.latest.values()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.rank) < int(b.rank))
	var rows: Array = []
	for e: Dictionary in order:
		var slot := int(e.slot)
		var gone := (int(e.flags) & NetSnapshot3D.FLAG_DISCONNECTED) != 0
		rows.append({"name": names.get(slot, "?"), "color": _slot_color.get(slot, Color.WHITE), "me": slot == my_slot,
			"finished": false, "note": "✓" if (int(e.flags) & NetSnapshot3D.FLAG_FINISHED) != 0 else ("fuera" if gone else "")})
	var dots: Array = [{"pos": player.global_position, "me": true}]
	for slot: int in remotes:
		var rb: RemoteBike3D = remotes[slot]
		if rb.visible:
			dots.append({"pos": rb.global_position, "color": _slot_color.get(slot, Color.WHITE)})
	hud.show_state({"lap": clampi(int(me.lap) + 1, 1, tracker.laps), "laps": tracker.laps, "pos": my_rank(), "total": names.size(),
		"time": maxf(race_ms(), 0) / 1000.0, "best": me.best_lap, "speed": player.speed_kmh(), "gear": player.gear + 1,
		"rpm": player.rpm, "manual": player.manual_gears, "ping": net.rtt_ms, "standings": rows, "dots": dots})
	_note_t -= delta
	if not results.is_empty():
		pass
	elif _countdown > 0.0:
		hud.show_center(str(ceili(_countdown)), "EN LÍNEA · %d jugadores" % names.size())
	elif race_ms() < 1000:
		hud.show_center("¡YA!")
	elif finished_locally:
		hud.show_center("META", "%dº · esperando al resto…" % my_rank())
	elif _note_t > 0.0:
		hud.show_center("", _note)
	elif player.state == Bike3D.State.CRASHED:
		hud.show_center("¡CAÍDA!", "reapareces enseguida")
	else:
		hud.show_center("")


func _show_note(text: String) -> void:
	_note = text
	_note_t = 2.5

func _on_event(kind: String, data: Dictionary) -> void:
	match kind:
		"player_finished":
			if int(data.slot) != my_slot:
				_show_note("%s llegó %dº" % [data.name, int(data.rank)])
		"player_left":
			if int(data.slot) != my_slot:
				_show_note("%s se desconectó" % data.name)
		"disqualified":
			player.player_controlled = false
			_show_note("Descalificado")


func _on_results(res: Dictionary) -> void:
	if _closing or not results.is_empty():
		return
	results = res
	if visual:
		var rows: Array = []
		for p: Dictionary in res.players:
			rows.append({"pos": int(p.position), "name": p.name, "time": int(p.time_ms) / 1000.0, "finished": p.finished, "me": int(p.slot) == my_slot})
		hud.show_results("RESULTADOS", rows)
		await get_tree().create_timer(6.0, false).timeout
		_return_to_lobby()


func _return_to_lobby() -> void:
	if _closing:
		return
	_closing = true
	if net.is_client_connected():
		net.back_to_lobby()
	_exit()


func _on_connection_lost() -> void:
	if _closing:
		return
	_show_note("Se perdió la conexión con el servidor")
	_closing = true
	await get_tree().create_timer(2.5, false).timeout
	_exit()


func _exit() -> void:
	if not visual:
		return
	SceneManager.goto_scene(MotoApp.menu_scene())


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match (e as InputEventKey).keycode:
			KEY_R:
				if not finished_locally:
					player.respawn()
			KEY_ESCAPE:
				_closing = true
				if net.is_client_connected():
					net.leave_room()
				_exit()
