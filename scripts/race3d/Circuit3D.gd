class_name Circuit3D
extends Node3D
## Circuito cerrado de motocross generado por código: trazado suave (Catmull-Rom) por puntos de
## control, perfil de alturas con mesa de salto, lomas (whoops), doble salto, escalón, charco de
## lodo y peraltes en las curvas. La pista y sus taludes tienen colisión de malla; el suelo
## alrededor es plano y unas vallas invisibles mantienen la moto dentro.

const HALF_W := 8.5          ## m: medio ancho de la pista.
const STEP := 1.0            ## m entre secciones.
const BANK_MAX := 0.12       ## rad de peralte máximo.
const WALL_H := 14.0         ## m que sube la valla invisible sobre la pista.
const WALL_T := 1.6          ## m de grosor de la valla invisible.
const GROUND_MARGIN := 140.0 ## m de campo alrededor del trazado (después vienen las montañas).
## Charcos en la pista: (fracción de la vuelta, desplazamiento lateral, medio largo, medio ancho).
const PUDDLES := [
	Vector4(0.2, -3.0, 3.6, 1.8), Vector4(0.27, 3.5, 2.4, 1.4), Vector4(0.45, 0.5, 4.5, 2.5),
	Vector4(0.6, -4.0, 2.8, 1.4), Vector4(0.75, 1.5, 5.0, 3.0), Vector4(0.82, 3.0, 3.0, 1.8),
	Vector4(0.9, -1.5, 2.0, 1.2), Vector4(0.95, 4.0, 2.6, 1.5),
]

## Trazado (x, z) en metros, en el sentido de la carrera (unos 1,7 km por vuelta).
const CONTROL := [
	Vector2(0, 0), Vector2(110, 0), Vector2(165, 12), Vector2(205, -10), Vector2(225, -55),
	Vector2(210, -100), Vector2(170, -115), Vector2(135, -95), Vector2(110, -60), Vector2(75, -50),
	Vector2(50, -80), Vector2(60, -125), Vector2(95, -150), Vector2(140, -165), Vector2(185, -185),
	Vector2(200, -225), Vector2(170, -260), Vector2(115, -265), Vector2(60, -240), Vector2(10, -250),
	Vector2(-40, -270), Vector2(-95, -255), Vector2(-120, -215), Vector2(-100, -175), Vector2(-60, -160),
	Vector2(-35, -125), Vector2(-60, -95), Vector2(-110, -100), Vector2(-160, -120), Vector2(-200, -95),
	Vector2(-215, -50), Vector2(-195, -5), Vector2(-150, 20), Vector2(-95, 25), Vector2(-45, 15),
]

var points: PackedVector3Array = PackedVector3Array()   ## Centro de la pista cada STEP m.
var dists: PackedFloat32Array = PackedFloat32Array()
var length: float = 0.0
var curve := Curve3D.new()
var mud_from: float = 0.0
var mud_to: float = 0.0
var _banks: PackedFloat32Array = PackedFloat32Array()
var world_center := Vector2.ZERO   ## Centro del trazado (el campo y las montañas giran en torno a él).
var world_r: float = 0.0             ## Radio que abarca todo el trazado.
var _rng := RandomNumberGenerator.new()
var _cnoise: FastNoiseLite
var meadow_tex: Array = []   ## Texturas del prado (las usa también el pasto de los taludes).

const GRASS := Color(0.135, 0.2, 0.06)
const DRY_GRASS := Color(0.27, 0.255, 0.115)
const EDGE_DIRT := Color(0.2, 0.125, 0.07)


func build(visual: bool) -> void:
	_rng.seed = 7
	_cnoise = FastNoiseLite.new()
	_cnoise.seed = 5
	_cnoise.frequency = 0.03
	meadow_tex = [noise_tex(0.09, 17, 256), noise_tex(0.015, 23, 256)]
	_sample_centerline()
	_build_track(visual)
	_build_ground(visual)
	_build_walls()
	_build_mud()


# --- Trazado ------------------------------------------------------------------

