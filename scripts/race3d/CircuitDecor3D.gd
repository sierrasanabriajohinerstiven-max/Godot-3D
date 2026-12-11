class_name CircuitDecor3D
extends Node3D
## Decoración realista del circuito: cielo y luz, montañas al fondo, árboles, granjas,
## pasto que se mece, rocas y arbustos, cerca de ramas, torre de jueces y arco de
## salida/meta. Todo lo repetido va instanciado (MultiMesh) con rangos de visibilidad.

var circuit: Circuit3D
var _rng := RandomNumberGenerator.new()
var _keep_out: Dictionary = {}   ## Celda → [(x, z, radio)] de construcciones y caminos: ahí no hay árboles.
var roads: Roads3D
var _rotors: Array[Node3D] = []
var _tree_pos: Array[Vector3] = []   ## Pie de los árboles: los arbustos crecen al borde del bosque.


func build(p_circuit: Circuit3D) -> void:
	circuit = p_circuit
	_rng.seed = 21
	_environment()
	_mountains()
	roads = Roads3D.new()
	add_child(roads)
	roads.build(circuit)
	for k in roads.keep_points():
		_keep(k.x, k.y, k.z)
	_buildings()
	for k in roads.keep_points(true):
		_keep(k.x, k.y, k.z)
	_trees()
	_far_forest()
	if not low_quality():
		_grass()
	_rocks()

	_fence()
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
		var proxy: Mesh = mesh.get_meta("shadow") if mesh.has_meta("shadow") else null
		if proxy != null and mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			# La sombra la proyecta una forma sencilla de la copa, no las hojas.
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var smm := MultiMesh.new()
			smm.transform_format = MultiMesh.TRANSFORM_3D
			smm.use_colors = mm.use_colors
			smm.instance_count = mm.instance_count
			smm.buffer = mm.buffer
			smm.mesh = proxy
			var sh := MultiMeshInstance3D.new()
			sh.multimesh = smm
			sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			add_child(sh)

func _environment() -> void:
	# Iluminación realista: cielo con atmósfera y nubes, sol de media tarde (sombras largas),
	# tonemapping fílmico, oclusión ambiental (SSAO), reflejos en los charcos (SSR) y una niebla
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
	env.adjustment_saturation = 0.96   # verdes naturales, no de dibujo animado
	env.adjustment_contrast = 1.06
	var high := not low_quality()
	env.ssao_enabled = high
	env.ssr_enabled = high   # los charcos reflejan motos, árboles y cielo
	env.ssr_max_steps = 32
	env.ssr_fade_in = 0.1
	env.ssr_fade_out = 2.0
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.ssao_power = 1.6
	env.ssao_detail = 0.6
	# Sin SSIL ni desenfoque lejano: juntos costaban más de 3 ms por imagen a 1080p y casi no se notan.
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.6
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.64, 0.74, 0.86)
	env.fog_sun_scatter = 0.25
	env.fog_density = 0.0012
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
			var rad := lerpf(circuit.world_r + 115.0, circuit.world_r + 420.0, t)
			var x := cos(ang) * rad + circuit.world_center.x
			var z := sin(ang) * rad + circuit.world_center.y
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
		var reach := circuit.world_r + 110.0
		var x := circuit.world_center.x + _rng.randf_range(-reach, reach)
		var z := circuit.world_center.y + _rng.randf_range(-reach, reach)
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
		_tree_pos.append(p)
		var tint := Color(0.5, 0.5, 0.5).lerp(Color(0.56, 0.54, 0.42), _rng.randf()).darkened(_rng.randf() * 0.12)
		(cols[k] as Array).append(tint)
	for k in kinds.size():
		var a: Array[Transform3D] = []
		a.assign(xfs[k])
		var c: Array[Color] = []
		c.assign(cols[k])
		_mm(kinds[k], a, c, null)


