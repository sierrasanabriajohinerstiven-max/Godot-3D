class_name CircuitDecor3D
extends Node3D
## Decoración del circuito en estilo arcade colorido: cielo y luz, montañas al fondo, árboles,
## pasto que se mece, rocas y arbustos, cerca de madera, banderas, torre de observación y arco de
## salida/meta. Todo lo repetido va instanciado (MultiMesh) con rangos de visibilidad.

var circuit: Circuit3D
var _rng := RandomNumberGenerator.new()
var _keep_out: Array[Vector3] = []   ## (x, z, radio) de las construcciones: ahí no hay árboles.
var _rotors: Array[Node3D] = []


func build(p_circuit: Circuit3D) -> void:
	circuit = p_circuit
	_rng.seed = 21
	_environment()
	_mountains()
	_buildings()
	_trees()
	_far_forest()
	if not low_quality():
		_grass()
	_rocks()

	_fence()
	_flags()
	_tower(circuit.transform_at(circuit.length * 0.12, -(Circuit3D.HALF_W + 14.0)))
	_start_gate()


const CHUNK := 60.0   ## m: la decoración se reparte en celdas para que la cámara y las sombras descarten lo que no ven.


## Calidad baja (opción "modo rendimiento" de los ajustes): sin sombras ni hierba y menos árboles.
static var force_low: bool = false


static func low_quality() -> bool:
	return force_low or bool(SaveManager.data.settings.get("performance_mode", false)) if SaveManager.data != null else false


func _mm(mesh: Mesh, xfs: Array[Transform3D], cols: Array[Color], mat: Material, shadows: bool = true, vis_end: float = 0.0) -> void:
	var cells := {}
	for i in xfs.size():
		var o := xfs[i].origin
		var key := Vector2i(floori(o.x / CHUNK), floori(o.z / CHUNK))
		if not cells.has(key):
			cells[key] = []
		(cells[key] as Array).append(i)
	for key: Vector2i in cells:
		var ids: Array = cells[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = not cols.is_empty()
		mm.mesh = mesh
		mm.instance_count = ids.size()
		for j in ids.size():
			mm.set_instance_transform(j, xfs[ids[j]])
			if not cols.is_empty():
				mm.set_instance_color(j, cols[ids[j]])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		if not shadows or low_quality():
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if vis_end > 0.0:
			mi.visibility_range_end = vis_end
			mi.visibility_range_end_margin = 10.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED   # el difuminado con tramado se veía rayado
		add_child(mi)

func _environment() -> void:
	# Iluminación realista: cielo con atmósfera y nubes, sol de media tarde (sombras largas),
	# tonemapping fílmico AgX, oclusión ambiental (SSAO), luz rebotada (SSIL) y una niebla
	# atmosférica que azula lo lejano. Lo que el renderer no soporta (web/móvil) se ignora solo.
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky_real.gdshader")
	sky_mat.set_shader_parameter("cloud_noise", Circuit3D.noise_tex(0.012, 77, 512))
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.78
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.1
	var high := not low_quality()
	env.ssao_enabled = high
	env.ssr_enabled = high   # los charcos reflejan motos, árboles y cielo
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.1
	env.ssr_fade_out = 2.0
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.ssao_power = 1.6
	env.ssao_detail = 0.6
	env.ssil_enabled = high
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.8
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.6
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.64, 0.74, 0.86)
	env.fog_sun_scatter = 0.25
	env.fog_density = 0.0009
	env.fog_aerial_perspective = 0.35
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34.0, -35.0, 0.0)
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.light_energy = 1.4
	sun.light_angular_distance = 0.6   # penumbra realista
	sun.shadow_enabled = high
	sun.shadow_blur = 1.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 180.0
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.85
	add_child(sun)


