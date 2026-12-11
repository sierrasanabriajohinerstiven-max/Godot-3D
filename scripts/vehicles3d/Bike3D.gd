class_name Bike3D
extends RigidBody3D
## Moto con física 3D. Un cuerpo rígido (moto + piloto) y dos ruedas modeladas como rayos con
## suspensión de resorte y amortiguador. Cada rueda genera fuerza normal, fuerza longitudinal
## (motor y frenos) y lateral (deriva del neumático) limitadas por el círculo de fricción: si pides
## más de lo que el neumático da, desliza (derrape). La moto gira inclinándose: el piloto la
## mantiene en el ángulo de equilibrio de la curva. Ejes locales: −Z adelante, +X derecha, +Y arriba.

signal crashed
signal respawned

enum State { RIDING, CRASHED }

const TRICK_RATE := 7.2      ## rad/s de mortal o giro.
const TRICK_WHIP := 1.15     ## rad que se tumba la moto en un whip.

@export var tuning: BikeTuning3D

# Mandos (0..1, dirección y peso −1..1). Los rellena el jugador o un piloto automático.
var throttle: float = 0.0
var brake_f: float = 0.0
var brake_r: float = 0.0
var reverse_input: float = 0.0   ## 0..1: marcha atrás (S con la moto casi parada).
var _rev_hold: float = 0.0
var steer_input: float = 0.0
var rider_lean: float = 0.0          ## +1 = peso atrás (levantar), −1 = adelante.
var trick_input: bool = false       ## Botón de piruetas: en el aire gira la moto a voluntad.
var player_controlled: bool = true
var manual_gears: bool = false    ## Se activa al usar Shift / Ctrl (o RB / LB).
var surface_grip: float = 1.0      ## Multiplica el agarre (lodo < 1).

# Estado visible para la cámara, el HUD y la red.
var state: State = State.RIDING
var gear: int = 0
var rpm: float = 0.0                 ## 0..1 dentro de la marcha.
var steer_angle: float = 0.0
var lean_angle: float = 0.0          ## Alabeo real de la moto (rad, + = derecha).
var grounded_f: bool = false
var grounded_r: bool = false
var compression_f: float = 0.0       ## 0..1
var compression_r: float = 0.0
var wheel_spin_f: float = 0.0        ## Ángulo de giro de cada rueda (para dibujarla).
var wheel_spin_r: float = 0.0
var slip_r: float = 0.0              ## Deriva de la rueda trasera (rad): mide el derrape.
var air_time: float = 0.0
var last_impact: float = 0.0

var _throttle_s: float = 0.0
var _shift_timer: float = 0.0
var _prev_comp := [0.0, 0.0]
var _crash_timer: float = 0.0
var _respawn_xf: Transform3D
var _fall_v: float = 0.0
var _tilt_timer: float = 0.0
var _contact_grace: float = 0.0     ## s: tras rozar una valla u otra moto no cuenta como caída.
var wall_hits: int = 0                ## Para pruebas y estadísticas.
var _prev_v := Vector3.ZERO
var contact_p: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]   ## Punto de apoyo de cada rueda (0 delantera).
var contact_n: Array[Vector3] = [Vector3.UP, Vector3.UP]


func _ready() -> void:
	if tuning == null:
		tuning = BikeTuning3D.new()
	mass = tuning.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, tuning.com_height, 0)
	inertia = tuning.inertia
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 8
	var pm := PhysicsMaterial.new()
	pm.friction = 0.2
	pm.bounce = 0.0
	physics_material_override = pm
	continuous_cd = true
	angular_damp = 0.4
	linear_damp = 0.0
	custom_integrator = false
	if get_child_count() == 0 or not _has_shape():
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.36, 0.5, tuning.wheelbase * 0.8)
		shape.shape = box
		shape.position = Vector3(0, 0.38, 0)
		add_child(shape)
		var rider := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.2
		cap.height = 0.8
		rider.shape = cap
		rider.position = Vector3(0, 0.95, 0.1)
		add_child(rider)
	_respawn_xf = global_transform


