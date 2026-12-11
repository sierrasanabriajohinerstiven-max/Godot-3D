class_name ChaseCamera3D
extends Camera3D
## Cámara en tercera persona para la moto 3D.
## - Sigue el rumbo de la moto con retraso suave (sin tirones al girar ni al chocar).
## - En los saltos se aleja y sube para ver la moto y el aterrizaje.
## - Se puede orbitar con el ratón (botón derecho), con el stick derecho o con I/J/K/L;
##   si no se toca, vuelve sola detrás de la moto.
## - No atraviesa la pista ni las vallas: un rayo la acerca si hay algo en medio.
## - C (o pulsar el stick derecho) cambia entre distancia normal y cercana.

const DISTANCES := [4.5, 3.0]
const HEIGHTS := [1.6, 1.15]
const ORBIT_SPEED := 2.2         ## rad/s con stick o teclas.
const MOUSE_SENS := 0.005
const RECENTER_DELAY := 1.4      ## s sin tocar la órbita antes de volver detrás.

var target: Bike3D
var ground_y: Callable = Callable()   ## (x, z) → altura del terreno visual (opcional).
var mode: int = 0
var orbit_yaw: float = 0.0
var orbit_pitch: float = 0.0
var input_enabled: bool = true
var hold_orbit: bool = false   ## Solo desarrollo (capturas): mantiene el ángulo de órbita.

var _yaw: float = 0.0
var _air: float = 0.0           ## 0..1: cuánto se aleja por estar en el aire.
var _pos := Vector3.ZERO
var _look := Vector3.ZERO
var _ready_once: bool = false
var _idle: float = 0.0
var _shake: float = 0.0
var _was_air: bool = false


func _init() -> void:
	fov = 70.0
	far = 1200.0
	near = 0.05


func snap() -> void:
	_ready_once = false


func _unhandled_input(e: InputEvent) -> void:
	if not input_enabled:
		return
	if e is InputEventMouseMotion and (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		var m := e as InputEventMouseMotion
		orbit_yaw -= m.relative.x * MOUSE_SENS
		orbit_pitch = clampf(orbit_pitch + m.relative.y * MOUSE_SENS, -0.35, 0.9)
		_idle = 0.0
	elif e.is_action_pressed(InputConfig.CAM_MODE):
		mode = (mode + 1) % DISTANCES.size()


func _process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	var xf := target.get_global_transform_interpolated()
	var bike_pos := xf.origin
	var v := target.linear_velocity
	var flat_v := Vector3(v.x, 0, v.z)
	var fwd := -xf.basis.z
	var flat_f := Vector3(fwd.x, 0, fwd.z)
	# Rumbo a seguir: la velocidad si se mueve, si no hacia donde mira la moto.
	var heading := flat_v if flat_v.length() > 3.0 and (flat_v.dot(flat_f) > 0.0 or target.air_time > 0.1) else flat_f
	if heading.length() > 0.05:
		var want := atan2(-heading.x, -heading.z)
		_yaw = want if not _ready_once else lerp_angle(_yaw, want, 1.0 - exp(-3.5 * delta))
	_update_orbit(delta)
	# Saltos: se aleja y sube suavemente; al aterrizar, pequeña sacudida según el impacto.
	var in_air := not (target.grounded_f or target.grounded_r) and target.air_time > 0.15
	_air = move_toward(_air, 1.0 if in_air else 0.0, delta * (1.8 if in_air else 1.2))
	if _was_air and not in_air:
		_shake = clampf(target.last_impact / 10.0, 0.0, 0.6)
	_was_air = in_air
	_shake = move_toward(_shake, 0.0, delta * 1.5)
	var speed := v.length()
	# Sensación de velocidad: a más velocidad la cámara se pega y baja (el suelo pasa más cerca),
	# el campo de visión se abre y aparece una vibración leve.
	var fast := clampf((speed - 8.0) / 22.0, 0.0, 1.0)
	var dist: float = DISTANCES[mode] * (1.0 - fast * 0.22) + _air * 1.6
	var height: float = HEIGHTS[mode] * (1.0 - fast * 0.25) + _air * 0.8
	var yaw := _yaw + orbit_yaw
	var pitch := atan2(height, dist) + orbit_pitch
	var back := Vector3(sin(yaw), 0, cos(yaw))       # hacia atrás de la moto
	var look := bike_pos + Vector3(0, 0.7, 0) - back * (3.0 + speed * 0.06) * (1.0 - _air * 0.5)
	var arm := (back * cos(pitch) + Vector3.UP * sin(pitch)).normalized() * sqrt(dist * dist + height * height)
	var pivot := bike_pos + Vector3(0, 0.9, 0)
	var want_pos := pivot + arm
	want_pos = _avoid_obstacles(pivot, want_pos)
	if ground_y.is_valid():
		want_pos.y = maxf(want_pos.y, float(ground_y.call(want_pos.x, want_pos.z)) + 0.6)
	if not _ready_once:
		_pos = want_pos
		_look = look
		_ready_once = true
	# Seguimiento: rápido para no quedarse atrás, nunca de golpe.
	_pos = _pos.lerp(want_pos, 1.0 - exp(-8.0 * delta))
	_look = _look.lerp(look, 1.0 - exp(-12.0 * delta))
	global_position = _pos
	if _pos.distance_to(_look) > 0.1:
		look_at(_look, Vector3.UP)
	var tms := Time.get_ticks_msec()
	if _shake > 0.0:
		rotate_object_local(Vector3.RIGHT, sin(tms * 0.05) * _shake * 0.03)
	if target.grounded_r and fast > 0.0:
		rotate_object_local(Vector3.RIGHT, (sin(tms * 0.071) + sin(tms * 0.113)) * fast * 0.0025)
		rotate_object_local(Vector3.FORWARD, sin(tms * 0.089) * fast * 0.002)
	# Inclinación leve con la moto y más campo de visión con la velocidad.
	rotate_object_local(Vector3.FORWARD, -clampf(target.lean_angle, -0.8, 0.8) * 0.12 * (1.0 - _air))
	fov = lerpf(fov, 66.0 + fast * 26.0, 1.0 - exp(-2.5 * delta))


func _update_orbit(delta: float) -> void:
	if hold_orbit:
		return
	if input_enabled:
		var ox := Input.get_action_strength(InputConfig.CAM_RIGHT) - Input.get_action_strength(InputConfig.CAM_LEFT)
		var oy := Input.get_action_strength(InputConfig.CAM_DOWN) - Input.get_action_strength(InputConfig.CAM_UP)
		if absf(ox) > 0.05 or absf(oy) > 0.05:
			orbit_yaw -= ox * ORBIT_SPEED * delta
			orbit_pitch = clampf(orbit_pitch + oy * ORBIT_SPEED * 0.6 * delta, -0.35, 0.9)
			_idle = 0.0
	_idle += delta
	if _idle > RECENTER_DELAY:
		orbit_yaw = lerp_angle(orbit_yaw, 0.0, 1.0 - exp(-3.0 * delta))
		orbit_pitch = lerpf(orbit_pitch, 0.0, 1.0 - exp(-3.0 * delta))


## Si la pista, una valla o un talud quedan entre la moto y la cámara, la acerca.
func _avoid_obstacles(from: Vector3, to: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	if space == null:
		return to
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [target.get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return to
	var p: Vector3 = hit.position
	return p + (from - to).normalized() * 0.35 + Vector3(0, 0.2, 0)
