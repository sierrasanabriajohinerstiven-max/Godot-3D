class_name Roads3D
extends Node3D
## Carreteras del campo alrededor del circuito: una carretera asfaltada de dos carriles que lo
## rodea (líneas pintadas, arcén de grava, postes de luz con cables y buzones) y caminos de grava
## hasta las granjas. Solo visuales: las vallas no dejan salir de la pista.

const ROAD_HALF := 3.5     ## m: medio ancho del asfalto.
const SHOULDER := 1.3      ## m de arcén de grava a cada lado.
const GAP := 80.0          ## m entre la pista y la carretera.
const STEP := 2.0          ## m entre secciones de la cinta.
const POLE_EVERY := 46.0   ## m entre postes de luz.
const GRASS_EDGE := 2.2   ## m de cinta extra donde el pasto del campo invade la grava.

var circuit: Circuit3D
var ring := PackedVector3Array()   ## Centro de la carretera (y = suelo), cada STEP m, cerrada.
var lanes: Array[PackedVector3Array] = []
var _noise: NoiseTexture2D


func build(p_circuit: Circuit3D) -> void:
	circuit = p_circuit
	_noise = Circuit3D.noise_tex(0.05, 31, 256)
	ring = _plan_ring()
	add_child(_ribbon(ring, ROAD_HALF + SHOULDER + GRASS_EDGE, 0.04, _mat(true, ROAD_HALF + SHOULDER), true))
	add_child(_ribbon(ring, ROAD_HALF, 0.07, _mat(false, ROAD_HALF), true))
	_poles()


## Puntos (x, z) por los que pasa algún camino, para que no crezcan árboles ni se construya encima.
func keep_points(lanes_only: bool = false) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(0, 0 if lanes_only else ring.size(), 3):
		out.append(Vector3(ring[i].x, ring[i].z, ROAD_HALF + SHOULDER + 3.0))
	for l in lanes:
		for i in range(0, l.size(), 2):
			out.append(Vector3(l[i].x, l[i].z, 4.0))
	return out


## Camino de grava desde la puerta de una granja hasta la carretera, con buzón en el cruce.
func add_lane(from: Vector3, out_dir: Vector3) -> void:
	var best := 0
	var bd := INF
	for i in range(0, ring.size(), 2):
		var dd := Vector2(ring[i].x - from.x, ring[i].z - from.z).length_squared()
		if dd < bd:
			bd = dd
			best = i
	var to := ring[best]
	if sqrt(bd) > 140.0:
		return
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var ctrl := a + Vector2(out_dir.x, out_dir.z).normalized() * minf(a.distance_to(b) * 0.4, 25.0)
	var pts := PackedVector3Array()
	var n := maxi(4, int(a.distance_to(b) / STEP))
	for k in n + 1:
		var t := float(k) / n
		var p := a.lerp(ctrl, t).lerp(ctrl.lerp(b, t), t)   # Bézier cuadrática
		if circuit.near_track(p.x, p.y) < Circuit3D.HALF_W + 14.0:
			return   # nunca cruza la pista
		pts.append(Vector3(p.x, 0, p.y))
	lanes.append(pts)
	add_child(_ribbon(pts, 1.9 + GRASS_EDGE, 0.05, _mat(true, 1.9), false))
	# Buzón junto a la carretera.
	var side := (Vector2(from.x, from.z) - b).normalized()
	var mp := b + side * (ROAD_HALF + SHOULDER + 0.6) + Vector2(-side.y, side.x) * 2.6
	var k2 := Buildings3D.Kit.new()
	var gy := circuit.ground_y(mp.x, mp.y)
	k2.box(Buildings3D.mat(Buildings3D.PLANKS, Color(0.42, 0.36, 0.3)), Vector3(mp.x, gy + 0.55, mp.y), Vector3(0.1, 1.1, 0.1))
	k2.box(Buildings3D.mat(Buildings3D.METAL, Color(0.25, 0.26, 0.27)), Vector3(mp.x, gy + 1.18, mp.y), Vector3(0.24, 0.24, 0.48), atan2(side.x, side.y))
	add_child(k2.build())


