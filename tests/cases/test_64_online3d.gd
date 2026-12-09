extends TestCase
## Multijugador 3D de punta a punta: servidor real (ENet por loopback) y 4 clientes, cada uno
## con su OnlineRace3D y su moto con física real (piloto automático). Comprueba la sala de 4,
## la salida común, que cada cliente ve a los demás donde están, que el servidor cuenta la
## vuelta y reparte los puestos sin rechazar estados legítimos, y que detecta un teletransporte.

var rig: NetRig


func run() -> void:
	rig = NetRig.create(self, {"min_players": 2})
	var nets: Array[NetworkNode] = []
	var names := ["Johiner", "Carlos", "Andres", "Sofia"]
	var s := {"infos": {}}
	for i in 4:
		var n := rig.new_client("C%d" % i)
		rig.connect_client(n, names[i])
		await wait_until(func() -> bool: return n.is_welcomed, 5.0)
		n.lobby.race_starting.connect(func(info: Dictionary) -> void: s.infos[i] = info)
		nets.append(n)
	nets[0].lobby.create_room("rookie", NetProtocol.TRACK_3D)
	await wait_until(func() -> bool: return nets[0].lobby.in_room, 3.0)
	var code := nets[0].lobby.code()
	for i in range(1, 4):
		nets[i].lobby.join_room(code, "rookie")
		await wait_until(func() -> bool: return nets[i].lobby.in_room, 3.0)
		nets[i].lobby.set_ready(true)
	# Un quinto jugador no cabe en una sala 3D.
	var extra := rig.new_client("C4")
	rig.connect_client(extra, "Quinto")
	await wait_until(func() -> bool: return extra.is_welcomed, 5.0)
	extra.lobby.join_room(code, "rookie")
	await wait_sim(0.5)
	check(not extra.lobby.in_room, "la sala 3D admite como máximo 4 jugadores")
	await wait_sim(0.3)
	nets[0].lobby.start_race()
	await wait_until(func() -> bool: return (s.infos as Dictionary).size() == 4, 3.0)
	check((s.infos as Dictionary).size() == 4, "los 4 reciben la carrera")
	var server_race: ServerRace3D = null
	for c in rig.server.server.rooms.rooms:
		server_race = rig.server.server.rooms.rooms[c].race
	check(server_race is ServerRace3D, "el servidor crea una carrera 3D")
	server_race.laps = 1

	var races: Array[OnlineRace3D] = []
	for i in 4:
		var r := OnlineRace3D.new()
		r.visual = false
		r.remote_collision = false
		r.net_override = nets[i]
		r.info_override = s.infos[i]
		add_child(r)
		r.tracker.laps = 1
		races.append(r)
	check(races[0].remotes.size() == 3, "cada cliente dibuja a los otros 3")

	# Durante la carrera: lo que ve el cliente 0 de los demás coincide con donde están.
	var err := {"max": 0.0, "n": 0}
	var t0 := Time.get_ticks_msec()
	await wait_until(func() -> bool:
		if races[0].race_ms() > 3000:
			for j in range(1, 4):
				var seen: Vector3 = races[0].remotes[races[j].my_slot].global_position
				# El remoto se dibuja con ~110 ms de retraso: se compara con la posición real menos ese retraso.
				var real: Vector3 = races[j].player.global_position - races[j].player.linear_velocity * 0.11
				err.max = maxf(float(err.max), seen.distance_to(real))
				err.n = int(err.n) + 1
		for r in races:
			if r.results.is_empty():
				return false
		return true, 150.0)
	log_line("vuelta online en %.1f s reales; desfase máx. visto %.1f m (%d muestras)" % [(Time.get_ticks_msec() - t0) / 1000.0, float(err.max), int(err.n)])
	for r in races:
		check(not r.results.is_empty(), "%s recibe los resultados" % names[r.my_slot])
	var res: Dictionary = races[0].results
	if not res.is_empty():
		var finished := 0
		for p: Dictionary in res.players:
			log_line("%dº %s %s (%.1f s)" % [int(p.position), p.name, "meta" if p.finished else p.dnf_reason, int(p.time_ms) / 1000.0])
			finished += 1 if p.finished else 0
		check(finished == 4, "los 4 completan la vuelta validados por el servidor")
	check(float(err.max) < 3.0, "las motos remotas se ven donde están (desfase %.1f m)" % float(err.max))
	var rejected := 0
	for r in server_race.racers:
		rejected += r.rejected
	check(rejected == 0, "el servidor no rechaza estados legítimos (%d rechazados)" % rejected)

	# Un tramposo que se teletransporta es rechazado.
	var cheat := ServerRace3D.new()
	cheat.setup([{"peer_id": 1, "name": "T", "vehicle": "rookie"}], 0)
	cheat.tick(0)
	var st := {"pos": cheat.circuit.transform_at(10.0).origin, "rot": Quaternion.IDENTITY, "vel": Vector3.ZERO}
	check(bool(cheat.submit_state(0, NetSnapshot3D.encode_client(100, 1, 0, 0, st), 100).ok), "estado normal aceptado")
	st.pos = cheat.circuit.transform_at(300.0).origin
	check(not bool(cheat.submit_state(0, NetSnapshot3D.encode_client(200, 2, 0, 0, st), 200).ok), "teletransporte rechazado")
	st.pos = Vector3(500, 0, 500)
	check(not bool(cheat.submit_state(0, NetSnapshot3D.encode_client(300, 3, 0, 0, st), 300).ok), "fuera del circuito rechazado")

	for r in races:
		r.queue_free()
	rig.shutdown()
	ServerRace3D.release_shared()
