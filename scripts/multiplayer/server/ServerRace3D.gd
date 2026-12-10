class_name ServerRace3D
extends RefCounted
## Carrera en el circuito 3D, del lado del servidor (autoritativa). Mismo ciclo de vida que
## ServerRace (cuenta atrás → carrera → resultados) y mismas señales, para que GameServer la
## trate igual. Los clientes simulan su moto y reportan su estado; el servidor:
##  - valida reloj, velocidad máxima, saltos de posición y que la moto siga en el circuito;
##  - cuenta sectores y vueltas (en orden: no se puede atajar) y decide la meta y los puestos;
##  - difunde el estado de todos a 20 Hz.

signal event(slot: int, kind: String, data: Dictionary)
signal race_over

enum Phase { COUNTDOWN, RACING, DONE }

const LAPS := 3
const SECTORS := 4
const CLOCK_TOLERANCE_MS := 300
const SPEED_MAX := 40.0          ## m/s (≈ 144 km/h): más que cualquier moto.
const JUMP_SLACK := 4.0          ## m de holgura al comparar desplazamiento y tiempo.
const OFF_TRACK := 16.0          ## m desde el centro de la pista (incluye taludes y saltos).
const VIOLATION_LIMIT := 8
const VIOLATION_WINDOW_MS := 10000
const MAX_PLAYERS := 4

static var _circuit: Circuit3D = null


class Racer:
	var slot: int = 0
	var peer_id: int = 0
	var player_name: String = ""
	var vehicle_id: String = ""
	var has_state: bool = false
	var state: Dictionary = {}
	var flags: int = 0
	var last_t: int = -1
	var last_seq: int = -1
	var last_recv_ms: int = 0
	var lap: int = -1                ## −1: aún no cruzó la salida (empieza detrás de la línea).
	var sector: int = SECTORS - 1
	var progress: float = 0.0
	var finished: bool = false
	var finish_ms: int = -1
	var disconnected: bool = false
	var dnf: bool = false
	var disqualified: bool = false
	var dnf_reason: String = ""
	var violations: Array[int] = []
	var rejected: int = 0

	func is_active() -> bool:
		return not (finished or dnf or disconnected or disqualified)


var laps: int = LAPS
var phase: Phase = Phase.COUNTDOWN
var start_ms: int = 0
var racers: Array[Racer] = []
var player_count: int = 0
var finish_deadline_ms: int = -1
var circuit: Circuit3D


## El circuito es el mismo para todos: se genera una vez (sin gráficos) y se reutiliza.
static func shared_circuit() -> Circuit3D:
	if _circuit == null:
		_circuit = Circuit3D.new()
		_circuit.build(false)
	return _circuit


## Libera el circuito compartido (al cerrar el servidor o en las pruebas).
static func release_shared() -> void:
	if _circuit != null:
		_circuit.free()
		_circuit = null


func setup(players: Array, p_start_ms: int) -> void:
	circuit = shared_circuit()
	start_ms = p_start_ms
	player_count = players.size()
	for i in players.size():
		var r := Racer.new()
		r.slot = i
		r.peer_id = int(players[i].peer_id)
		r.player_name = str(players[i].name)
		r.vehicle_id = str(players[i].vehicle)
		r.last_recv_ms = p_start_ms
		racers.append(r)


func racer(slot: int) -> Racer:
	return racers[slot] if slot >= 0 and slot < racers.size() else null


func racer_by_peer(peer_id: int) -> Racer:
	for r in racers:
		if r.peer_id == peer_id:
			return r
	return null


func tick(now_ms: int) -> void:
	if phase == Phase.DONE:
		return
	if phase == Phase.COUNTDOWN and now_ms >= start_ms:
		phase = Phase.RACING
		for r in racers:
			r.last_recv_ms = now_ms
		event.emit(-1, "go", {})
	if phase != Phase.RACING:
		return
	for r in racers:
		if r.is_active() and now_ms - r.last_recv_ms > int(NetProtocol.STALL_TIMEOUT_S * 1000.0):
			_dnf(r, "timeout")
	if finish_deadline_ms >= 0 and now_ms >= finish_deadline_ms:
		for r in racers:
			if r.is_active():
				_dnf(r, "tiempo_agotado")
	_check_over()


func _check_over() -> void:
	if phase == Phase.DONE:
		return
	for r in racers:
		if r.is_active():
			return
	phase = Phase.DONE
	race_over.emit()


func player_left(slot: int, reason: String = "left") -> void:
	var r := racer(slot)
	if r == null or r.disconnected:
		return
	r.disconnected = true
	r.flags |= NetSnapshot3D.FLAG_DISCONNECTED
	if not r.finished:
		r.dnf = true
		r.dnf_reason = reason
	event.emit(slot, "player_left", {"name": r.player_name, "reason": reason})
	_check_over()


func _dnf(r: Racer, reason: String) -> void:
	r.dnf = true
	r.dnf_reason = reason
	event.emit(r.slot, "dnf", {"reason": reason})


func _violation(r: Racer, reason: String, now_ms: int) -> Dictionary:
	r.rejected += 1
	r.violations.append(now_ms)
	while not r.violations.is_empty() and now_ms - r.violations[0] > VIOLATION_WINDOW_MS:
		r.violations.pop_front()
	if r.violations.size() >= VIOLATION_LIMIT and not r.disqualified:
		r.disqualified = true
		r.dnf = true
		r.dnf_reason = "descalificado:" + reason
		Log.warn("Player %s disqualified (3D): %s" % [r.player_name, reason], "ServerRace3D")
		event.emit(r.slot, "disqualified", {"reason": reason})
		_check_over()
	return {"ok": false, "reason": reason}


