class_name Buildings3D
extends RefCounted
## Construcciones rurales realistas, hechas por código a escala real: casa de campo de dos plantas,
## granero de techo holandés con silo de hormigón, cabaña de troncos, galpón de maquinaria, silos
## de grano, molino de bombeo, torre de jueces y detalles de granja. Cada una es un Node3D con una
## malla de varias superficies (una por material); el shader de materiales trabaja en metros.

enum { PLANKS, METAL, LOGS, PLASTER, STONE, GLASS, TRIM, TILES, STRAW, SIDING, SHINGLE, CONCRETE, BRICK, BIN }

static var _mats: Dictionary = {}


static func mat(kind: int, tint: Color) -> ShaderMaterial:
	var key := "%d_%s" % [kind, tint.to_html()]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/building.gdshader")
		m.set_shader_parameter("kind", kind)
		m.set_shader_parameter("tint", tint)
		m.set_shader_parameter("noise", Circuit3D.noise_tex(0.08, 17, 256))
		_mats[key] = m
	return _mats[key]


## Juntador de piezas: una SurfaceTool por material. `xf` se aplica a todo lo que se agrega.
class Kit:
	var tools: Dictionary = {}
	var xf := Transform3D.IDENTITY

	func st(m: ShaderMaterial) -> SurfaceTool:
		if not tools.has(m):
			var s := SurfaceTool.new()
			s.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[m] = s
		return tools[m]

	func _add(s: SurfaceTool, p: Vector3, nrm: Vector3) -> void:
		s.set_normal(nrm)
		s.set_uv(Vector2(p.x + p.z, p.y))
		s.add_vertex(p)

	func quad(m: ShaderMaterial, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		var pa := xf * a
		var pb := xf * b
		var pc := xf * c
		var pd := xf * d
		var nrm := (pb - pa).cross(pd - pa).normalized()
		var s := st(m)
		for p: Vector3 in [pa, pc, pb, pa, pd, pc]:   # Godot: cara frontal en sentido horario
			_add(s, p, nrm)

	## Cuadrilátero que mira hacia `out` (ordena los vértices solo).
	func face(m: ShaderMaterial, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3) -> void:
		if (b - a).cross(d - a).dot(out) < 0.0:
			quad(m, a, d, c, b)
		else:
			quad(m, a, b, c, d)

	func tri(m: ShaderMaterial, a: Vector3, b: Vector3, c: Vector3, out: Vector3) -> void:
		if (b - a).cross(c - a).dot(out) < 0.0:
			var t := b
			b = c
			c = t
		var pa := xf * a
		var pb := xf * b
		var pc := xf * c
		var nrm := (pb - pa).cross(pc - pa).normalized()
		var s := st(m)
		for p: Vector3 in [pa, pc, pb]:
			_add(s, p, nrm)

	## Caja con su propia transformación (centro y ejes de t).
	func obox(m: ShaderMaterial, t: Transform3D, sz: Vector3, bottom: bool = false) -> void:
		var h := sz * 0.5
		var p := func(x: float, y: float, z: float) -> Vector3: return t * Vector3(x * h.x, y * h.y, z * h.z)
		var bx := t.basis
		face(m, p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(-1, 1, 1), bx.z)
		face(m, p.call(1, -1, -1), p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(1, 1, -1), -bx.z)
		face(m, p.call(1, -1, 1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(1, 1, 1), bx.x)
		face(m, p.call(-1, -1, -1), p.call(-1, -1, 1), p.call(-1, 1, 1), p.call(-1, 1, -1), -bx.x)
		face(m, p.call(-1, 1, 1), p.call(1, 1, 1), p.call(1, 1, -1), p.call(-1, 1, -1), bx.y)
		if bottom:
			face(m, p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, -1, 1), p.call(-1, -1, 1), -bx.y)

	func box(m: ShaderMaterial, c: Vector3, sz: Vector3, yaw: float = 0.0, bottom: bool = false) -> void:
		obox(m, Transform3D(Basis(Vector3.UP, yaw), c), sz, bottom)

	## Viga de sección cuadrada entre dos puntos.
	func beam(m: ShaderMaterial, a: Vector3, b: Vector3, t: float) -> void:
		var z := (b - a).normalized()
		var x := (Vector3.UP if absf(z.y) < 0.9 else Vector3.RIGHT).cross(z).normalized()
		obox(m, Transform3D(Basis(x, z.cross(x), z), (a + b) * 0.5), Vector3(t, t, a.distance_to(b)), true)

	## Cilindro vertical de normales suaves, desde c hacia arriba, con tapas opcionales.
	func cylinder(m: ShaderMaterial, c: Vector3, r: float, h: float, seg: int = 24, top: bool = true, bottom: bool = false) -> void:
		var s := st(m)
		for i in seg:
			var d0 := Vector3(cos(TAU * i / seg), 0, sin(TAU * i / seg))
			var d1 := Vector3(cos(TAU * (i + 1) / seg), 0, sin(TAU * (i + 1) / seg))
			var b0 := c + d0 * r
			var b1 := c + d1 * r
			var t0 := b0 + Vector3.UP * h
			var t1 := b1 + Vector3.UP * h
			for e: Array in [[b1, d1], [t0, d0], [b0, d0], [b1, d1], [t1, d1], [t0, d0]]:
				_add(s, xf * (e[0] as Vector3), (xf.basis * (e[1] as Vector3)).normalized())
			if top:
				tri(m, c + Vector3.UP * h, t1, t0, Vector3.UP)
			if bottom:
				tri(m, c, b0, b1, Vector3.DOWN)

	## Barra redonda entre dos puntos (troncos, tuberías, depósitos).
	func rod(m: ShaderMaterial, a: Vector3, b: Vector3, r: float, seg: int = 10) -> void:
		var y := (b - a).normalized()
		var x := (Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).cross(y).normalized()
		var saved := xf
		xf = saved * Transform3D(Basis(x, y, x.cross(y)), a)
		cylinder(m, Vector3.ZERO, r, a.distance_to(b), seg, true, true)
		xf = saved

	## Cono de normales suaves (techo de silo).
	func cone(m: ShaderMaterial, c: Vector3, r: float, h: float, seg: int = 32) -> void:
		var s := st(m)
		var apex := c + Vector3.UP * h
		for i in seg:
			var a0 := TAU * i / seg
			var a1 := TAU * (i + 1) / seg
			var p0 := c + Vector3(cos(a0), 0, sin(a0)) * r
			var p1 := c + Vector3(cos(a1), 0, sin(a1)) * r
			var n0 := Vector3(cos(a0) * h, r, sin(a0) * h).normalized()
			var n1 := Vector3(cos(a1) * h, r, sin(a1) * h).normalized()
			for e: Array in [[p1, n1], [apex, (n0 + n1).normalized()], [p0, n0]]:
				_add(s, xf * (e[0] as Vector3), (xf.basis * (e[1] as Vector3)).normalized())
			tri(m, c, p0, p1, Vector3.DOWN)

	## Faldón de tejado entre el borde bajo (lo) y el alto (hi) del perfil (x, y), de -hd a hd en z,
	## con grosor: cara de arriba, cara de abajo de tablas y cantos.
	func slope(roof: ShaderMaterial, under: ShaderMaterial, lo: Vector2, hi: Vector2, hd: float, t: float) -> void:
		var dir := (hi - lo).normalized()
		var perp := Vector2(-dir.y, dir.x)
		if perp.y < 0.0:
			perp = -perp
		var nrm := Vector3(perp.x, perp.y, 0)
		var a := Vector3(lo.x, lo.y, hd)
		var b := Vector3(hi.x, hi.y, hd)
		var c := Vector3(hi.x, hi.y, -hd)
		var d := Vector3(lo.x, lo.y, -hd)
		var dn := -nrm * t
		face(roof, a, b, c, d, nrm)
		face(under, a + dn, b + dn, c + dn, d + dn, -nrm)
		face(under, a, b, b + dn, a + dn, Vector3.BACK)
		face(under, d, c, c + dn, d + dn, Vector3.FORWARD)
		face(under, a, d, d + dn, a + dn, Vector3(lo.x - hi.x, lo.y - hi.y, 0))

	## Tejado a dos aguas (cumbrera en z) sobre un rectángulo w × d a la altura y, con alero.
	func gable(roof: ShaderMaterial, wall: ShaderMaterial, w: float, d: float, y: float, rise: float, over: float = 0.4) -> void:
		var hw := w * 0.5
		var ex := hw + over
		var ey := y - over * rise / hw
		var under := Buildings3D.mat(Buildings3D.PLANKS, Color(0.44, 0.39, 0.33))
		slope(roof, under, Vector2(-ex, ey), Vector2(0, y + rise), d * 0.5 + over, 0.14)
		slope(roof, under, Vector2(ex, ey), Vector2(0, y + rise), d * 0.5 + over, 0.14)
		box(roof, Vector3(0, y + rise + 0.02, 0), Vector3(0.34, 0.08, d + over * 2.0 + 0.04))   # caballete
		for sz: float in [-1.0, 1.0]:
			tri(wall, Vector3(-hw, y, d * 0.5 * sz), Vector3(hw, y, d * 0.5 * sz), Vector3(0, y + rise, d * 0.5 * sz), Vector3(0, 0, sz))

	## Techo holandés (gambrel) de granero, cumbrera en z. Devuelve la altura de la cumbrera.
	func gambrel(roof: ShaderMaterial, wall: ShaderMaterial, w: float, d: float, y: float, over: float = 0.45) -> float:
		var hw := w * 0.5
		var knee := Vector2(hw * 0.58, y + hw * 0.72)
		var ridge := y + hw * 1.04
		var hd := d * 0.5 + over * 0.6
		var under := Buildings3D.mat(Buildings3D.PLANKS, Color(0.36, 0.31, 0.26))
		var trim := Buildings3D.mat(Buildings3D.PLANKS, Color(0.3, 0.27, 0.23))
		for sx: float in [-1.0, 1.0]:
			var k := Vector2(knee.x * sx, knee.y)
			var base := Vector2(hw * sx, y)
			var lo := base + (base - k).normalized() * over
			slope(roof, under, lo, k, hd, 0.12)
			slope(roof, under, k, Vector2(0, ridge), hd, 0.12)
			box(trim, Vector3(lo.x, lo.y - 0.1, 0), Vector3(0.06, 0.24, hd * 2.0), 0.0, true)
		box(roof, Vector3(0, ridge + 0.02, 0), Vector3(0.34, 0.08, hd * 2.0 + 0.04))
		for sz: float in [-1.0, 1.0]:
			var z := d * 0.5 * sz
			var o := Vector3(0, y, z)
			var ring := [Vector3(hw, y, z), Vector3(knee.x, knee.y, z), Vector3(0, ridge, z), Vector3(-knee.x, knee.y, z), Vector3(-hw, y, z)]
			for i in 4:
				tri(wall, o, ring[i], ring[i + 1], Vector3(0, 0, sz))
		return ridge

	func build() -> MeshInstance3D:
		var am := ArrayMesh.new()
		for m: ShaderMaterial in tools:
			var s: SurfaceTool = tools[m]
			s.generate_tangents()
			s.commit(am)
			am.surface_set_material(am.get_surface_count() - 1, m)
		var mi := MeshInstance3D.new()
		mi.mesh = am
		return mi


static func _t(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


## Punto en la cara de un muro (lado 0 = +z, 1 = +x, 2 = −z, 3 = −x) de una caja w × d centrada:
## x recorre la cara, y es la altura; el +z local apunta hacia fuera.
static func _on_wall(side: int, w: float, d: float, x: float, y: float, center: Vector3 = Vector3.ZERO) -> Transform3D:
	var b := Basis(Vector3.UP, side * PI * 0.5)
	var half := d * 0.5 if side % 2 == 0 else w * 0.5
	return Transform3D(b, center + b * Vector3(x, y, half))


## Ventana de guillotina: marco, alféizar, vidrio, travesaño y contraventanas opcionales.
static func _window(k: Kit, t: Transform3D, w: float, h: float, frame: ShaderMaterial, shutter: ShaderMaterial = null, panes: bool = true) -> void:
	var fw := 0.1
	k.obox(mat(GLASS, Color.BLACK), t * _t(0, 0, 0.012), Vector3(w, h, 0.02))
	k.obox(frame, t * _t(0, h * 0.5 + fw * 0.5, 0.035), Vector3(w + fw * 2.0 + 0.04, fw + 0.02, 0.07))
	k.obox(frame, t * _t(0, -h * 0.5 - 0.04, 0.06), Vector3(w + fw * 2.0 + 0.12, 0.06, 0.13), true)
	for sx: float in [-1.0, 1.0]:
		k.obox(frame, t * _t(sx * (w * 0.5 + fw * 0.5), 0, 0.035), Vector3(fw, h, 0.07))
	k.obox(frame, t * _t(0, 0, 0.03), Vector3(w, 0.05, 0.05))
	if panes:
		k.obox(frame, t * _t(0, h * 0.25, 0.025), Vector3(0.025, h * 0.5, 0.03))
		k.obox(frame, t * _t(0, -h * 0.25, 0.025), Vector3(0.025, h * 0.5, 0.03))
		var r := fposmod(t.origin.x * 7.31 + t.origin.y * 3.17 + t.origin.z * 5.73, 1.0)   # dentro: cortinas o persiana
		var cloth := mat(TRIM, [Color(0.55, 0.52, 0.45), Color(0.5, 0.42, 0.36), Color(0.45, 0.48, 0.5)][int(r * 3.0)])
		for sx: float in ([-1.0, 1.0] if r < 0.6 else []):
			k.obox(cloth, t * _t(sx * w * 0.37, 0.02, 0.025), Vector3(w * 0.22, h * 0.94, 0.006))
		if r >= 0.6 and r < 0.85:
			k.obox(cloth, t * _t(0, h * (0.375 - r * 0.15), 0.025), Vector3(w * 0.96, h * (0.25 + r * 0.3), 0.006))
	if shutter:
		for sx: float in [-1.0, 1.0]:
			k.obox(shutter, t * _t(sx * (w * 0.5 + fw + w * 0.25), 0, 0.03), Vector3(w * 0.46, h + 0.1, 0.04))


## Puerta de entrada con cuarterones, vidrio arriba, marco y pomo (t en el pie de la puerta).
static func _door(k: Kit, t: Transform3D, w: float, h: float, color: Color, frame: ShaderMaterial) -> void:
	var leaf := mat(TRIM, color)
	k.obox(leaf, t * _t(0, h * 0.5, 0.02), Vector3(w, h, 0.04))
	k.obox(mat(GLASS, Color.BLACK), t * _t(0, h * 0.8, 0.045), Vector3(w * 0.62, h * 0.22, 0.01))
	for sx: float in [-1.0, 1.0]:
		k.obox(leaf, t * _t(sx * w * 0.2, h * 0.33, 0.045), Vector3(w * 0.3, h * 0.42, 0.02))
		k.obox(frame, t * _t(sx * (w * 0.5 + 0.06), h * 0.5, 0.04), Vector3(0.12, h + 0.06, 0.08))
	k.obox(frame, t * _t(0, h + 0.08, 0.04), Vector3(w + 0.36, 0.16, 0.09))
	k.obox(mat(METAL, Color(0.75, 0.68, 0.45)), t * _t(w * 0.38, h * 0.48, 0.07), Vector3(0.05, 0.05, 0.06))


## Tabla de alero, canaletas y bajantes de un tejado a dos aguas (en el marco del tejado).
static func _eaves(k: Kit, trim: ShaderMaterial, metal: ShaderMaterial, w: float, d: float, y: float, rise: float, over: float, gutters: bool = true) -> void:
	var hw := w * 0.5
	var ex := hw + over
	var ey := y - over * rise / hw
	var hd := d * 0.5 + over
	for sx: float in [-1.0, 1.0]:
		k.obox(trim, _t(sx * ex, ey - 0.1, 0), Vector3(0.05, 0.22, hd * 2.0), true)
		for sz: float in [-1.0, 1.0]:
			k.beam(trim, Vector3(sx * (ex + 0.02), ey - 0.02, sz * (hd + 0.03)), Vector3(0, y + rise - 0.02, sz * (hd + 0.03)), 0.16)
		if not gutters:
			continue
		k.obox(metal, _t(sx * (ex + 0.08), ey - 0.14, 0), Vector3(0.14, 0.13, hd * 2.0), true)
		for sz: float in [-1.0, 1.0]:
			var z := sz * (d * 0.5 - 0.3)
			k.obox(metal, _t(sx * (hw + over * 0.5 + 0.08), ey - 0.3, z), Vector3(over + 0.08, 0.07, 0.07), true)
			k.obox(metal, _t(sx * (hw + 0.06), (ey - 0.3) * 0.5, z), Vector3(0.07, ey - 0.3, 0.07))


## Casa de campo de dos plantas: cimiento de hormigón, tablas horizontales pintadas, tejas
## asfálticas con canaletas, ventanas de guillotina, porche con baranda, chimenea de ladrillo y,
## a veces, un ala de una planta atrás.
static func farmhouse(rng: RandomNumberGenerator) -> Node3D:
	var k := Kit.new()
	var w := rng.randf_range(9.0, 10.5)
	var d := 7.6
	var fy := 0.6
	var wh := 5.6
	var siding := mat(SIDING, [Color(0.86, 0.85, 0.81), Color(0.62, 0.66, 0.6), Color(0.72, 0.69, 0.62), Color(0.56, 0.61, 0.66)][rng.randi() % 4])
	var trim := mat(TRIM, Color(0.9, 0.89, 0.86))
	var roof := mat(SHINGLE, [Color(0.27, 0.27, 0.28), Color(0.34, 0.3, 0.26), Color(0.24, 0.27, 0.26)][rng.randi() % 3])
	var conc := mat(CONCRETE, Color(0.62, 0.6, 0.57))
	var metal := mat(METAL, Color(0.8, 0.8, 0.78))
	var shutter: ShaderMaterial = null
	if rng.randf() < 0.6:
		shutter = mat(PLANKS, [Color(0.16, 0.22, 0.18), Color(0.12, 0.12, 0.13), Color(0.36, 0.14, 0.12)][rng.randi() % 3])
	k.box(conc, Vector3(0, (fy - 0.8) * 0.5, 0), Vector3(w + 0.12, fy + 0.8, d + 0.12))
	k.box(siding, Vector3(0, fy + wh * 0.5, 0), Vector3(w, wh, d))
	var top := fy + wh
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			k.box(trim, Vector3(sx * (w * 0.5 + 0.01), fy + wh * 0.5, sz * (d * 0.5 + 0.01)), Vector3(0.18, wh, 0.18))
	k.box(trim, Vector3(0, top - 0.15, 0), Vector3(w + 0.06, 0.3, d + 0.06))
	k.box(trim, Vector3(0, fy + 2.75, 0), Vector3(w + 0.04, 0.12, d + 0.04))   # faja entre plantas
	# Tejado con la cumbrera a lo largo de la fachada.
	var rise := d * 0.5 * 0.78
	k.xf = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	k.gable(roof, siding, d, w, top, rise, 0.5)
	_eaves(k, trim, metal, d, w, top, rise, 0.5)
	k.xf = Transform3D.IDENTITY
	# Ventanas: dos plantas en cada cara (la chimenea ocupa el centro del lado −x).
	var y1 := fy + 1.45
	var y2 := fy + 4.2
	for x: float in [-w * 0.33, 0.0, w * 0.33]:
		_window(k, _on_wall(0, w, d, x, y2), 0.95, 1.45, trim, shutter)
	for x: float in [-w * 0.33, w * 0.33]:
		_window(k, _on_wall(0, w, d, x, y1), 0.95, 1.45, trim, shutter)
	for x: float in [-w * 0.25, w * 0.25]:
		for y: float in [y1, y2]:
			_window(k, _on_wall(2, w, d, x, y), 0.95, 1.45, trim, shutter)
	for side in [1, 3]:
		for x: float in ([-1.6, 1.6] if side == 1 else [-2.3, 2.3]):
			for y: float in [y1, y2]:
				_window(k, _on_wall(side, w, d, x, y), 0.9, 1.4, trim, shutter)
	_door(k, _on_wall(0, w, d, 0.0, fy), 1.0, 2.15, [Color(0.3, 0.12, 0.1), Color(0.14, 0.18, 0.24), Color(0.2, 0.2, 0.2)][rng.randi() % 3], trim)
	# Porche a todo lo ancho: tarima, zócalo, pilares, baranda, escalones y tejadillo.
	var pz := d * 0.5
	var deck := mat(PLANKS, Color(0.52, 0.46, 0.38))
	k.box(deck, Vector3(0, fy - 0.08, pz + 1.35), Vector3(w + 0.2, 0.16, 2.7))
	k.box(mat(PLANKS, Color(0.4, 0.38, 0.34)), Vector3(0, (fy - 0.55) * 0.5, pz + 1.35), Vector3(w + 0.16, fy + 0.25, 2.6))   # zócalo de listones
	var posts := int(w / 2.4) + 1
	var py := fy + 1.35
	for i in posts:
		var x := lerpf(-w * 0.5 + 0.15, w * 0.5 - 0.15, float(i) / (posts - 1))
		k.box(trim, Vector3(x, py, pz + 2.55), Vector3(0.16, 2.7, 0.16))
	k.box(trim, Vector3(0, fy + 2.62, pz + 2.55), Vector3(w + 0.2, 0.24, 0.2))
	for sx: float in [-1.0, 1.0]:
		var x0 := 0.85 * sx
		var x1 := (w * 0.5 - 0.15) * sx
		for ry: float in [fy + 0.12, fy + 0.9]:
			k.beam(trim, Vector3(x0, ry, pz + 2.55), Vector3(x1, ry, pz + 2.55), 0.07)
		var nb := int(absf(x1 - x0) / 0.14)
		for j in nb:
			k.box(trim, Vector3(lerpf(x0, x1, (j + 0.5) / nb), fy + 0.51, pz + 2.55), Vector3(0.04, 0.78, 0.04))
	for i in 3:
		var sy := fy - 0.2 * (i + 1)
		k.box(deck, Vector3(0, (sy - 0.4) * 0.5, pz + 2.85 + i * 0.3), Vector3(1.6, sy + 0.4, 0.3))
	k.xf = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3.ZERO)
	k.slope(roof, mat(PLANKS, Color(0.6, 0.58, 0.54)), Vector2(pz + 2.9, fy + 2.68), Vector2(pz - 0.05, fy + 3.25), w * 0.5 + 0.15, 0.12)
	k.xf = Transform3D.IDENTITY
	# Chimenea de ladrillo por fuera del hastial −x, más alta que la cumbrera.
	var brick := mat(BRICK, Color(0.5, 0.25, 0.18))
	var cx := -w * 0.5 - 0.4
	k.box(brick, Vector3(cx, (top - 1.0 - 0.6) * 0.5, 0), Vector3(0.8, top - 1.0 + 0.6, 1.3))
	k.box(brick, Vector3(cx + 0.05, (top - 1.0 + top + rise + 1.0) * 0.5, 0), Vector3(0.6, rise + 2.0, 0.7))
	k.box(conc, Vector3(cx + 0.05, top + rise + 1.05, 0), Vector3(0.72, 0.1, 0.82))
	# Ala trasera de una planta (cocina), con su propio tejado.
	if rng.randf() < 0.7:
		var ac := Vector3(w * 0.2, 0, -d * 0.5 - 2.1)
		var aw := 4.4
		var ad := 4.2
		k.box(conc, ac + Vector3(0, (fy - 0.8) * 0.5, 0), Vector3(aw + 0.1, fy + 0.8, ad + 0.1))
		k.box(siding, ac + Vector3(0, fy + 1.5, 0), Vector3(aw, 3.0, ad))
		k.xf = Transform3D(Basis.IDENTITY, ac)
		k.gable(roof, siding, aw, ad + 0.4, fy + 3.0, 1.7, 0.4)
		_eaves(k, trim, metal, aw, ad + 0.4, fy + 3.0, 1.7, 0.4)
		k.xf = Transform3D.IDENTITY
		for side in [1, 3]:
			_window(k, _on_wall(side, aw, ad, 0.0, y1, ac), 0.9, 1.2, trim, shutter)
		# Tanque de gas junto al ala.
		var tank := ac + Vector3(aw * 0.5 + 1.6, 0.7, 0)
		k.rod(mat(TRIM, Color(0.88, 0.88, 0.86)), tank + Vector3(0, 0, -0.75), tank + Vector3(0, 0, 0.75), 0.45, 18)
		for sz: float in [-0.45, 0.45]:
			k.box(conc, tank + Vector3(0, -0.5, sz), Vector3(0.6, 0.4, 0.15))
	var n := Node3D.new()
	n.add_child(k.build())
	return n


## Granero de techo holandés: tablas curtidas, chapa galvanizada, portones corredizos con su
## riel, puerta del pajar, ventanas pequeñas, cobertizo lateral y silo de hormigón con aros.
static func barn(rng: RandomNumberGenerator) -> Node3D:
	var k := Kit.new()
	var w := 12.0
	var d := 18.0
	var fy := 0.3
	var wh := 4.4
	var tone: Color = [Color(0.44, 0.2, 0.16), Color(0.47, 0.44, 0.4), Color(0.42, 0.34, 0.26)][rng.randi() % 3]
	var boards := mat(PLANKS, tone)
	var dark_boards := mat(PLANKS, tone.darkened(0.25))
	var frame := mat(PLANKS, tone.darkened(0.4))
	var inside := mat(PLANKS, Color(0.06, 0.05, 0.045))
	var roof := mat(METAL, Color(0.6, 0.61, 0.62))
	var steel := mat(METAL, Color(0.25, 0.25, 0.26))
	var conc := mat(CONCRETE, Color(0.6, 0.58, 0.55))
	k.box(conc, Vector3(0, (fy - 0.6) * 0.5, 0), Vector3(w + 0.1, fy + 0.6, d + 0.1))
	k.box(boards, Vector3(0, fy + wh * 0.5, 0), Vector3(w, wh, d))
	var top := fy + wh
	k.gambrel(roof, boards, w, d, top)
	for side in [0, 2]:
		var dw := 4.4
		var dh := 3.9
		var t := _on_wall(side, w, d, 0.0, fy)
		k.obox(inside, t * _t(0, dh * 0.5, 0.01), Vector3(dw, dh, 0.02))
		var slide := dw * 0.42 if side == 0 else 0.0
		for lx: float in [dw * 0.25, -dw * 0.25 - slide]:
			k.obox(dark_boards, t * _t(lx, dh * 0.5, 0.08), Vector3(dw * 0.5, dh, 0.06))
			for e: Vector4 in [Vector4(0, 0.07, dw * 0.5, 0.14), Vector4(0, dh - 0.07, dw * 0.5, 0.14), Vector4(0, dh * 0.5, dw * 0.5, 0.12)]:
				k.obox(frame, t * _t(lx + e.x, e.y, 0.12), Vector3(e.z, e.w, 0.04))
			for ex: float in [-1.0, 1.0]:
				k.obox(frame, t * _t(lx + ex * (dw * 0.25 - 0.07), dh * 0.5, 0.12), Vector3(0.14, dh, 0.04))
		k.obox(steel, t * _t(-dw * 0.4, dh + 0.12, 0.14), Vector3(dw * 2.0, 0.1, 0.06), true)
		k.obox(roof, t * _t(-dw * 0.4, dh + 0.3, 0.2), Vector3(dw * 2.1, 0.04, 0.36), true)
		# Puerta del pajar y viga para izar fardos.
		k.obox(dark_boards, t * _t(0, wh + 1.25, 0.05), Vector3(1.8, 1.7, 0.06))
		for e: Vector4 in [Vector4(0, wh + 0.36, 2.0, 0.12), Vector4(0, wh + 2.14, 2.0, 0.12)]:
			k.obox(frame, t * _t(e.x, e.y, 0.09), Vector3(e.z, e.w, 0.04))
		k.obox(frame, t * _t(0, wh + 3.3, 0.6), Vector3(0.22, 0.22, 1.3), true)
	for side in [1, 3]:
		for i in 5:
			_window(k, _on_wall(side, w, d, -d * 0.5 + d * (i + 0.5) / 5.0, fy + 2.7), 0.8, 0.7, frame, null, true)
	# Cobertizo lateral abierto con tejado de chapa.
	var lw := 4.2
	k.slope(roof, mat(PLANKS, Color(0.4, 0.34, 0.28)), Vector2(w * 0.5 + lw + 0.3, fy + 2.5), Vector2(w * 0.5 - 0.05, top - 0.25), d * 0.36, 0.1)
	for i in 4:
		var z := lerpf(-d * 0.33, d * 0.33, i / 3.0)
		k.box(frame, Vector3(w * 0.5 + lw, fy + 1.2, z), Vector3(0.2, 2.6, 0.2))
	k.box(frame, Vector3(w * 0.5 + lw, fy + 2.5, 0), Vector3(0.22, 0.22, d * 0.7))
	# Silo de hormigón: aros de acero, escalera y techo cónico de chapa.
	var sp := Vector3(-w * 0.5 - 3.3, 0, -d * 0.22)
	var sr := 2.6
	var sh := 15.5
	k.cylinder(mat(CONCRETE, Color(0.66, 0.64, 0.6)), sp + Vector3(0, -0.5, 0), sr, sh + 0.5, 36, true)
	for i in 13:
		k.cylinder(steel, sp + Vector3(0, 0.8 + i * 1.15, 0), sr + 0.03, 0.05, 36, false)
	k.cone(roof, sp + Vector3(0, sh, 0), sr + 0.25, 1.7, 36)
	k.obox(steel, _t(sp.x + sr + 0.12, sh * 0.5, sp.z), Vector3(0.12, sh, 0.55))
	var n := Node3D.new()
	n.add_child(k.build())
	return n


## Cabaña de troncos: esquinas entrelazadas, zócalo de piedra, techo de chapa, porche con
## pilares, chimenea de piedra y ventanas con marco.
static func cabin(rng: RandomNumberGenerator) -> Node3D:
	var k := Kit.new()
	var w := rng.randf_range(6.0, 7.5)
	var d := 5.6
	var fy := 0.45
	var wh := 2.7
	var logs := mat(LOGS, Color(0.47, 0.35, 0.24))
	var stone := mat(STONE, Color(0.52, 0.5, 0.47))
	var roof := mat(METAL, [Color(0.32, 0.34, 0.32), Color(0.44, 0.33, 0.25), Color(0.5, 0.51, 0.52)][rng.randi() % 3])
	var frame := mat(PLANKS, Color(0.34, 0.25, 0.17))
	k.box(stone, Vector3(0, (fy - 0.5) * 0.5, 0), Vector3(w + 0.2, fy + 0.5, d + 0.2))
	k.box(logs, Vector3(0, fy + wh * 0.5, 0), Vector3(w, wh, d))
	var rows := int(wh / 0.3)
	for r in rows:
		var y := fy + 0.15 + r * 0.3
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var c := Vector3(sx * w * 0.5, y, sz * d * 0.5)
				var o := 0.03 if r % 2 == 0 else -0.03
				k.rod(logs, c + Vector3(-sx * 0.1, o, 0), c + Vector3(sx * 0.28, o, 0), 0.15, 8)
				k.rod(logs, c + Vector3(0, -o, -sz * 0.1), c + Vector3(0, -o, sz * 0.28), 0.15, 8)
	var top := fy + wh
	k.xf = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	k.gable(roof, logs, d, w, top, 2.0, 0.55)
	_eaves(k, frame, frame, d, w, top, 2.0, 0.55, false)
	k.xf = Transform3D.IDENTITY
	_door(k, _on_wall(0, w, d, w * 0.15, fy), 0.95, 2.05, Color(0.3, 0.2, 0.13), frame)
	_window(k, _on_wall(0, w, d, -w * 0.25, fy + 1.4), 0.85, 0.95, frame)
	_window(k, _on_wall(1, w, d, 0.0, fy + 1.4), 0.85, 0.95, frame)
	_window(k, _on_wall(2, w, d, 0.0, fy + 1.4), 0.85, 0.95, frame)
	# Porche delantero.
	var deck := mat(PLANKS, Color(0.46, 0.38, 0.3))
	k.box(deck, Vector3(0, fy - 0.07, d * 0.5 + 0.95), Vector3(w, 0.14, 1.9))
	for sx: float in [-1.0, 1.0]:
		k.box(frame, Vector3(sx * (w * 0.5 - 0.2), fy + 1.05, d * 0.5 + 1.7), Vector3(0.18, 2.1, 0.18))
	k.box(frame, Vector3(0, fy + 2.1, d * 0.5 + 1.7), Vector3(w - 0.2, 0.2, 0.2))
	k.xf = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3.ZERO)
	k.slope(roof, deck, Vector2(d * 0.5 + 2.0, fy + 2.25), Vector2(d * 0.5 - 0.05, top - 0.35), w * 0.5, 0.1)
	k.xf = Transform3D.IDENTITY
	k.box(stone, Vector3(-w * 0.5 - 0.45, (top + 2.6 - 0.5) * 0.5, 0), Vector3(0.9, top + 2.6 + 0.5, 1.2))
	var n := Node3D.new()
	n.add_child(k.build())
	return n


