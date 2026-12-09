class_name RemoteBike3D
extends Bike3D
## Moto de otro jugador en línea: no simula física, solo copia el estado interpolado que llega
## del servidor (posición, giro, suspensión, dirección, peso). Es cinemática: la moto local
## choca con ella y se empujan de forma creíble, pero nunca la desvía.

var slot: int = 0
var player_name: String = ""


func _ready() -> void:
	super._ready()
	player_controlled = false
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	set_physics_process(false)


func apply(s: Dictionary, delta: float) -> void:
	if s.is_empty():
		return
	global_transform = Transform3D(Basis(s.rot as Quaternion), s.pos as Vector3)
	var flags := int(s.flags)
	var airborne := (flags & NetSnapshot3D.FLAG_AIRBORNE) != 0
	grounded_f = not airborne
	grounded_r = not airborne
	compression_f = float(s.comp_f)
	compression_r = float(s.comp_r)
	steer_angle = float(s.steer) * 0.6
	rider_lean = float(s.lean)
	state = State.CRASHED if (flags & NetSnapshot3D.FLAG_CRASHED) != 0 else State.RIDING
	var v_fwd := (s.vel as Vector3).dot(-global_basis.z)
	wheel_spin_f = fposmod(wheel_spin_f + v_fwd / tuning.wheel_radius * delta, TAU)
	wheel_spin_r = wheel_spin_f
	visible = (flags & NetSnapshot3D.FLAG_DISCONNECTED) == 0


func _integrate_forces(_st: PhysicsDirectBodyState3D) -> void:
	pass
