class_name BikeWheel3D
extends RefCounted
## Rueda de motocross detallada: neumático de tacos, llanta anodizada, 36 radios cruzados, buje,
## disco de freno ondulado y, atrás, corona dentada. Eje de giro = z local.

static var _cache: Dictionary = {}


static func mesh(rear: bool) -> ArrayMesh:
	if _cache.has(rear):
		return _cache[rear]
	var m := ArrayMesh.new()
	var radius := 0.356 if rear else 0.348
	var half := 0.07 if rear else 0.052
	var rim_r := 0.248 if rear else 0.276
	_add(m, _tire(radius, half, rim_r), _mat(Color(0.016, 0.015, 0.014), 0.0, 0.93))
	_add(m, _rim(rim_r, half * 0.62), _mat(Color(0.035, 0.035, 0.04), 0.75, 0.34))
	_add(m, _spokes(rim_r), _mat(Color(0.72, 0.73, 0.75), 1.0, 0.3))
	_add(m, _hub(rear), _mat(Color(0.5, 0.5, 0.52), 0.9, 0.38))
	_add(m, _disc(0.112 if rear else 0.133, 0.06 if rear else 0.058, 1.0 if rear else -1.0), _mat(Color(0.5, 0.49, 0.48), 0.95, 0.32, true))
	if rear:
		_add(m, _sprocket(0.108, -0.066), _mat(Color(0.62, 0.6, 0.56), 0.95, 0.36, true))
	_cache[rear] = m
	return m


static func _add(m: ArrayMesh, st: SurfaceTool, mat: Material) -> void:
	st.commit(m)
	m.surface_set_material(m.get_surface_count() - 1, mat)