func _has_shape() -> bool:
	for c in get_children():
		if c is CollisionShape3D:
			return true
	return false


## Punto de reaparición (checkpoint).
func set_respawn(xf: Transform3D) -> void:
	_respawn_xf = xf


func forward() -> Vector3:
	return -global_basis.z


func speed() -> float:
	return linear_velocity.dot(forward())


func speed_kmh() -> float:
	return absf(speed()) * 3.6


func _physics_process(delta: float) -> void:
	if player_controlled:
		_read_player_input()
	tricks.update(self, delta)
	if state == State.CRASHED:
		_crash_timer -= delta
		if _crash_timer <= 0.0:
			respawn()


func _read_player_input() -> void:
	if state != State.RIDING:
		throttle = 0.0
		reverse_input = 0.0
		trick_input = false
		return
	throttle = Input.get_action_strength(InputConfig.ACCELERATE)
	var b := Input.get_action_strength(InputConfig.BRAKE)
	brake_f = b
	brake_r = b
	# Dirección: stick izquierdo / A-D / flechas (y los botones de carril táctiles).
	var s3 := Input.get_action_strength(InputConfig.STEER3D_RIGHT) - Input.get_action_strength(InputConfig.STEER3D_LEFT)
	var s2 := Input.get_action_strength(InputConfig.STEER_RIGHT) - Input.get_action_strength(InputConfig.STEER_LEFT)
	steer_input = clampf(s3 if absf(s3) >= absf(s2) else s2, -1.0, 1.0)
	# Peso del piloto: Q/E o stick izquierdo arriba/abajo.
	rider_lean = clampf(Input.get_action_strength(InputConfig.LEAN3D_BACK) - Input.get_action_strength(InputConfig.LEAN3D_FORWARD), -1.0, 1.0)
	trick_input = Input.is_action_pressed(InputConfig.TRICK)
	# Freno trasero aparte (derrapes): Espacio o B.
	brake_r = maxf(b * 0.6, Input.get_action_strength(InputConfig.BRAKE_REAR))
	# Marcha atrás: manteniendo el freno con la moto parada (sin acelerar), empieza a retroceder
	# despacio; al soltarlo, vuelve a frenar normal. Sirve para salir de una valla o un atasco.
	var v_f := linear_velocity.dot(-global_basis.z)
	if b > 0.3 and throttle < 0.05 and (v_f < 1.0 or reverse_input > 0.0):
		_rev_hold += get_physics_process_delta_time()
	else:
		_rev_hold = 0.0
	reverse_input = b if _rev_hold > 0.35 else 0.0
	if reverse_input > 0.0:
		brake_f = 0.0
		brake_r = 0.0
	if Input.is_action_just_pressed(InputConfig.SHIFT_UP):
		shift_up()
	if Input.is_action_just_pressed(InputConfig.SHIFT_DOWN):
		shift_down()


