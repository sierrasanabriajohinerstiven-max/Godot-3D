class_name RaceTracker3D
extends Node
## Vueltas, sectores, tiempos y posiciones de una carrera en el circuito 3D. La vuelta se divide
## en 4 sectores que hay que pasar en orden (no vale atajar). Cada sector guarda el punto de
## reaparición. Si una moto se sale del circuito o cae al vacío, reaparece en su último sector.

signal lap_completed(rider: Dictionary)
signal rider_finished(rider: Dictionary)

const SECTORS := 4

var circuit: Circuit3D
var laps: int = 3
var riders: Array[Dictionary] = []
var race_time: float = 0.0
var running: bool = false


func add_rider(bike: Bike3D, rider_name: String) -> Dictionary:
	var r := {"bike": bike, "name": rider_name, "lap": 0, "sector": 0, "offset": 0.0, "progress": 0.0,
		"finished": false, "time": 0.0, "best_lap": INF, "lap_start": 0.0, "position": riders.size() + 1}
	riders.append(r)
	return r


func start() -> void:
	running = true
	race_time = 0.0


func _physics_process(delta: float) -> void:
	if not running or circuit == null:
		return
	race_time += delta
	var sec_len := circuit.length / SECTORS
	for r in riders:
		var b: Bike3D = r.bike
		if not is_instance_valid(b):
			continue
		var off := circuit.offset_of(b.global_position)
		r.offset = off
		# Fuera de las vallas o bajo el suelo: vuelve enseguida a la pista, junto al punto por
		# donde salió (no se puede correr por el campo).
		var center := circuit.curve.sample_baked(off)
		var lat := Vector2(b.global_position.x - center.x, b.global_position.z - center.z).length()
		if b.global_position.y < center.y - 6.0 or lat > Circuit3D.HALF_W + 1.0:
			var back := circuit.transform_at(off)
			back.origin.y += 0.6
			b.respawn_at(back)
			continue
		if r.finished:
			continue
		var s := int(off / sec_len) % SECTORS
		if s == (int(r.sector) + 1) % SECTORS:
			r.sector = s
			var rx := circuit.transform_at(s * sec_len + 3.0)
			rx.origin.y += 0.6
			b.set_respawn(rx)
			if s == 0:
				r.lap = int(r.lap) + 1
				var lap_t := race_time - float(r.lap_start)
				if int(r.lap) >= 1:
					r.best_lap = minf(float(r.best_lap), lap_t)
				r.lap_start = race_time
				lap_completed.emit(r)
				if int(r.lap) >= laps:
					r.finished = true
					r.time = race_time
					rider_finished.emit(r)
		# Progreso total para ordenar posiciones (sector protege del salto 0/length en la meta).
		var lap_off := off
		if int(r.sector) == SECTORS - 1 and off < sec_len:
			lap_off += circuit.length
		elif int(r.sector) == 0 and off > circuit.length - sec_len:
			lap_off -= circuit.length
		r.progress = float(r.lap) * circuit.length + lap_off
	_rank()


func _rank() -> void:
	var order := riders.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.finished and b.finished:
			return float(a.time) < float(b.time)
		if a.finished != b.finished:
			return a.finished
		return float(a.progress) > float(b.progress))
	for i in order.size():
		(order[i] as Dictionary).position = i + 1


func all_finished() -> bool:
	for r in riders:
		if not r.finished:
			return false
	return not riders.is_empty()