## Recorrido de la carretera: un anillo suave a GAP m del borde más lejano del trazado en cada
## dirección, empujado hacia fuera donde se acerque demasiado a la pista.
func _plan_ring() -> PackedVector3Array:
	var c := circuit.world_center
	var bins := 96
	var reach := PackedFloat32Array()
	reach.resize(bins)
	reach.fill(0.0)
	for p in circuit.points:
		var v := Vector2(p.x, p.z) - c
		var b := int(posmod(int(floor((v.angle() + PI) / TAU * bins)), bins))
		for o in range(-2, 3):
			var bb := posmod(b + o, bins)
			reach[bb] = maxf(reach[bb], v.length())
	var r := PackedFloat32Array()
	r.resize(bins)
	for i in bins:
		r[i] = reach[i] + GAP
	for pass_i in 6:
		var sm := r.duplicate()
		for i in bins:
			sm[i] = maxf((r[posmod(i - 1, bins)] + r[i] * 2.0 + r[posmod(i + 1, bins)]) * 0.25, reach[i] + GAP * 0.85)
		r = sm
	var ctrl: Array[Vector2] = []
	for i in bins:
		var ang := (i + 0.5) / bins * TAU - PI
		ctrl.append(c + Vector2(cos(ang), sin(ang)) * r[i])
	var out := PackedVector3Array()
	var carry := 0.0
	for i in bins:
		var p0 := ctrl[posmod(i - 1, bins)]
		var p1 := ctrl[i]
		var p2 := ctrl[(i + 1) % bins]
		var p3 := ctrl[(i + 2) % bins]
		var prev := p1
		for k in range(1, 21):
			var q := Circuit3D._catmull(p0, p1, p2, p3, k / 20.0)
			var seg := prev.distance_to(q)
			var pos := STEP - carry
			while pos <= seg:
				var m := prev.lerp(q, pos / seg)
				out.append(Vector3(m.x, 0, m.y))
				pos += STEP
			carry = seg - (pos - STEP)
			prev = q
	return out


## Cinta pegada al terreno a lo largo de `path` (de ancho 2·half), en trozos para el recorte. Lleva
## el color del prado en los vértices para que el pasto del borde sea el mismo que el del campo.
func _ribbon(path: PackedVector3Array, half: float, lift: float, m: Material, closed: bool) -> Node3D:
	var root := Node3D.new()
	var cols := 11 if half > 5.0 else 7
	var n := path.size()
	var rows: Array = []
	var along := 0.0
	for i in n:
		var a := path[posmod(i - 1, n)] if (closed or i > 0) else path[i]
		var b := path[(i + 1) % n] if (closed or i < n - 1) else path[i]
		var t := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
		var right := t.cross(Vector3.UP)
		if i > 0:
			along += path[i].distance_to(path[i - 1])
		var row: Array = []
		for c in cols:
			var lat := lerpf(-half, half, float(c) / (cols - 1))
			var q := path[i] + right * lat
			q.y = circuit.ground_y(q.x, q.z) + lift
			row.append([q, Vector2(lat, along), circuit.ground_color(q.x, q.z, circuit.near_track(q.x, q.z))])
		rows.append(row)
	if closed:
		rows.append(rows[0])
	var chunk := 40
	var start := 0
	while start < rows.size() - 1:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var end := mini(start + chunk, rows.size() - 1)
		for i in range(start, end):
			var r0: Array = rows[i]
			var r1: Array = rows[i + 1]
			var v_fix := 0.0
			if closed and i + 1 == rows.size() - 1:
				v_fix = along + path[n - 1].distance_to(path[0])   # cierra el anillo sin saltar la UV
			for c in cols - 1:
				var quad := [r0[c], r0[c + 1], r1[c + 1], r1[c]]
				var pa: Vector3 = quad[0][0]
				var pb: Vector3 = quad[1][0]
				var pd: Vector3 = quad[3][0]
				var order := [0, 1, 2, 0, 2, 3] if (pb - pa).cross(pd - pa).y < 0.0 else [0, 2, 1, 0, 3, 2]
				for o: int in order:
					var e: Array = quad[o]
					var uv: Vector2 = e[1]
					if v_fix > 0.0 and o >= 2:
						uv.y = v_fix
					st.set_uv(uv)
					st.set_color(e[2])
					st.add_vertex(e[0])
		st.index()
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		start = end
	return root