func _integrate_forces(st: PhysicsDirectBodyState3D) -> void:
	if _pending_respawn:
		_apply_respawn(st)
		return
	var dt := st.step
	var t := tuning
	_soft_contacts(st, dt)
	var xf := st.transform
	var up := xf.basis.y
	var fwd := -xf.basis.z
	var right := xf.basis.x
	var v := st.linear_velocity
	var v_fwd := v.dot(fwd)
	var riding := state == State.RIDING
	var thr := throttle if riding else 0.0

	# Dirección: el manillar gira menos cuanto más rápido (como una moto real).
	var spd01 := clampf(absf(v_fwd) / t.top_speed, 0.0, 1.0)
	# Límite físico: el giro no pide más aceleración lateral de la que da el neumático (a = v²·tan(δ)/L).
	var a_max := t.grip * 9.8 * 1.5
	var steer_lim := minf(t.steer_max_slow, atan(t.wheelbase * a_max / maxf(v_fwd * v_fwd, 0.01)))
	steer_lim = maxf(steer_lim, t.steer_max_fast * (1.0 - spd01))
	var want_steer := (steer_input if riding else 0.0) * steer_lim
	steer_angle = move_toward(steer_angle, want_steer, t.steer_speed * dt)

	# Motor: aceleración progresiva, marchas automáticas y pausa al cambiar.
	_throttle_s = move_toward(_throttle_s, thr, t.throttle_response * dt)
	var gear_v := t.top_speed * t.gear_top[gear]
	rpm = clampf(absf(v_fwd) / gear_v, 0.0, 1.2)
	_shift_timer = maxf(_shift_timer - dt, 0.0)
	if manual_gears:
		pass
	elif rpm > 0.96 and gear < t.gear_top.size() - 1 and _throttle_s > 0.3:
		gear += 1
		_shift_timer = t.shift_time
	elif gear > 0 and absf(v_fwd) < t.top_speed * t.gear_top[gear - 1] * 0.62:
		gear -= 1
	gear_v = t.top_speed * t.gear_top[gear]
	rpm = clampf(absf(v_fwd) / gear_v, 0.0, 1.2)
	# Curva de par: sube desde bajas, máximo a media, cae al llegar al corte.
	var torque_curve := (0.55 + 0.45 * sin(clampf(rpm, 0.0, 1.0) * PI * 0.85)) * (1.0 - smoothstep(0.98, 1.08, rpm))
	var gear_mult := t.gear_top[0] / t.gear_top[gear]
	var drive := t.drive_force * torque_curve * pow(gear_mult, 0.75) * _throttle_s
	if tricks.boost > 0.0:
		drive *= 1.3   # impulso por caer bien una pirueta
	if _shift_timer > 0.0:
		drive *= 0.15
	if v_fwd < -0.5 and thr > 0.0:
		drive = t.drive_force * _throttle_s   # sale hacia delante si iba marcha atrás
	if riding and reverse_input > 0.0:
		drive = -t.drive_force * 0.35 * reverse_input * (1.0 - smoothstep(2.0, 3.5, -v_fwd))   # hasta ~12 km/h

	# Ruedas.
	var anchors := [Vector3(0, 0.12, -t.wheelbase * 0.5), Vector3(0, 0.12, t.wheelbase * 0.5)]
	var space := st.get_space_state()
	var total_load := 0.0
	var ground_n := Vector3.ZERO
	for i in 2:
		var front := i == 0
		var a: Vector3 = xf * anchors[i]
		var reach := t.susp_rest + t.wheel_radius
		var q := PhysicsRayQueryParameters3D.create(a, a - up * reach, collision_mask, [get_rid()])
		var hit := space.intersect_ray(q)
		var comp := 0.0
		if hit.is_empty():
			if front:
				grounded_f = false
			else:
				grounded_r = false
			_prev_comp[i] = 0.0
			_spin_wheel(i, v_fwd, dt)
			if front:
				compression_f = 0.0
			else:
				compression_r = 0.0
			continue
		var n: Vector3 = hit.normal
		var p: Vector3 = hit.position
		var dist := a.distance_to(p) - t.wheel_radius
		comp = clampf(t.susp_rest - dist, 0.0, t.susp_rest + 0.2)
		var comp_v: float = (comp - float(_prev_comp[i])) / dt
		_prev_comp[i] = comp
		var k := t.spring_front if front else t.spring_rear
		var damp := t.damp_compression if comp_v > 0.0 else t.damp_rebound
		var f_n := k * comp + damp * comp_v
		if comp > t.susp_travel:
			f_n += t.bump_stop * (comp - t.susp_travel)   # hace fondo: tope de goma
		f_n = maxf(f_n, 0.0)
		# La suspensión empuja a lo largo de la moto, no siempre hacia la normal del suelo.
		var cos_a := maxf(up.dot(n), 0.2)
		var load := f_n * cos_a
		total_load += load
		ground_n += n
		contact_p[i] = p
		contact_n[i] = n
		if front:
			grounded_f = true
			compression_f = clampf(comp / t.susp_travel, 0.0, 1.0)
		else:
			grounded_r = true
			compression_r = clampf(comp / t.susp_travel, 0.0, 1.0)
		var rel := p - xf.origin
		st.apply_force(up * f_n, a - xf.origin)

		# Neumático: base de la rueda en el plano del suelo.
		var heading := fwd
		if front:
			heading = fwd.rotated(up, -steer_angle)
		var wf := (heading - n * heading.dot(n)).normalized()
		var ws := n.cross(wf).normalized()   # izquierda de la rueda
		var vp := st.get_velocity_at_local_position(rel)
		var v_long := vp.dot(wf)
		var v_lat := vp.dot(ws)
		var mu := t.grip * surface_grip
		var f_max := mu * load
		# Longitudinal: motor (trasera), frenos, freno motor y rodadura.
		var f_long := 0.0
		if not front:
			f_long += drive
			if thr < 0.05 and reverse_input <= 0.0 and absf(v_long) > 0.5:
				f_long -= signf(v_long) * t.engine_brake
		var bk := (brake_f * t.brake_front) if front else (brake_r * t.brake_rear)
		if riding and bk > 0.0:
			f_long -= clampf(v_long * 4.0, -1.0, 1.0) * bk
		f_long -= v_long * t.rolling * load * 0.1
		# Lateral: curva de deriva con pico y caída (al pasarse, la rueda desliza).
		var slip := atan2(v_lat, absf(v_long) + 0.8)
		var x := absf(slip) / t.slip_peak
		var lat_k := x if x < 1.0 else lerpf(1.0, t.slide_grip, clampf((x - 1.0) * 0.6, 0.0, 1.0))
		var f_lat := -signf(slip) * lat_k * f_max
		# A muy baja velocidad: frena el resbalón lateral sin vibrar.
		if absf(v_long) < 1.0:
			f_lat = clampf(-v_lat * mass * 0.5 / dt * 0.5, -f_max, f_max)
		# Círculo de fricción: si el motor o el freno piden demasiado, se pierde agarre lateral.
		var mag := sqrt(f_long * f_long + f_lat * f_lat)
		if mag > f_max and mag > 0.0:
			var s := f_max / mag
			f_long *= s
			f_lat *= s * (0.85 if not front and drive > f_max else 1.0)
		if not front:
			slip_r = slip
		st.apply_force(wf * f_long + ws * f_lat, rel)
		_spin_wheel(i, v_long, dt)

	var on_ground := grounded_f or grounded_r
	# Resistencia del aire.
	st.apply_central_force(-v * v.length() * t.air_drag)

	# Equilibrio: el piloto lleva la moto al ángulo de inclinación que pide la curva.
	var flat_fwd := Vector3(fwd.x, 0, fwd.z)
	if flat_fwd.length() < 0.1:
		flat_fwd = Vector3.FORWARD
	flat_fwd = flat_fwd.normalized()
	var flat_right := flat_fwd.cross(Vector3.UP)   # derecha horizontal
	lean_angle = atan2(up.dot(flat_right), up.dot(Vector3.UP))
	var yaw_rate := st.angular_velocity.dot(Vector3.UP)
	var w := st.angular_velocity
	var roll_rate := w.dot(fwd)
	if riding:
		var target_lean := 0.0
		if on_ground:
			# Inclinación de equilibrio: tan(θ) = v·ω / g  (positivo hacia la derecha).
			target_lean = clampf(atan(-v_fwd * yaw_rate / 9.8), -t.max_lean, t.max_lean)
			# Además el piloto se inclina con el manillar para iniciar la curva (contramanillar simplificado).
			target_lean += steer_input * clampf(absf(v_fwd) / 8.0, 0.0, 1.0) * 0.12
			target_lean = clampf(target_lean, -t.max_lean, t.max_lean)
		elif trick_input and absf(rider_lean) < 0.3:
			target_lean = steer_input * TRICK_WHIP
		var err := target_lean - lean_angle
		var k_bal := t.balance_k if on_ground else t.balance_k * 0.8
		# Momento alrededor del eje adelante: positivo inclina a la derecha.
		if not on_ground and up.y < 0.35:
			k_bal = 0.0   # boca abajo (mortal): el alabeo no tiene sentido hasta completar la vuelta
		var tq := (err * k_bal - roll_rate * t.balance_d) * t.inertia.z
		st.apply_torque(fwd * tq)
		# Manejo arcade: la dirección pide un ritmo de giro claro y la moto lo sigue (mucha maniobra),
		# y el agarre lateral extra evita que patine de lado salvo que se use el freno trasero (derrape).
		if on_ground and absf(v_fwd) > 0.5:
			var spd_k := clampf(absf(v_fwd) / 3.0, 0.0, 1.0)
			var want_yaw := -steer_input * lerpf(2.4, 1.35, spd01) * spd_k * signf(v_fwd)
			st.apply_torque(Vector3.UP * (want_yaw - yaw_rate) * t.arcade_turn * t.inertia.y)
			var v_side := v.dot(right)
			var drift := clampf(brake_r, 0.0, 1.0)
			st.apply_central_force(-right * v_side * mass * t.arcade_grip * (1.0 - drift * 0.75))
			if reverse_input > 0.0:
				# Marcha atrás estable (una moto empujada hacia atrás tiende a cruzarse).
				st.apply_torque(Vector3.UP * (steer_input * 0.8 - yaw_rate) * t.arcade_turn * 3.0 * t.inertia.y)
				st.apply_central_force(-right * v_side * mass * t.arcade_grip * 2.0)
		if on_ground:
			if grounded_r != grounded_f or absf(rider_lean) > 0.0:
				st.apply_torque(right * rider_lean * t.rider_pitch_ground * t.inertia.x)
		elif trick_input:
			_trick_torque(st, right, fwd, w, v, yaw_rate)
		else:
			_air_torque(st, right, fwd, w, v, yaw_rate)

	# Saltos y aterrizajes.
	if on_ground:
		if air_time > 0.25:
			last_impact = _fall_v
			if riding and _fall_v > t.crash_land_speed and _contact_grace <= 0.0:
				_crash("aterrizaje demasiado fuerte")
			elif riding and _contact_grace <= 0.0 and _fall_v > 7.0 and up.dot(ground_n.normalized()) < cos(1.2):
				_crash("aterrizaje torcido (%.1f m/s, %.0f° con el suelo, z %.0f)" % [_fall_v, rad_to_deg(acos(clampf(up.dot(ground_n.normalized()), -1, 1))), xf.origin.z])
		air_time = 0.0
	else:
		air_time += dt
		_fall_v = maxf(-v.y, 0.0)
	# Caída por inclinación excesiva o moto volcada tocando el suelo.
	if riding and acos(clampf(up.dot(Vector3.UP), -1.0, 1.0)) > t.crash_angle:
		_tilt_timer += dt
		if _tilt_timer > 0.35 and _contact_grace <= 0.0 and (on_ground or st.get_contact_count() > 0):
			_crash("se volcó")
	else:
		_tilt_timer = 0.0


