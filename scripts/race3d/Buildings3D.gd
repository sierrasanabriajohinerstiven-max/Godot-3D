class_name Buildings3D
extends RefCounted
## Construcciones rurales procedurales: casa de campo, establo, cabaña de troncos, molino de
## granja (rotor de chapa) y molino de piedra con aspas. Cada una es un Node3D con una malla de
## varias superficies (una por material) y, en los molinos, la parte que gira.

enum { PLANKS, METAL, LOGS, PLASTER, STONE, GLASS, TRIM, TILES, STRAW }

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


## Juntador de piezas: una SurfaceTool por material.
class Kit:
	var tools: Dictionary = {}

	func st(m: ShaderMaterial) -> SurfaceTool:
		if not tools.has(m):
			var s := SurfaceTool.new()
			s.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[m] = s
		return tools[m]

	func quad(m: ShaderMaterial, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		var s := st(m)
		var nrm := (b - a).cross(d - a).normalized()
		var uv := func(p: Vector3) -> Vector2: return Vector2(p.x + p.z, p.y)
		for p: Vector3 in [a, b, c, a, c, d]:
			s.set_normal(nrm)
			s.set_uv(uv.call(p))
			s.add_vertex(p)

	func tri(m: ShaderMaterial, a: Vector3, b: Vector3, c: Vector3) -> void:
		var s := st(m)
		var nrm := (b - a).cross(c - a).normalized()
		for p: Vector3 in [a, b, c]:
			s.set_normal(nrm)
			s.set_uv(Vector2(p.x + p.z, p.y))
			s.add_vertex(p)

	## Caja alineada (centro, tamaño), opcionalmente girada sobre Y.
	func box(m: ShaderMaterial, c: Vector3, sz: Vector3, yaw: float = 0.0) -> void:
		var h := sz * 0.5
		var b := Basis(Vector3.UP, yaw)
		var p := func(x: float, y: float, z: float) -> Vector3: return c + b * Vector3(x * h.x, y * h.y, z * h.z)
		quad(m, p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(-1, 1, 1))
		quad(m, p.call(1, -1, -1), p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(1, 1, -1))
		quad(m, p.call(1, -1, 1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(1, 1, 1))
		quad(m, p.call(-1, -1, -1), p.call(-1, -1, 1), p.call(-1, 1, 1), p.call(-1, 1, -1))
		quad(m, p.call(-1, 1, 1), p.call(1, 1, 1), p.call(1, 1, -1), p.call(-1, 1, -1))

	## Tejado a dos aguas sobre un rectángulo w (x) × d (z) a la altura y, con alero.
	func gable(roof: ShaderMaterial, wall: ShaderMaterial, w: float, d: float, y: float, rise: float, over: float = 0.4) -> void:
		var hw := w * 0.5 + over
		var hd := d * 0.5 + over
		var top := y + rise
		quad(roof, Vector3(-hw, y - over * rise / (w * 0.5), hd), Vector3(0, top, hd), Vector3(0, top, -hd), Vector3(-hw, y - over * rise / (w * 0.5), -hd))
		quad(roof, Vector3(0, top, hd), Vector3(hw, y - over * rise / (w * 0.5), hd), Vector3(hw, y - over * rise / (w * 0.5), -hd), Vector3(0, top, -hd))
		# Grosor: cara de abajo (se ve el alero desde el suelo) y cantos.
		var ey := y - over * rise / (w * 0.5)
		var t := 0.14
		var under := Buildings3D.mat(Buildings3D.PLANKS, Color(0.42, 0.34, 0.26))
		quad(under, Vector3(-hw, ey - t, -hd), Vector3(0, top - t, -hd), Vector3(0, top - t, hd), Vector3(-hw, ey - t, hd))
		quad(under, Vector3(0, top - t, -hd), Vector3(hw, ey - t, -hd), Vector3(hw, ey - t, hd), Vector3(0, top - t, hd))
		for sx: float in [-1.0, 1.0]:
			if sx > 0:
				quad(under, Vector3(hw, ey - t, hd), Vector3(hw, ey - t, -hd), Vector3(hw, ey, -hd), Vector3(hw, ey, hd))
			else:
				quad(under, Vector3(-hw, ey - t, -hd), Vector3(-hw, ey - t, hd), Vector3(-hw, ey, hd), Vector3(-hw, ey, -hd))
		for sz: float in [-1.0, 1.0]:
			var z := hd * sz
			var pts := [Vector3(-hw, ey - t, z), Vector3(0, top - t, z), Vector3(hw, ey - t, z), Vector3(hw, ey, z), Vector3(0, top, z), Vector3(-hw, ey, z)]
			if sz > 0:
				quad(under, pts[0], pts[1], pts[4], pts[5])
				quad(under, pts[1], pts[2], pts[3], pts[4])
			else:
				quad(under, pts[5], pts[4], pts[1], pts[0])
				quad(under, pts[4], pts[3], pts[2], pts[1])
		# Hastiales (triángulos de pared).
		tri(wall, Vector3(-w * 0.5, y, d * 0.5), Vector3(w * 0.5, y, d * 0.5), Vector3(0, top, d * 0.5))
		tri(wall, Vector3(w * 0.5, y, -d * 0.5), Vector3(-w * 0.5, y, -d * 0.5), Vector3(0, top, -d * 0.5))

	## Ventana con marco y vidrio en la cara +z (o −z) de un muro.
	func window(c: Vector3, w: float, h: float, face: float) -> void:
		var trim := Buildings3D.mat(Buildings3D.TRIM, Color(0.88, 0.86, 0.8))
		box(trim, c, Vector3(w + 0.16, h + 0.16, 0.08))
		box(Buildings3D.mat(Buildings3D.GLASS, Color.BLACK), c + Vector3(0, 0, 0.03 * face), Vector3(w, h, 0.06))
		box(trim, c + Vector3(0, 0, 0.05 * face), Vector3(0.05, h, 0.04))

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


## Casa de campo: zócalo de piedra, revoque claro, tejas, chimenea, porche y ventanas.
static func farmhouse(rng: RandomNumberGenerator) -> Node3D:
	var k := Kit.new()
	var w := 8.0
	var d := 6.0
	var wall := mat(PLASTER, [Color(0.86, 0.82, 0.74), Color(0.8, 0.74, 0.62), Color(0.9, 0.88, 0.84)][rng.randi() % 3])
	var stone := mat(STONE, Color(0.55, 0.52, 0.48))
	var roof := mat(TILES, [Color(0.52, 0.24, 0.16), Color(0.3, 0.3, 0.32)][rng.randi() % 2])
	k.box(stone, Vector3(0, -0.3, 0), Vector3(w + 0.2, 1.4, d + 0.2))
	k.box(wall, Vector3(0, 2.0, 0), Vector3(w, 3.2, d))
	k.gable(roof, wall, w, d, 3.6, 2.4, 0.5)
	k.box(stone, Vector3(2.4, 5.2, -1.0), Vector3(0.7, 2.6, 0.7))
	for face: float in [1.0, -1.0]:
		for x: float in [-2.6, 2.6]:
			k.window(Vector3(x, 2.1, (d * 0.5 + 0.02) * face), 1.0, 1.2, face)
	var door := mat(PLANKS, Color(0.42, 0.26, 0.16))
	k.box(door, Vector3(0, 1.4, d * 0.5 + 0.03), Vector3(1.1, 2.2, 0.08))
	# Porche: tarima, postes y tejadillo.
	var wood := mat(PLANKS, Color(0.5, 0.4, 0.3))
	k.box(wood, Vector3(0, 0.45, d * 0.5 + 1.2), Vector3(5.0, 0.15, 2.4))
	for x: float in [-2.3, 2.3]:
		k.box(wood, Vector3(x, 1.9, d * 0.5 + 2.25), Vector3(0.15, 2.8, 0.15))
	k.quad(roof, Vector3(-2.7, 3.2, d * 0.5 + 2.6), Vector3(2.7, 3.2, d * 0.5 + 2.6), Vector3(2.7, 3.7, d * 0.5), Vector3(-2.7, 3.7, d * 0.5))
	var n := Node3D.new()
	n.add_child(k.build())
	return n


## Establo/granero: tablas rojas curtidas, tejado de chapa, portón con cruces en X, ventanas del altillo, silo.
static func barn(rng: RandomNumberGenerator) -> Node3D:
	var k := Kit.new()
	var w := 10.0
	var d := 14.0
	var wall := mat(PLANKS, [Color(0.55, 0.18, 0.12), Color(0.5, 0.42, 0.32), Color(0.45, 0.2, 0.14)][rng.randi() % 3])
	var trim := mat(TRIM, Color(0.86, 0.84, 0.78))
	var roof := mat(METAL, Color(0.55, 0.56, 0.58))
	k.box(mat(STONE, Color(0.5, 0.48, 0.45)), Vector3(0, -0.4, 0), Vector3(w + 0.2, 1.2, d + 0.2))
	k.box(wall, Vector3(0, 2.6, 0), Vector3(w, 5.0, d))
	k.gable(roof, wall, w, d, 5.1, 3.6, 0.6)
	for face: float in [1.0, -1.0]:
		var z := (d * 0.5 + 0.04) * face
		k.box(wall, Vector3(0, 1.9, z), Vector3(3.6, 3.6, 0.1))
		k.box(trim, Vector3(0, 3.75, z + 0.04 * face), Vector3(3.8, 0.18, 0.06))
		for x: float in [-1.85, 0.0, 1.85]:
			k.box(trim, Vector3(x, 1.9, z + 0.04 * face), Vector3(0.16, 3.6, 0.06))
		for sx: float in [-0.92, 0.92]:
			_rot_box(k, trim, Basis(Vector3.BACK, 0.75 * signf(sx)), Basis(Vector3.BACK, 0.75 * signf(sx)).inverse() * Vector3(sx, 1.9, z + 0.05 * face), Vector3(0.14, 4.6, 0.05))
		k.window(Vector3(0, 6.3, z), 1.2, 1.2, face)
	for side: float in [-1.0, 1.0]:
		for zz: float in [-4.0, 0.0, 4.0]:
			var c := Vector3((w * 0.5 + 0.02) * side, 3.0, zz)
			k.box(trim, c, Vector3(0.08, 1.0, 1.0))
			k.box(mat(GLASS, Color.BLACK), c + Vector3(0.03 * side, 0, 0), Vector3(0.06, 0.8, 0.8))
	var n := Node3D.new()
	n.add_child(k.build())
	# Silo de chapa al lado.
	var silo := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 2.0
	cyl.bottom_radius = 2.0
	cyl.height = 11.0
	cyl.radial_segments = 24
	silo.mesh = cyl
	silo.material_override = mat(METAL, Color(0.7, 0.71, 0.72))
	silo.position = Vector3(w * 0.5 + 2.8, 5.0, -d * 0.25)
	n.add_child(silo)
	var dome := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 2.05
	sph.height = 2.0
	sph.is_hemisphere = true
	dome.mesh = sph
	dome.material_override = silo.material_override
	dome.position = silo.position + Vector3(0, 5.5, 0)
	n.add_child(dome)
	return n


## Cabaña de troncos con chimenea de piedra y tejado de tablas.
static func cabin(rng: RandomNumberGenerator) -> Node3D:
	var k := Kit.new()
	var w := 5.0 + rng.randf() * 1.5
	var d := 4.5
	var logs := mat(LOGS, Color(0.5, 0.36, 0.22))
	k.box(mat(STONE, Color(0.5, 0.48, 0.45)), Vector3(0, -0.4, 0), Vector3(w + 0.3, 1.0, d + 0.3))
	k.box(logs, Vector3(0, 1.4, 0), Vector3(w, 2.6, d))
	k.gable(mat(PLANKS, Color(0.36, 0.3, 0.24)), logs, w, d, 2.7, 1.8, 0.5)
	k.box(mat(STONE, Color(0.55, 0.52, 0.48)), Vector3(-w * 0.5 - 0.35, 2.2, 0), Vector3(0.8, 4.6, 1.1))
	k.box(mat(PLANKS, Color(0.38, 0.24, 0.14)), Vector3(0.8, 1.2, d * 0.5 + 0.03), Vector3(0.9, 2.0, 0.08))
	k.window(Vector3(-1.0, 1.6, d * 0.5 + 0.02), 0.8, 0.8, 1.0)
	var n := Node3D.new()
	n.add_child(k.build())
	return n


## Molino de granja: torre de celosía metálica, rotor de aspas de chapa y veleta.
static func farm_windmill(_rng: RandomNumberGenerator) -> Node3D:
	var k := Kit.new()
	var steel := mat(METAL, Color(0.62, 0.63, 0.64))
	var h := 11.0
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var a := Vector3(1.4 * sx, 0, 1.4 * sz)
			var b := Vector3(0.25 * sx, h, 0.25 * sz)
			_beam(k, steel, a, b, 0.09)
	for i in 5:
		var y := 1.5 + i * 2.0
		var r := lerpf(1.4, 0.25, y / h)
		for e in [[Vector3(-r, y, -r), Vector3(r, y, -r)], [Vector3(r, y, -r), Vector3(r, y, r)], [Vector3(r, y, r), Vector3(-r, y, r)], [Vector3(-r, y, r), Vector3(-r, y, -r)]]:
			_beam(k, steel, e[0], e[1], 0.05)
	k.box(steel, Vector3(0, h + 0.3, 0.3), Vector3(0.4, 0.4, 1.4))
	var vane := mat(METAL, Color(0.75, 0.74, 0.7))
	k.box(steel, Vector3(0, h + 0.35, 1.8), Vector3(0.06, 0.06, 2.2))
	k.box(vane, Vector3(0, h + 0.5, 3.0), Vector3(0.03, 1.0, 1.4))
	var n := Node3D.new()
	n.add_child(k.build())
	var rotor := Node3D.new()
	rotor.name = "Rotor"
	rotor.position = Vector3(0, h + 0.3, -0.5)
	var rmi := _fan(vane, 18, 0.35, 2.0, 0.25)
	rotor.add_child(rmi)
	n.add_child(rotor)
	n.set_meta("spin", 2.2)
	return n


## Molino de piedra (torre troncocónica) con cuatro aspas de celosía y tela.
static func stone_windmill(_rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var tower := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 2.2
	cyl.bottom_radius = 3.2
	cyl.height = 11.0
	cyl.radial_segments = 20
	tower.mesh = cyl
	tower.material_override = mat(STONE, Color(0.68, 0.64, 0.58))
	tower.position.y = 5.0
	n.add_child(tower)
	var cap := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.1
	cone.bottom_radius = 2.6
	cone.height = 2.6
	cone.radial_segments = 20
	cap.mesh = cone
	cap.material_override = mat(PLANKS, Color(0.4, 0.3, 0.22))
	cap.position.y = 11.8
	n.add_child(cap)
	var k := Kit.new()
	k.box(mat(PLANKS, Color(0.38, 0.24, 0.14)), Vector3(0, 1.1, 3.05), Vector3(1.0, 2.0, 0.3))
	k.window(Vector3(0, 6.0, 2.62), 0.6, 0.9, 1.0)
	n.add_child(k.build())
	var rotor := Node3D.new()
	rotor.name = "Rotor"
	rotor.position = Vector3(0, 10.4, 2.7)
	var sk := Kit.new()
	var wood := mat(PLANKS, Color(0.46, 0.36, 0.26))
	var cloth := mat(PLASTER, Color(0.85, 0.82, 0.74))
	for i in 4:
		var b := Basis(Vector3.BACK, TAU * i / 4.0)
		sk.box(wood, b * Vector3(0, 4.5, 0), Vector3(0.25, 9.0, 0.2), 0.0)
		for j in 8:
			var y := 1.5 + j * 1.0
			_rot_box(sk, wood, b, Vector3(0.65, y, 0.05), Vector3(1.3, 0.06, 0.05))
		_rot_box(sk, cloth, b, Vector3(0.75, 5.2, 0.08), Vector3(1.2, 7.2, 0.02))
		_rot_box(sk, wood, b, Vector3(1.35, 5.2, 0.05), Vector3(0.08, 7.4, 0.06))
	sk.box(wood, Vector3.ZERO, Vector3(0.6, 0.6, 0.8))
	rotor.add_child(sk.build())
	n.add_child(rotor)
	n.set_meta("spin", 0.6)
	return n


static func _rot_box(k: Kit, m: ShaderMaterial, b: Basis, c: Vector3, sz: Vector3) -> void:
	var h := sz * 0.5
	var p := func(x: float, y: float, z: float) -> Vector3: return b * (c + Vector3(x * h.x, y * h.y, z * h.z))
	k.quad(m, p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(-1, 1, 1))
	k.quad(m, p.call(1, -1, -1), p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(1, 1, -1))
	k.quad(m, p.call(1, -1, 1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(1, 1, 1))
	k.quad(m, p.call(-1, -1, -1), p.call(-1, -1, 1), p.call(-1, 1, 1), p.call(-1, 1, -1))


## Viga recta de sección cuadrada entre dos puntos.
static func _beam(k: Kit, m: ShaderMaterial, a: Vector3, b: Vector3, t: float) -> void:
	var z := (b - a).normalized()
	var x := (Vector3.UP if absf(z.y) < 0.9 else Vector3.RIGHT).cross(z).normalized()
	var y := z.cross(x)
	var bs := Basis(x, y, z)
	var len := a.distance_to(b)
	var c := (a + b) * 0.5
	var h := Vector3(t, t, len) * 0.5
	var p := func(i: float, j: float, l: float) -> Vector3: return c + bs * Vector3(i * h.x, j * h.y, l * h.z)
	k.quad(m, p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, -1, 1), p.call(-1, -1, 1))
	k.quad(m, p.call(1, 1, -1), p.call(-1, 1, -1), p.call(-1, 1, 1), p.call(1, 1, 1))
	k.quad(m, p.call(1, -1, -1), p.call(1, 1, -1), p.call(1, 1, 1), p.call(1, -1, 1))
	k.quad(m, p.call(-1, 1, -1), p.call(-1, -1, -1), p.call(-1, -1, 1), p.call(-1, 1, 1))


## Rotor de molino de granja: aspas de chapa inclinadas alrededor de un aro.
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
			_beam(k, m, Vector3(cos(a0), sin(a0), 0.05) * r, Vector3(cos(a1), sin(a1), 0.05) * r, 0.04)
	return k.build()


## Paca redonda de heno (rollo) tumbada, con la espiral de paja en las caras.
static func hay_bale() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.75
	cyl.bottom_radius = 0.75
	cyl.height = 1.2
	cyl.radial_segments = 20
	mi.mesh = cyl
	mi.material_override = mat(STRAW, Color(0.78, 0.66, 0.38))
	mi.rotation.z = PI * 0.5
	mi.position.y = 0.72
	return mi


## Detalles de granja alrededor de un establo: corral de madera, rollos de heno y bebedero.
static func farm_props(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var k := Kit.new()
	var wood := mat(PLANKS, Color(0.5, 0.44, 0.36))
	# Corral: rectángulo de 16 × 12 m con postes cada 2 m y dos tablas.
	var w := 16.0
	var d := 12.0
	var corners := [Vector3(-w * 0.5, 0, -d * 0.5), Vector3(w * 0.5, 0, -d * 0.5), Vector3(w * 0.5, 0, d * 0.5), Vector3(-w * 0.5, 0, d * 0.5)]
	for s in 4:
		var a: Vector3 = corners[s]
		var b: Vector3 = corners[(s + 1) % 4]
		var count := int(a.distance_to(b) / 2.0)
		for i in count + 1:
			var p := a.lerp(b, float(i) / count)
			if s == 0 and i == count / 2:
				continue   # hueco de la puerta
			k.box(wood, p + Vector3(0, 0.6, 0), Vector3(0.12, 1.5, 0.12), rng.randf_range(-0.1, 0.1))
		for h: float in [0.55, 1.05]:
			_beam(k, wood, a + Vector3(0, h, 0), b + Vector3(0, h, 0), 0.08)
	# Bebedero de chapa.
	k.box(mat(METAL, Color(0.6, 0.62, 0.6)), Vector3(3.0, 0.35, 3.0), Vector3(2.4, 0.6, 0.7))
	k.box(mat(GLASS, Color.BLACK), Vector3(3.0, 0.62, 3.0), Vector3(2.3, 0.02, 0.6))
	n.add_child(k.build())
	for i in rng.randi_range(3, 6):
		var b := hay_bale()
		b.position += Vector3(-w * 0.5 - 2.5 - (i % 3) * 1.4, 0, -3.0 + (i / 3) * 1.6) + Vector3(rng.randf_range(-0.2, 0.2), 0, 0)
		b.rotation.y = rng.randf_range(-0.2, 0.2)
		n.add_child(b)
	return n


## Pila de leña cortada junto a una cabaña.
static func woodpile(rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var log_mesh := CylinderMesh.new()
	log_mesh.top_radius = 0.09
	log_mesh.bottom_radius = 0.09
	log_mesh.height = 0.5
	log_mesh.radial_segments = 7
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
