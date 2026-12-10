extends TestCase
## Colisiones jugables 3D: al rozar la valla la moto se desliza y conserva velocidad (no se frena
## en seco ni se cae), y dos motos que se chocan de lado siguen en pie.


func run() -> void:
	var race := CircuitRace3D.new()
	race.setup(false)
	add_child(race)
	await wait_sim(3.5)
	var b: Bike3D = race.player
	(b.get_node("Pilot") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	var s := {"crashes": 0, "min_v": 999.0}
	b.crashed.connect(func() -> void: s.crashes = int(s.crashes) + 1)
	# 1) Contra la valla: acelerar y girar hacia un lado hasta tocarla, luego seguir pegado.
	for i in int(6.0 * Engine.physics_ticks_per_second):
		b.throttle = 1.0
		b.steer_input = 0.22 if b.wall_hits == 0 else 0.08   # roce en ángulo bajo, como en carrera
		if i > int(3.0 * Engine.physics_ticks_per_second):
			s.min_v = minf(float(s.min_v), b.speed())
		await get_tree().physics_frame
	log_line("roces con valla %d, velocidad mínima al rozar %.1f m/s, caídas %d" % [b.wall_hits, float(s.min_v), int(s.crashes)])
	check(b.wall_hits > 0, "la moto llegó a tocar la valla")
	check(int(s.crashes) == 0, "rozar la valla no tira al piloto")
	check(float(s.min_v) > 4.0, "al rozar la valla la moto sigue avanzando (no se frena en seco)")
	# 2) Contra otra moto: empujar de lado a un rival.
	var rival: Bike3D = null
	for n in race.bikes:
		if n != b:
			rival = n
			break
	var rc := {"n": 0}
	rival.crashed.connect(func() -> void: rc.n = int(rc.n) + 1)
	var xf := rival.global_transform
	b.global_transform = Transform3D(xf.basis, xf.origin + xf.basis.x * 1.2 + Vector3(0, 0.3, 0))
	b.linear_velocity = rival.linear_velocity - xf.basis.x * 4.0
	for i in int(2.0 * Engine.physics_ticks_per_second):
		b.throttle = 1.0
		b.steer_input = -0.5
		await get_tree().physics_frame
	log_line("choque lateral: caídas jugador %d, rival %d" % [int(s.crashes), int(rc.n)])
	check(int(s.crashes) == 0 and int(rc.n) == 0, "un choque lateral entre motos no tira a nadie")

	# 3) Marcha atrás: con la moto parada, mantener el freno la hace retroceder despacio.
	var rb: Bike3D = race.player
	rb.global_transform = race.circuit.transform_at(20.0)
	rb.global_position.y += 0.6
	rb.linear_velocity = Vector3.ZERO
	rb.angular_velocity = Vector3.ZERO
	await wait_sim(1.5)
	rb.player_controlled = true
	Input.action_press(InputConfig.BRAKE)
	await wait_sim(2.5)
	Input.action_release(InputConfig.BRAKE)
	var v_back := -rb.linear_velocity.dot(-rb.global_basis.z)
	log_line("marcha atrás: %.1f m/s hacia atrás" % v_back)
	check(v_back > 1.5, "con S y la moto parada, retrocede")
	check(v_back < 4.0, "la marcha atrás es lenta")
	race.queue_free()
