extends TestCase
## Cámara de persecución y controles 3D (fase 3): la cámara va detrás de la moto a buena
## distancia, se aleja en los saltos, no se mete bajo la pista, vuelve sola detrás tras orbitar,
## y el cambio manual sube y baja marchas sin pasar de vueltas el motor.


func run() -> void:
	var race := CircuitRace3D.new()
	race.setup(false)
	add_child(race)
	var cam := ChaseCamera3D.new()
	cam.target = race.player
	cam.ground_y = race.circuit.ground_y
	cam.input_enabled = false
	race.add_child(cam)
	var s := {"behind": 0, "frames": 0, "min_d": INF, "max_d": 0.0, "air_d": 0.0, "low": 0}
	await wait_until(func() -> bool:
		var b: Bike3D = race.player
		if race.tracker.race_time < 2.0:
			return false
		var to_bike := b.global_position - cam.global_position
		var d := to_bike.length()
		s.frames = int(s.frames) + 1
		if Vector3(to_bike.x, 0, to_bike.z).normalized().dot(Vector3(b.linear_velocity.x, 0, b.linear_velocity.z).normalized()) > 0.6:
			s.behind = int(s.behind) + 1
		s.min_d = minf(float(s.min_d), d)
		s.max_d = maxf(float(s.max_d), d)
		if b.air_time > 0.5:
			s.air_d = maxf(float(s.air_d), d)
		var cy := race.circuit.height_at(race.circuit.offset_of(cam.global_position))
		if race.circuit.near_track(cam.global_position.x, cam.global_position.z) < Circuit3D.HALF_W and cam.global_position.y < cy:
			s.low = int(s.low) + 1
		return race.tracker.race_time > 30.0, 40.0)
	var behind_pct := float(s.behind) / maxf(float(s.frames), 1.0)
	log_line("detrás %.0f%% · distancia %.1f-%.1f m · en el aire %.1f m · bajo la pista %d" % [behind_pct * 100.0, float(s.min_d), float(s.max_d), float(s.air_d), int(s.low)])
	check(behind_pct > 0.85, "la cámara va detrás de la moto casi siempre")
	check_between(float(s.min_d), 2.0, 9.0, "nunca se pega a la moto")
	check(float(s.max_d) < 14.0, "nunca se aleja demasiado")
	check(float(s.air_d) > float(s.min_d) + 0.5, "en los saltos se aleja para ver el aterrizaje")
	check(int(s.low) == 0, "no se mete bajo la pista")
	# Órbita y vuelta automática detrás.
	cam.orbit_yaw = 1.5
	cam._idle = 0.0
	await wait_sim(4.0)
	check(absf(cam.orbit_yaw) < 0.15, "tras orbitar, vuelve sola detrás de la moto (%.2f rad)" % cam.orbit_yaw)
	# Cambio manual.
	var b2: Bike3D = race.player
	var g0 := b2.gear
	b2.shift_up()
	check(b2.manual_gears and b2.gear == mini(g0 + 1, 4), "Shift sube una marcha y activa el modo manual")
	b2.gear = 4
	b2.shift_down()
	var fast := absf(b2.speed()) > b2.tuning.top_speed * b2.tuning.gear_top[3] * 1.02
	check(b2.gear == (4 if fast else 3), "Ctrl baja marcha solo si el motor no se pasa de vueltas")
	race.queue_free()