func _grass() -> void:
	# Un prado real no es un mar de matas sueltas: el pasto alto queda al pie de la cerca (donde
	# no pasa la segadora) y en algunos manchones; el resto es campo abierto.
	var mesh := Foliage3D.grass_mesh()
	var turf_m := Foliage3D.turf_mesh()
	var chunk := 60.0
	var d := 0.0
	while d < circuit.length:
		var xfs: Array[Transform3D] = []
		var cols: Array[Color] = []
		var fl: Array[Transform3D] = []
		var fc: Array[Color] = []
		var spots: Array[Vector3] = []
		for k in 22:
			var xf := circuit.transform_at(d + _rng.randf() * chunk)
			var side := -1.0 if _rng.randf() < 0.5 else 1.0
			var c := xf.origin + xf.basis.x * side * (Circuit3D.HALF_W + 2.4 + _rng.randf_range(-0.6, 1.6))
			for j in _rng.randi_range(2, 6):
				spots.append(c + xf.basis.z * _rng.randf_range(-1.2, 1.2) + xf.basis.x * side * _rng.randf_range(-0.5, 0.9))
		# Matas al pie del talud, donde la tierra de la pista se encuentra con el pasto.
		var edge: Array[Vector3] = []
		for k in 16:
			var dd := d + _rng.randf() * chunk
			var xf := circuit.transform_at(dd)
			var side := -1.0 if _rng.randf() < 0.5 else 1.0
			for j in _rng.randi_range(2, 4):
				var q := xf.origin + xf.basis.x * side * (Circuit3D.HALF_W + _rng.randf_range(0.2, 1.7)) + xf.basis.z * _rng.randf_range(-0.7, 0.7)
				var i := circuit._index_at(dd)
				if circuit._hits_track(q, i):
					continue
				q.y = circuit._surface_height(i, q) - 0.03
				edge.append(q)
		for k in 7:
			var xf := circuit.transform_at(d + _rng.randf() * chunk)
			var side := -1.0 if _rng.randf() < 0.5 else 1.0
			var c := xf.origin + xf.basis.x * side * (Circuit3D.HALF_W + _rng.randf_range(5.0, 20.0))
			for j in _rng.randi_range(8, 20):
				var r := pow(_rng.randf(), 0.7) * 2.6
				var a := _rng.randf() * TAU
				spots.append(c + Vector3(cos(a) * r, 0, sin(a) * r))
		for p in edge:
			var s := _rng.randf_range(0.45, 0.9)
			xfs.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.8, 1.2), s)), p))
			cols.append(_meadow_tint())
		for p in spots:
			if circuit.near_track(p.x, p.z) < Circuit3D.HALF_W + 1.2:
				continue
			p.y = circuit.ground_y(p.x, p.z) - 0.02
			var s := _rng.randf_range(0.6, 1.25)
			xfs.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.8, 1.3), s)), p))
			cols.append(_meadow_tint())
			if _rng.randf() < 0.18:
				fl.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.7, 1.3)), p + Vector3(_rng.randf_range(-0.4, 0.4), 0, _rng.randf_range(-0.4, 0.4))))
				fc.append(Color(0.5, 0.5, 0.5))
		# Césped corto en la franja que más se ve desde la pista, con el tono del prado debajo
		# (también sus zonas secas).
		var turf: Array[Transform3D] = []
		var tc: Array[Color] = []
		for k in 2600:
			var dd := d + _rng.randf() * chunk
			var xf := circuit.transform_at(dd)
			var lat := Circuit3D.HALF_W + 2.4 + pow(_rng.randf(), 1.8) * 16.0   # se aclara hacia el campo
			var q := xf.origin + xf.basis.x * lat * (-1.0 if k % 2 == 0 else 1.0)
			if circuit.near_track(q.x, q.z) < Circuit3D.HALF_W + 1.0:
				continue
			var i := circuit._index_at(dd)
			var sh := circuit._surface_height(i, q)
			var gy := circuit.ground_y(q.x, q.z)
			q.y = (sh if sh > gy + 0.1 else gy) - 0.02
			var gc := circuit.ground_color(q.x, q.z, lat)
			var s := _rng.randf_range(0.8, 1.3)
			turf.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.7, 1.3), s)), q))
			tc.append(Color(gc.r / 0.135, gc.g / 0.2, gc.b / 0.06) * 0.52)
		_mm(turf_m, turf, tc, null, false, 40.0)
		_mm(mesh, xfs, cols, null, false, 60.0)
		_mm(Foliage3D.flower_mesh(), fl, fc, null, false, 45.0)
		d += chunk
	_road_grass(mesh)


