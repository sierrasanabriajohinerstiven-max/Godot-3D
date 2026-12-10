class_name TireTracks3D
extends Node3D
## Huellas de neumático que se quedan en la tierra: una cinta por rueda pegada al suelo,
## hecha por tramos (solo se reconstruye el tramo actual) y con un límite de tramos por moto.

const SPACING := 0.35      ## m entre puntos de la huella.
const CHUNK := 48          ## puntos por tramo.
const MAX_CHUNKS := 40     ## tramos guardados por rueda (~670 m de huella).

var bike: Bike3D
var _wheels: Array = []    # por rueda: {pts, chunks: Array[MeshInstance3D], cur, last}
static var _mat: ShaderMaterial


func setup(p_bike: Bike3D) -> void:
	bike = p_bike
	top_level = true
	global_transform = Transform3D.IDENTITY
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://shaders/tire_track.gdshader")
		_mat.set_shader_parameter("grain", Circuit3D.noise_tex(0.2, 77, 128))
	for i in 2:
		_wheels.append({"pts": [], "chunks": [], "cur": null, "last": Vector3.INF})


func _process(_delta: float) -> void:
	if bike == null:
		return
	for i in 2:
		var on := bike.grounded_f if i == 0 else bike.grounded_r
		var w: Dictionary = _wheels[i]
		if not on or bike.state != Bike3D.State.RIDING:
			_break(w)
			continue
		var p: Vector3 = bike.contact_p[i] + bike.contact_n[i] * 0.025
		var last: Vector3 = w.last
		if last != Vector3.INF and last.distance_to(p) < SPACING:
			continue
		if last != Vector3.INF and last.distance_to(p) > 3.0:
			_break(w)
		var side := bike.global_basis.x
		var pts: Array = w.pts
		pts.append([p, side, bike.contact_n[i], 0.11 if i == 0 else 0.14])
		w.last = p
		_rebuild(w)
		if pts.size() >= CHUNK:
			var keep: Array = pts[pts.size() - 1]
			w.cur = null
			w.pts = [keep]


## La huella se corta (salto o caída): el siguiente punto empieza un tramo nuevo.
func _break(w: Dictionary) -> void:
	w.cur = null
	w.pts = []
	w.last = Vector3.INF


func _rebuild(w: Dictionary) -> void:
	var pts: Array = w.pts
	if pts.size() < 2:
		return
	if w.cur == null:
		var mi := MeshInstance3D.new()
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		w.cur = mi
		var chunks: Array = w.chunks
		chunks.append(mi)
		if chunks.size() > MAX_CHUNKS:
			(chunks.pop_front() as Node).queue_free()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var along := 0.0
	for k in pts.size():
		var e: Array = pts[k]
		var p: Vector3 = e[0]
		var s: Vector3 = e[1]
		var n: Vector3 = e[2]
		var hw: float = e[3]
		if k > 0:
			along += p.distance_to((pts[k - 1] as Array)[0])
		verts.append(p - s * hw)
		verts.append(p + s * hw)
		norms.append(n)
		norms.append(n)
		uvs.append(Vector2(0, along))
		uvs.append(Vector2(1, along))
		if k > 0:
			var b := k * 2
			idx.append_array([b - 2, b, b - 1, b - 1, b, b + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	(w.cur as MeshInstance3D).mesh = am
