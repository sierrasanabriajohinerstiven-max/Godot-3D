class_name CircuitDecor3D
extends Node3D
## Decoración del circuito en estilo arcade colorido: cielo y luz, montañas al fondo, árboles,
## pasto que se mece, rocas y arbustos, cerca de madera, banderas, torre de observación y arco de
## salida/meta. Todo lo repetido va instanciado (MultiMesh) con rangos de visibilidad.

var circuit: Circuit3D
var _rng := RandomNumberGenerator.new()


func build(p_circuit: Circuit3D) -> void:
	circuit = p_circuit
	_rng.seed = 21
	_environment()
	_mountains()
	_trees()
	_far_forest()
	if not low_quality():
		_grass()
	_rocks()
	_clouds()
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
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.42, 0.88)
	sky_mat.sky_horizon_color = Color(0.66, 0.8, 0.95)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	sky_mat.ground_bottom_color = Color(0.3, 0.4, 0.3)
	sky_mat.sun_angle_max = 8.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.34
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.88
	env.tonemap_white = 1.2
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.15
	env.adjustment_contrast = 1.1
	env.glow_enabled = true
	env.glow_intensity = 0.15
	env.glow_hdr_threshold = 1.2
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.74, 0.9)
	env.fog_density = 0.0011
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	sun.light_color = Color(1.0, 0.94, 0.82)
	sun.light_energy = 1.0
	sun.shadow_enabled = not low_quality()
	sun.shadow_blur = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25.0, 140.0, 0.0)
	fill.light_color = Color(0.6, 0.72, 1.0)
	fill.light_energy = 0.18
	fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(fill)


## Anillo de montañas suaves con bosque, roca y nieve en las cumbres.
func _mountains() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 3
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise.fractal_octaves = 4
	noise.frequency = 0.006
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var na := 160 if low_quality() else 320
	var nr := 14 if low_quality() else 28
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
			var env := pow(sin(t * PI), 0.8)
			var n := noise.get_noise_2d(x, z) * 0.5 + 0.5
			var h := env * (20.0 + 130.0 * n * n * (0.6 + 0.4 * t))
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
		if d >= min_d and d <= max_d:
			return Vector3(x, circuit.ground_y(x, z), z)
	return Vector3.INF


func _trees() -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.12
	trunk.bottom_radius = 0.24
	trunk.height = 1.0
	trunk.radial_segments = 7
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	var crown_c: Array[Color] = []
	var pines: Array[Transform3D] = []
	var pine_c: Array[Color] = []
	var leaf := Color(0.24, 0.52, 0.2)
	for i in (200 if low_quality() else 420):
		var p := _spot(16.0, 60.0) if i < 300 else _spot(25.0, 60.0)
		if p == Vector3.INF:
			continue
		var s := _rng.randf_range(0.9, 1.7)
		var col := leaf.lerp(Color(0.45, 0.62, 0.2), _rng.randf() * 0.5).darkened(_rng.randf() * 0.15)
		if _rng.randf() < 0.4:
			trunks.append(Transform3D(Basis.from_scale(Vector3(s, 1.4 * s, s)), p + Vector3(0, 0.7 * s, 0)))
			for t in 4:
				var f := t / 4.0
				var r := lerpf(1.7, 0.5, f) * s
				pines.append(Transform3D(Basis(Vector3.UP, t * 0.8).scaled(Vector3(r, lerpf(1.7, 1.1, f) * s, r)), p + Vector3(0, (1.0 + f * 3.6) * s, 0)))
				pine_c.append(col.darkened(0.15).lightened(f * 0.1))
		else:
			var th := 2.2 * s
			trunks.append(Transform3D(Basis.from_scale(Vector3(s, th, s)), p + Vector3(0, th * 0.5, 0)))
			var top := p + Vector3(0, th + 0.9 * s, 0)
			for l in 5:
				var a := TAU * l / 5.0 + _rng.randf()
				var off := Vector3(cos(a) * 0.9 * s, _rng.randf_range(-0.3, 0.7) * s, sin(a) * 0.9 * s)
				var bs := _rng.randf_range(1.0, 1.4) * s
				crowns.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(bs, bs * 0.9, bs)), top + off))
				crown_c.append(col.darkened(0.12 - off.y / s * 0.15))
			crowns.append(Transform3D(Basis.from_scale(Vector3(1.4, 1.2, 1.4) * s), top + Vector3(0, 0.8 * s, 0)))
			crown_c.append(col.lightened(0.08))
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(0.4, 0.27, 0.17)
	bark.roughness = 0.95
	_mm(trunk, trunks, [], bark)
	var leaves := World3DView._detail_mat(Vector3(1.4, 1.4, 1.4), 0.12, 0.78, 5.0)
	leaves.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mm(World3DView._lumpy(3, 0.2, 9, 5, 0.25), crowns, crown_c, leaves)
	_mm(World3DView._pine_tier(), pines, pine_c, leaves)