## Matas en la orilla de la carretera y de los caminos, donde no llega la segadora ni las ruedas.
func _road_grass(mesh: Mesh) -> void:
	var paths: Array = [[roads.ring, Roads3D.ROAD_HALF + Roads3D.SHOULDER]]
	for l in roads.lanes:
		paths.append([l, 1.9])
	for pw: Array in paths:
		var path: PackedVector3Array = pw[0]
		var w: float = pw[1]
		for start in range(0, path.size() - 1, 30):
			var xfs: Array[Transform3D] = []
			var cols: Array[Color] = []
			for i in range(start, mini(start + 30, path.size() - 1)):
				if _rng.randf() < 0.35 or (path != roads.ring and i < 4):   # junto a la casa no
					continue
				var t := (path[i + 1] - path[i]).normalized()
				var right := t.cross(Vector3.UP).normalized()
				var side := -1.0 if _rng.randf() < 0.5 else 1.0
				for j in _rng.randi_range(1, 3):
					var q := path[i] + right * side * (w + _rng.randf_range(-0.2, 1.4)) + t * _rng.randf_range(0.0, 2.0)
					q.y = circuit.ground_y(q.x, q.z) - 0.02
					var s := _rng.randf_range(0.5, 1.1)
					xfs.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.8, 1.3), s)), q))
					cols.append(_meadow_tint())
			_mm(mesh, xfs, cols, null, false, 60.0)


## Tinte de las matas: claro y amarillento, del color del prado, para que no se vean como
## manchas oscuras sobre el césped.
func _meadow_tint() -> Color:
	return Color(0.6, 0.62, 0.5).lerp(Color(0.74, 0.68, 0.46), _rng.randf())


func _rocks() -> void:
	var rocks: Array[Transform3D] = []
	var rc: Array[Color] = []
	for i in 110:
		var p := _spot(9.0, 40.0)
		if p == Vector3.INF:
			continue
		var s := _rng.randf_range(0.3, 1.3)
		rocks.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s * 1.3, s * 0.75, s)), p))
		rc.append(Color(0.46, 0.44, 0.41).lightened(_rng.randf_range(-0.12, 0.08)))
	_mm(World3DView._lumpy(41, 0.3, 14, 9, 0.5), rocks, rc, _rock_mat())
	_thickets()