## Galpón de maquinaria: estructura de pilares de acero, chapa en tres lados, frente abierto y
## piso de hormigón. Dentro guarda fardos de heno.
static func machine_shed(rng: RandomNumberGenerator) -> Node3D:
	var k := Kit.new()
	var w := 16.0
	var d := 10.0
	var h := 4.8
	var cl := mat(METAL, [Color(0.72, 0.72, 0.7), Color(0.42, 0.48, 0.42), Color(0.6, 0.53, 0.43)][rng.randi() % 3])
	var roof := mat(METAL, Color(0.62, 0.63, 0.64))
	var steel := mat(METAL, Color(0.3, 0.31, 0.32))
	k.box(mat(CONCRETE, Color(0.6, 0.59, 0.56)), Vector3(0, -0.2, 0), Vector3(w + 0.4, 0.5, d + 0.4))
	k.box(cl, Vector3(0, h * 0.5, -d * 0.5), Vector3(w, h, 0.08), 0.0, true)
	for sx: float in [-1.0, 1.0]:
		k.box(cl, Vector3(sx * w * 0.5, h * 0.5, 0), Vector3(0.08, h, d), 0.0, true)
	for i in 5:
		k.box(steel, Vector3(lerpf(-w * 0.5 + 0.1, w * 0.5 - 0.1, i / 4.0), h * 0.5, d * 0.5 - 0.1), Vector3(0.2, h, 0.2))
	k.box(steel, Vector3(0, h - 0.15, d * 0.5 - 0.1), Vector3(w, 0.3, 0.25), 0.0, true)
	k.xf = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	k.gable(roof, cl, d, w, h, 1.4, 0.4)
	_eaves(k, roof, roof, d, w, h, 1.4, 0.4, false)
	k.xf = Transform3D.IDENTITY
	var n := Node3D.new()
	n.add_child(k.build())
	for i in 6:
		var b := hay_bale()
		b.position += Vector3(w * 0.5 - 1.2 - (i % 3) * 1.3, (i / 3) * 1.45, -d * 0.5 + 1.2)
		n.add_child(b)
	return n