## Anillo de montañas suaves con bosque, roca y nieve en las cumbres.
func _mountains() -> void:
	# Relieve natural: macizos amplios (fbm) con crestas erosionadas (ridged) solo arriba,
	# colinas boscosas delante y deformación de dominio para que no parezcan dientes.
	var noise := FastNoiseLite.new()
	noise.seed = 3
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise.fractal_octaves = 5
	noise.frequency = 0.007
	var mass := FastNoiseLite.new()
	mass.seed = 8
	mass.fractal_octaves = 5
	mass.frequency = 0.0032
	var warp := FastNoiseLite.new()
	warp.seed = 21
	warp.frequency = 0.004
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var na := 160 if low_quality() else 480
	var nr := 14 if low_quality() else 40
	var forest := Color(0.2, 0.4, 0.2)
	var rock := Color(0.48, 0.46, 0.5)
	var snow := Color(0.94, 0.95, 0.98)
	var haze := Color(0.62, 0.74, 0.9)
	var P: Array = []
	var C: Array = []
	for a in na + 1:
		var ang := TAU * a / na
		var pr: Array = []
		var cr: Array = []
		for r in nr:
			var t := float(r) / (nr - 1)
			var rad := lerpf(250.0, 520.0, t)
			var x := cos(ang) * rad
			var z := sin(ang) * rad - 40.0
			var wx := x + warp.get_noise_2d(x, z) * 60.0
			var wz := z + warp.get_noise_2d(z + 300.0, x) * 60.0
			var base := clampf(mass.get_noise_2d(wx, wz) * 0.7 + 0.5, 0.0, 1.0)
			var ridge := noise.get_noise_2d(wx, wz) * 0.5 + 0.5
			var env := smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.88, 1.0, t))
			var k := smoothstep(0.12, 0.6, t)
			var hills := 8.0 + 26.0 * base
			var massif := 30.0 + 150.0 * pow(base, 1.4) * (0.55 + 0.45 * ridge * ridge)
			var h := env * lerpf(hills, massif, k)
			pr.append(Vector3(x, h - 2.0, z))
			var rel := h / 150.0
			var c := forest.lerp(rock, clampf(rel * 2.2 - 0.3, 0.0, 1.0))
			if rel > 0.5:
				c = c.lerp(snow, clampf((rel - 0.5) * 5.0, 0.0, 1.0))
			cr.append(c.lerp(haze, 0.15 + t * 0.3))
		P.append(pr)
		C.append(cr)
	for a in na:
		for r in nr - 1:
			World3DView._quad4(st, P[a][r], P[a][r + 1], P[a + 1][r + 1], P[a + 1][r], C[a][r], C[a][r + 1], C[a + 1][r + 1], C[a + 1][r])
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/mountain.gdshader")
	m.set_shader_parameter("detail", Circuit3D.noise_tex(0.05, 31, 256))
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Punto al azar en el valle, a cierta distancia de la pista.
func _spot(min_d: float, max_d: float) -> Vector3:
	for k in 30:
		var x := _rng.randf_range(-240.0, 240.0)
		var z := _rng.randf_range(-250.0, 190.0)
		var d := circuit.near_track(x, z)
		if d >= min_d and d <= max_d and not _blocked(x, z):
			return Vector3(x, circuit.ground_y(x, z), z)
	return Vector3.INF


func _trees() -> void:
	# Árboles con hojas de verdad (tarjetas recortadas): 3 variantes de hoja ancha y 2 de pino,
	# cada instancia con escala, giro y tinte propios para que no se note la repetición.
	var kinds: Array[ArrayMesh] = [Foliage3D.broadleaf_mesh(1), Foliage3D.broadleaf_mesh(2), Foliage3D.broadleaf_mesh(3), Foliage3D.pine_mesh(4), Foliage3D.pine_mesh(5)]
	var xfs: Array = [[], [], [], [], []]
	var cols: Array = [[], [], [], [], []]
	for i in (200 if low_quality() else 520):
		var p := _spot(16.0, 60.0) if i < 300 else _spot(25.0, 60.0)
		if p == Vector3.INF:
			continue
		var k := _rng.randi_range(3, 4) if _rng.randf() < 0.4 else _rng.randi_range(0, 2)
		var s := _rng.randf_range(0.85, 1.35)
		var tilt := Basis(Vector3(_rng.randf() - 0.5, 0, _rng.randf() - 0.5).normalized(), _rng.randf() * 0.04)
		(xfs[k] as Array).append(Transform3D(tilt * Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.9, 1.15), s)), p))
		var tint := Color(0.5, 0.5, 0.5).lerp(Color(0.56, 0.54, 0.42), _rng.randf()).darkened(_rng.randf() * 0.12)
		(cols[k] as Array).append(tint)
	for k in kinds.size():
		var a: Array[Transform3D] = []
		a.assign(xfs[k])
		var c: Array[Color] = []
		c.assign(cols[k])
		_mm(kinds[k], a, c, null)


