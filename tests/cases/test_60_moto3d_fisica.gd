extends TestCase
## Física 3D de la moto (fase 1): suspensión en reposo, aceleración, frenado, giro con
## inclinación, salto con aterrizaje y caballito al echar el peso atrás.

var _world: Node3D
var _crashes: int = 0


func _fresh(pos: Vector3 = Vector3(0, 0.9, 0), yaw: float = 0.0) -> Bike3D:
	if _world != null:
		_world.queue_free()
		await get_tree().physics_frame
	_world = Node3D.new()
	add_child(_world)
	Playground3D.build_world(_world, false)
	var b := Playground3D.spawn_bike(_world, Transform3D(Basis(Vector3.UP, yaw), pos))
	b.player_controlled = false
	_crashes = 0
	b.crashed.connect(func() -> void: _crashes += 1)
	await wait_sim(1.0)
	return b


func _heading(b: Bike3D) -> float:
	var f := b.forward()
	return atan2(-f.x, -f.z)


## Dirección para seguir la línea x = line_x hacia −Z (+ = derecha).
func _keep_line(b: Bike3D, line_x: float) -> float:
	return clampf((line_x - b.global_position.x) * 0.08 + _heading(b) * 1.5, -1.0, 1.0)


## Mantiene una velocidad (km/h) recta hasta `z` (o `secs`).
func _cruise_to(b: Bike3D, kmh: float, secs: float, until_z: float = -INF) -> void:
	var n := int(secs * Engine.physics_ticks_per_second)
	for i in n:
		b.throttle = 1.0 if b.speed_kmh() < kmh else 0.25
		b.steer_input = _keep_line(b, -60.0 if b.global_position.x < -30.0 else 0.0)
		if b.global_position.z < until_z:
			return
		await get_tree().physics_frame


func run() -> void:
	# 1) En reposo: la suspensión soporta el peso sin hacer fondo ni quedar estirada.
	var b := await _fresh()
	log_line("reposo: compresión del. %.2f tras. %.2f, altura %.2f" % [b.compression_f, b.compression_r, b.global_position.y])
	check(b.grounded_f and b.grounded_r, "en reposo: las dos ruedas tocan el suelo")
	check_between(b.compression_r, 0.15, 0.8, "en reposo: compresión trasera razonable")
	check_between(rad_to_deg(absf(b.lean_angle)), 0.0, 5.0, "en reposo: la moto se mantiene derecha")

	# 2) Aceleración progresiva 0 → 60 km/h.
	var t := 0.0
	var dt := 1.0 / Engine.physics_ticks_per_second
	var gears_seen := 0
	while b.speed_kmh() < 60.0 and t < 15.0:
		b.throttle = 1.0
		gears_seen = maxi(gears_seen, b.gear)
		t += dt
		await get_tree().physics_frame
	log_line("0-60 km/h en %.2f s (marcha %d)" % [t, b.gear + 1])
	check_between(t, 2.0, 8.0, "0 a 60 km/h en un tiempo de moto real")
	check(gears_seen >= 1, "el cambio automático sube de marcha")
	check(_crashes == 0, "acelerando recto no se cae")

	# 3) Frenado desde ~60 km/h con los dos frenos.
	var z0 := b.global_position.z
	b.throttle = 0.0
	b.brake_f = 1.0
	b.brake_r = 1.0
	await wait_until(func() -> bool: return b.speed_kmh() < 1.0, 10.0)
	b.brake_f = 0.0
	b.brake_r = 0.0
	var dist := absf(b.global_position.z - z0)
	log_line("frenada 60→0 en %.1f m" % dist)
	check_between(dist, 8.0, 40.0, "distancia de frenado realista")
	check(_crashes == 0, "frenando fuerte no se cae")

	# 4) Giro: a ~35 km/h con la dirección a la derecha, se inclina hacia dentro y cambia de rumbo.
	b = await _fresh(Vector3(-60, 0.9, 0))
	await _cruise_to(b, 35.0, 4.0)
	var h0 := _heading(b)
	var max_lean := 0.0
	for i in int(3.0 * Engine.physics_ticks_per_second):
		b.throttle = 0.45
		b.steer_input = 1.0
		max_lean = maxf(max_lean, b.lean_angle)
		await get_tree().physics_frame
	var turned := rad_to_deg(absf(wrapf(_heading(b) - h0, -PI, PI)))
	log_line("giro: %.0f° en 3 s, inclinación máx. %.0f°, %.0f km/h" % [turned, rad_to_deg(max_lean), b.speed_kmh()])
	check(turned > 45.0, "gira con la dirección")
	check_between(rad_to_deg(max_lean), 8.0, 52.0, "se inclina hacia dentro de la curva")
	check(_crashes == 0, "en la curva no se cae")

	# 5) Salto: rampa a ~50 km/h, vuela y aterriza de pie.
	b = await _fresh()
	var max_air := 0.0
	var max_h := 0.0
	for i in int(14.0 * Engine.physics_ticks_per_second):
		b.throttle = 1.0 if b.speed_kmh() < 52.0 else 0.3
		b.steer_input = _keep_line(b, 0.0)
		max_air = maxf(max_air, b.air_time)
		max_h = maxf(max_h, b.global_position.y)
		if b.global_position.z < Playground3D.KICKER_Z - 50.0:
			break
		await get_tree().physics_frame
	log_line("salto: %.2f s en el aire, altura máx. %.1f m, impacto %.1f m/s" % [max_air, max_h, b.last_impact])
	check(max_air > 0.5, "la rampa lanza la moto con trayectoria física")
	check(_crashes == 0, "aterriza sin caerse (la suspensión absorbe el golpe)")

	# 6) Caballito: con gas y el peso atrás, la rueda delantera se levanta.
	b = await _fresh(Vector3(-60, 0.9, 0))
	await _cruise_to(b, 20.0, 3.0)
	var lifted := false
	for i in int(2.0 * Engine.physics_ticks_per_second):
		b.throttle = 1.0
		b.rider_lean = 1.0
		if not b.grounded_f and b.grounded_r:
			lifted = true
			break
		await get_tree().physics_frame
	b.rider_lean = 0.0
	check(lifted, "echando el peso atrás con gas levanta la rueda delantera")
	_world.queue_free()