## Silos metálicos de grano: chapa ondulada, techo cónico con respiradero, escalera y sinfín.
static func grain_bins(rng: RandomNumberGenerator) -> Node3D:
	var k := Kit.new()
	var bin := mat(BIN, Color(0.76, 0.77, 0.78))
	var roof := mat(METAL, Color(0.72, 0.73, 0.74))
	var steel := mat(METAL, Color(0.34, 0.35, 0.36))
	var conc := mat(CONCRETE, Color(0.6, 0.59, 0.56))
	var count := rng.randi_range(2, 3)
	var tops: Array[Vector3] = []
	for i in count:
		var r := rng.randf_range(2.6, 3.4)
		var h := rng.randf_range(5.0, 6.5)
		var c := Vector3(i * 8.0 - (count - 1) * 4.0, 0, rng.randf_range(-1.0, 1.0))
		k.cylinder(conc, c + Vector3(0, -0.45, 0), r + 0.35, 0.7, 36, true)
		k.cylinder(bin, c + Vector3(0, 0.25, 0), r, h, 40, false)
		k.cone(roof, c + Vector3(0, 0.25 + h, 0), r + 0.18, r * 0.5, 40)
		k.cylinder(roof, c + Vector3(0, 0.15 + h + r * 0.5, 0), 0.45, 0.45, 12, true)
		for sx: float in [-0.22, 0.22]:
			k.box(steel, c + Vector3(sx, 0.25 + h * 0.5 + 0.4, r + 0.14), Vector3(0.05, h + 0.8, 0.05))
		for j in int(h / 0.4):
			k.box(steel, c + Vector3(0, 0.6 + j * 0.4, r + 0.14), Vector3(0.44, 0.03, 0.03))
		tops.append(c + Vector3(0, 0.25 + h + r * 0.4, 0))
	var first: Vector3 = tops[0]
	k.rod(steel, first + Vector3(-7.0, -first.y + 0.9, 3.0), first + Vector3(-0.3, 0, 0.1), 0.16, 10)
	k.rod(steel, first + Vector3(-6.6, -first.y, 2.8), first + Vector3(-6.6, -first.y + 1.0, 2.8), 0.06, 6)
	var n := Node3D.new()
	n.add_child(k.build())
	return n