## Arbustos agrupados en matorrales, casi todos al borde del bosque (al pie de los árboles) y
## unos pocos sueltos en el campo, con pasto alto alrededor. Nada en medio de la pradera.
func _thickets() -> void:
	var meshes: Array[ArrayMesh] = [Foliage3D.bush_mesh(0, 17), Foliage3D.bush_mesh(0, 29), Foliage3D.bush_mesh(1, 41), Foliage3D.bush_mesh(2, 53), Foliage3D.grass_mesh()]
	var xfs: Array = [[], [], [], [], []]
	var cols: Array = [[], [], [], [], []]
	for i in (22 if low_quality() else 46):
		var c := Vector3.INF
		if i % 5 != 0 and not _tree_pos.is_empty():
			var a := _rng.randf() * TAU
			c = _tree_pos[_rng.randi() % _tree_pos.size()] + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(2.0, 4.0)
		else:
			c = _spot(14.0, 45.0)
		if c == Vector3.INF:
			continue
		for j in _rng.randi_range(2, 5):
			var a := _rng.randf() * TAU
			var p := c + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(0.0, 3.2)
			if circuit.near_track(p.x, p.z) < 9.0 or _blocked(p.x, p.z):
				continue
			p.y = circuit.ground_y(p.x, p.z)
			var r := _rng.randf()
			var k := 0 if r < 0.25 else (1 if r < 0.5 else (2 if r < 0.72 else 3))
			var s := _rng.randf_range(0.75, 1.3)
			(xfs[k] as Array).append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.85, 1.15), s)), p))
			var tint := Color(0.5, 0.5, 0.5).lerp(Color(0.57, 0.55, 0.42), _rng.randf()).darkened(_rng.randf() * 0.08)
			if k == 2:
				tint = tint.lerp(Color(0.42, 0.47, 0.46), 0.6)   # enebro: verde azulado oscuro
			elif k == 3:
				tint = tint.lerp(Color(0.6, 0.6, 0.44), 0.5)    # avellano: verde claro
			(cols[k] as Array).append(tint)
			for g in _rng.randi_range(2, 5):
				var b := _rng.randf() * TAU
				var q := p + Vector3(cos(b), 0, sin(b)) * _rng.randf_range(0.9, 2.2) * s
				if circuit.near_track(q.x, q.z) < 8.0:
					continue
				q.y = circuit.ground_y(q.x, q.z) - 0.02
				var gs := _rng.randf_range(1.0, 1.6)
				(xfs[4] as Array).append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(gs, gs * 1.3, gs)), q))
				(cols[4] as Array).append(_meadow_tint())
	for k in meshes.size():
		var a: Array[Transform3D] = []
		a.assign(xfs[k])
		var c: Array[Color] = []
		c.assign(cols[k])
		_mm(meshes[k], a, c, null, k < 4)


