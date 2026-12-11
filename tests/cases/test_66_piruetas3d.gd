extends TestCase
## Piruetas 3D: con el botón de truco en el aire la moto hace whip, mortal y giro de 360°; se
## puntúan al caer de pie, y sin el botón un salto normal no da puntos ni descontrola la moto.

var _got: Array = []
var _fails := 0


func run() -> void:
	var race := CircuitRace3D.new()
	race.setup(false)
	add_child(race)
	await wait_sim(3.5)
	var b: Bike3D = race.player
	(b.get_node("Pilot") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	b.tricks.landed.connect(func(label: String, _p: int) -> void: _got.append(label))
	b.tricks.failed.connect(func() -> void: _fails += 1)
	var c := race.circuit
	var tries := [
		["salto normal", 0.0, 0.0, 0.0, ""],
		["whip derecha", 1.0, 0.0, 0.45, "WHIP"],
		["whip izquierda", -1.0, 0.0, 0.45, "WHIP"],
		["mortal", 0.0, 1.0, 0.86, "MORTAL ATRÁS"],
		["giro", 1.0, -1.0, 0.86, "GIRO 360°"],
	]
	for t: Array in tries:
		_got.clear()
		_fails = 0
		var xf := c.transform_at(70.0)
		xf.origin.y += 0.6
		b.respawn_at(xf)
		await wait_sim(0.4)
		b.linear_velocity = -xf.basis.z * 15.0 + Vector3.UP * 6.8
		await wait_sim(0.1)
		var max_lean := 0.0
		for i in int(1.6 * Engine.physics_ticks_per_second):
			var s := i / float(Engine.physics_ticks_per_second)
			var on: bool = s < float(t[3])
			b.trick_input = on
			b.steer_input = float(t[1]) if on else 0.0
			b.rider_lean = float(t[2]) if on else 0.0
			max_lean = maxf(max_lean, absf(b.lean_angle))
			await get_tree().physics_frame
		await wait_sim(1.2)
		log_line("%s: %s, caídas %d" % [t[0], str(_got), _fails])
		if t[4] == "":
			check(_got.is_empty() and _fails == 0, "un salto normal no cuenta como pirueta")
		else:
			check(_got.size() == 1 and String(_got[0]).contains(t[4]), "%s reconocido al caer" % t[0])
		check(b.state == Bike3D.State.RIDING, "%s: la moto termina de pie" % t[0])
	# Caer boca abajo: sin puntos.
	_got.clear()
	var total := b.tricks.total
	var xf2 := c.transform_at(70.0)
	xf2.origin.y += 0.6
	b.respawn_at(xf2)
	await wait_sim(0.4)
	b.linear_velocity = -xf2.basis.z * 15.0 + Vector3.UP * 6.8
	for i in int(2.2 * Engine.physics_ticks_per_second):
		b.trick_input = i < int(0.4 * Engine.physics_ticks_per_second)
		b.rider_lean = 1.0 if i < int(1.2 * Engine.physics_ticks_per_second) else 0.0
		await get_tree().physics_frame
	log_line("mortal a medias: %s, fallos %d" % [str(_got), _fails])
	check(b.tricks.total >= total, "los puntos nunca bajan")