## Vuelo normal: la dirección corrige el rumbo, Q/E el cabeceo, y la moto tiende a alinearse con
## la trayectoria para caer de pie (efecto giroscópico de las ruedas y cuerpo del piloto).
func _air_torque(st: PhysicsDirectBodyState3D, right: Vector3, fwd: Vector3, w: Vector3, v: Vector3, yaw_rate: float) -> void:
	var t := tuning
	var yaw_acc := -steer_input * 1.2 - yaw_rate * 0.8
	var flat_f := Vector3(fwd.x, 0, fwd.z)
	var flat_v := Vector3(v.x, 0, v.z)
	if flat_f.length() > 0.3 and flat_v.length() > 4.0:
		var off := flat_f.signed_angle_to(flat_v, Vector3.UP)
		if absf(off) > 0.3:   # viene de un whip o un giro: endereza hacia donde vuela
			yaw_acc = clampf(off, -1.2, 1.2) * 26.0 - yaw_rate * 6.0
	st.apply_torque(Vector3.UP * yaw_acc * t.inertia.y)
	st.apply_torque(right * rider_lean * t.rider_pitch_air * t.inertia.x)
	st.apply_torque(-right * w.dot(right) * 0.6 * t.inertia.x)
	if v.length() > 4.0 and absf(rider_lean) < 0.1:
		var align := fwd.cross(v.normalized()).dot(right)
		st.apply_torque(right * align * 9.0 * t.inertia.x)
		if absf(w.dot(right)) > 2.0 and fwd.dot(v.normalized()) > 0.5:
			st.apply_torque(-right * w.dot(right) * 7.0 * t.inertia.x)   # frena el mortal al quedar de frente


