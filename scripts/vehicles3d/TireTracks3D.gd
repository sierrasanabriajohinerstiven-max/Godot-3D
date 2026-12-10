class_name TireTracks3D
extends Node3D
## Huellas de neumático permanentes: una cinta por rueda pegada al suelo. El tramo que se está
## dibujando es una malla propia pequeña; al cerrarse, se funde en la malla de su celda del
## mapa (compartida por todas las motos), así quedan todas las huellas de la carrera con
## pocas llamadas de dibujo.

const SPACING := 0.35      ## m entre puntos de la huella.
const CHUNK := 40          ## puntos por tramo activo.
const CELL := 60.0         ## m: tamaño de las celdas donde se funden las huellas.

var bike: Bike3D
var _wheels: Array = []    # por rueda: {pts, mi, last}
static var _mat: ShaderMaterial
static var _cells: Dictionary = {}   # Vector2i → {mi, v, n, uv, idx}


func setup(p_bike: Bike3D) -> void:
	bike = p_bike
	top_level = true
	global_transform = Transform3D.IDENTITY
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://shaders/tire_track.gdshader")
		_mat.set_shader_parameter("grain", Circuit3D.noise_tex(0.2, 77, 128))
	for i in 2:
		var mi := _new_mi()
		add_child(mi)
		_wheels.append({"pts": [], "mi": mi, "last": Vector3.INF})


func _process(_delta: float) -> void:
	if bike == null:
		return
	for i in 2:
		var on := bike.grounded_f if i == 0 else bike.grounded_r
		var w: Dictionary = _wheels[i]
		if not on or bike.state != Bike3D.State.RIDING:
			_close(w)
			continue
		var p: Vector3 = bike.contact_p[i] + bike.contact_n[i] * 0.025
		var last: Vector3 = w.last
		if last != Vector3.INF and last.distance_to(p) < SPACING:
			continue
		if last != Vector3.INF and last.distance_to(p) > 3.0:
			_close(w)
		var pts: Array = w.pts
		pts.append([p, bike.global_basis.x, bike.contact_n[i], 0.11 if i == 0 else 0.14])
		w.last = p
		if pts.size() >= CHUNK:
			var keep: Array = pts[pts.size() - 1]
			_close(w)
			w.pts = [keep]
			w.last = keep[0]
		else:
			var arr := _strip(pts, 0)
			if not arr.is_empty():
				var am := ArrayMesh.new()
				am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				(w.mi as MeshInstance3D).mesh = am


## Cierra el tramo activo: lo funde en la celda del mapa y deja la rueda lista para otro.
func _close(w: Dictionary) -> void:
	var pts: Array = w.pts
	if pts.size() >= 2:
		var key := Vector2i(floori((pts[0][0] as Vector3).x / CELL), floori((pts[0][0] as Vector3).z / CELL))
		if not _cells.has(key) or not is_instance_valid(_cells[key].mi):
			var mi := _new_mi()
			var host: Node = get_tree().current_scene if get_tree().current_scene else get_parent()
			host.add_child(mi)   # en la escena: sigue aunque la moto se vaya
			_cells[key] = {"mi": mi, "v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "idx": PackedInt32Array()}
		var c: Dictionary = _cells[key]
		var arr := _strip(pts, (c.v as PackedVector3Array).size())
		c.v.append_array(arr[Mesh.ARRAY_VERTEX])
		c.n.append_array(arr[Mesh.ARRAY_NORMAL])
		c.uv.append_array(arr[Mesh.ARRAY_TEX_UV])
		c.idx.append_array(arr[Mesh.ARRAY_INDEX])
		var all := []
		all.resize(Mesh.ARRAY_MAX)
		all[Mesh.ARRAY_VERTEX] = c.v
		all[Mesh.ARRAY_NORMAL] = c.n
		all[Mesh.ARRAY_TEX_UV] = c.uv
		all[Mesh.ARRAY_INDEX] = c.idx
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all)
		(c.mi as MeshInstance3D).mesh = am
	w.pts = []
	w.last = Vector3.INF
	(w.mi as MeshInstance3D).mesh = null


static func _new_mi() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	return mi


## Cinta de dos vértices por punto; los índices empiezan en `base`.
static func _strip(pts: Array, base: int) -> Array:
	if pts.size() < 2:
		return []
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var along := 0.0
	for k in pts.size():
		var e: Array = pts[k]
		var p: Vector3 = e[0]
		var s: Vector3 = e[1]
		var hw: float = e[3]
		if k > 0:
			along += p.distance_to((pts[k - 1] as Array)[0])
		verts.append(p - s * hw)
		verts.append(p + s * hw)
		norms.append(e[2])
		norms.append(e[2])
		uvs.append(Vector2(0, along))
		uvs.append(Vector2(1, along))
		if k > 0:
			var b := base + k * 2
			idx.append_array([b - 2, b, b - 1, b - 1, b, b + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	return arr
