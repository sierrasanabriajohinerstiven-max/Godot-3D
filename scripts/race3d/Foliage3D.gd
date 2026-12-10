class_name Foliage3D
extends RefCounted
## Vegetación realista generada por código (sin archivos externos): texturas de hojas, ramas de
## pino y pasto dibujadas en imágenes, y mallas de árbol hechas de tronco + tarjetas con
## transparencia recortada. Las normales de las hojas apuntan hacia afuera de la copa para que
## la luz la modele como un volumen (técnica estándar de follaje en tiempo real).

static var _cache: Dictionary = {}


static func _tex(key: String, maker: Callable) -> Texture2D:
	if not _cache.has(key):
		var img: Image = maker.call()
		img.generate_mipmaps()
		_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]


## Dibuja una hoja (elipse puntiaguda con nervio) en la imagen.
static func _leaf(img: Image, c: Vector2, ang: float, l: float, w: float, col: Color) -> void:
	var dir := Vector2(cos(ang), sin(ang))
	var nrm := Vector2(-dir.y, dir.x)
	var r := int(l) + 2
	var sz := img.get_size()
	for y in range(int(c.y) - r, int(c.y) + r):
		for x in range(int(c.x) - r, int(c.x) + r):
			if x < 0 or y < 0 or x >= sz.x or y >= sz.y:
				continue
			var p := Vector2(x, y) - c
			var u := p.dot(dir) / l          # -1..1 a lo largo
			var v := p.dot(nrm) / w
			var half := sqrt(maxf(0.0, 1.0 - u * u)) * (1.0 - 0.35 * maxf(u, 0.0))
			if absf(v) > half or absf(u) > 1.0:
				continue
			var shade := 0.82 + 0.25 * (1.0 - absf(v) / maxf(half, 0.01)) - 0.12 * u
			var k := col * shade
			if absf(v) < 0.08 * half + 0.04:
				k = k.lightened(0.12)       # nervio central
			k.a = 1.0
			img.set_pixel(x, y, k)


static func leaf_texture() -> Texture2D:
	return _tex("leaf", func() -> Image:
		var img := Image.create(512, 512, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.18, 0.27, 0.1, 0.0))   # color de fondo para el filtrado de bordes
		var rng := RandomNumberGenerator.new()
		rng.seed = 4
		# Racimo: ramitas desde el centro inferior con hojas alternas.
		for b in 9:
			var a0 := -PI * 0.5 + rng.randf_range(-1.1, 1.1)
			var p := Vector2(256, 470)
			var dir := Vector2(cos(a0), sin(a0))
			for s in 14:
				p += dir * rng.randf_range(16.0, 26.0)
				dir = dir.rotated(rng.randf_range(-0.2, 0.2))
				if p.x < 30 or p.x > 482 or p.y < 30 or p.y > 482:
					break
				for side: float in [-1.0, 1.0]:
					var la: float = dir.angle() + side * rng.randf_range(0.5, 1.1)
					var col := Color(0.2, 0.33, 0.1).lerp(Color(0.38, 0.47, 0.16), rng.randf())
					_leaf(img, p + Vector2(cos(la), sin(la)) * 12.0, la, rng.randf_range(14.0, 22.0), rng.randf_range(6.0, 9.0), col)
		return img)