## Piruetas (botón de truco en el aire): Q mortal atrás, E giro de 360° (hacia A o D) y A/D solos,
## whip; el alabeo del whip lo lleva el equilibrio y aquí se cruza la moto respecto a la trayectoria.
func _trick_torque(st: PhysicsDirectBodyState3D, right: Vector3, fwd: Vector3, w: Vector3, v: Vector3, yaw_rate: float) -> void:
	var t := tuning
	if rider_lean > 0.3:
		st.apply_torque(right * (rider_lean * TRICK_RATE - w.dot(right)) * 9.0 * t.inertia.x)
		st.apply_torque(Vector3.UP * -yaw_rate * 4.0 * t.inertia.y)
		return
	if rider_lean < -0.3:
		var dir := -signf(steer_input) if absf(steer_input) > 0.2 else 1.0
		st.apply_torque(Vector3.UP * (-rider_lean * dir * TRICK_RATE - yaw_rate) * 9.0 * t.inertia.y)
		st.apply_torque(-right * w.dot(right) * 4.0 * t.inertia.x)
		return
	var flat_f := Vector3(fwd.x, 0, fwd.z)
	var flat_v := Vector3(v.x, 0, v.z)
	if flat_f.length() > 0.3 and flat_v.length() > 2.0:
		var off := flat_v.signed_angle_to(flat_f, Vector3.UP)
		st.apply_torque(Vector3.UP * ((-steer_input * 0.6 - off) * 30.0 - yaw_rate * 7.0) * t.inertia.y)
	st.apply_torque(-right * w.dot(right) * 2.0 * t.inertia.x)


