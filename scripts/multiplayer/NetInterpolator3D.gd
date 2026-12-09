class_name NetInterpolator3D
extends RefCounted
## Buffer e interpolación de las motos remotas en 3D: se dibujan INTERP_DELAY_MS "en el pasado"
## para tener casi siempre dos muestras; posición con Hermite (usa la velocidad, curvas suaves),
## rotación con slerp. Si faltan datos se extrapola un poco y luego se mantiene la última pose.

const INTERP_DELAY_MS := 110
const MAX_EXTRAPOLATE_MS := 250
const KEEP_MS := 1500

var _buffers: Dictionary = {}       ## slot → Array de muestras
var latest: Dictionary = {}         ## slot → última entrada (puesto, vuelta, flags)
var latest_t: int = -1


func add_packet(packet: PackedByteArray) -> bool:
	var snap := NetSnapshot3D.decode_snapshot(packet)
	if snap.is_empty():
		return false
	var t: int = snap.t
	latest_t = maxi(latest_t, t)
	for e: Dictionary in snap.entries:
		var slot: int = e.slot
		latest[slot] = e
		var buf: Array = _buffers.get(slot, [])
		if not buf.is_empty() and t <= int(buf[buf.size() - 1].t):
			continue
		var s := e.duplicate()
		s["t"] = t
		buf.append(s)
		while buf.size() > 2 and t - int(buf[0].t) > KEEP_MS:
			buf.pop_front()
		_buffers[slot] = buf
	return true


func sample(slot: int, render_t: int) -> Dictionary:
	var buf: Array = _buffers.get(slot, [])
	if buf.is_empty():
		return {}
	var last: Dictionary = buf[buf.size() - 1]
	if render_t >= int(last.t):
		var out := last.duplicate()
		var ahead := mini(render_t - int(last.t), MAX_EXTRAPOLATE_MS)
		if ahead > 0 and (int(last.flags) & NetSnapshot3D.FLAG_DISCONNECTED) == 0:
			out["pos"] = (last.pos as Vector3) + (last.vel as Vector3) * (ahead / 1000.0)
		return out
	if render_t <= int(buf[0].t):
		return (buf[0] as Dictionary).duplicate()
	for i in buf.size() - 1:
		var a: Dictionary = buf[i]
		var b: Dictionary = buf[i + 1]
		if render_t >= int(a.t) and render_t <= int(b.t):
			var f := float(render_t - int(a.t)) / float(maxi(int(b.t) - int(a.t), 1))
			var dt := float(int(b.t) - int(a.t)) / 1000.0
			var out := b.duplicate()
			out["pos"] = _hermite(a.pos, a.vel * dt, b.pos, b.vel * dt, f)
			out["rot"] = (a.rot as Quaternion).slerp(b.rot, f)
			out["vel"] = (a.vel as Vector3).lerp(b.vel, f)
			for k in ["steer", "lean", "comp_f", "comp_r"]:
				out[k] = lerpf(float(a[k]), float(b[k]), f)
			return out
	return last.duplicate()


static func _hermite(p0: Vector3, m0: Vector3, p1: Vector3, m1: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return (2.0 * t3 - 3.0 * t2 + 1.0) * p0 + (t3 - 2.0 * t2 + t) * m0 + (-2.0 * t3 + 3.0 * t2) * p1 + (t3 - t2) * m1