static func _mat(c: Color, metal: float, rough: float, two_sided: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c.linear_to_srgb()
	m.metallic = metal
	m.roughness = rough
	if two_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _polar(a: float, r: float, z: float) -> Vector3:
	return Vector3(cos(a) * r, sin(a) * r, z)


## Triángulos de un cuadrilátero orientado hacia `n` (cara frontal horaria, como pide Godot).
static func _quad(st: SurfaceTool, v: Array, n: Array) -> void:
	var face: Vector3 = (v[1] - v[0]).cross(v[2] - v[0])
	var order: Array = [0, 2, 1, 0, 3, 2] if face.dot(n[0] + n[2]) > 0.0 else [0, 1, 2, 0, 2, 3]
	for k: int in order:
		st.set_normal((n[k] as Vector3).normalized())
		st.add_vertex(v[k])


## Sólido de revolución alrededor de z: perfil de puntos (radio, z), suave a lo largo del giro.
static func _lathe(st: SurfaceTool, profile: PackedVector2Array, seg: int, smooth: bool = true) -> void:
	var normals: PackedVector2Array = []
	for i in profile.size():
		var a := profile[maxi(i - 1, 0)]
		var b := profile[mini(i + 1, profile.size() - 1)]
		normals.append(Vector2(b.y - a.y, -(b.x - a.x)).normalized())
	for i in profile.size() - 1:
		var p := profile[i]
		var q := profile[i + 1]
		var flat := Vector2(q.y - p.y, -(q.x - p.x)).normalized()
		var np := normals[i] if smooth else flat
		var nq := normals[i + 1] if smooth else flat
		for s in seg:
			var a0 := TAU * s / seg
			var a1 := TAU * (s + 1) / seg
			_quad(st, [_polar(a0, p.x, p.y), _polar(a1, p.x, p.y), _polar(a1, q.x, q.y), _polar(a0, q.x, q.y)],
				[_polar(a0, np.x, np.y), _polar(a1, np.x, np.y), _polar(a1, nq.x, nq.y), _polar(a0, nq.x, nq.y)])


## Barra de sección cuadrada entre dos puntos (radios, brazos).
static func _bar(st: SurfaceTool, a: Vector3, b: Vector3, r: float, sides: int = 4) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.BACK if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
	var w := axis.cross(u)
	for s in sides:
		var d0 := u * cos(TAU * s / sides) + w * sin(TAU * s / sides)
		var d1 := u * cos(TAU * (s + 1) / sides) + w * sin(TAU * (s + 1) / sides)
		_quad(st, [a + d0 * r, a + d1 * r, b + d1 * r, b + d0 * r], [d0, d1, d1, d0])


static func _tire(radius: float, half: float, rim_r: float) -> SurfaceTool:
	var st := _begin()
	var knob := 0.017
	var top := radius - knob
	var profile: PackedVector2Array = []
	for i in 17:
		var t := lerpf(-1.0, 1.0, i / 16.0)
		var z := sin(t * PI * 0.5) * half
		var r := lerpf(rim_r, top, pow(1.0 - pow(absf(t), 2.6), 0.55))
		if absf(t) > 0.97:
			z *= 0.72
		profile.append(Vector2(r, z))
	_lathe(st, profile, 72)
	# Tacos: pares centrales alternados con intermedios y laterales.
	var rows := 34
	for k in rows:
		var a := TAU * k / rows
		var gap := TAU / rows
		if k % 2 == 0:
			for s: float in [-1.0, 1.0]:
				_knob(st, a, s * half * 0.22, top, half, Vector3(0.034, half * 0.34, knob), 0.0)
		else:
			_knob(st, a, 0.0, top, half, Vector3(0.026, half * 0.42, knob * 0.95), 0.0)
		for s: float in [-1.0, 1.0]:
			_knob(st, a + gap * 0.5, s * half * 0.58, top - 0.002, half, Vector3(0.03, half * 0.3, knob), s * 0.42)
			_knob(st, a, s * half * 0.88, top - 0.016, half, Vector3(0.024, half * 0.22, knob * 0.9), s * 0.95)
	return st


static func _knob(st: SurfaceTool, a: float, z: float, r: float, _half: float, sz: Vector3, tilt: float) -> void:
	var radial := Vector3(cos(a), sin(a), 0)
	var tangent := Vector3(-sin(a), cos(a), 0)
	var up := (radial * cos(tilt) + Vector3.BACK * sin(tilt)).normalized()
	var side := tangent.cross(up).normalized()
	var c := radial * r + Vector3(0, 0, z) - up * 0.004
	var t := tangent * sz.x * 0.5
	var s := side * sz.y * 0.5
	var h := up * (sz.z + 0.004)
	var lo := [c - t - s, c + t - s, c + t + s, c - t + s]
	var hi := []
	for p: Vector3 in lo:
		hi.append(c + (p - c) * 0.82 + h)
	_quad(st, hi, [up, up, up, up])
	for k in 4:
		var j := (k + 1) % 4
		var n: Vector3 = [-side, tangent, side, -tangent][k]
		_quad(st, [lo[k], lo[j], hi[j], hi[k]], [n, n, n, n])


static func _rim(r: float, half: float) -> SurfaceTool:
	var st := _begin()
	_lathe(st, PackedVector2Array([Vector2(r + 0.012, -half - 0.006), Vector2(r + 0.012, -half), Vector2(r - 0.006, -half * 0.8),
		Vector2(r - 0.02, -half * 0.35), Vector2(r - 0.02, half * 0.35), Vector2(r - 0.006, half * 0.8), Vector2(r + 0.012, half), Vector2(r + 0.012, half + 0.006)]), 64)
	# El perfil va de dentro afuera: se repite al revés para la cara interior.
	_lathe(st, PackedVector2Array([Vector2(r + 0.012, half + 0.006), Vector2(r - 0.004, half * 0.9), Vector2(r - 0.019, half * 0.35),
		Vector2(r - 0.019, -half * 0.35), Vector2(r - 0.004, -half * 0.9), Vector2(r + 0.012, -half - 0.006)]), 64)
	return st


static func _spokes(rim_r: float) -> SurfaceTool:
	var st := _begin()
	for k in 36:
		var a := TAU * k / 36.0
		var s := 1.0 if k % 2 == 0 else -1.0
		var cross := 0.5 if (k / 2) % 2 == 0 else -0.5
		_bar(st, _polar(a + cross, 0.042, s * 0.04), _polar(a, rim_r - 0.018, s * 0.008), 0.0019, 4)
		_bar(st, _polar(a + cross * 0.06, rim_r - 0.04, s * 0.0115), _polar(a, rim_r - 0.018, s * 0.008), 0.0036, 5)
	return st


static func _hub(rear: bool) -> SurfaceTool:
	var st := _begin()
	var w := 0.062 if rear else 0.056
	var r := 0.034 if rear else 0.026
	_lathe(st, PackedVector2Array([Vector2(0.0, -w), Vector2(0.016, -w), Vector2(0.018, -0.046), Vector2(0.046, -0.044), Vector2(0.046, -0.036),
		Vector2(r, -0.028), Vector2(r * 0.85, 0.0), Vector2(r, 0.028), Vector2(0.046, 0.036), Vector2(0.046, 0.044), Vector2(0.018, 0.046), Vector2(0.016, w), Vector2(0.0, w)]), 28, false)
	return st


## Disco ondulado: anillo con ventanas y borde en pétalo, sujeto al buje por seis brazos.
static func _disc(r: float, z: float, side: float) -> SurfaceTool:
	var st := _begin()
	var n := 96
	var zz := z * side
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		var wave0 := r + sin(a0 * 12.0) * 0.0045
		var wave1 := r + sin(a1 * 12.0) * 0.0045
		var bands := [[r * 0.76, r * 0.76, r * 0.83, r * 0.83], [r * 0.83, r * 0.83, r * 0.92, r * 0.92], [r * 0.92, r * 0.92, wave1, wave0]]
		for b in 3:
			if b == 1 and k % 4 < 2:
				continue
			var e: Array = bands[b]
			_quad(st, [_polar(a0, e[0], zz), _polar(a1, e[1], zz), _polar(a1, e[2], zz), _polar(a0, e[3], zz)], _flat(side))
		_quad(st, [_polar(a0, wave0, zz), _polar(a1, wave1, zz), _polar(a1, wave1, zz - side * 0.004), _polar(a0, wave0, zz - side * 0.004)], [_polar(a0, 1, 0), _polar(a1, 1, 0), _polar(a1, 1, 0), _polar(a0, 1, 0)])
	_arms(st, r * 0.79, zz, side)
	return st


static func _sprocket(r: float, z: float) -> SurfaceTool:
	var st := _begin()
	var teeth := 48
	for k in teeth * 2:
		var a0 := TAU * k / (teeth * 2)
		var a1 := TAU * (k + 1) / (teeth * 2)
		var r0 := r + (0.006 if k % 2 == 0 else 0.0)
		var r1 := r + (0.0 if k % 2 == 0 else 0.006)
		for d: float in [0.0, 0.005]:
			_quad(st, [_polar(a0, r * 0.82, z + d), _polar(a1, r * 0.82, z + d), _polar(a1, r1, z + d), _polar(a0, r0, z + d)], _flat(-1.0 if d == 0.0 else 1.0))
		_quad(st, [_polar(a0, r0, z), _polar(a1, r1, z), _polar(a1, r1, z + 0.005), _polar(a0, r0, z + 0.005)], [_polar(a0, 1, 0), _polar(a1, 1, 0), _polar(a1, 1, 0), _polar(a0, 1, 0)])
	_arms(st, r * 0.85, z, -1.0)
	return st


static func _arms(st: SurfaceTool, r: float, z: float, side: float) -> void:
	for k in 6:
		var a := TAU * k / 6.0
		_quad(st, [_polar(a - 0.32, 0.03, z), _polar(a + 0.12, 0.03, z), _polar(a + 0.26, r, z), _polar(a + 0.14, r, z)], _flat(side))


static func _flat(side: float) -> Array:
	var n := Vector3(0, 0, side)
	return [n, n, n, n]
