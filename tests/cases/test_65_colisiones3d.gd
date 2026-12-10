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
		b.steer_input = -0.22 if b.wall_hits == 0 else -0.08   # roce en ángulo bajo (la salida gira a la derecha)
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

	# 4) No se puede salir de la pista: las vallas no tienen huecos ni se saltan, y quien
	#    salga volando hacia un lado vuelve a la pista.
	var c: Circuit3D = race.circuit
	var space := rb.get_world_3d().direct_space_state
	var holes := 0
	for i in 400:
		var ex := c.transform_at(c.length * i / 400.0)
		for sd: float in [-1.0, 1.0]:
			for h: float in [0.3, 2.0, 5.0, 9.0]:
				var q := PhysicsRayQueryParameters3D.create(ex.origin + ex.basis.x * sd * (Circuit3D.HALF_W - 1.0) + Vector3.UP * h, ex.origin + ex.basis.x * sd * (Circuit3D.HALF_W + 3.0) + Vector3.UP * h)
				q.collision_mask = 1
				if space.intersect_ray(q).is_empty():
					holes += 1
	log_line("huecos en las vallas: %d" % holes)
	check(holes == 0, "las vallas cierran toda la pista y son más altas que cualquier salto")
	var max_out := 0.0
	for side: float in [-1.0, 1.0]:
		var fx := c.transform_at(300.0, side * 5.0)
		rb.global_transform = fx
		rb.global_position.y += 1.0
		rb.linear_velocity = fx.basis.x * side * 22.0 + Vector3.UP * 14.0 - fx.basis.z * 15.0
		rb.angular_velocity = Vector3.ZERO
		for k in 360:
			await get_tree().physics_frame
			var off := c.offset_of(rb.global_position)
			var cen := c.curve.sample_baked(off)
			max_out = maxf(max_out, Vector2(rb.global_position.x - cen.x, rb.global_position.z - cen.z).length())
	var off2 := c.offset_of(rb.global_position)
	var cen2 := c.curve.sample_baked(off2)
	var lat2 := Vector2(rb.global_position.x - cen2.x, rb.global_position.z - cen2.z).length()
	log_line("lanzada hacia la valla: se alejó %.1f m del centro (borde %.1f), termina a %.1f m" % [max_out, Circuit3D.HALF_W, lat2])
	check(lat2 < Circuit3D.HALF_W, "lanzada contra la valla, la moto termina dentro de la pista")
	check(max_out < Circuit3D.HALF_W + 3.0, "la moto nunca llega al campo")
	race.queue_free()
