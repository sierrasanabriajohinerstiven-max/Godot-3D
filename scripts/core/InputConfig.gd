class_name InputConfig
extends RefCounted
## Acciones de entrada del juego. Se registran por código para que teclado,
## mando y controles táctiles compartan exactamente las mismas acciones.

const ACCELERATE := &"accelerate"
const BRAKE := &"brake"
const LEAN_BACK := &"lean_back"
const LEAN_FORWARD := &"lean_forward"
const RESTART := &"restart"
const PAUSE := &"pause"
## Vista 3D: cambiar de carril a lo ancho de la pista (no afecta a las físicas 2D).
const STEER_LEFT := &"steer_left"
const STEER_RIGHT := &"steer_right"

const STEER3D_LEFT := &"steer3d_left"
const STEER3D_RIGHT := &"steer3d_right"
const LEAN3D_BACK := &"lean3d_back"
const LEAN3D_FORWARD := &"lean3d_forward"
const BRAKE_REAR := &"brake_rear"
const SHIFT_UP := &"shift_up"
const SHIFT_DOWN := &"shift_down"
const TRICK := &"trick"
const CAM_LEFT := &"cam_left"
const CAM_RIGHT := &"cam_right"
const CAM_UP := &"cam_up"
const CAM_DOWN := &"cam_down"
const CAM_MODE := &"cam_mode"

const DRIVE_ACTIONS: Array[StringName] = [ACCELERATE, BRAKE, LEAN_BACK, LEAN_FORWARD]


static func register_defaults() -> void:
	_bind(ACCELERATE, [KEY_W, KEY_UP], [JOY_BUTTON_A], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]])
	_bind(BRAKE, [KEY_S, KEY_DOWN], [JOY_BUTTON_X], [[JOY_AXIS_TRIGGER_LEFT, 1.0]])
	# Q / E levantan o bajan la moto (caballito); A / D mueven de lado en la vista 3D.
	_bind(LEAN_BACK, [KEY_Q, KEY_LEFT], [JOY_BUTTON_DPAD_LEFT], [[JOY_AXIS_LEFT_X, -1.0]])
	_bind(LEAN_FORWARD, [KEY_E, KEY_RIGHT], [JOY_BUTTON_DPAD_RIGHT], [[JOY_AXIS_LEFT_X, 1.0]])
	_bind(RESTART, [KEY_R], [JOY_BUTTON_Y], [])
	_bind(PAUSE, [KEY_ESCAPE, KEY_P], [JOY_BUTTON_START], [])
	_bind(STEER_LEFT, [KEY_A], [JOY_BUTTON_LEFT_SHOULDER], [[JOY_AXIS_RIGHT_X, -1.0]])
	_bind(STEER_RIGHT, [KEY_D], [JOY_BUTTON_RIGHT_SHOULDER], [[JOY_AXIS_RIGHT_X, 1.0]])
	# --- Carrera 3D (moto con física 3D): el 2D no usa estas acciones. ---
	_bind(STEER3D_LEFT, [KEY_A, KEY_LEFT], [], [[JOY_AXIS_LEFT_X, -1.0]])
	_bind(STEER3D_RIGHT, [KEY_D, KEY_RIGHT], [], [[JOY_AXIS_LEFT_X, 1.0]])
	_bind(LEAN3D_BACK, [KEY_Q], [], [[JOY_AXIS_LEFT_Y, 1.0]])
	_bind(LEAN3D_FORWARD, [KEY_E], [], [[JOY_AXIS_LEFT_Y, -1.0]])
	_bind(BRAKE_REAR, [KEY_SPACE], [JOY_BUTTON_B], [])
	_bind(SHIFT_UP, [KEY_SHIFT], [JOY_BUTTON_RIGHT_SHOULDER], [])
	_bind(SHIFT_DOWN, [KEY_CTRL], [JOY_BUTTON_LEFT_SHOULDER], [])
	_bind(TRICK, [KEY_F], [JOY_BUTTON_Y], [])
	_bind(CAM_LEFT, [KEY_J], [], [[JOY_AXIS_RIGHT_X, -1.0]])
	_bind(CAM_RIGHT, [KEY_L], [], [[JOY_AXIS_RIGHT_X, 1.0]])
	_bind(CAM_UP, [KEY_I], [], [[JOY_AXIS_RIGHT_Y, -1.0]])
	_bind(CAM_DOWN, [KEY_K], [], [[JOY_AXIS_RIGHT_Y, 1.0]])
	_bind(CAM_MODE, [KEY_C], [JOY_BUTTON_RIGHT_STICK], [])


static func _bind(action: StringName, keys: Array, buttons: Array, axes: Array) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action, 0.2)
	for k: int in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k as Key
		InputMap.action_add_event(action, ev)
	for b: int in buttons:
		var jb := InputEventJoypadButton.new()
		jb.button_index = b as JoyButton
		InputMap.action_add_event(action, jb)
	for a: Array in axes:
		var jm := InputEventJoypadMotion.new()
		jm.axis = a[0] as JoyAxis
		jm.axis_value = a[1]
		InputMap.action_add_event(action, jm)