static func needle_texture() -> Texture2D:
	return _tex("needle", func() -> Image:
		var img := Image.create(256, 512, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.1, 0.18, 0.1, 0.0))
		var rng := RandomNumberGenerator.new()
		rng.seed = 8
		# Rama de pino vista desde arriba: eje central (de abajo arriba) con ramillas y agujas.
		for y in range(500, 10, -2):
			var t := 1.0 - y / 512.0
			var half_w := 118.0 * sin(clampf(t * 1.15, 0.0, 1.0) * PI) + 6.0
			for side: float in [-1.0, 1.0]:
				var len_n := half_w * rng.randf_range(0.6, 1.0)
				var col := Color(0.09, 0.2, 0.1).lerp(Color(0.2, 0.33, 0.15), rng.randf())
				for k in int(len_n):
					var x: float = 128.0 + float(side) * k
					var yy := y - int(k * 0.45)
					if yy >= 0 and x >= 0 and x < 256:
						img.set_pixel(int(x), yy, Color(col.r, col.g, col.b, 1.0))
						if yy + 2 < 512:
							img.set_pixel(int(x), yy + 2, Color(col.r * 0.7, col.g * 0.7, col.b * 0.7, 1.0))
						if yy + 1 < 512:
							img.set_pixel(int(x), yy + 1, Color(col.r * 0.8, col.g * 0.8, col.b * 0.8, 1.0))
		for y in 512:
			for x in range(125, 131):
				img.set_pixel(x, y, Color(0.25, 0.18, 0.12, 1.0))
		return img)


static func grass_texture() -> Texture2D:
	return _tex("grass", func() -> Image:
		# Mata de pasto: muchas briznas finas que nacen juntas y se abren en abanico, raíz
		# oscura (sombra dentro de la mata) y algunas puntas secas o espigadas.
		var n := 512
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.22, 0.3, 0.1, 0.0))
		var rng := RandomNumberGenerator.new()
		rng.seed = 2
		for b in 190:
			var x0 := n * 0.5 + rng.randfn(0.0, 1.0) * n * 0.1
			var tall := rng.randf()
			var h := lerpf(n * 0.25, n * 0.98, pow(tall, 0.7)) * (1.0 - absf(x0 - n * 0.5) / n)
			var lean := (x0 - n * 0.5) * rng.randf_range(1.0, 3.2) + rng.randf_range(-40.0, 40.0)
			var w := rng.randf_range(2.5, 5.0)
			var green := Color(0.2, 0.33, 0.09).lerp(Color(0.38, 0.47, 0.16), rng.randf())
			var dry := rng.randf() < 0.22
			var tip := Color(0.62, 0.56, 0.3) if dry else green.lightened(0.25)
			for i in int(h):
				var t := i / h
				var x := x0 + lean * t * t
				var ww := w * (1.0 - t * 0.92)
				var k := green.lerp(tip, smoothstep(0.45, 1.0, t)) * lerpf(0.42, 1.08, sqrt(t))
				k.a = 1.0
				var py := n - 1 - i
				for dx in range(int(-ww), int(ww) + 1):
					var px := int(x) + dx
					if px >= 0 and px < n and py >= 0:
						var edge := 1.0 - absf(dx) / maxf(ww, 1.0) * 0.25   # nervio central más claro
						img.set_pixel(px, py, Color(k.r * edge, k.g * edge, k.b * edge, 1.0))
		return img)


static func foliage_material(tex: Texture2D, translucency: float = 0.35) -> ShaderMaterial:
	var key := "mat_%d_%.2f" % [tex.get_instance_id(), translucency]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/foliage.gdshader")
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("translucency", translucency)
	_cache[key] = m
	return m


static func bark_material() -> StandardMaterial3D:
	if not _cache.has("bark"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.3, 0.24, 0.19)
		m.roughness = 0.95
		var n := Circuit3D.normal_tex(0.05, 31, 256, 12.0)
		(n.noise as FastNoiseLite).frequency = 0.08
		m.normal_enabled = true
		m.normal_texture = n
		m.uv1_scale = Vector3(1.0, 3.0, 1.0)
		_cache["bark"] = m
	return _cache["bark"]


## Tronco cónico con ramas principales (para que la copa no parezca flotar).
static func _trunk(st: SurfaceTool, base: Vector3, top: Vector3, r0: float, r1: float, seg: int = 7) -> void:
	var axis := (top - base).normalized()
	var side := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
	var side2 := axis.cross(side)
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var d0 := side * cos(a0) + side2 * sin(a0)
		var d1 := side * cos(a1) + side2 * sin(a1)
		var v := [base + d0 * r0, base + d1 * r0, top + d1 * r1, top + d0 * r1]
		var n := [d0, d1, d1, d0]
		var uv := [Vector2(float(i) / seg, 0), Vector2(float(i + 1) / seg, 0), Vector2(float(i + 1) / seg, 1), Vector2(float(i) / seg, 1)]
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_normal(n[k])
			st.set_uv(uv[k])
			st.add_vertex(v[k])