## Molino de bombeo: torre de celosía galvanizada, rotor de aspas de chapa y cola.
static func farm_windmill(_rng: RandomNumberGenerator) -> Node3D:
	var k := Kit.new()
	var steel := mat(METAL, Color(0.6, 0.61, 0.62))
	var h := 11.0
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			k.beam(steel, Vector3(1.4 * sx, -0.3, 1.4 * sz), Vector3(0.25 * sx, h, 0.25 * sz), 0.09)
			k.box(mat(CONCRETE, Color(0.6, 0.59, 0.56)), Vector3(1.4 * sx, 0.0, 1.4 * sz), Vector3(0.5, 0.4, 0.5))
	for i in 5:
		var y := 1.5 + i * 2.0
		var r := lerpf(1.4, 0.25, (y + 0.3) / (h + 0.3))
		var c := [Vector3(-r, y, -r), Vector3(r, y, -r), Vector3(r, y, r), Vector3(-r, y, r)]
		for e in 4:
			k.beam(steel, c[e], c[(e + 1) % 4], 0.05)
	k.rod(steel, Vector3(0, 0.0, 0), Vector3(0, h, 0), 0.04, 6)
	k.box(steel, Vector3(0, h + 0.3, 0.3), Vector3(0.4, 0.4, 1.4))
	var vane := mat(METAL, Color(0.7, 0.7, 0.68))
	k.box(steel, Vector3(0, h + 0.35, 1.8), Vector3(0.06, 0.06, 2.2))
	k.box(vane, Vector3(0, h + 0.5, 3.0), Vector3(0.03, 1.0, 1.4))
	var n := Node3D.new()
	n.add_child(k.build())
	var rotor := Node3D.new()
	rotor.name = "Rotor"
	rotor.position = Vector3(0, h + 0.3, -0.5)
	rotor.add_child(_fan(vane, 18, 0.35, 2.0, 0.25))
	n.add_child(rotor)
	n.set_meta("spin", 2.2)
	return n