## Choques jugables (estilo arcade). Contra la valla: se quita la velocidad que va hacia ella,
## se pierde un poco al rozar y la moto se alinea con la valla en vez de clavarse. Contra otra
## moto: el motor de física resuelve el golpe y el roce no cuenta como caída (el online
## interpola mejor sin correcciones extra). El suelo no cuenta.
func _soft_contacts(st: PhysicsDirectBodyState3D, dt: float) -> void:
	_contact_grace = maxf(_contact_grace - dt, 0.0)
	if state != State.RIDING:
		return
	var v := st.linear_velocity
	var pv := _prev_v
	_prev_v = v
	var wall := false
	var bike := false
	for i in st.get_contact_count():
		var n := st.get_contact_local_normal(i)
		if n.y > 0.6:
			continue   # suelo o rampa
		var other := st.get_contact_collider_object(i)
		if other is Bike3D:
			bike = true
			continue
		if not (other is StaticBody3D and (other as Node).name == "Walls"):
			continue
		# La normal debe apuntar de la valla hacia la moto. Según la versión, la posición del
		# contacto viene en coordenadas globales o relativa al centro de la moto.
		var cp := st.get_contact_local_position(i)
		var away := -cp if cp.length() < 3.0 else st.transform.origin - cp
		away.y = 0.0
		if n.dot(away) < 0.0:
			n = -n
		n = Vector3(n.x, 0, n.z).normalized()
		var into := v.dot(-n)
		if into > 0.0:
			v += n * into
		v *= 1.0 - 0.35 * dt   # roce: pierde algo de velocidad
		# Valla blanda: parada contra ella, la empuja suavemente hacia la pista (no se queda atascada).
		if Vector2(v.x, v.z).length() < 2.0 and reverse_input <= 0.0:
			v += n * 1.2 * dt * 10.0 * maxf(0.0, 1.0 - v.dot(n))
		wall = true
	if not wall and not bike:
		return
	if wall and _contact_grace <= 0.0 and v.length() > 3.0:
		wall_hits += 1
	_contact_grace = 0.6
	if not wall:
		return   # contra otra moto basta con no contar el roce como caída
	# El choque contra la valla nunca lanza la moto: ni sube más de lo que ya subía, ni gana
	# velocidad, ni gira de golpe (la corrección de penetración del motor físico la catapultaba).
	v.y = minf(v.y, maxf(pv.y, 0.0) + 0.2)
	var hv := Vector2(v.x, v.z)
	var hp := Vector2(pv.x, pv.z).length()
	if hv.length() > hp and hp > 0.1:
		hv = hv.normalized() * hp
		v = Vector3(hv.x, v.y, hv.y)
	_prev_v = v
	var w := st.angular_velocity
	var fwd := -st.transform.basis.z
	var right := st.transform.basis.x
	w -= fwd * w.dot(fwd) * 0.6
	w -= right * w.dot(right) * 0.6
	st.linear_velocity = v
	var flat_v := Vector3(v.x, 0, v.z)
	if flat_v.length() > 2.0:
		var yaw_err := Vector3(fwd.x, 0, fwd.z).normalized().cross(flat_v.normalized()).y
		w.y += yaw_err * 30.0 * dt
	st.angular_velocity = w.limit_length(2.5)