## Procesa un reporte de estado del cliente. Devuelve { ok, reason }.
func submit_state(slot: int, bytes: PackedByteArray, now_ms: int, _rtt_ms: int = 0) -> Dictionary:
	var r := racer(slot)
	# Quien ya cruzó la meta sigue enviando su moto (frenando tras la línea) para que los demás
	# no la vean congelada; solo deja de contar para vueltas y puestos.
	if r == null or not (r.is_active() or r.finished) or phase == Phase.DONE:
		return {"ok": false, "reason": "inactive"}
	var s := NetSnapshot3D.decode_client(bytes)
	if s.is_empty():
		return _violation(r, "bad_packet", now_ms)
	r.last_recv_ms = now_ms
	var t: int = s.t
	if r.last_t >= 0 and t <= r.last_t:
		return {"ok": false, "reason": "old"}
	if t > now_ms - start_ms + CLOCK_TOLERANCE_MS:
		return _violation(r, "clock_ahead", now_ms)
	var pos: Vector3 = s.pos
	var vel: Vector3 = s.vel
	if vel.length() > SPEED_MAX:
		return _violation(r, "too_fast", now_ms)
	var off := circuit.offset_of(pos)
	var center := circuit.curve.sample_baked(off)
	if Vector2(pos.x - center.x, pos.z - center.z).length() > OFF_TRACK or pos.y < -5.0 or pos.y > 30.0:
		return _violation(r, "off_track", now_ms)
	# Desplazamiento imposible para el tiempo transcurrido (salvo reaparición al último sector).
	if r.has_state and r.last_t >= 0:
		var dt := float(t - r.last_t) / 1000.0
		var moved := (r.state.pos as Vector3).distance_to(pos)
		var respawn_spot := _sector_spot(r.sector).origin
		if moved > SPEED_MAX * dt + JUMP_SLACK and pos.distance_to(respawn_spot) > 6.0:
			return _violation(r, "teleport", now_ms)
	r.has_state = true
	r.state = s
	r.last_t = t
	r.flags = (int(s.flags) & (NetSnapshot3D.FLAG_CRASHED | NetSnapshot3D.FLAG_AIRBORNE)) | (NetSnapshot3D.FLAG_FINISHED if r.finished else 0)
	if not r.finished:
		_advance(r, off, t)
	return {"ok": true, "reason": ""}


func _sector_spot(sector: int) -> Transform3D:
	return circuit.transform_at(sector * circuit.length / SECTORS + 3.0)


## Sectores en orden, vueltas, meta y progreso para ordenar los puestos.
func _advance(r: Racer, off: float, t: int) -> void:
	var sec_len := circuit.length / SECTORS
	var s := int(off / sec_len) % SECTORS
	if s == (r.sector + 1) % SECTORS:
		r.sector = s
		if s == 0:
			r.lap += 1
			event.emit(r.slot, "lap", {"lap": r.lap})
			if r.lap >= laps and not r.finished:
				r.finished = true
				r.finish_ms = t
				r.flags |= NetSnapshot3D.FLAG_FINISHED
				if finish_deadline_ms < 0:
					finish_deadline_ms = start_ms + t + int(NetProtocol.FINISH_GRACE_S * 1000.0)
				event.emit(r.slot, "finished", {"time_ms": t})
				_check_over()
	var lap_off := off
	if r.sector == SECTORS - 1 and off < sec_len:
		lap_off += circuit.length
	elif r.sector == 0 and off > circuit.length - sec_len:
		lap_off -= circuit.length
	r.progress = float(r.lap) * circuit.length + lap_off


## No usado en 3D (el cliente reaparece solo en su sector); se mantiene por compatibilidad.
func report_respawn(_slot: int, _cp: int, _now_ms: int) -> bool:
	return true


func ranking() -> Array[Racer]:
	var order: Array[Racer] = racers.duplicate()
	order.sort_custom(func(a: Racer, b: Racer) -> bool:
		if a.finished and b.finished:
			return a.finish_ms < b.finish_ms
		if a.finished != b.finished:
			return a.finished
		if a.dnf != b.dnf:
			return not a.dnf
		return a.progress > b.progress)
	return order


func rank_of(slot: int) -> int:
	var order := ranking()
	for i in order.size():
		if order[i].slot == slot:
			return i + 1
	return 0


func build_snapshot(now_ms: int) -> PackedByteArray:
	var entries: Array = []
	var order := ranking()
	for i in order.size():
		var r := order[i]
		if not r.has_state:
			continue
		var e := r.state.duplicate()
		e["slot"] = r.slot
		e["flags"] = r.flags
		e["rank"] = i + 1
		e["lap"] = maxi(r.lap, 0)
		entries.append(e)
	return NetSnapshot3D.encode_snapshot(now_ms - start_ms, entries)


func build_results() -> Dictionary:
	var list: Array = []
	var order := ranking()
	for i in order.size():
		var r := order[i]
		list.append({"slot": r.slot, "name": r.player_name, "position": i + 1, "finished": r.finished,
			"time_ms": r.finish_ms if r.finished else 0, "dnf_reason": r.dnf_reason, "vehicle": r.vehicle_id})
	return {"track": NetProtocol.TRACK_3D, "players": list, "count": player_count, "mode": "3d"}