## Torre de jueces de madera: pilares, cruces de refuerzo, cabina con ventanas, techo de chapa
## y escalera con barandas.
static func judge_tower() -> Node3D:
	var k := Kit.new()
	var wood := mat(PLANKS, Color(0.5, 0.42, 0.33))
	var post := mat(PLANKS, Color(0.42, 0.35, 0.27))
	var roof := mat(METAL, Color(0.58, 0.59, 0.6))
	var h := 5.0
	var s := 1.7
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			k.box(post, Vector3(sx * s, h * 0.5, sz * s), Vector3(0.26, h + 0.4, 0.26))
			k.box(mat(CONCRETE, Color(0.6, 0.59, 0.56)), Vector3(sx * s, 0.0, sz * s), Vector3(0.5, 0.4, 0.5))
	for e in 4:
		var b := Basis(Vector3.UP, e * PI * 0.5)
		for lv in 2:
			var y0 := 0.4 + lv * 2.3
			k.beam(post, b * Vector3(-s, y0, s + 0.12), b * Vector3(s, y0 + 2.2, s + 0.12), 0.1)
	k.box(wood, Vector3(0, h, 0), Vector3(s * 2.0 + 0.6, 0.2, s * 2.0 + 0.6), 0.0, true)
	var cab := s + 0.25
	for side in 4:
		var t := _on_wall(side, cab * 2.0, cab * 2.0, 0.0, h + 0.55)
		k.obox(wood, t * _t(0, 0, -0.04), Vector3(cab * 2.0, 1.0, 0.08))
		k.obox(post, t * _t(0, 0.55, 0.0), Vector3(cab * 2.0 + 0.1, 0.1, 0.16))
		for x: float in [-cab, cab]:
			k.obox(post, t * _t(x, 0.9, -0.04), Vector3(0.14, 1.8, 0.14))
	k.gable(roof, wood, cab * 2.0, cab * 2.0, h + 2.35, 0.8, 0.45)
	# Escalera por el lado +z.
	var steps := 13
	for i in steps:
		var y := (i + 1) * h / (steps + 1)
		k.box(wood, Vector3(s + 0.6, y, s + 1.2 + (steps - i) * 0.26 - 0.3), Vector3(0.9, 0.06, 0.28), 0.0, true)
	for sx: float in [-0.48, 0.48]:
		k.beam(post, Vector3(s + 0.6 + sx, 0.0, s + 1.2 + steps * 0.26), Vector3(s + 0.6 + sx, h, s + 0.9), 0.1)
		k.beam(post, Vector3(s + 0.6 + sx, 0.9, s + 1.2 + steps * 0.26), Vector3(s + 0.6 + sx, h + 0.9, s + 0.9), 0.05)
	var n := Node3D.new()
	n.add_child(k.build())
	return n