static func _catmull(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


func _sample_centerline() -> void:
	# Curva densa en 2D y luego remuestreo cada STEP m exactos.
	var dense: Array[Vector2] = []
	var n := CONTROL.size()
	for i in n:
		var p0: Vector2 = CONTROL[(i - 1 + n) % n]
		var p1: Vector2 = CONTROL[i]
		var p2: Vector2 = CONTROL[(i + 1) % n]
		var p3: Vector2 = CONTROL[(i + 2) % n]
		for k in 40:
			dense.append(_catmull(p0, p1, p2, p3, k / 40.0))
	dense.append(dense[0])
	var flat: Array[Vector2] = [dense[0]]
	var carry := 0.0
	for i in range(1, dense.size()):
		var a := dense[i - 1]
		var b := dense[i]
		var seg := a.distance_to(b)
		var pos := STEP - carry
		while pos <= seg:
			flat.append(a.lerp(b, pos / seg))
			pos += STEP
		carry = seg - (pos - STEP)
	length = flat.size() * STEP
	var lo := flat[0]
	var hi := flat[0]
	for p in flat:
		lo = lo.min(p)
		hi = hi.max(p)
	world_center = (lo + hi) * 0.5
	world_r = maxf(hi.x - lo.x, hi.y - lo.y) * 0.5 + HALF_W
	# Features a lo largo de la vuelta (en metros desde la salida).
	mud_from = length * 0.66
	mud_to = mud_from + 22.0
	points.resize(flat.size())
	dists.resize(flat.size())
	_banks.resize(flat.size())
	for i in flat.size():
		var d := i * STEP
		points[i] = Vector3(flat[i].x, height_at(d), flat[i].y)
		dists[i] = d
	# Peralte según la curvatura (girando a la derecha, el borde derecho baja).
	for i in flat.size():
		var a := flat[(i - 4 + flat.size()) % flat.size()]
		var b := flat[i]
		var c := flat[(i + 4) % flat.size()]
		var h0 := (b - a).angle()
		var h1 := (c - b).angle()
		var turn := wrapf(h1 - h0, -PI, PI) / 8.0      # rad/m (+ = a la derecha en x,z)
		_banks[i] = clampf(turn * 9.0, -BANK_MAX, BANK_MAX)
	# Suaviza el peralte.
	var sm := _banks.duplicate()
	for i in flat.size():
		var acc := 0.0
		for k in range(-6, 7):
			acc += sm[(i + k + flat.size()) % flat.size()]
		_banks[i] = acc / 13.0
	# En las curvas peraltadas la pista sube: el borde interior queda a la altura de siempre y
	# el exterior forma la berma (si no, el borde interior se hundía bajo el prado).
	for i in flat.size():
		points[i].y += absf(sin(_banks[i])) * HALF_W
	curve.bake_interval = 1.0
	for p in points:
		curve.add_point(p)
	curve.add_point(points[0])


## Rampa lineal de 0 a 1 entre a y b.
static func _ramp(d: float, a: float, b: float) -> float:
	return clampf((d - a) / (b - a), 0.0, 1.0)


## Altura (m) de la pista a `d` metros de la salida.
func height_at(d: float) -> float:
	var h := 0.0
	# 1) Mesa de salto tras la recta de salida.
	h += 2.4 * _ramp(d, 30.0, 37.0) * (1.0 - _ramp(d, 50.0, 60.0))
	# 2) Lomas (whoops): una tanda tras la salida y otra en la recta del oeste.
	if d > 100.0 and d < 140.0:
		h += 0.4 * (0.5 - 0.5 * cos((d - 100.0) / 6.0 * TAU))
	var w2 := length * 0.8
	if d > w2 and d < w2 + 42.0:
		h += 0.45 * (0.5 - 0.5 * cos((d - w2) / 6.0 * TAU))
	# Segunda mesa de salto, más larga.
	var t2 := length * 0.44
	h += 2.0 * _ramp(d, t2, t2 + 8.0) * (1.0 - _ramp(d, t2 + 24.0, t2 + 34.0))
	# 3) Doble salto: despegue y aterrizaje separados por un hueco.
	var dj := length * 0.36
	h += 2.2 * _ramp(d, dj, dj + 7.0) * (1.0 - _ramp(d, dj + 7.0, dj + 10.0))
	h += 2.0 * _ramp(d, dj + 16.0, dj + 24.0) * (1.0 - _ramp(d, dj + 24.0, dj + 34.0))
	# 4) Escalón (step-up) con meseta y bajada suave.
	var su := length * 0.52
	h += 1.6 * _ramp(d, su, su + 6.0) * (1.0 - _ramp(d, su + 20.0, su + 32.0))
	# 5) Charco de lodo: la pista baja un poco.
	if mud_to > 0.0:
		h -= 0.25 * _ramp(d, mud_from - 4.0, mud_from) * (1.0 - _ramp(d, mud_to, mud_to + 4.0))
	# Ondulación suave en toda la vuelta (nunca bajo el suelo).
	h += 0.2 * (0.5 + 0.5 * sin(d * 0.045))
	return h + 0.08


func _index_at(d: float) -> int:
	return posmod(int(round(d / STEP)), points.size())


## Posición y orientación (−Z adelante) del centro de la pista a `d` m.
func transform_at(d: float, lateral: float = 0.0) -> Transform3D:
	var i := _index_at(d)
	var p := points[i]
	var q := points[(i + 3) % points.size()]
	var fwd := Vector3(q.x - p.x, 0, q.z - p.z).normalized()
	var right := fwd.cross(Vector3.UP)
	var basis := Basis(right, Vector3.UP, -fwd)
	return Transform3D(basis, p + right * lateral)


## Distancia recorrida (0..length) del punto más cercano del trazado.
func offset_of(pos: Vector3) -> float:
	return curve.get_closest_offset(pos)


func bank_at(d: float) -> float:
	return _banks[_index_at(d)]


# --- Malla de la pista con taludes (visual y colisión) ------------------------

func _build_track(visual: bool) -> void:
	var n := points.size()
	var cols := [-1.0, -0.5, 0.0, 0.5, 1.0]
	var rows: Array = []
	var rights: Array[Vector3] = []
	for i in n:
		var p := points[i]
		var q := points[(i + 1) % n]
		var o := points[(i - 1 + n) % n]
		var fwd := Vector3(q.x - o.x, 0, q.z - o.z).normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		var bank := _banks[i]
		rights.append(right)
		var row: Array = []
		# Talud izquierdo, superficie y talud derecho.
		for c in cols:
			var lat: float = c * HALF_W
			row.append(p + right * lat + Vector3(0, -sin(bank) * lat, 0))
		var le: Vector3 = row[0]
		var re: Vector3 = row[row.size() - 1]
		var out_l := maxf(le.y, 0.0) * 1.4 + 0.6
		var out_r := maxf(re.y, 0.0) * 1.4 + 0.6
		row.push_front(le - right * out_l + Vector3(0, -le.y - 0.05, 0))
		row.push_back(re + right * out_r + Vector3(0, -re.y - 0.05, 0))
		rows.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var dirt := Color(0.3, 0.21, 0.14)
	var side := Color(0.27, 0.19, 0.13)
	var mud := Color(0.24, 0.16, 0.09)
	for i in n:
		var r0: Array = rows[i]
		var r1: Array = rows[(i + 1) % n]
		var d := i * STEP
		var wet := 1.0 - clampf(minf(absf(d - mud_from), absf(d - mud_to)) / 10.0, 0.0, 1.0) if d < mud_from or d > mud_to else 1.0
		for j in r0.size() - 1:
			var col := side if (j == 0 or j == r0.size() - 2) else dirt
			if j == 2 or j == 3:
				col = col.darkened(0.06)   # trazadas del centro, más compactas
			col = col.lerp(mud, wet * 0.8)
			var a: Vector3 = r0[j]
			var b: Vector3 = r1[j]
			var c: Vector3 = r1[j + 1]
			var e: Vector3 = r0[j + 1]
			var p0 := points[i]
			var p1 := points[(i + 1) % n]
			var r_0 := rights[i]
			var r_1 := rights[(i + 1) % n]
			var uvs := {a: Vector2((a - p0).dot(r_0), d), e: Vector2((e - p0).dot(r_0), d), b: Vector2((b - p1).dot(r_1), d + STEP), c: Vector2((c - p1).dot(r_1), d + STEP)}
			for v in [a, c, e, a, b, c]:
				st.set_color(col)
				st.set_uv(uvs[v])
				st.add_vertex(v)
				faces.append(v)
	var body := StaticBody3D.new()
	body.name = "Track"
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	if visual:
		var mi := MeshInstance3D.new()
		mi.mesh = _visual_track_mesh(rights)
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/dirt_track.gdshader")
		sm.set_shader_parameter("grain", noise_tex(0.08, 3, 256))
		sm.set_shader_parameter("clods", noise_tex(0.02, 9, 256))
		sm.set_shader_parameter("half_w", HALF_W)
		sm.set_shader_parameter("n_fine", normal_tex(0.09, 5, 512, 6.0))
		var cells := normal_tex(0.12, 13, 512, 1.0, true)
		cells.as_normal_map = false
		sm.set_shader_parameter("stones", cells)
		var pd: Array[Vector4] = []
		for f in PUDDLES:
			pd.append(Vector4(length * f.x, f.y, f.z, f.w))
		sm.set_shader_parameter("puddles", pd)
		sm.set_shader_parameter("puddle_count", pd.size())
		sm.set_shader_parameter("mud_range", Vector2(mud_from, mud_to))
		sm.set_shader_parameter("m_grain", meadow_tex[0])
		sm.set_shader_parameter("m_patches", meadow_tex[1])
		mi.material_override = sm
		body.add_child(mi)


## Suelo plano (colisión) y terreno visual con lomas que crecen lejos de la pista.
func _build_ground(visual: bool) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1200, 2, 1200)
	cs.shape = bs
	cs.position = Vector3(0, -1.0, 0)
	body.add_child(cs)
	add_child(body)
	if not visual:
		return
	var cell := 3.0
	var half := world_r + GROUND_MARGIN
	var x0 := world_center.x - half
	var z0 := world_center.y - half
	var nx := int(half * 2.0 / cell) + 1
	var nz := nx
	# Distancia aproximada a la pista por celdas (sellos alrededor de cada punto del trazado).
	var near := PackedFloat32Array()
	near.resize(nx * nz)
	near.fill(60.0)
	var near_y := PackedFloat32Array()   # altura de la pista más cercana: el terreno pasa por debajo
	near_y.resize(nx * nz)
	for k in range(0, points.size(), 2):
		var p := points[k]
		var ci := int((p.x - x0) / cell)
		var cj := int((p.z - z0) / cell)
		var r := 20
		for di in range(-r, r + 1):
			for dj in range(-r, r + 1):
				var ii := ci + di
				var jj := cj + dj
				if ii < 0 or jj < 0 or ii >= nx or jj >= nz:
					continue
				var dd := Vector2(x0 + ii * cell - p.x, z0 + jj * cell - p.z).length()
				var idx := ii * nz + jj
				if dd < near[idx]:
					near[idx] = dd
					near_y[idx] = _surface_height(k, Vector3(x0 + ii * cell, 0, z0 + jj * cell))
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var V: Array = []
	var C: Array = []
	for i in nx:
		var vr: Array = []
		var cr: Array = []
		for j in nz:
			var x := x0 + i * cell
			var z := z0 + j * cell
			var d: float = near[i * nz + j]
			var k := smoothstep(20.0, 60.0, d)
			var y := -0.02 + k * (noise.get_noise_2d(x, z) * 0.5 + 0.5) * 9.0
			if d < HALF_W + 12.0:
				y = minf(y, near_y[i * nz + j] - 0.06)   # bajo la pista; pegado al talud
			vr.append(Vector3(x, y, z))
			cr.append(ground_color(x, z, d))
		V.append(vr)
		C.append(cr)
	for i in nx - 1:
		for j in nz - 1:
			World3DView._quad4(st, V[i][j], V[i + 1][j], V[i + 1][j + 1], V[i][j + 1], C[i][j], C[i + 1][j], C[i + 1][j + 1], C[i][j + 1])   # cara hacia arriba
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var gm := ShaderMaterial.new()
	gm.shader = load("res://shaders/meadow.gdshader")
	gm.set_shader_parameter("grain", meadow_tex[0])
	gm.set_shader_parameter("patches", meadow_tex[1])
	mi.material_override = gm
	add_child(mi)
	_near = near
	_grid = {"x0": x0, "z0": z0, "cell": cell, "nx": nx, "nz": nz}
	_ground_v = V
	# Distancia lejana (más allá de lo sellado) en una rejilla gruesa: para repartir granjas y bosques.
	_far_cell = 15.0
	_far_n = int(half * 2.0 / _far_cell) + 1
	_far.resize(_far_n * _far_n)
	for i in _far_n:
		for j in _far_n:
			var q := Vector2(x0 + i * _far_cell, z0 + j * _far_cell)
			var best := INF
			for k in range(0, points.size(), 6):
				best = minf(best, q.distance_squared_to(Vector2(points[k].x, points[k].z)))
			_far[i * _far_n + j] = sqrt(best)