## Tarjeta de follaje: un cuadrado orientado, normales "esféricas" desde el centro de la copa.
static func _card(st: SurfaceTool, c: Vector3, right: Vector3, up: Vector3, crown_c: Vector3, crown_r: Vector3, tone: float = 1.0) -> void:
	# Oclusión de la copa: los racimos del interior y de abajo reciben menos luz del cielo.
	var depth := clampf(((c - crown_c) / crown_r).length(), 0.0, 1.0)
	var low := clampf(0.5 - (c.y - crown_c.y) / crown_r.y * 0.5, 0.0, 1.0)
	var shade := (0.55 + 0.45 * depth) * (1.0 - 0.25 * low) * tone
	var vc := Color(shade, shade * lerpf(0.98, 1.03, tone - 0.9), shade * 0.97)
	var v := [c - right - up, c + right - up, c + right + up, c - right + up]
	var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	for k in [0, 1, 2, 0, 2, 3]:
		var p: Vector3 = v[k]
		var n := ((p - crown_c) / crown_r).normalized()
		n = (n + Vector3.UP * 0.35).normalized()
		st.set_normal(n)
		st.set_color(vc)
		st.set_uv(uv[k])
		st.add_vertex(p)


## Árbol de hoja ancha: tronco, 4-5 ramas y una copa irregular de ~44 racimos.
static func broadleaf_mesh(seed_v: int, detailed: bool = true) -> ArrayMesh:
	var key := "broad_%d_%s" % [seed_v, detailed]
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var h := rng.randf_range(4.2, 5.6)
	var crown_c := Vector3(0, h + 1.6, 0)
	var crown_r := Vector3(rng.randf_range(2.4, 3.0), rng.randf_range(2.2, 2.8), rng.randf_range(2.4, 3.0))
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(bark, Vector3(0, -0.3, 0), Vector3(0, h, 0), 0.28, 0.16)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	if detailed:
		_leafy_crown(leaves, bark, rng, Vector3(0, h * 0.75, 0), crown_c - Vector3(0, 0.5, 0), crown_r * 1.15, 700, Vector2(0.5, 0.8))
		var dm := ArrayMesh.new()
		bark.commit(dm)
		leaves.commit(dm)
		dm.surface_set_material(0, bark_material())
		dm.surface_set_material(1, foliage_material(leafy_twig_texture(), 0.45))
		_cache[key] = dm
		return dm
	for b in 5:
		var a := TAU * b / 5.0 + rng.randf()
		var from := Vector3(0, h * rng.randf_range(0.6, 0.95), 0)
		var to := crown_c + Vector3(cos(a) * crown_r.x * 0.7, rng.randf_range(-0.6, 0.8), sin(a) * crown_r.z * 0.7)
		_trunk(bark, from, to, 0.11, 0.04, 5)
	for i in 70:
		# Puntos en la superficie del elipsoide (algo hacia dentro): la copa se ve llena.
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.7, 1), rng.randf_range(-1, 1)).normalized()
		var c := crown_c + dir * crown_r * rng.randf_range(0.55, 1.0)
		var s := rng.randf_range(1.1, 1.6)
		var yaw := rng.randf() * TAU
		var right := Vector3(cos(yaw), 0, sin(yaw)) * s
		var up := (Vector3.UP * cos(0.4) + dir * 0.5).normalized() * s
		var tone := rng.randf_range(0.88, 1.12)
		_card(leaves, c, right, up, crown_c, crown_r, tone)
		_card(leaves, c, up.cross(right).normalized() * s, up, crown_c, crown_r, tone)
	var mesh := ArrayMesh.new()
	bark.commit(mesh)
	leaves.commit(mesh)
	mesh.surface_set_material(0, bark_material())
	mesh.surface_set_material(1, foliage_material(leaf_texture()))
	_cache[key] = mesh
	return mesh


