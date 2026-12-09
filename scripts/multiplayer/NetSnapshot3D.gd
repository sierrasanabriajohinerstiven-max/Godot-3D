class_name NetSnapshot3D
extends RefCounted
## Formato binario de los estados de la moto 3D (carrera en el circuito).
##  Cliente → servidor (CLIENT_SIZE bytes):
##    t_ms u32 · seq u16 · flags u8 · marcha u8 · CUERPO
##  Servidor → clientes:
##    t_ms i32 · n u8 · n × (slot u8 · flags u8 · puesto u8 · vuelta u8 · CUERPO)
##  CUERPO (BODY_SIZE bytes): pos 3×f32 · rotación (cuaternión 4×i16) · vel 3×f32 ·
##    dirección i8 · peso i8 · compresión del./tras. 2×u8

const BODY_SIZE := 36
const CLIENT_SIZE := 8 + BODY_SIZE
const ENTRY_SIZE := 4 + BODY_SIZE

const FLAG_CRASHED := 1
const FLAG_AIRBORNE := 2
const FLAG_FINISHED := 4
const FLAG_DISCONNECTED := 8


static func _put_body(b: StreamPeerBuffer, s: Dictionary) -> void:
	var p: Vector3 = s.pos
	var q: Quaternion = s.rot
	var v: Vector3 = s.vel
	for f in [p.x, p.y, p.z]:
		b.put_float(f)
	for f in [q.x, q.y, q.z, q.w]:
		b.put_16(clampi(int(round(float(f) * 32767.0)), -32767, 32767))
	for f in [v.x, v.y, v.z]:
		b.put_float(f)
	b.put_8(clampi(int(round(float(s.get("steer", 0.0)) * 127.0)), -127, 127))
	b.put_8(clampi(int(round(float(s.get("lean", 0.0)) * 127.0)), -127, 127))
	b.put_u8(int(clampf(float(s.get("comp_f", 0.5)), 0.0, 1.0) * 255.0))
	b.put_u8(int(clampf(float(s.get("comp_r", 0.5)), 0.0, 1.0) * 255.0))


static func _get_body(b: StreamPeerBuffer, d: Dictionary) -> bool:
	var p := Vector3(b.get_float(), b.get_float(), b.get_float())
	var q := Quaternion(b.get_16() / 32767.0, b.get_16() / 32767.0, b.get_16() / 32767.0, b.get_16() / 32767.0)
	var v := Vector3(b.get_float(), b.get_float(), b.get_float())
	d["steer"] = b.get_8() / 127.0
	d["lean"] = b.get_8() / 127.0
	d["comp_f"] = b.get_u8() / 255.0
	d["comp_r"] = b.get_u8() / 255.0
	if not (p.is_finite() and v.is_finite()) or q.length_squared() < 0.5:
		return false
	d["pos"] = p
	d["rot"] = q.normalized()
	d["vel"] = v
	return true


## Estado de una Bike3D listo para enviar.
static func state_of(bike: Bike3D) -> Dictionary:
	return {"pos": bike.global_position, "rot": bike.global_basis.get_rotation_quaternion(), "vel": bike.linear_velocity,
		"steer": bike.steer_angle / 0.6, "lean": bike.rider_lean, "comp_f": bike.compression_f, "comp_r": bike.compression_r}


static func encode_client(t_ms: int, seq: int, flags: int, gear: int, s: Dictionary) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u32(t_ms & 0xFFFFFFFF)
	b.put_u16(seq & 0xFFFF)
	b.put_u8(flags & 0xFF)
	b.put_u8(gear & 0xFF)
	_put_body(b, s)
	return b.data_array


## {} si el paquete es inválido.
static func decode_client(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() != CLIENT_SIZE:
		return {}
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	var d := {"t": b.get_u32(), "seq": b.get_u16(), "flags": b.get_u8(), "gear": b.get_u8()}
	return d if _get_body(b, d) else {}


## entries: Array de { slot, flags, rank, lap, + cuerpo }
static func encode_snapshot(t_ms: int, entries: Array) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_32(t_ms)
	b.put_u8(entries.size())
	for e: Dictionary in entries:
		b.put_u8(int(e.slot))
		b.put_u8(int(e.flags))
		b.put_u8(int(e.rank))
		b.put_u8(clampi(int(e.lap), 0, 255))
		_put_body(b, e)
	return b.data_array


static func decode_snapshot(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 5:
		return {}
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	var t := b.get_32()
	var n := b.get_u8()
	if bytes.size() != 5 + n * ENTRY_SIZE:
		return {}
	var entries: Array = []
	for i in n:
		var e := {"slot": b.get_u8(), "flags": b.get_u8(), "rank": b.get_u8(), "lap": b.get_u8()}
		if not _get_body(b, e):
			return {}
		entries.append(e)
	return {"t": t, "entries": entries}