func _grass() -> void:
	var mesh := World3DView._grass_mesh()
	var mat := World3DView._grass_material()
	# Por tramos de la vuelta para poder ocultarlos lejos de la cámara.
	var chunk := 60.0
	var d := 0.0
	while d < circuit.length:
		var xfs: Array[Transform3D] = []
		var cols: Array[Color] = []
		for k in 260:
			var xf := circuit.transform_at(d + _rng.randf() * chunk)
			var side := -1.0 if _rng.randf() < 0.5 else 1.0
			var lat := side * (Circuit3D.HALF_W + 2.5 + pow(_rng.randf(), 1.8) * 14.0)
			var p := xf.origin + xf.basis.x * lat
			if circuit.near_track(p.x, p.z) < Circuit3D.HALF_W + 2.0:
				continue
			p.y = circuit.ground_y(p.x, p.z) - 0.03
			var s := _rng.randf_range(0.8, 1.6)
			xfs.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s, s)), p))
			cols.append(Color(0.36, 0.62, 0.22).lerp(Color(0.6, 0.66, 0.28), _rng.randf() * 0.4))
		_mm(mesh, xfs, cols, mat, false, 90.0)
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
			rc.append(Color(0.55, 0.53, 0.56).lightened(_rng.randf_range(-0.1, 0.12)))
		else:
			var s := _rng.randf_range(0.5, 1.1)
			bushes.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s * 1.2, s * 0.8, s * 1.2)), p + Vector3(0, s * 0.35, 0)))
			bc.append(Color(0.22, 0.48, 0.2).lightened(_rng.randf_range(-0.05, 0.12)))
	_mm(World3DView._lumpy(41, 0.3, 9, 5, 0.5), rocks, rc, World3DView._detail_mat(Vector3(1.5, 1.5, 1.5), 0.1, 0.6, 8.0))
	_mm(World3DView._lumpy(53, 0.3, 10, 6, 0.4), bushes, bc, World3DView._detail_mat(Vector3(1.6, 1.6, 1.6), 0.15, 0.7, 6.0))


## Cerca de madera sobre las vallas invisibles: postes y dos tablas.
func _fence() -> void:
	# Cercado de madera de rancho: postes redondos algo irregulares, tres travesaños y, cada
	# cierto trecho, una lona publicitaria en morado y blanco.
	var post := CylinderMesh.new()
	post.top_radius = 0.07
	post.bottom_radius = 0.085
	post.height = 1.35
	post.radial_segments = 8
	var rail := BoxMesh.new()
	rail.size = Vector3(0.05, 0.11, 1.0)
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
	var wood := Color(0.6, 0.42, 0.26)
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
			posts.append(Transform3D(tilt * Basis(Vector3.UP, randf() * TAU), p + Vector3(0, 0.62, 0)))
			post_c.append(wood.darkened(randf() * 0.25))
			if prev != Vector3.INF and prev.distance_to(p) < 7.0:
				run += 1
				var d: Vector3 = p - prev
				for h in [0.35, 0.72, 1.08]:
					var sag := randf_range(-0.03, 0.03)
					rails.append(Transform3D(_rail_basis(d + Vector3(0, sag, 0)), (prev + p) * 0.5 + Vector3(0, h, 0)))
					rail_c.append(wood.lightened(0.05).darkened(randf() * 0.22))
				if run % 9 < 3:
					var bb := _rail_basis(d)
					banners.append(Transform3D(bb, (prev + p) * 0.5 + Vector3(0, 0.72, 0) - right * s * 0.06))
					banner_c.append(Color(0.5, 0.2, 0.95) if run % 9 != 1 else Color(0.97, 0.97, 0.97))
			else:
				run = 0
			prev = p
	var wm := World3DView._detail_mat(Vector3(1.5, 0.15, 1.5), 0.06, 0.65, 4.0)
	_mm(post, posts, post_c, wm, true, 140.0)
	_mm(rail, rails, rail_c, wm, true, 140.0)
	var bm := StandardMaterial3D.new()
	bm.vertex_color_use_as_albedo = true
	bm.roughness = 0.7
	_mm(banner, banners, banner_c, bm, false, 140.0)


## Franjas de bosque denso a lo lejos (entre el campo y las montañas): sin sombras, muy baratas.
func _far_forest() -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.0
	cone.height = 1.0
	cone.radial_segments = 6
	cone.rings = 1
	var blob := World3DView._lumpy(5, 0.2, 7, 4, 0.3)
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
		var col := Color(0.12, 0.27, 0.12).lerp(Color(0.2, 0.35, 0.15), randf())
		if randf() < 0.6:
			pines.append(Transform3D(Basis.from_scale(Vector3(h * 0.28, h, h * 0.28)), Vector3(x, y + h * 0.5 + 1.0, z)))
			pc.append(col)
		else:
			var r := h * 0.4
			leafy.append(Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(r, r * 0.9, r)), Vector3(x, y + r * 0.9, z)))
			lc.append(col.lightened(0.08))
	var m := World3DView._detail_mat(Vector3(0.3, 0.3, 0.3), 0.1, 0.75, 3.0)
	_mm(cone, pines, pc, m, false)
	_mm(blob, leafy, lc, m, false)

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


## Nubes de algodón (como en la pista clásica), altas y repartidas alrededor del circuito.
func _clouds() -> void:
	var xfs: Array[Transform3D] = []
	var cols: Array[Color] = []
	for i in 26:
		var ang := randf() * TAU
		var rad := randf_range(90.0, 380.0)
		var c := Vector3(cos(ang) * rad, randf_range(60.0, 110.0), sin(ang) * rad - 40.0)
		for k in randi_range(5, 9):
			var r := randf_range(5.0, 11.0)
			var off := Vector3(randf_range(-14.0, 14.0), randf_range(-1.5, 3.5), randf_range(-7.0, 7.0))
			xfs.append(Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(r * 1.4, r * 0.6, r)), c + off))
			cols.append(Color(0.96, 0.96, 0.98).darkened(randf() * 0.08 + (0.12 if off.y < 0.0 else 0.0)))
	var m := World3DView._mat(Color.WHITE, 1.0)
	m.vertex_color_use_as_albedo = true
	m.emission_enabled = true
	m.emission = Color(0.24, 0.24, 0.25)
	_mm(World3DView._lumpy(11, 0.25, 14, 8), xfs, cols, m, false)