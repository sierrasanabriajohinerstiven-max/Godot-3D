class_name BikeTuning3D
extends Resource
## Ajustes de la física 3D de una moto (unidades SI: m, kg, s, N). Se crean desde las mismas
## estadísticas del juego (VehicleStats), así las motos y las mejoras siguen siendo distintas.

# --- Masa y geometría ---
@export var mass: float = 175.0                 ## Moto + piloto.
@export var com_height: float = 0.05            ## Centro de gravedad respecto al origen (origen ≈ 0.55 m sobre el suelo).
@export var wheelbase: float = 1.46
@export var wheel_radius: float = 0.33
@export var inertia: Vector3 = Vector3(32.0, 30.0, 11.0)   ## Cabeceo (x), giro (y), alabeo (z).

# --- Suspensión (por rueda) ---
@export var susp_rest: float = 0.32             ## Largo libre del amortiguador.
@export var susp_travel: float = 0.3            ## Recorrido útil antes del tope.
@export var spring_front: float = 16000.0       ## N/m.
@export var spring_rear: float = 19000.0
@export var damp_compression: float = 1500.0    ## N·s/m.
@export var damp_rebound: float = 2300.0
@export var bump_stop: float = 90000.0          ## Tope de goma al hacer fondo.

# --- Motor y transmisión ---
@export var top_speed: float = 30.0             ## m/s en la última marcha.
@export var drive_force: float = 2600.0         ## N en la rueda trasera en 1.ª a par máximo.
@export var gear_top: PackedFloat32Array = PackedFloat32Array([0.24, 0.4, 0.58, 0.79, 1.0])  ## Fracción de top_speed por marcha.
@export var throttle_response: float = 8.0      ## 1/s.
@export var shift_time: float = 0.18            ## s sin empuje al cambiar.
@export var engine_brake: float = 260.0         ## N al soltar el acelerador.

# --- Frenos ---
@export var brake_front: float = 2100.0         ## N máx. en la rueda delantera.
@export var brake_rear: float = 1100.0

# --- Neumáticos ---
@export var grip: float = 1.15                  ## Coeficiente de fricción (μ) en tierra.
@export var slip_peak: float = 0.16             ## rad de deriva con agarre máximo.
@export var slide_grip: float = 0.78            ## Fracción de agarre al pasar la deriva máxima (derrape).
@export var rolling: float = 0.015

# --- Dirección y equilibrio ---
@export var steer_max_slow: float = 0.55        ## rad a velocidad baja.
@export var steer_max_fast: float = 0.07        ## rad a máxima velocidad.
@export var steer_speed: float = 7.0            ## rad/s del manillar.
@export var max_lean: float = 0.7               ## rad (≈ 49°).
@export var balance_k: float = 240.0            ## Rigidez del piloto que mantiene la moto equilibrada (> m·g·h / I).
@export var balance_d: float = 42.0

@export var arcade_turn: float = 7.0           ## Fuerza con que la moto sigue el giro pedido.
@export var arcade_grip: float = 4.0           ## Agarre lateral extra (1/s): 0 = solo neumáticos.

# --- Piloto y aire ---
@export var rider_pitch_ground: float = 13.0    ## rad/s² de cabeceo al echar el peso con las ruedas en el suelo.
@export var rider_pitch_air: float = 5.5        ## rad/s² en el aire.
@export var air_drag: float = 0.38              ## ½·ρ·Cd·A.

# --- Caídas ---
@export var crash_land_speed: float = 19.0      ## m/s de impacto vertical que el piloto no aguanta.
@export var crash_angle: float = 1.45           ## rad entre la moto y la vertical estando en el suelo.


static func from_stats(st: VehicleStats) -> BikeTuning3D:
	var t := BikeTuning3D.new()
	if st == null:
		return t
	# Las estadísticas del 2D están en px (100 px = 1 m) y su escala es de juego, no real.
	t.top_speed = clampf(st.max_speed * 0.024, 22.0, 38.0)
	t.drive_force = clampf(st.engine_torque * 0.9, 1800.0, 3600.0) if st.engine_torque > 100.0 else 2600.0
	t.throttle_response = clampf(st.throttle_response, 4.0, 14.0)
	t.grip = clampf(1.0 + (st.tire_grip - 1.0) * 0.4, 0.9, 1.4) if st.tire_grip > 0.0 else 1.15
	var soft := clampf(st.susp_stiffness / 600.0, 0.7, 1.4) if st.susp_stiffness > 0.0 else 1.0
	t.spring_front *= soft
	t.spring_rear *= soft
	return t