func _mat(gravel: bool, half: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/road.gdshader")
	m.set_shader_parameter("gravel", gravel)
	m.set_shader_parameter("half_w", half)
	m.set_shader_parameter("noise", _noise)
	m.set_shader_parameter("m_grain", circuit.meadow_tex[0])
	m.set_shader_parameter("m_patches", circuit.meadow_tex[1])
	return m


## Postes de luz de madera por el lado de fuera, con cruceta, aisladores y tres cables colgando.
func _poles() -> void:
	var wood := Buildings3D.mat(Buildings3D.PLANKS, Color(0.36, 0.3, 0.24))
	var dark := Buildings3D.mat(Buildings3D.METAL, Color(0.12, 0.12, 0.13))
	var porcelain := Buildings3D.mat(Buildings3D.TRIM, Color(0.75, 0.78, 0.76))
	var every := int(POLE_EVERY / STEP)
	var tops: Array = []
	for i in range(0, ring.size(), every):
		var a := ring[posmod(i - 1, ring.size())]
		var b := ring[(i + 1) % ring.size()]
		var t := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
		var right := t.cross(Vector3.UP)
		var p := ring[i] + right * (ROAD_HALF + SHOULDER + 2.2)
		var away := Vector2(p.x, p.z) - circuit.world_center
		if Vector2(right.x, right.z).dot(away) < 0.0:
			p = ring[i] - right * (ROAD_HALF + SHOULDER + 2.2)
		p.y = circuit.ground_y(p.x, p.z)
		tops.append([p, t])
	var k := Buildings3D.Kit.new()
	var count := 0
	for idx in tops.size():
		var p: Vector3 = tops[idx][0]
		var t: Vector3 = tops[idx][1]
		k.rod(wood, p + Vector3(0, -0.5, 0), p + Vector3(0, 9.6, 0), 0.14, 8)
		var arm := Vector3(-t.z, 0, t.x)
		k.beam(wood, p + Vector3(0, 9.0, 0) - arm * 1.2, p + Vector3(0, 9.0, 0) + arm * 1.2, 0.12)
		for o: float in [-1.0, 0.0, 1.0]:
			k.cylinder(porcelain, p + Vector3(0, 9.06, 0) + arm * o, 0.05, 0.16, 6, true)
		# Cables hasta el poste siguiente, con su comba.
		var nq: Vector3 = tops[(idx + 1) % tops.size()][0]
		var nt: Vector3 = tops[(idx + 1) % tops.size()][1]
		var narm := Vector3(-nt.z, 0, nt.x)
		for o: float in [-1.0, 0.0, 1.0]:
			var a := p + Vector3(0, 9.22, 0) + arm * o
			var b := nq + Vector3(0, 9.22, 0) + narm * o
			var segs := 8
			var prev := a
			for s in range(1, segs + 1):
				var f := float(s) / segs
				var q := a.lerp(b, f) - Vector3(0, 4.0 * f * (1.0 - f) * 0.9, 0)
				k.beam(dark, prev, q, 0.025)
				prev = q
		count += 1
		if count % 8 == 0 or idx == tops.size() - 1:
			var mi := k.build()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			k = Buildings3D.Kit.new()