## Cerca rústica de ramas sobre las vallas invisibles.
func _fence() -> void:
	# Cerca rústica de ramas: estacas torcidas clavadas a mano, sin alinear, y palos largos
	# atados encima que se cruzan y sobresalen; grosor y color de corteza irregulares.
	var stakes := [Foliage3D.branch_mesh(3, true, 1.45, 0.07, 0.05), Foliage3D.branch_mesh(4, true, 1.35, 0.06, 0.045), Foliage3D.branch_mesh(5, true, 1.55, 0.075, 0.05)]
	var poles := [Foliage3D.branch_mesh(11, false, 1.0, 0.055, 0.035), Foliage3D.branch_mesh(12, false, 1.0, 0.05, 0.03), Foliage3D.branch_mesh(13, false, 1.0, 0.06, 0.04)]
	var sx: Array = [[], [], []]
	var sc: Array = [[], [], []]
	var px: Array = [[], [], []]
	var pc: Array = [[], [], []]
	var pts := circuit.points
	var bark := Color(0.5, 0.5, 0.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	for s in [-1.0, 1.0]:
		var prev := Vector3.INF
		var i := 0
		while i < pts.size():
			var step := rng.randi_range(2, 4)
			var a := pts[i]
			var b := pts[(i + 3) % pts.size()]
			var fwd := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
			var right := fwd.cross(Vector3.UP)
			var p: Vector3 = Vector3(a.x, 0, a.z) + right * (Circuit3D.HALF_W + 2.4 + rng.randf_range(-0.25, 0.25)) * s
			p.y = circuit.ground_y(p.x, p.z) - 0.15
			if circuit._hits_track(p, i):
				prev = Vector3.INF
				i += step
				continue
			var k := rng.randi() % 3
			var tilt := Basis(Vector3(rng.randf() - 0.5, 0, rng.randf() - 0.5).normalized(), rng.randf_range(0.02, 0.14))
			(sx[k] as Array).append(Transform3D(tilt * Basis(Vector3.UP, rng.randf() * TAU), p))
			(sc[k] as Array).append(bark.lerp(Color(0.62, 0.58, 0.5), rng.randf()).darkened(rng.randf() * 0.25))
			if prev != Vector3.INF and prev.distance_to(p) < 6.0:
				var d: Vector3 = p - prev
				for h: float in [rng.randf_range(0.42, 0.6), rng.randf_range(0.9, 1.15)]:
					if rng.randf() < 0.04:
						continue
					var kk := rng.randi() % 3
					var dd: Vector3 = d * rng.randf_range(1.1, 1.3) + Vector3(0, rng.randf_range(-0.12, 0.12), 0)
					var c: Vector3 = (prev + p) * 0.5 - dd * 0.5 + Vector3(0, h, 0) - right * s * 0.09
					var bs := _rail_basis(dd)
					bs = Basis(bs.z.normalized(), rng.randf() * TAU) * bs   # gira el palo sobre su eje
					(px[kk] as Array).append(Transform3D(bs, c))
					(pc[kk] as Array).append(bark.lerp(Color(0.6, 0.55, 0.46), rng.randf()).darkened(rng.randf() * 0.2))
			prev = p
			i += step
	var fm := Foliage3D.bark_material().duplicate() as StandardMaterial3D
	fm.vertex_color_use_as_albedo = true
	fm.albedo_color = Color(0.66, 0.56, 0.46)
	for k in 3:
		var a1: Array[Transform3D] = []
		a1.assign(sx[k])
		var c1: Array[Color] = []
		c1.assign(sc[k])
		_mm(stakes[k], a1, c1, fm, true, 140.0)
		var a2: Array[Transform3D] = []
		a2.assign(px[k])
		var c2: Array[Color] = []
		c2.assign(pc[k])
		_mm(poles[k], a2, c2, fm, true, 140.0)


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
		var rad := randf_range(circuit.world_r + 15.0, circuit.world_r + 120.0)
		var x := cos(ang) * rad + circuit.world_center.x
		var z := sin(ang) * rad + circuit.world_center.y
		if circuit.near_track(x, z) < 70.0 or _blocked(x, z):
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
	_mm(Foliage3D.broadleaf_mesh(2, false), leafy, lc, null, false)

## Base para una tabla (caja de 1 m en Z) que va de un poste al siguiente.
static func _rail_basis(d: Vector3) -> Basis:
	var z := d.normalized()
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x)
	return Basis(x, y, z * d.length())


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


## Torre de jueces de madera junto a la pista.
func _tower(xf: Transform3D) -> void:
	var t := Buildings3D.judge_tower()
	t.transform = xf
	t.position.y = circuit.ground_y(xf.origin.x, xf.origin.z)
	add_child(t)


## Arco de salida y meta con banderola a cuadros.
func _start_gate() -> void:
	var xf := circuit.transform_at(2.0)
	var g := Node3D.new()
	g.transform = xf
	add_child(g)
	var post_m := Buildings3D.mat(Buildings3D.METAL, Color(0.5, 0.51, 0.52))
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


const KEEP_CELL := 24.0


## Marca un círculo donde no van árboles, rocas ni otras construcciones.
func _keep(x: float, z: float, r: float) -> void:
	for i in range(floori((x - r) / KEEP_CELL), floori((x + r) / KEEP_CELL) + 1):
		for j in range(floori((z - r) / KEEP_CELL), floori((z + r) / KEEP_CELL) + 1):
			var key := Vector2i(i, j)
			if not _keep_out.has(key):
				_keep_out[key] = []
			(_keep_out[key] as Array).append(Vector3(x, z, r))


## ¿Algún punto del contorno (radio r) cae sobre un camino u otra construcción?
func _blocked_ring(p: Vector3, r: float) -> bool:
	for a in 8:
		if _blocked(p.x + cos(a * TAU / 8.0) * r, p.z + sin(a * TAU / 8.0) * r):
			return true
	return false


