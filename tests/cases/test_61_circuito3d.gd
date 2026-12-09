extends TestCase
## Circuito 3D (fase 2): se genera cerrado y con colisión, las 4 motos con piloto automático
## completan una vuelta pasando la mesa, las lomas, el doble salto y el lodo, y las posiciones
## se ordenan bien.


func run() -> void:
	var race := CircuitRace3D.new()
	race.setup(false)
	race.tracker.laps = 1
	add_child(race)
	var c := race.circuit
	log_line("circuito: %.0f m, %d puntos" % [c.length, c.points.size()])
	check_between(c.length, 450.0, 1000.0, "longitud de vuelta de un circuito compacto")
	check(c.points[0].distance_to(c.points[c.points.size() - 1]) < 2.0, "el trazado es cerrado")
	var crashes := [0, 0, 0, 0]
	for i in race.bikes.size():
		var idx := i
		race.bikes[i].crashed.connect(func() -> void: crashes[idx] += 1)
	var s := {"air": 0.0, "mud": false, "min_y": INF}
	var ok := await wait_until(func() -> bool:
		var p: Bike3D = race.player
		s.air = maxf(float(s.air), p.air_time)
		s.mud = bool(s.mud) or p.surface_grip < 0.9
		s.min_y = minf(float(s.min_y), p.global_position.y)
		return race.tracker.all_finished(), 150.0)
	var me: Dictionary = race.tracker.riders[0]
	log_line("vuelta del jugador (piloto automático): %.1f s, aire máx. %.2f s, caídas %s" % [float(me.time), float(s.air), str(crashes)])
	for r in race.tracker.riders:
		var b: Bike3D = r.bike
		log_line("%s: vuelta %d sector %d offset %.0f fin %s pos %s vel %.1f" % [r.name, r.lap, r.sector, r.offset, str(r.finished), str(b.global_position.round()), b.speed_kmh()])
	check(ok, "las 4 motos completan la vuelta")
	check(float(s.air) > 0.4, "los saltos del circuito lanzan la moto")
	check(bool(s.mud), "el charco de lodo reduce el agarre")
	check(float(s.min_y) > -0.5, "la moto nunca atraviesa el suelo")
	check(crashes[0] <= 1, "el piloto automático casi no se cae")
	var positions: Array = []
	for r in race.tracker.riders:
		positions.append(int(r.position))
	positions.sort()
	check(positions == [1, 2, 3, 4], "posiciones 1 a 4 sin repetir")
	race.queue_free()