var _near := PackedFloat32Array()
var _far := PackedFloat32Array()
var _far_cell: float = 15.0
var _far_n: int = 0
var _grid: Dictionary = {}
var _ground_v: Array = []


## Distancia aproximada a la pista y altura del terreno visual en (x, z).
func near_track(x: float, z: float) -> float:
	if _near.is_empty():
		return 60.0
	var i := clampi(int(round((x - float(_grid.x0)) / float(_grid.cell))), 0, int(_grid.nx) - 1)
	var j := clampi(int(round((z - float(_grid.z0)) / float(_grid.cell))), 0, int(_grid.nz) - 1)
	var dn: float = _near[i * int(_grid.nz) + j]
	if dn < 58.0 or _far.is_empty():
		return dn
	var fi := clampi(int(round((x - float(_grid.x0)) / _far_cell)), 0, _far_n - 1)
	var fj := clampi(int(round((z - float(_grid.z0)) / _far_cell)), 0, _far_n - 1)
	return maxf(58.0, _far[fi * _far_n + fj])


func ground_y(x: float, z: float) -> float:
	if _ground_v.is_empty():
		return 0.0
	# Interpolada entre los vértices de la celda (los caminos y objetos quedan pegados al suelo).
	var fx := clampf((x - float(_grid.x0)) / float(_grid.cell), 0.0, float(_grid.nx) - 1.001)
	var fz := clampf((z - float(_grid.z0)) / float(_grid.cell), 0.0, float(_grid.nz) - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var y00: float = (_ground_v[i][j] as Vector3).y
	var y10: float = (_ground_v[i + 1][j] as Vector3).y
	var y01: float = (_ground_v[i][j + 1] as Vector3).y
	var y11: float = (_ground_v[i + 1][j + 1] as Vector3).y
	return lerpf(lerpf(y00, y10, tx), lerpf(y01, y11, tx), tz)


## Vallas invisibles a los lados (la cerca de madera visible va encima). Son una pared continua
## y lisa (sin esquinas entre tramos donde engancharse) y sin fricción: la moto que la toca
## resbala a lo largo en vez de frenarse en seco y volcar.
func _build_walls() -> void:
	var body := StaticBody3D.new()
	body.name = "Walls"
	var pm := PhysicsMaterial.new()
	pm.friction = 0.0
	pm.bounce = 0.0
	body.physics_material_override = pm
	add_child(body)
	# Tramos cortos y solapados que siguen la curva: el lado interior queda casi liso.
	var seg := 2
	for i in range(0, points.size(), seg):
		var a := points[i]
		var b := points[(i + seg) % points.size()]
		var fwd := Vector3(b.x - a.x, 0, b.z - a.z)
		var seg_len := fwd.length()
		if seg_len < 0.1:
			continue
		fwd /= seg_len
		var right := fwd.cross(Vector3.UP)
		for s: float in [-1.0, 1.0]:
			var edge_h := maxf(a.y, b.y)
			var bs := BoxShape3D.new()
			# Alta (nadie la salta en un salto) y gruesa (no se atraviesa a toda velocidad).
			bs.size = Vector3(WALL_T, edge_h + WALL_H + 0.6, seg_len + 1.2)
			var mid := (a + b) * 0.5
			var pos: Vector3 = Vector3(mid.x, (edge_h + WALL_H + 0.6) * 0.5 - 0.6, mid.z) + right * (HALF_W + 0.15 + WALL_T * 0.5) * s
			if _hits_track(pos, i):
				continue
			var cs := CollisionShape3D.new()
			cs.shape = bs
			cs.transform = Transform3D(Basis(right, Vector3.UP, -fwd), pos)
			body.add_child(cs)


## ¿Una valla en pos invadiría otro tramo de la pista (curvas cerradas)?
func _hits_track(pos: Vector3, near_i: int) -> bool:
	for k in range(-40, 41, 2):
		var p := points[posmod(near_i + k, points.size())]
		if Vector2(p.x - pos.x, p.z - pos.z).length() < HALF_W + WALL_T * 0.5 + 0.2:
			return true
	return false


## Zona de lodo y charcos: menos agarre mientras la moto está dentro.
func _build_mud() -> void:
	var mid_d := (mud_from + mud_to) * 0.5
	var xf := transform_at(mid_d)
	var area := Area3D.new()
	area.name = "Mud"
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(HALF_W * 2.0, 2.0, mud_to - mud_from)
	cs.shape = bs
	area.add_child(cs)
	area.transform = xf
	add_child(area)
	area.body_entered.connect(func(b: Node3D) -> void:
		if b is Bike3D:
			(b as Bike3D).surface_grip = 0.62)
	area.body_exited.connect(func(b: Node3D) -> void:
		if b is Bike3D:
			(b as Bike3D).surface_grip = 1.0)
	# Charcos: algo menos de agarre y salpicaduras al cruzarlos.
	for f: Vector4 in PUDDLES:
		var pa := Area3D.new()
		var pcs := CollisionShape3D.new()
		var pbs := BoxShape3D.new()
		pbs.size = Vector3(f.w * 1.6, 2.0, f.z * 1.6)
		pcs.shape = pbs
		pa.add_child(pcs)
		pa.transform = transform_at(length * f.x, f.y)
		add_child(pa)
		pa.body_entered.connect(func(b: Node3D) -> void:
			if b is Bike3D:
				(b as Bike3D).surface_grip = 0.85)
		pa.body_exited.connect(func(b: Node3D) -> void:
			if b is Bike3D:
				(b as Bike3D).surface_grip = 1.0)
	# El aspecto del lodo lo dibuja el shader de la pista (sigue el peralte, sin bordes).


## Textura de ruido repetible (0..1) para los shaders de tierra y prado.
static func noise_tex(freq: float, seed_v: int, size: int) -> NoiseTexture2D:
	var nz := FastNoiseLite.new()
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nz.frequency = freq
	nz.seed = seed_v
	nz.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = nz
	return t

## Mapa de normales a partir de ruido (relieve fino sin texturas externas).
static func normal_tex(freq: float, seed_v: int, size: int, strength: float, cellular: bool = false) -> NoiseTexture2D:
	var t := noise_tex(freq, seed_v, size)
	if cellular:
		var nz := t.noise as FastNoiseLite
		nz.noise_type = FastNoiseLite.TYPE_CELLULAR
		nz.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
		nz.fractal_octaves = 1
	t.as_normal_map = true
	t.bump_strength = strength
	return t


## Altura del terreno bajo la pista (con peralte) o de su talud cerca del punto k del trazado:
## el terreno visual se pega justo debajo y la pista no parece flotar.
func _surface_height(k: int, g: Vector3) -> float:
	var n := points.size()
	var p := points[k]
	var q := points[(k + 1) % n]
	var o := points[(k - 1 + n) % n]
	var right := Vector3(q.x - o.x, 0, q.z - o.z).normalized().cross(Vector3.UP)
	var lat := Vector3(g.x - p.x, 0, g.z - p.z).dot(right)
	var bank := _banks[k]
	if absf(lat) <= HALF_W + 0.5:
		return p.y - sin(bank) * lat - 1.2   # oculto bajo la pista: bien abajo (baches)
	var edge := p.y - sin(bank) * signf(lat) * HALF_W
	return shoulder_y(edge, (absf(lat) - HALF_W) / shoulder_w(edge))


## Ancho (m) del talud que baja del borde de la pista al campo: más tendido cuanto más alto.
static func shoulder_w(edge_y: float) -> float:
	return maxf(edge_y, 0.0) * 1.9 + 1.6


## Altura del talud a una fracción t (0 = borde, 1 = pie): redondeado arriba y abajo, como
## la tierra asentada con los años.
static func shoulder_y(edge_y: float, t: float) -> float:
	return lerpf(edge_y, -0.05, smoothstep(0.0, 1.0, clampf(t, 0.0, 1.0)))


## Color base del suelo (vértices): pasto con zonas secas y tierra que se derrama junto a la pista.
func ground_color(x: float, z: float, d: float) -> Color:
	d = minf(d, 60.0)   # la rejilla del suelo no mide más allá
	var pc := _cnoise.get_noise_2d(x, z) * 0.5 + 0.5
	var c := GRASS.lerp(DRY_GRASS, smoothstep(0.55, 0.85, pc) * 0.6).darkened(smoothstep(20.0, 60.0, d) * 0.12)
	var spill := 1.0 - smoothstep(HALF_W + 0.5, HALF_W + 3.0 + pc * 3.5, d)
	c = c.lerp(EDGE_DIRT, spill * 0.55)
	c.a = smoothstep(45.0, 75.0, d)   # lejos de la pista: campos de cultivo
	return c


## Malla visual fina de la pista: roderas en la trazada, cordones de tierra suelta junto a
## los bordes, berma más alta por fuera de las curvas y baches pequeños. La colisión usa la
## malla gruesa (lisa); la diferencia es de pocos centímetros. Los taludes bajan al campo con
## un perfil redondeado; su color de vértice es el del prado (el sombreador hace crecer el
## pasto por ellos) y UV2.x dice cuánto se ha bajado (0 en el borde, 1 al pie).
func _visual_track_mesh(rights: Array[Vector3]) -> ArrayMesh:
	var n := points.size()
	var bumps := FastNoiseLite.new()
	bumps.seed = 23
	bumps.frequency = 0.25
	var cols := 28
	var slope_t: Array[float] = [0.1, 0.24, 0.42, 0.62, 0.82, 1.0]
	var rows: Array = []
	var colors: Array = []
	var downs: Array = []
	for i in n:
		var p := points[i]
		var right := rights[i]
		var bank := _banks[i]
		var d := i * STEP
		var wet := 1.0 if d >= mud_from and d <= mud_to else 1.0 - clampf(minf(absf(d - mud_from), absf(d - mud_to)) / 10.0, 0.0, 1.0)
		var row: Array = []
		for c in cols + 1:
			var lat := lerpf(-HALF_W, HALF_W, float(c) / cols)
			row.append(p + right * lat + Vector3(0, -sin(bank) * lat + _relief(d, lat, bank, wet, bumps), 0))
		var down: Array = []
		down.resize(row.size())
		down.fill(0.0)
		for s: float in [-1.0, 1.0]:
			var edge: Vector3 = row[0] if s < 0.0 else row[cols]
			var w := shoulder_w(edge.y)
			for t in slope_t:
				var v := edge + right * s * w * t
				v.y = shoulder_y(edge.y, t) + bumps.get_noise_2d(d * 0.7, s * 40.0 + t * 9.0) * 0.07 * sin(PI * t)
				if s < 0.0:
					row.push_front(v)
					down.push_front(t)
				else:
					row.push_back(v)
					down.push_back(t)
		var crow: Array = []
		for v: Vector3 in row:
			crow.append(ground_color(v.x, v.z, absf((v - p).dot(right))))
		rows.append(row)
		colors.append(crow)
		downs.append(down)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var i1 := (i + 1) % n
		var r0: Array = rows[i]
		var r1: Array = rows[i1]
		var d0 := i * STEP
		var d1 := d0 + STEP
		for j in r0.size() - 1:
			var vs: Array = [r0[j], r1[j], r1[j + 1], r0[j + 1]]
			var cs: Array = [colors[i][j], colors[i1][j], colors[i1][j + 1], colors[i][j + 1]]
			var ts: Array = [downs[i][j], downs[i1][j], downs[i1][j + 1], downs[i][j + 1]]
			var ds := [d0, d1, d1, d0]
			var ps := [points[i], points[i1], points[i1], points[i]]
			var rs := [rights[i], rights[i1], rights[i1], rights[i]]
			for q in [0, 2, 3, 0, 1, 2]:
				st.set_color(cs[q])
				st.set_uv2(Vector2(ts[q], 0.0))
				var v: Vector3 = vs[q]
				st.set_uv(Vector2((v - (ps[q] as Vector3)).dot(rs[q]), ds[q]))
				st.add_vertex(v)
	st.index()
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


## Relieve (m) sobre la superficie lisa de la pista en (distancia, lateral).
func _relief(d: float, lat: float, bank: float, wet: float, bumps: FastNoiseLite) -> float:
	var a := absf(lat)
	var wob := sin(d * 0.07) * 0.6 + sin(d * 0.023 + 1.0) * 0.9
	var rut := 0.0
	for c: float in [2.0, 4.6]:
		var x := absf(lat + wob) - c
		rut -= exp(-x * x / 0.12) * (0.05 + 0.08 * wet)
	# Cordón de tierra suelta junto al borde; más alto por fuera de la curva (berma).
	var outer := 1.0 if signf(lat) == -signf(bank) else 0.0
	var b := (a - (HALF_W - 0.9)) / 0.55
	var berm := exp(-b * b) * (0.12 + 0.28 * outer * absf(bank) / BANK_MAX)
	var bump := bumps.get_noise_2d(d, lat * 0.8) * 0.045 * (1.0 - smoothstep(HALF_W - 2.0, HALF_W, a))
	return rut + berm + bump
