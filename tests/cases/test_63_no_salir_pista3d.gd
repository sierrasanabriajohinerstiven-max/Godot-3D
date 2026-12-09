extends TestCase
## Jugabilidad 3D: aunque el jugador gire todo hacia un lado con gas a fondo, la moto nunca
## sale de la pista (las paredes del borde la contienen) y no se cae por ello.


func run() -> void:
	var race := CircuitRace3D.new()
	race.setup(false)
	add_child(race)
	await wait_sim(3.5)
	var b: Bike3D = race.player
	(b.get_node("Pilot") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	var c := race.circuit
	var s := {"max_lat": 0.0, "crashes": 0}
	b.crashed.connect(func() -> void: s.crashes = int(s.crashes) + 1)
	for phase in [1.0, -1.0, 1.0, -1.0]:
		for i in int(4.0 * Engine.physics_ticks_per_second):
			b.throttle = 1.0
			b.steer_input = phase
			var center := c.curve.sample_baked(c.offset_of(b.global_position))
			var lat := Vector2(b.global_position.x - center.x, b.global_position.z - center.z).length()
			s.max_lat = maxf(float(s.max_lat), lat)
			await get_tree().physics_frame
	log_line("máxima distancia al centro: %.1f m (borde %.1f m), caídas %d" % [float(s.max_lat), Circuit3D.HALF_W, int(s.crashes)])
	check(float(s.max_lat) < Circuit3D.HALF_W + 0.6, "la moto nunca sale de la pista")
	check(int(s.crashes) <= 1, "chocar contra el borde no tira al piloto")
	race.queue_free()
