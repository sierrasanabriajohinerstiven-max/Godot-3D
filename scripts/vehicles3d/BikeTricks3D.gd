class_name BikeTricks3D
extends RefCounted
## Piruetas de un salto: mide lo que gira la moto en el aire y las puntúa si el piloto cae bien.
## Whip (moto cruzada), mortal atrás o adelante y giro de 360°. Una caída anula el salto.

signal landed(label: String, points: int)
signal failed

const MIN_AIR := 0.4
const CONFIRM := 0.45          ## s rodando tras aterrizar para dar por buena la pirueta.
const TURN_SLACK := 0.9        ## rad que se perdonan para contar una vuelta completa.
const WHIP_MIN := 0.6          ## rad de inclinación para que cuente como whip.
const BOOST_TIME := 1.6

var total: int = 0
var boost: float = 0.0         ## s de impulso que quedan (premio por caer bien).

var _flip := 0.0
var _spin := 0.0
var _whip := 0.0
var _time := 0.0
var _label := ""
var _points := 0
var _confirm := 0.0


func update(bike: Bike3D, dt: float) -> void:
	boost = maxf(boost - dt, 0.0)
	if bike.state != Bike3D.State.RIDING:
		cancel()
		return
	if not (bike.grounded_f or bike.grounded_r):
		_measure(bike, dt)
		return
	if _time > 0.0:
		_evaluate()
		_time = 0.0
		_flip = 0.0
		_spin = 0.0
		_whip = 0.0
	if _confirm > 0.0:
		_confirm -= dt
		if _confirm <= 0.0:
			total += _points
			boost = BOOST_TIME
			landed.emit(_label, _points)
			_points = 0


func cancel() -> void:
	var lost := _points > 0 or absf(_flip) > 1.5 or absf(_spin) > 1.5
	_time = 0.0
	_flip = 0.0
	_spin = 0.0
	_whip = 0.0
	_points = 0
	_confirm = 0.0
	if lost:
		failed.emit()


func _measure(bike: Bike3D, dt: float) -> void:
	var w := bike.angular_velocity
	_time += dt
	_flip += w.dot(bike.global_basis.x) * dt
	_spin += w.dot(Vector3.UP) * dt
	if absf(_flip) < 0.8 and absf(_spin) < 1.8:
		_whip = maxf(_whip, absf(bike.lean_angle))


func _evaluate() -> void:
	if _time < MIN_AIR:
		return
	var names: PackedStringArray = []
	var pts := 0
	var flips := int((absf(_flip) + TURN_SLACK) / TAU)
	var spins := int((absf(_spin) + TURN_SLACK) / TAU)
	if flips > 0:
		names.append(("DOBLE " if flips > 1 else "") + ("MORTAL ATRÁS" if _flip > 0.0 else "MORTAL ADELANTE"))
		pts += 1000 * flips * flips
	if spins > 0:
		names.append("GIRO %d°" % (360 * spins))
		pts += 700 * spins * spins
	if _whip > WHIP_MIN:
		names.append("WHIP")
		pts += 250 + int((_whip - WHIP_MIN) * 400.0)
	if names.is_empty():
		return
	if names.size() > 1:
		pts = int(pts * 1.5)
	_label = " + ".join(names)
	_points = int(round((pts + _time * 100.0) / 10.0)) * 10
	_confirm = CONFIRM