## Rotor de molino de bombeo: aspas de chapa inclinadas alrededor de dos aros.
static func _fan(m: ShaderMaterial, count: int, r0: float, r1: float, w: float) -> MeshInstance3D:
	var k := Kit.new()
	for i in count:
		var ang := TAU * i / count
		var d := Vector3(cos(ang), sin(ang), 0)
		var t := Vector3(-sin(ang), cos(ang), 0)
		var tilt := Vector3(0, 0, 0.12)
		var a := d * r0 - t * w * 0.3
		var b := d * r1 - t * w * 0.5
		var c := d * r1 + t * w * 0.5 + tilt
		var e := d * r0 + t * w * 0.3 + tilt
		k.quad(m, a, b, c, e)
		k.quad(m, e, c, b, a)
	for r: float in [r0, r1 * 0.75]:
		for i in 24:
			var a0 := TAU * i / 24.0
			var a1 := TAU * (i + 1) / 24.0
			k.beam(m, Vector3(cos(a0), sin(a0), 0.05) * r, Vector3(cos(a1), sin(a1), 0.05) * r, 0.04)
	return k.build()


## Fardo redondo de heno tumbado (con la espiral de paja en las caras).
static func hay_bale() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.72
	cyl.bottom_radius = 0.72
	cyl.height = 1.2
	cyl.radial_segments = 20
	mi.mesh = cyl
	mi.material_override = mat(STRAW, Color(0.72, 0.62, 0.38))
	mi.rotation.z = PI * 0.5
	mi.position.y = 0.7
	return mi


