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
		var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.25, 0.35, 0.12, 0.0))
		var rng := RandomNumberGenerator.new()
		rng.seed = 2
		for b in 60:
			var x0 := 128.0 + rng.randf_range(-1.0, 1.0) * rng.randf() * 100.0
			var h := rng.randf_range(60.0, 250.0) * rng.randf_range(0.6, 1.0)
			var lean := rng.randf_range(-70.0, 70.0)
			var w := rng.randf_range(2.0, 3.5)
			var col := Color(0.3, 0.42, 0.14).lerp(Color(0.5, 0.52, 0.24), rng.randf() * 0.7)
			for i in int(h):
				var t := i / h
				var x := x0 + lean * t * t
				var ww := w * (1.0 - t)
				for dx in range(int(-ww - 1), int(ww + 1)):
					var px := int(x) + dx
					var py := 255 - i
					if px >= 0 and px < 256 and py >= 0:
						var k := col * (0.78 + 0.32 * t)
						k.a = 1.0
						img.set_pixel(px, py, k)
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
static func broadleaf_mesh(seed_v: int) -> ArrayMesh:
	var key := "broad_%d" % seed_v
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
static func bush_mesh() -> ArrayMesh:
	if _cache.has("bush"):
		return _cache["bush"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cc := Vector3(0, 0.3, 0)
	var cr := Vector3(1.0, 0.75, 1.0)
	for i in 16:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.0, 1), rng.randf_range(-1, 1)).normalized()
		var c := cc + dir * cr * rng.randf_range(0.4, 0.9)
		var yaw := rng.randf() * TAU
		var right := Vector3(cos(yaw), 0, sin(yaw)) * 0.6
		_card(st, c, right, Vector3.UP * 0.6, cc, cr)
		_card(st, c, Vector3.UP.cross(right).normalized() * 0.6, Vector3.UP * 0.6, cc, cr)
	var mesh := st.commit()
	mesh.surface_set_material(0, foliage_material(leaf_texture()))
	_cache["bush"] = mesh
	return mesh


## Mata de pasto: tres tarjetas cruzadas con la textura de briznas.
static func grass_mesh() -> ArrayMesh:
	if _cache.has("grass_m"):
		return _cache["grass_m"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var a := PI * k / 3.0
		var r := Vector3(cos(a), 0, sin(a)) * 0.3
		var v := [-r, r, r * 1.3 + Vector3.UP * 0.42, -r * 1.3 + Vector3.UP * 0.42]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for q in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)     # se ilumina como el suelo: sin cortes visibles
			st.set_uv(uv[q])
			st.add_vertex(v[q])
	var mesh := st.commit()
	var m := foliage_material(grass_texture(), 0.3).duplicate() as ShaderMaterial
	m.set_shader_parameter("wind_strength", 0.12)
	m.set_shader_parameter("fade_dist", 55.0)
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