func _spin_wheel(i: int, v_long: float, dt: float) -> void:
	var w := v_long / tuning.wheel_radius
	if i == 0:
		wheel_spin_f = fmod(wheel_spin_f + w * dt, TAU)
	else:
		wheel_spin_r = fmod(wheel_spin_r + w * dt, TAU)


func _crash(reason: String) -> void:
	state = State.CRASHED
	_crash_timer = 2.0
	throttle = 0.0
	Log.info("Caída: %s" % reason, "Bike3D")
	crashed.emit()


## Cambio manual: al usarlo se desactiva el automático. No deja bajar si el motor se pasaría de vueltas.
func shift_up() -> void:
	manual_gears = true
	if gear < tuning.gear_top.size() - 1:
		gear += 1
		_shift_timer = tuning.shift_time


func shift_down() -> void:
	manual_gears = true
	if gear > 0 and absf(speed()) < tuning.top_speed * tuning.gear_top[gear - 1] * 1.02:
		gear -= 1
		_shift_timer = tuning.shift_time * 0.6


## Vuelve a la pista en el último punto de reaparición, parada y recta.
func respawn() -> void:
	state = State.RIDING
	gear = 0
	_throttle_s = 0.0
	air_time = 0.0
	_tilt_timer = 0.0
	_fall_v = 0.0
	tricks.cancel()
	# Se aplica dentro del paso de física: fuera de él, el estado del cuerpo pisaría la orientación.
	_pending_respawn = true
	respawned.emit()


var _pending_respawn: bool = false
var tricks := BikeTricks3D.new()
var _once_xf: Variant = null   ## Reaparición puntual (sin cambiar el punto de reaparición).


## Vuelve a la pista en xf, una sola vez (p. ej. tras salirse de las vallas).
func respawn_at(xf: Transform3D) -> void:
	_once_xf = xf
	respawn()


func _apply_respawn(st: PhysicsDirectBodyState3D) -> void:
	_pending_respawn = false
	st.transform = _once_xf if _once_xf != null else _respawn_xf
	_once_xf = null
	st.linear_velocity = Vector3.ZERO
	st.angular_velocity = Vector3.ZERO
	_prev_comp = [0.0, 0.0]
	reset_physics_interpolation.call_deferred()   # que no se dibuje deslizándose hasta el punto de reaparición