## Pino: tronco recto y pisos de ramas caídas (tarjetas de agujas) que se acortan hacia arriba.
static func pine_mesh(seed_v: int) -> ArrayMesh:
	var key := "pine_%d" % seed_v
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var h := rng.randf_range(8.0, 11.0)
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(bark, Vector3(0, -0.3, 0), Vector3(0, h, 0), 0.26, 0.05)
	var nd := SurfaceTool.new()
	nd.begin(Mesh.PRIMITIVE_TRIANGLES)
	var crown_c := Vector3(0, h * 0.55, 0)
	var crown_r := Vector3(2.5, h * 0.5, 2.5)
	var y := 1.4
	while y < h:
		var t := (y - 1.4) / (h - 1.4)
		var reach := lerpf(2.6, 0.45, t) * rng.randf_range(0.9, 1.1)
		var n := int(lerpf(7.0, 4.0, t))
		for k in n:
			var a := TAU * k / n + rng.randf() * 0.6 + y
			var out := Vector3(cos(a), 0, sin(a))
			var droop := -0.35 - rng.randf() * 0.2
			var along := (out + Vector3.UP * droop).normalized()
			var mid := Vector3(0, y, 0) + along * reach * 0.5
			var width := out.cross(Vector3.UP) * reach * 0.42
			var up := along * reach * 0.55
			var v := [mid - width - up, mid + width - up, mid + width + up, mid - width + up]
			var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
			for q in [0, 1, 2, 0, 2, 3]:
				var p: Vector3 = v[q]
				nd.set_normal((((p - crown_c) / crown_r).normalized() + Vector3.UP * 0.5).normalized())
				var sh := lerpf(0.55, 1.0, clampf(float(q % 3) * 0.5 + 0.3, 0.0, 1.0)) * lerpf(0.8, 1.05, t)
				nd.set_color(Color(sh, sh, sh))
				nd.set_uv(uv[q])
				nd.add_vertex(p)
		y += lerpf(0.75, 0.45, t)
	var mesh := ArrayMesh.new()
	bark.commit(mesh)
	nd.commit(mesh)
	mesh.surface_set_material(0, bark_material())
	mesh.surface_set_material(1, foliage_material(needle_texture(), 0.25))
	_cache[key] = mesh
	return mesh


## Arbusto: racimos de hojas en media esfera, sin tronco.
static func bush_mesh(seed_v: int = 17) -> ArrayMesh:
	var key := "bush_%d" % seed_v
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Arbusto: varios lóbulos irregulares (no una bola), racimos pequeños e inclinados, más
	# densos por fuera; el interior y la base quedan en sombra.
	var cc := Vector3(0, 0.45, 0)
	var cr := Vector3(1.1, 0.8, 1.1)
	var lobes: Array[Vector3] = []
	for l in rng.randi_range(3, 6):
		lobes.append(Vector3(rng.randf_range(-0.55, 0.55), rng.randf_range(0.25, 0.7), rng.randf_range(-0.55, 0.55)))
	for i in rng.randi_range(110, 140):
		var lobe: Vector3 = lobes[i % lobes.size()]
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 1), rng.randf_range(-1, 1)).normalized()
		var c := lobe + dir * rng.randf_range(0.25, 0.6)
		var sz := rng.randf_range(0.16, 0.27)
		var yaw := rng.randf() * TAU
		var right := Vector3(cos(yaw), rng.randf_range(-0.3, 0.3), sin(yaw)).normalized() * sz
		var up := (Vector3.UP + dir * 0.5).normalized() * sz
		_card(st, c + dir * sz * 0.3, right, up, cc, cr, rng.randf_range(0.85, 1.1))
	var mesh := st.commit()
	mesh.surface_set_material(0, foliage_material(leafy_twig_texture(), 0.45))
	# Ramitas leñosas que asoman por debajo de las hojas.
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	for l in lobes.size():
		var lobe: Vector3 = lobes[l]
		var base := Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.12, 0.12))
		var side := (lobe - base).cross(Vector3.UP).normalized() * 0.025
		for p: Vector3 in [base - side, lobe, base + side, base + side, lobe, base - side]:
			wood.set_normal(Vector3.UP)
			wood.set_uv(Vector2(0.5, p.y))
			wood.add_vertex(p)
	wood.commit(mesh)
	mesh.surface_set_material(1, bark_material())
	_cache[key] = mesh
	return mesh