## Detalles de granja: corral de madera, fardos de heno (algunos envueltos en plástico) y bebedero.
static func farm_props(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var k := Kit.new()
	var wood := mat(PLANKS, Color(0.46, 0.42, 0.36))
	var w := 16.0; var d := 12.0
	var corners := [Vector3(-w * 0.5, 0, -d * 0.5), Vector3(w * 0.5, 0, -d * 0.5), Vector3(w * 0.5, 0, d * 0.5), Vector3(-w * 0.5, 0, d * 0.5)]
	for s in 4:
		var a: Vector3 = corners[s]
		var b: Vector3 = corners[(s + 1) % 4]
		var count := int(a.distance_to(b) / 2.4)
		for i in count + 1:
			var p := a.lerp(b, float(i) / count)
			if s == 0 and i == count / 2:
				continue   # hueco del portón
			k.box(wood, p + Vector3(0, 0.55, 0), Vector3(0.13, 1.5, 0.13), rng.randf_range(-0.1, 0.1))
		for hy: float in [0.45, 0.85, 1.2]:
			k.beam(wood, a + Vector3(0, hy, 0), b + Vector3(0, hy, 0), 0.07)
	k.box(mat(METAL, Color(0.6, 0.62, 0.6)), Vector3(3.0, 0.35, 3.0), Vector3(2.4, 0.6, 0.7))
	k.box(mat(GLASS, Color.BLACK), Vector3(3.0, 0.62, 3.0), Vector3(2.3, 0.02, 0.6))
	n.add_child(k.build())
	var wrap := mat(TRIM, Color(0.9, 0.9, 0.88))
	for i in rng.randi_range(4, 7):
		var b := hay_bale()
		if i >= 4:
			b.material_override = wrap
		b.position += Vector3(-w * 0.5 - 2.5 - (i % 3) * 1.4, 0, -3.0 + (i / 3) * 1.6) + Vector3(rng.randf_range(-0.2, 0.2), 0, 0)
		b.rotation.y = rng.randf_range(-0.2, 0.2)
		n.add_child(b)
	return n


## Pila de leña cortada junto a una cabaña.
static func woodpile(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var log_mesh := CylinderMesh.new()
	for kv: Array in [["top_radius", 0.09], ["bottom_radius", 0.09], ["height", 0.5], ["radial_segments", 7]]:
		log_mesh.set(kv[0], kv[1])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = log_mesh
	var xfs: Array[Transform3D] = []
	for row in 5:
		for i in 12 - row:
			var p := Vector3((i - (12 - row) * 0.5) * 0.19 + row * 0.095, 0.09 + row * 0.16, rng.randf_range(-0.04, 0.04))
			xfs.append(Transform3D(Basis(Vector3.RIGHT, PI * 0.5).rotated(Vector3.UP, rng.randf_range(-0.05, 0.05)), p))
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat(LOGS, Color(0.55, 0.42, 0.28))
	n.add_child(mmi)
	return n
