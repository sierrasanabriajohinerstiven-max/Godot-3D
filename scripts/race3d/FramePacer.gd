class_name FramePacer
extends Node
## Ritmo de fotogramas estable. Si la GPU no llega a la frecuencia de la pantalla, cada imagen
## dura un número distinto de refrescos (6 ms, luego 12 ms, luego 18 ms) y a alta velocidad la
## moto avanza a saltos aunque los FPS sean altos. En ese caso se fija la mitad de la frecuencia
## (165 Hz → 82 FPS): todas las imágenes duran lo mismo y el movimiento se ve fluido.

const WARMUP := 2.5
const WINDOW := 3.0

var _t := 0.0
var _samples := PackedFloat32Array()
var _done := false


static func enabled() -> bool:
	return SaveManager.data == null or bool(SaveManager.data.settings.get("stable_fps", true))


func _ready() -> void:
	_done = not enabled() or OS.get_cmdline_user_args().has("--no-pace") or DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED


func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	if _t < WARMUP:
		return
	_samples.append(delta)
	if _t < WARMUP + WINDOW:
		return
	_done = true
	var hz := DisplayServer.screen_get_refresh_rate()
	if hz < 100.0:
		return
	var s := _samples.duplicate()
	s.sort()
	if s[int(s.size() * 0.8)] > 1.12 / hz:
		Engine.max_fps = roundi(hz * 0.5)


func _exit_tree() -> void:
	Engine.max_fps = 0