## Mata de pasto: tres tarjetas cruzadas con la textura de briznas.
static func grass_mesh() -> ArrayMesh:
	if _cache.has("grass_m"):
		return _cache["grass_m"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 4:
		var a := PI * k / 4.0 + 0.3
		var r := Vector3(cos(a), 0, sin(a)) * 0.26
		var bend := Vector3(-sin(a), 0, cos(a)) * 0.06 * (1.0 if k % 2 == 0 else -1.0)
		var v := [-r, r, r * 1.6 + bend + Vector3.UP * 0.5, -r * 1.6 + bend + Vector3.UP * 0.5]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for q in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)     # se ilumina como el suelo: sin cortes visibles
			st.set_uv(uv[q])
			st.add_vertex(v[q])
	var mesh := st.commit()
	var m := foliage_material(grass_texture(), 0.3).duplicate() as ShaderMaterial
	m.set_shader_parameter("wind_strength", 0.12)
	m.set_shader_parameter("fade_dist", 55.0)
	m.set_shader_parameter("mip_boost", 0.12)   # sin esto, de lejos las matas se vuelven cuadros
	mesh.surface_set_material(0, m)
	_cache["grass_m"] = mesh
	return mesh


## Flores silvestres y hierbas altas: tallos finos con flores pequeñas (amarillas, blancas,
## lila) y espigas secas.
static func flower_texture() -> Texture2D:
	return _tex("flower", func() -> Image:
		var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.3, 0.38, 0.14, 0.0))
		var rng := RandomNumberGenerator.new()
		rng.seed = 12
		var petals := [Color(0.95, 0.82, 0.2), Color(0.96, 0.96, 0.92), Color(0.72, 0.58, 0.86), Color(0.92, 0.9, 0.6)]
		for s in 26:
			var x := 128.0 + rng.randf_range(-1.0, 1.0) * 100.0
			var h := rng.randf_range(90.0, 235.0)
			var lean := rng.randf_range(-30.0, 30.0)
			var stem := Color(0.28, 0.4, 0.14).lerp(Color(0.5, 0.48, 0.24), rng.randf())
			var top := Vector2.ZERO
			for i in int(h):
				var t := i / h
				var px := int(x + lean * t * t)
				var py := 255 - i
				for dx in 2:
					if px + dx >= 0 and px + dx < 256:
						img.set_pixel(px + dx, py, Color(stem.r, stem.g, stem.b, 1.0))
				top = Vector2(px, py)
			if rng.randf() < 0.65:
				var pc: Color = petals[rng.randi() % petals.size()]
				var r := rng.randf_range(4.0, 7.0)
				for yy in range(int(top.y - r), int(top.y + r) + 1):
					for xx in range(int(top.x - r), int(top.x + r) + 1):
						var d := Vector2(xx, yy).distance_to(top) / r
						if d <= 1.0 and xx >= 0 and xx < 256 and yy >= 0 and yy < 256:
							var k := pc if d > 0.35 else Color(0.85, 0.6, 0.15)
							img.set_pixel(xx, yy, Color(k.r * (1.0 - d * 0.2), k.g * (1.0 - d * 0.2), k.b * (1.0 - d * 0.2), 1.0))
			else:
				# Espiga seca.
				for yy in range(int(top.y), int(top.y) + 26):
					for dx in range(-2, 3):
						var xx := int(top.x) + dx
						if xx >= 0 and xx < 256 and yy < 256 and absi(dx) <= 2 - (yy - int(top.y)) / 13:
							img.set_pixel(xx, yy, Color(0.72, 0.62, 0.36, 1.0))
		return img)