func _grass() -> void:
	var mesh := Foliage3D.grass_mesh()
	# Por tramos de la vuelta para poder ocultarlos lejos de la cámara.
	var chunk := 60.0
	var d := 0.0
	while d < circuit.length:
		var xfs: Array[Transform3D] = []
		var cols: Array[Color] = []
		var fl: Array[Transform3D] = []
		var fc: Array[Color] = []
		for k in 1500:
			var xf := circuit.transform_at(d + _rng.randf() * chunk)
			var side := -1.0 if _rng.randf() < 0.5 else 1.0
			var lat := side * (Circuit3D.HALF_W + 1.6 + pow(_rng.randf(), 1.6) * 16.0)
			var p := xf.origin + xf.basis.x * lat
			if circuit.near_track(p.x, p.z) < Circuit3D.HALF_W + 1.2:
				continue
			p.y = circuit.ground_y(p.x, p.z) - 0.02
			var s := _rng.randf_range(0.6, 1.3)
			xfs.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.8, 1.3), s)), p))
			cols.append(Color(0.62, 0.62, 0.54).lerp(Color(0.72, 0.66, 0.46), _rng.randf() * 0.6))
			if _rng.randf() < 0.14:
				fl.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.7, 1.3)), p + Vector3(_rng.randf_range(-0.4, 0.4), 0, _rng.randf_range(-0.4, 0.4))))
				fc.append(Color(0.5, 0.5, 0.5))
		_mm(mesh, xfs, cols, null, false, 60.0)
		_mm(Foliage3D.flower_mesh(), fl, fc, null, false, 45.0)
		# Campo abierto: matas más grandes y espaciadas hasta 70 m de la pista, visibles de lejos,
		# para que el prado tenga volumen también en la distancia (no solo color).
		var far: Array[Transform3D] = []
		var far_c: Array[Color] = []
		for k in 900:
			var xf := circuit.transform_at(d + _rng.randf() * chunk)
			var side := -1.0 if _rng.randf() < 0.5 else 1.0
			var p := xf.origin + xf.basis.x * side * (Circuit3D.HALF_W + 14.0 + _rng.randf() * 56.0)
			if circuit.near_track(p.x, p.z) < Circuit3D.HALF_W + 12.0 or _blocked(p.x, p.z):
				continue
			p.y = circuit.ground_y(p.x, p.z) - 0.03
			var s := _rng.randf_range(1.3, 2.4)
			far.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.9, 1.5), s)), p))
			far_c.append(Color(0.6, 0.6, 0.5).lerp(Color(0.74, 0.66, 0.42), _rng.randf()))
		_mm(mesh, far, far_c, null, false, 170.0)
		d += chunk


func _rocks() -> void:
	var rocks: Array[Transform3D] = []
	var rc: Array[Color] = []
	var bushes: Array[Transform3D] = []
	var bc: Array[Color] = []
	for i in 260:
		var p := _spot(9.0, 40.0)
		if p == Vector3.INF:
			continue
		if _rng.randf() < 0.45:
			var s := _rng.randf_range(0.3, 1.3)
			rocks.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s * 1.3, s * 0.75, s)), p))
			rc.append(Color(0.46, 0.44, 0.41).lightened(_rng.randf_range(-0.12, 0.08)))
		else:
			var s := _rng.randf_range(0.5, 1.1)
			bushes.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s * 1.2, s * 0.8, s * 1.2)), p + Vector3(0, -0.1, 0)))
			bc.append(Color(0.5, 0.5, 0.5).lerp(Color(0.58, 0.55, 0.42), _rng.randf()))
	_mm(World3DView._lumpy(41, 0.3, 14, 9, 0.5), rocks, rc, _rock_mat())
	_mm(Foliage3D.bush_mesh(), bushes, bc, null)


