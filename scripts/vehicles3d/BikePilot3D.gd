class_name BikePilot3D
extends Node
## Piloto automático para las motos rivales (y para las pruebas): sigue el trazado mirando un
## punto por delante, frena antes de las curvas cerradas y mantiene su carril. Solo usa los
## mismos mandos que un jugador (gas, frenos, dirección, peso), no toca la física.

var bike: Bike3D
var circuit: Circuit3D
var skill: float = 1.0          ## 0.7..1.1: multiplica la velocidad de paso por curva.
var lane: float = 0.0           ## m a la derecha del centro.


func _physics_process(_delta: float) -> void:
	if bike == null or circuit == null or bike.state != Bike3D.State.RIDING:
		return
	var off := circuit.offset_of(bike.global_position)
	var v := absf(bike.speed())
	var look := circuit.transform_at(off + 6.0 + v * 0.45, lane)
	var to := look.origin - bike.global_position
	var local := bike.global_basis.inverse() * to
	var angle := atan2(local.x, -local.z)     # + = el objetivo está a la derecha
	bike.steer_input = clampf(angle * 2.4, -1.0, 1.0)
	# Velocidad según lo cerrada que sea la curva que viene.
	var h0 := circuit.transform_at(off + 4.0).basis.z
	var h1 := circuit.transform_at(off + 28.0).basis.z
	var bend := acos(clampf(h0.dot(h1), -1.0, 1.0))
	var target := lerpf(19.0, 7.5, clampf(bend / 1.4, 0.0, 1.0)) * skill
	# Antes de un salto: velocidad justa para caer en la bajada, no pasarse de largo.
	var rise := circuit.height_at(off + 14.0) - circuit.height_at(off)
	if rise > 1.0:
		target = minf(target, 12.5)
	if bike.surface_grip < 0.9:
		target = minf(target, 9.0)
	var err := target - v
	bike.throttle = clampf(err * 0.6 + 0.3, 0.0, 1.0)
	var brake := clampf(-err * 0.25, 0.0, 1.0) if err < -1.5 else 0.0
	bike.brake_f = brake
	bike.brake_r = brake * 0.6
	bike.rider_lean = 0.0