static func flower_mesh() -> ArrayMesh:
	if _cache.has("flower_m"):
		return _cache["flower_m"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 2:
		var a := PI * 0.5 * k + 0.3
		var r := Vector3(cos(a), 0, sin(a)) * 0.35
		var v := [-r, r, r + Vector3.UP * 0.7, -r + Vector3.UP * 0.7]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for q in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.set_uv(uv[q])
			st.add_vertex(v[q])
	var mesh := st.commit()
	var m := foliage_material(flower_texture(), 0.3).duplicate() as ShaderMaterial
	m.set_shader_parameter("wind_strength", 0.18)
	m.set_shader_parameter("fade_dist", 45.0)
	mesh.surface_set_material(0, m)
	_cache["flower_m"] = mesh
	return mesh


## Rama/palo torcido para cercas rústicas: eje que se dobla en varios tramos, grosor que
## adelgaza, sección irregular y algún muñón de rama cortada. Largo 1 en +Z (travesaños, se
## estira con la escala) o `length` m en +Y (estacas).
static func branch_mesh(seed_v: int, upright: bool, length: float = 1.0, r0: float = 0.06, r1: float = 0.04) -> ArrayMesh:
	var key := "branch_%d_%s_%.2f" % [seed_v, upright, length]
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 7
	var sides := 7
	var axis := Vector3.UP if upright else Vector3.BACK
	var side_a := Vector3.RIGHT
	var side_b := axis.cross(side_a)
	var off := Vector2.ZERO
	var ring_prev: Array[Vector3] = []
	var bump: Array[float] = []
	for k in sides:
		bump.append(rng.randf_range(0.82, 1.15))
	for s in segs + 1:
		var t := float(s) / segs
		if s > 0:
			off += Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * (0.022 if upright else 0.03)
		var c := axis * t * length + side_a * off.x + side_b * off.y
		var r := lerpf(r0, r1, t) * (1.0 + 0.1 * sin(t * 17.0 + seed_v))
		var ring: Array[Vector3] = []
		for k in sides + 1:
			var a := TAU * k / sides
			var kk := k % sides
			ring.append(c + (side_a * cos(a) + side_b * sin(a)) * r * bump[kk])
		if s > 0:
			for k in sides:
				var v0 := float(s - 1) / segs * length * 3.0
				var v1 := t * length * 3.0
				var q := [ring_prev[k], ring_prev[k + 1], ring[k + 1], ring[k]]
				var uv := [Vector2(float(k) / sides, v0), Vector2(float(k + 1) / sides, v0), Vector2(float(k + 1) / sides, v1), Vector2(float(k) / sides, v1)]
				for i in [0, 2, 1, 0, 3, 2]:
					st.set_uv(uv[i])
					st.add_vertex(q[i])
		ring_prev = ring
		# Muñón de rama cortada.
		if s > 0 and s < segs and rng.randf() < 0.3:
			var dir := (side_a * rng.randf_range(-1, 1) + side_b * rng.randf_range(-1, 1)).normalized()
			var base := c
			var tip := c + (dir * 0.12 + axis * 0.05)
			var rr := r * 0.5
			for k in 5:
				var a0 := TAU * k / 5.0
				var a1 := TAU * (k + 1) / 5.0
				var p0 := base + (side_a * cos(a0) + side_b * sin(a0)) * rr
				var p1 := base + (side_a * cos(a1) + side_b * sin(a1)) * rr
				for p: Vector3 in [p0, tip, p1]:
					st.set_uv(Vector2(0.5, 0.5))
					st.add_vertex(p)
	st.generate_normals()
	st.generate_tangents()
	var mesh := st.commit()
	mesh.surface_set_material(0, bark_material())
	_cache[key] = mesh
	return mesh


## Ramillete de hojas grandes (para copas y arbustos de cerca): una ramita con 10–14 hojas
## de tamaño real, cada una con su tono (algunas amarillentas o más oscuras), nervio y tallo.
static func leafy_twig_texture() -> Texture2D:
	return _tex("leaf2", func() -> Image:
		var n := 512
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.16, 0.24, 0.09, 0.0))
		var rng := RandomNumberGenerator.new()
		rng.seed = 8
		for b in 3:
			var p := Vector2(256 + rng.randf_range(-60, 60), 500)
			var dir := Vector2(rng.randf_range(-0.5, 0.5), -1).normalized()
			for s in 7:
				var q := p + dir * rng.randf_range(40.0, 60.0)
				_stem(img, p, q, 3.0, Color(0.3, 0.26, 0.16))
				p = q
				dir = dir.rotated(rng.randf_range(-0.3, 0.3))
				if p.x < 40 or p.x > 472 or p.y < 40:
					break
				for side: float in [-1.0, 1.0]:
					if rng.randf() < 0.15:
						continue
					var la: float = dir.angle() + side * rng.randf_range(0.6, 1.2)
					var tone := rng.randf()
					var col := Color(0.17, 0.3, 0.08).lerp(Color(0.36, 0.46, 0.14), tone)
					if rng.randf() < 0.08:
						col = Color(0.55, 0.5, 0.18)   # hoja amarillenta
					var stalk := p + Vector2(cos(la), sin(la)) * 10.0
					_stem(img, p, stalk, 1.5, Color(0.3, 0.32, 0.14))
					_leaf(img, stalk + Vector2(cos(la), sin(la)) * 30.0, la, rng.randf_range(28.0, 40.0), rng.randf_range(12.0, 17.0), col)
		return img)