## Cerca de madera sobre las vallas invisibles: postes y dos tablas.
func _fence() -> void:
	# Cerca de madera curtida a la intemperie: postes cuadrados aserrados (algunos torcidos),
	# dos tablas clavadas por el lado de la pista con algo de comba, alguna tabla rota o caída
	# y, de vez en cuando, una lona publicitaria tensada entre postes.
	var post := BoxMesh.new()
	post.size = Vector3(0.13, 1.3, 0.13)
	var rail := BoxMesh.new()
	rail.size = Vector3(0.035, 0.15, 1.0)
	var banner := BoxMesh.new()
	banner.size = Vector3(0.03, 0.62, 1.0)
	var posts: Array[Transform3D] = []
	var post_c: Array[Color] = []
	var rails: Array[Transform3D] = []
	var rail_c: Array[Color] = []
	var banners: Array[Transform3D] = []
	var banner_c: Array[Color] = []
	var pts := circuit.points
	var seg := 3
	var wood := Color(0.5, 0.42, 0.33)
	var grey := Color(0.48, 0.46, 0.42)
	for s in [-1.0, 1.0]:
		var prev := Vector3.INF
		var run := 0
		for i in range(0, pts.size(), seg):
			var a := pts[i]
			var b := pts[(i + seg) % pts.size()]
			var fwd := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
			var right := fwd.cross(Vector3.UP)
			var p: Vector3 = Vector3(a.x, 0, a.z) + right * (Circuit3D.HALF_W + 2.4) * s
			p.y = circuit.ground_y(p.x, p.z) - 0.05
			if circuit._hits_track(p, i):
				prev = Vector3.INF
				continue
			var tilt := Basis(Vector3(randf() - 0.5, 0, randf() - 0.5).normalized(), randf() * 0.05)
			var ph := randf_range(0.92, 1.08)
			posts.append(Transform3D(tilt * Basis(Vector3.UP, atan2(fwd.x, fwd.z) + randf_range(-0.08, 0.08)).scaled(Vector3(1, ph, 1)), p + Vector3(0, 0.6 * ph, 0)))
			post_c.append(wood.lerp(grey, randf()).darkened(randf() * 0.3))
			if prev != Vector3.INF and prev.distance_to(p) < 7.0:
				run += 1
				var d: Vector3 = p - prev
				var face: Vector3 = -right * s * 0.085   # tablas clavadas del lado de la pista
				for h in [0.48, 1.0]:
					var r := randf()
					if r < 0.03:
						continue   # tabla que falta
					var dd: Vector3 = d + Vector3(0, randf_range(-0.04, 0.04), 0)
					var c: Vector3 = (prev + p) * 0.5 + Vector3(0, h, 0) + face
					if r < 0.06 and h > 0.9:
						# Tabla desclavada por un extremo, colgando.
						dd = d + Vector3(0, -0.55, 0)
						c += Vector3(0, -0.27, 0)
					rails.append(Transform3D(_rail_basis(dd).scaled(Vector3(1, randf_range(0.85, 1.1), 1.04)), c))
					rail_c.append(wood.lerp(grey, randf_range(0.2, 0.9)).darkened(randf() * 0.25))
				if run % 16 < 2:
					var bb := _rail_basis(d)
					banners.append(Transform3D(bb.scaled(Vector3(1, 1, 0.94)), (prev + p) * 0.5 + Vector3(0, 0.74, 0) - right * s * 0.12))
					banner_c.append(Color(0.36, 0.16, 0.62) if run % 16 == 0 else Color(0.86, 0.86, 0.84))
			else:
				run = 0
			prev = p
	var wm := _wood_mat()
	_mm(post, posts, post_c, wm, true, 140.0)
	_mm(rail, rails, rail_c, wm, true, 140.0)
	var bm := StandardMaterial3D.new()
	bm.vertex_color_use_as_albedo = true
	bm.roughness = 0.85   # lona de vinilo mate
	_mm(banner, banners, banner_c, bm, false, 140.0)


## Franjas de bosque denso a lo lejos (entre el campo y las montañas): sin sombras, muy baratas.
func _far_forest() -> void:
	var pines: Array[Transform3D] = []
	var pc: Array[Color] = []
	var leafy: Array[Transform3D] = []
	var lc: Array[Color] = []
	var count := 500 if low_quality() else 1400
	for i in count:
		var ang := randf() * TAU
		# Más denso en bandas (bosques), no repartido igual.
		var band := sin(ang * 5.0 + 1.3) * 0.5 + 0.5
		if randf() > 0.25 + band * 0.75:
			continue
		var rad := randf_range(150.0, 245.0)
		var x := cos(ang) * rad
		var z := sin(ang) * rad - 40.0
		if circuit.near_track(x, z) < 70.0:
			continue
		var y := circuit.ground_y(x, z)
		var h := randf_range(7.0, 13.0)
		var col := Color(0.46, 0.48, 0.46).lerp(Color(0.52, 0.52, 0.44), randf())
		if randf() < 0.6:
			pines.append(Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3.ONE * h / 8.0), Vector3(x, y, z)))
			pc.append(col)
		else:
			var r := h * 0.4
			leafy.append(Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3.ONE * r / 2.4), Vector3(x, y, z)))
			lc.append(col.lightened(0.08))
	_mm(Foliage3D.pine_mesh(4), pines, pc, null, false)
	_mm(Foliage3D.broadleaf_mesh(2), leafy, lc, null, false)