func _blocked(x: float, z: float) -> bool:
	for k: Vector3 in _keep_out.get(Vector2i(floori(x / KEEP_CELL), floori(z / KEEP_CELL)), []):
		if Vector2(x - k.x, z - k.y).length() < k.z:
			return true
	return false


## Granjas (casa, granero con silo, galpón, silos de grano, molino de bombeo y corral),
## cabañas sueltas y galpones aislados en el campo.
func _buildings() -> void:
	var farms := 2 if low_quality() else 4
	for f in farms:
		var c := _spot(55.0, 140.0)
		if c == Vector3.INF:
			continue
		var yaw := atan2(circuit.world_center.x - c.x, circuit.world_center.y - c.z) + _rng.randf_range(-0.4, 0.4)   # mirando al circuito
		var basis := Basis(Vector3.UP, yaw)
		if not _place(Buildings3D.farmhouse(_rng), c, yaw, 10.0):
			continue
		roads.add_lane(c + basis * Vector3(0, 0, 9.0), basis.z)
		_place(Buildings3D.barn(_rng), c + basis * Vector3(22.0, 0, -10.0), yaw + PI * 0.5, 14.0)
		_place(Buildings3D.grain_bins(_rng), c + basis * Vector3(-16.0, 0, -18.0), yaw, 9.0)
		_place(Buildings3D.machine_shed(_rng), c + basis * Vector3(4.0, 0, -30.0), yaw, 10.0)
		_place(Buildings3D.farm_windmill(_rng), c + basis * Vector3(-14.0, 0, -2.0), yaw, 4.0)
		_place(Buildings3D.farm_props(_rng), c + basis * Vector3(26.0, 0, 16.0), yaw, 10.0)
	for i in (3 if low_quality() else 7):
		var c := _spot(40.0, 150.0)
		if c != Vector3.INF:
			var cy := _rng.randf() * TAU
			if not _place(Buildings3D.cabin(_rng), c, cy, 6.0):
				continue
			var wp := Buildings3D.woodpile(_rng)
			wp.position = c + Basis(Vector3.UP, cy) * Vector3(4.6, 0, 1.0)
			wp.position.y = circuit.ground_y(wp.position.x, wp.position.z)
			wp.rotation.y = cy + PI * 0.5
			add_child(wp)
	for i in 2:
		var c := _spot(60.0, 160.0)
		if c != Vector3.INF:
			_place(Buildings3D.machine_shed(_rng), c, atan2(circuit.world_center.x - c.x, circuit.world_center.y - c.z), 10.0)


func _place(n: Node3D, pos: Vector3, yaw: float, radius: float) -> bool:
	if pos == Vector3.INF or _blocked(pos.x, pos.z) or circuit.near_track(pos.x, pos.z) < radius + 14.0 or _blocked_ring(pos, radius * 0.8):
		n.free()
		return false
	# Asienta la construcción en el punto más bajo de su planta (el zócalo cubre la pendiente).
	var y := pos.y
	for a in 8:
		var o := Vector3(cos(a * TAU / 8.0), 0, sin(a * TAU / 8.0)) * radius * 0.6
		y = minf(y, circuit.ground_y(pos.x + o.x, pos.z + o.z))
	n.position = Vector3(pos.x, y, pos.z)
	n.rotation.y = yaw
	add_child(n)
	_keep(pos.x, pos.z, radius + 3.0)
	var rotor := n.get_node_or_null("Rotor") as Node3D
	if rotor:
		rotor.set_meta("spin", n.get_meta("spin", 1.0))
		_rotors.append(rotor)
	return true


func _process(delta: float) -> void:
	for r in _rotors:
		r.rotate_object_local(Vector3.BACK, float(r.get_meta("spin")) * delta)