static func _stem(img: Image, a: Vector2, b: Vector2, w: float, col: Color) -> void:
	var steps := int(a.distance_to(b))
	for i in steps + 1:
		var p := a.lerp(b, float(i) / maxi(steps, 1))
		for dy in range(-int(w), int(w) + 1):
			for dx in range(-int(w), int(w) + 1):
				var x := int(p.x) + dx
				var y := int(p.y) + dy
				if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height() and Vector2(dx, dy).length() <= w:
					img.set_pixel(x, y, Color(col.r, col.g, col.b, 1.0))


## Copa con volumen: ramas principales y secundarias de verdad, y muchos ramilletes pequeños
## agrupados en varias "nubes" (no un solo globo), cada uno inclinado hacia fuera.
static func _leafy_crown(st: SurfaceTool, bark: SurfaceTool, rng: RandomNumberGenerator, trunk_top: Vector3, crown_c: Vector3, crown_r: Vector3, count: int, size: Vector2) -> void:
	var clumps: Array[Vector3] = []
	for k in rng.randi_range(5, 8):
		var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 1), rng.randf_range(-1, 1)).normalized()
		var c := crown_c + d * crown_r * rng.randf_range(0.3, 0.6)
		clumps.append(c)
		var from := trunk_top.lerp(crown_c, rng.randf_range(0.0, 0.4))
		_trunk(bark, from, c, 0.09, 0.03, 5)
	for i in count:
		var cc: Vector3 = clumps[i % clumps.size()]
		var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 1), rng.randf_range(-1, 1)).normalized()
		var c := cc + d * crown_r * rng.randf_range(0.2, 0.62)
		var s := rng.randf_range(size.x, size.y)
		var out := (c - crown_c).normalized()
		var right := out.cross(Vector3.UP).normalized()
		if right.length() < 0.1:
			right = Vector3.RIGHT
		right = right.rotated(out, rng.randf_range(-0.8, 0.8)) * s
		var up := (Vector3.UP * 0.6 + out).normalized() * s
		_card(st, c + out * s * 0.3, right, up, crown_c, crown_r, rng.randf_range(0.85, 1.12))