## Base para una tabla (caja de 1 m en Z) que va de un poste al siguiente.
static func _rail_basis(d: Vector3) -> Basis:
	var z := d.normalized()
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x)
	return Basis(x, y, z * d.length())


func _flags() -> void:
	var pole := CylinderMesh.new()
	pole.top_radius = 0.03
	pole.bottom_radius = 0.045
	pole.height = 4.0
	pole.radial_segments = 6
	var poles: Array[Transform3D] = []
	var flags: Array[Transform3D] = []
	var fc: Array[Color] = []
	var palette := [Color(0.95, 0.25, 0.2), Color(1.0, 0.8, 0.15), Color(0.2, 0.55, 0.95), Color(0.6, 0.25, 0.85), Color(0.25, 0.8, 0.4), Color.WHITE]
	var d := 10.0
	var i := 0
	while d < circuit.length:
		var xf := circuit.transform_at(d)
		for s in [-1.0, 1.0]:
			var lat := Circuit3D.HALF_W + 1.3 + maxf(xf.origin.y, 0.0) * 1.4
			var p: Vector3 = xf.origin + xf.basis.x * lat * s
			p.y = circuit.ground_y(p.x, p.z)
			poles.append(Transform3D(Basis.IDENTITY, p + Vector3(0, 2.0, 0)))
			flags.append(Transform3D(xf.basis, p + Vector3(0, 3.6, 0)))
			fc.append(palette[i % palette.size()])
			i += 1
		d += _rng.randf_range(22.0, 36.0)
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.9, 0.9, 0.92)
	pm.metallic = 0.5
	pm.roughness = 0.4
	_mm(pole, poles, [], pm)
	_mm(World3DView._flag_mesh(), flags, fc, World3DView._flag_material(), false)


static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


## Torre de observación de madera con techo morado y escalera.
func _tower(xf: Transform3D) -> void:
	var g := Node3D.new()
	g.transform = xf
	g.position.y = circuit.ground_y(xf.origin.x, xf.origin.z)
	add_child(g)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.58, 0.38, 0.22)
	wood.roughness = 0.9
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.38, 0.24, 0.14)
	var h := 7.0
	for lx in [-1.5, 1.5]:
		for lz in [-1.5, 1.5]:
			_box(g, Vector3(0.25, h, 0.25), Vector3(lx, h * 0.5, lz), wood)
	for k in 3:
		var y := 1.5 + k * 2.0
		for s in [-1.0, 1.0]:
			_box(g, Vector3(3.2, 0.12, 0.12), Vector3(0, y, s * 1.5), dark, Vector3(0, 0, 0.5 * s))
			_box(g, Vector3(0.12, 0.12, 3.2), Vector3(s * 1.5, y, 0), dark, Vector3(0.5 * s, 0, 0))
	_box(g, Vector3(3.8, 0.22, 3.8), Vector3(0, h, 0), wood)
	for s in [-1.0, 1.0]:
		_box(g, Vector3(3.8, 0.1, 0.1), Vector3(0, h + 1.0, s * 1.85), wood)
		_box(g, Vector3(0.1, 0.1, 3.8), Vector3(s * 1.85, h + 1.0, 0), wood)
		for c in [-1.0, 1.0]:
			_box(g, Vector3(0.15, 2.6, 0.15), Vector3(s * 1.8, h + 1.3, c * 1.8), wood)
	var roof := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(4.6, 1.4, 4.6)
	roof.mesh = pm
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.5, 0.2, 0.62)
	roof.material_override = rm
	roof.position.y = h + 3.3
	g.add_child(roof)
	_box(g, Vector3(0.9, 0.12, h / sin(1.0)), Vector3(0, h * 0.5, 1.5 + h * 0.5 / tan(1.0)), dark, Vector3(1.0, 0, 0))


## Arco de salida y meta con banderola a cuadros.
func _start_gate() -> void:
	var xf := circuit.transform_at(2.0)
	var g := Node3D.new()
	g.transform = xf
	add_child(g)
	var post_m := StandardMaterial3D.new()
	post_m.albedo_color = Color(0.45, 0.2, 0.62)
	post_m.roughness = 0.5
	for s in [-1.0, 1.0]:
		_box(g, Vector3(0.6, 6.0, 0.6), Vector3(s * (Circuit3D.HALF_W + 1.2), 3.0, 0), post_m)
	var img := Image.create(20, 2, false, Image.FORMAT_RGB8)
	for ix in 20:
		for iy in 2:
			img.set_pixel(ix, iy, Color.WHITE if (ix + iy) % 2 == 0 else Color(0.08, 0.08, 0.1))
	var bm := StandardMaterial3D.new()
	bm.albedo_texture = ImageTexture.create_from_image(img)
	bm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_box(g, Vector3((Circuit3D.HALF_W + 1.5) * 2.0, 1.0, 0.2), Vector3(0, 6.2, 0), bm)


## Roca: textura y relieve triplanar (sin estirarse en ninguna cara), áspera y mate.
static func _rock_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	var alb := Circuit3D.noise_tex(0.08, 61, 256)
	(alb.noise as FastNoiseLite).fractal_octaves = 6
	alb.color_ramp = Gradient.new()
	alb.color_ramp.set_color(0, Color(0.62, 0.6, 0.57))
	alb.color_ramp.set_color(1, Color(1.1, 1.08, 1.04))
	m.albedo_texture = alb
	m.normal_enabled = true
	m.normal_texture = Circuit3D.normal_tex(0.1, 62, 256, 14.0)
	m.normal_scale = 1.3
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.6, 0.6, 0.6)
	m.roughness = 0.92
	return m


## Madera curtida: veta estirada a lo largo de la pieza, grietas y relieve; mate.
static func _wood_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	var grain := Circuit3D.noise_tex(0.05, 61, 256)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.55, 0.55, 0.55))
	ramp.set_color(1, Color.WHITE)
	grain.color_ramp = ramp
	m.albedo_texture = grain
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(6.0, 0.35, 6.0)
	m.normal_enabled = true
	m.normal_texture = Circuit3D.normal_tex(0.05, 61, 256, 4.0)
	m.normal_scale = 0.8
	m.roughness = 0.93
	return m


func _blocked(x: float, z: float) -> bool:
	for k in _keep_out:
		if Vector2(x - k.x, z - k.y).length() < k.z:
			return true
	return false


## Granjas (casa, establo con silo y molino), cabañas sueltas y molinos de piedra en lomas.
func _buildings() -> void:
	var farms := 2 if low_quality() else 4
	for f in farms:
		var c := _spot(45.0, 120.0)
		if c == Vector3.INF:
			continue
		var yaw := atan2(-c.x, -(c.z + 40.0)) + _rng.randf_range(-0.4, 0.4)   # mirando al circuito
		var basis := Basis(Vector3.UP, yaw)
		_place(Buildings3D.farmhouse(_rng), c, yaw, 9.0)
		_place(Buildings3D.barn(_rng), c + basis * Vector3(16.0, 0, -6.0), yaw + PI * 0.5, 13.0)
		_place(Buildings3D.farm_windmill(_rng), c + basis * Vector3(-10.0, 0, -9.0), yaw, 4.0)
	for i in (3 if low_quality() else 7):
		var c := _spot(40.0, 140.0)
		if c != Vector3.INF:
			_place(Buildings3D.cabin(_rng), c, _rng.randf() * TAU, 6.0)
	for i in 2:
		var c := _spot(70.0, 160.0)
		if c != Vector3.INF:
			_place(Buildings3D.stone_windmill(_rng), c, atan2(-c.x, -(c.z + 40.0)), 6.0)


func _place(n: Node3D, pos: Vector3, yaw: float, radius: float) -> void:
	if pos == Vector3.INF or _blocked(pos.x, pos.z) or circuit.near_track(pos.x, pos.z) < radius + 14.0:
		return
	# Asienta la construcción en el punto más bajo de su planta (el zócalo cubre la pendiente).
	var y := pos.y
	for a in 8:
		var o := Vector3(cos(a * TAU / 8.0), 0, sin(a * TAU / 8.0)) * radius * 0.6
		y = minf(y, circuit.ground_y(pos.x + o.x, pos.z + o.z))
	n.position = Vector3(pos.x, y, pos.z)
	n.rotation.y = yaw
	add_child(n)
	_keep_out.append(Vector3(pos.x, pos.z, radius + 3.0))
	var rotor := n.get_node_or_null("Rotor") as Node3D
	if rotor:
		rotor.set_meta("spin", n.get_meta("spin", 1.0))
		_rotors.append(rotor)


func _process(delta: float) -> void:
	for r in _rotors:
		r.rotate_object_local(Vector3.BACK, float(r.get_meta("spin")) * delta)
